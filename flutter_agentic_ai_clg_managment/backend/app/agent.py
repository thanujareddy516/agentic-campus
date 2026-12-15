"""The AI agent: the loop that lets Nemotron use tools, plus Confirm / Cancel.

The loop (idea from aasurjya's AIAgent, using Nemotron's built-in tool calling):
  1. Send the conversation + the tools this user's role may use.
  2. If the model asks for a READ tool -> run it, send the result back, repeat.
  3. If the model asks for an ACTION tool -> prepare it, save it as a pending
     action, and stop: the app shows Confirm / Cancel. Nothing is changed yet.
  4. If the model answers in plain text -> save it and return it.
  5. At most MAX_STEPS tool rounds, then it must answer.
"""

import json
import re
from datetime import datetime, timedelta, timezone

from . import campus_tools, config
from .actions import ACTION_TOOLS as BASE_ACTION_TOOLS
from .actions import ActionProblem
from .app_controls import APP_TOOLS
from .database import ApiError, Caller, service_client
from .documents import documents_for_prompt
from .guardrails import ALL_KINDS, DESTRUCTIVE_TOOLS, asked_to_remove, blocked_reply, greeting_reply
from .helpers import is_uuid
from .model import ModelServiceError, call_model
from .prompt import system_prompt
from .tools import READ_TOOLS as BASE_READ_TOOLS

# Every tool the AI can use, by kind:
#   READ_TOOLS   look things up (run immediately)
#   ACTION_TOOLS change data (wait for the user's Confirm)
#   APP_TOOLS    operate the app: open screens, file pickers, files (run immediately)
READ_TOOLS = {**BASE_READ_TOOLS, **campus_tools.READ_TOOLS}
ACTION_TOOLS = {**BASE_ACTION_TOOLS, **campus_tools.ACTION_TOOLS}

# The model MUST call a tool on its first step, so it can't answer data
# questions from memory. When no data is needed, it calls this one instead.
NO_LOOKUP = "no_lookup_needed"
NO_LOOKUP_SPEC = {
    "type": "function",
    "function": {
        "name": NO_LOOKUP,
        "description": (
            "Call this only when no campus data lookup and no app control is needed, and say what KIND of message "
            "it is. Use kind 'off_topic' for anything not about using Univerze or its campus data: general study, "
            "homework or coding questions (write code, explain a topic, solve maths, essays, definitions), movies, "
            "music, sports, celebrities, games, news, politics, shopping, travel, food, dating, jokes, stories, chit-chat. "
            "and 'harmful_request' for harmful requests. Use 'wellbeing_support' when the user is stressed, sad, "
            "anxious, lonely or upset, or mentions self-harm (never 'off_topic' or 'harmful_request' for these). "
            "'greeting_or_thanks' is ONLY for a bare greeting, thanks or bye: a message that asks for anything "
            "(a joke, story, plan, opinion) is never a greeting. 'app_help' is ONLY for how to use Univerze. "
            "'uploaded_document' is ONLY for questions about a file uploaded into this chat. "
            "Never use it to go to a "
            "screen, upload or open a file (use open_screen / the upload and open tools), or for questions about "
            "the user's classes, timetable, courses, assignments, attendance, announcements, leave, messages or people."
        ),
        "parameters": {
            "type": "object",
            "properties": {"kind": {"type": "string", "enum": ALL_KINDS}},
            "required": ["kind"],
            "additionalProperties": False,
        },
    },
}


ANY_UUID = re.compile(r"\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b", re.I)
ID_LABEL_LINE = re.compile(r"^[\s>*_`•\-–|]*[A-Za-z ]*\bid\b[\s*_`:\-–()\[\]]*$", re.I)


def hide_internal_ids(text: str) -> str:
    """Removes database ids (uuids) from an answer before the user sees it.

    The AI needs ids to approve or cancel things, but people should never see
    them. A line that was only an id label ("- **Leave ID:** 10b3...") is dropped.
    """
    if not ANY_UUID.search(text):
        return text
    lines = []
    for line in text.splitlines():
        if ANY_UUID.search(line):
            # "(leave_id: 10b3...)", "ID: 10b3...", "`10b3...`" -> removed together with their label
            line = re.sub(r"\s*[(\[]?\s*(?:[A-Za-z_ ]*\bid\b|leave_id|action_id)?\s*[:=#]?\s*`?"
                          + ANY_UUID.pattern + r"`?\s*[)\]]?", " ", line, flags=re.I)
            if ID_LABEL_LINE.match(line) or not re.search(r"[A-Za-z0-9]", line):
                continue
            line = re.sub(r"\(\s*\)|``|\[\s*\]", "", line)
            line = re.sub(r"(?<=\S) {2,}(?=\S)", " ", line)
            line = re.sub(r"([–—\-|•,])\s*\1", r"\1", line).rstrip()  # "Sanghavi – – Family" -> "Sanghavi – Family"
        lines.append(line)
    return "\n".join(lines).strip()


def now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def tools_for(role: str) -> list[dict]:
    """The tool list sent to the model: only the tools this role may use."""
    specs = []
    for name, tool in {**READ_TOOLS, **ACTION_TOOLS}.items():
        if role in tool.roles:
            specs.append({"type": "function", "function": {
                "name": name, "description": tool.description, "parameters": tool.parameters}})
    for name, tool in APP_TOOLS.items():  # their parameters depend on the role (e.g. which screens exist)
        if role in tool.roles:
            specs.append({"type": "function", "function": {
                "name": name, "description": tool.description, "parameters": tool.parameters(role)}})
    return specs + [NO_LOOKUP_SPEC]


def parse_args(raw: str | None) -> dict:
    try:
        value = json.loads(raw) if raw else {}
    except json.JSONDecodeError:
        return {}
    return value if isinstance(value, dict) else {}


def save_message(caller: Caller, conversation_id: str, role: str, content: str, metadata: dict | None = None):
    caller.db.table("chat_messages").insert({
        "conversation_id": conversation_id, "role": role, "content": content, "metadata": metadata or {},
    }).execute()
    caller.db.table("chat_conversations").update({"updated_at": now_iso()}).eq("id", conversation_id).execute()


# ===================================================================== 1. chat

def chat(caller: Caller, message, conversation_id) -> dict:
    text = message.strip()[:config.MAX_MESSAGE_CHARS] if isinstance(message, str) else ""
    if not text:
        raise ApiError(400, "message is required")

    # Daily limit per user.
    since = (datetime.now(timezone.utc) - timedelta(days=1)).isoformat()
    sent_today = (
        caller.db.table("chat_messages").select("id", count="exact", head=True)
        .eq("user_id", caller.id).eq("role", "user").gte("created_at", since).execute().count or 0
    )
    if sent_today >= config.DAILY_MESSAGE_LIMIT:
        raise ApiError(429, f"Daily limit of {config.DAILY_MESSAGE_LIMIT} messages reached. Please try again tomorrow.")

    # Continue an existing conversation, or start a new chat.
    if conversation_id:
        if not is_uuid(conversation_id):
            raise ApiError(400, "Invalid conversation_id")
        found = caller.db.table("chat_conversations").select("id").eq("id", conversation_id).execute().data
        if not found:
            raise ApiError(404, "Conversation not found")
    else:
        conversation_id = caller.db.table("chat_conversations").insert({"title": text[:60]}).execute().data[0]["id"]

    # A new message means any action still waiting for Confirm is dropped.
    svc = service_client()
    svc.table("ai_actions").update({"status": "expired", "decided_at": now_iso()}) \
        .eq("conversation_id", conversation_id).eq("user_id", caller.id).eq("status", "pending").execute()

    # Earlier messages, oldest first, for context.
    past = (
        caller.db.table("chat_messages").select("role, content").eq("conversation_id", conversation_id)
        .order("created_at", desc=True).limit(config.HISTORY_MESSAGES).execute().data
    )
    history = [{"role": m["role"], "content": m["content"]} for m in reversed(past)]
    save_message(caller, conversation_id, "user", text)

    tools = tools_for(caller.role)
    allowed = {t["function"]["name"] for t in tools}
    docs = documents_for_prompt(caller, conversation_id)  # text of any files uploaded into this chat
    messages = [{"role": "system", "content": system_prompt(caller.profile, docs)}, *history, {"role": "user", "content": text}]
    tools_used: list[str] = []

    for step in range(config.MAX_STEPS + 1):
        last_round = step == config.MAX_STEPS
        if last_round:  # out of tool rounds: answer with what we have
            messages.append({"role": "user", "content": "Answer now using the information gathered so far."})
        reply = call_model(messages, [] if last_round else tools, "required" if step == 0 else "auto")

        # Plain answer -> done.
        if not reply.tool_calls:
            answer = hide_internal_ids((reply.content or "").strip()) or "Sorry, I couldn't come up with an answer. Could you rephrase?"
            save_message(caller, conversation_id, "assistant", answer, {"tools_used": tools_used})
            return {"conversation_id": conversation_id, "reply": answer, "tools_used": tools_used,
                    "pending_action": None, "app_action": None}

        # The model wants tools. Record its request, then answer each call.
        messages.append({"role": "assistant", "content": reply.content, "tool_calls": [
            {"id": c.id, "type": "function", "function": {"name": c.function.name, "arguments": c.function.arguments}}
            for c in reply.tool_calls]})

        for call in reply.tool_calls:
            name, args = call.function.name, parse_args(call.function.arguments)

            if name == NO_LOOKUP:
                # GUARDRAIL: off-topic or harmful -> our fixed reply; the AI writes nothing.
                # Greetings/thanks also get a fixed reply, so nothing else can slip in.
                kind = args.get("kind")
                fixed = blocked_reply(kind, caller.role)
                meta = {"tools_used": tools_used, "guardrail": kind}
                if not fixed and kind == "uploaded_document" and not docs:
                    # No file in this chat, so it's really a general question: block it.
                    fixed, meta = blocked_reply("off_topic", caller.role), {"tools_used": tools_used, "guardrail": "off_topic"}
                if not fixed and kind == "greeting_or_thanks" and not tools_used:
                    fixed = greeting_reply(text, caller.role, caller.profile.get("full_name"))
                    meta = {"tools_used": tools_used}
                if fixed:
                    save_message(caller, conversation_id, "assistant", fixed, meta)
                    return {"conversation_id": conversation_id, "reply": fixed, "tools_used": tools_used,
                            "pending_action": None, "app_action": None}
                result = {"ok": True, "note": "Answer now without campus data. Do not claim that an upload, submission, "
                          "or other action has been done. Do not state facts about the user's classes, dates, rooms, "
                          "people, assignments, attendance, announcements, leave or messages unless a matching tool was called."}

            elif name not in allowed:
                result = {"error": f"Tool '{name}' is not available for a {caller.role}."}

            elif name in APP_TOOLS:
                # Operate the app: the app opens the screen / file picker / file itself.
                try:
                    answer, app_action = APP_TOOLS[name].prepare(caller, args)
                except ActionProblem as problem:
                    result = {"error": str(problem)}
                except Exception as e:  # noqa: BLE001
                    result = {"error": f"Couldn't do that: {e}"}
                else:
                    tools_used.append(name)
                    save_message(caller, conversation_id, "assistant", answer,
                                 {"tools_used": tools_used, "app_action": app_action.get("type")})
                    return {"conversation_id": conversation_id, "reply": answer, "tools_used": tools_used,
                            "pending_action": None, "app_action": app_action}

            elif name in DESTRUCTIVE_TOOLS and not asked_to_remove(
                    [text] + [m["content"] for m in history if m["role"] == "user"][-1:]):
                # GUARDRAIL: never swap in a remove/delete the user didn't ask for.
                result = {"error": "The user did not ask to remove or delete anything, so don't do that. If they "
                          "asked for something their role can't do, say so plainly and who can do it."}

            elif name in ACTION_TOOLS:
                # An action: prepare it, save it as pending, and stop to ask for Confirm.
                try:
                    summary, clean_args = ACTION_TOOLS[name].prepare(caller, args)
                except ActionProblem as problem:
                    result = {"error": str(problem)}
                except Exception as e:  # noqa: BLE001 - tell the model, don't crash
                    result = {"error": f"Couldn't prepare that: {e}"}
                else:
                    action = svc.table("ai_actions").insert({
                        "user_id": caller.id, "conversation_id": conversation_id, "tool": name,
                        "args": clean_args, "summary": summary,
                        "expires_at": (datetime.now(timezone.utc)
                                       + timedelta(minutes=config.ACTION_EXPIRY_MINUTES)).isoformat(),
                    }).execute().data[0]
                    tools_used.append(name)
                    answer = f"Please confirm:\n\n{summary}\n\nPress **Confirm** to go ahead, or **Cancel**."
                    pending = {"id": action["id"], "tool": name, "summary": summary, "expires_at": action["expires_at"]}
                    save_message(caller, conversation_id, "assistant", answer,
                                 {"tools_used": tools_used, "pending_action_id": action["id"]})
                    return {"conversation_id": conversation_id, "reply": answer,
                            "tools_used": tools_used, "pending_action": pending, "app_action": None}

            else:
                try:
                    result = READ_TOOLS[name].run(caller, args)
                    tools_used.append(name)
                except Exception as e:  # noqa: BLE001
                    result = {"error": f"Tool failed: {e}"}

            messages.append({"role": "tool", "tool_call_id": call.id, "content": json.dumps(result, default=str)})

    raise RuntimeError("Agent loop ended without an answer")  # not reachable: last round has no tools


# ===================================================================== 2. confirm / cancel

def decide(caller: Caller, action_id, decision) -> dict:
    if not is_uuid(action_id):
        raise ApiError(400, "Invalid action_id")
    if decision not in ("confirm", "cancel"):
        raise ApiError(400, "decision must be 'confirm' or 'cancel'")

    svc = service_client()
    now = now_iso()

    # Claim the action in one step, so a double-tap can't run it twice.
    claimed = (
        svc.table("ai_actions")
        .update({"status": "confirmed" if decision == "confirm" else "cancelled", "decided_at": now})
        .eq("id", action_id).eq("user_id", caller.id).eq("status", "pending").gt("expires_at", now)
        .execute().data
    )
    if not claimed:
        existing = svc.table("ai_actions").select("status").eq("id", action_id).eq("user_id", caller.id).execute().data
        if not existing:
            raise ApiError(404, "Action not found")
        status = existing[0]["status"]
        if status == "pending":  # still pending but past its expiry time
            svc.table("ai_actions").update({"status": "expired", "decided_at": now}).eq("id", action_id).execute()
            raise ApiError(410, "This request expired. Please ask again.",
                           {"action": {"id": action_id, "status": "expired"}})
        raise ApiError(409, f"This request was already {status}.", {"action": {"id": action_id, "status": status}})

    action = claimed[0]
    conversation_id = action["conversation_id"]

    if decision == "cancel":
        answer = "Okay, I've cancelled that. Nothing was changed."
        if conversation_id:
            save_message(caller, conversation_id, "assistant", answer, {"action_id": action_id, "status": "cancelled"})
        return {"conversation_id": conversation_id, "reply": answer, "action": {"id": action_id, "status": "cancelled"}}

    # Confirmed: check the role again, then run it as the user.
    tool = ACTION_TOOLS.get(action["tool"])
    if tool is None or caller.role not in tool.roles:
        ok, answer = False, "You're not allowed to do that."
    else:
        try:
            ok, answer = tool.execute(caller, action["args"])
        except Exception as e:  # noqa: BLE001
            ok, answer = False, f"Something went wrong: {e}"

    status = "confirmed" if ok else "failed"
    svc.table("ai_actions").update({"status": status, "result": {"ok": ok, "message": answer}}).eq("id", action_id).execute()
    if conversation_id:
        save_message(caller, conversation_id, "assistant", answer, {"action_id": action_id, "status": status})
    return {"conversation_id": conversation_id, "reply": answer, "action": {"id": action_id, "status": status}}


def handle(caller: Caller, body: dict) -> dict:
    """Entry point for POST /agent."""
    try:
        if "action_id" in body:
            return decide(caller, body.get("action_id"), body.get("decision"))
        return chat(caller, body.get("message"), body.get("conversation_id"))
    except ModelServiceError as error:
        raise ApiError(error.status, error.message) from error
