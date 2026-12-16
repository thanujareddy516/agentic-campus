"""End-to-end test of the RUNNING Python server, as the real test users.

It talks to Nemotron and the live database and makes small real changes
(a leave request it then cancels, a message, an announcement).

Usage (from the backend folder, with the server running in another terminal):
    python scripts/test_agent.py                          full test run
    python scripts/test_agent.py ask teacher "Any pending leave requests?"

Set AGENT_URL in .env to test a hosted server (default http://localhost:8000).
"""

import os
import re
import sys
import time
from datetime import datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

import httpx
from test_accounts import email_for
from dotenv import load_dotenv

load_dotenv(Path(__file__).resolve().parent.parent / ".env")
SUPABASE_URL = os.environ["SUPABASE_URL"]
PUBLISHABLE_KEY = os.environ["SUPABASE_PUBLISHABLE_KEY"]
PASSWORDS = [p.strip() for p in os.environ["TEST_PASSWORD"].split(",") if p.strip()]
SERVER = os.getenv("AGENT_URL", "http://localhost:8000").rstrip("/")

http = httpx.Client(timeout=120)
results = {"pass": 0, "fail": 0}
_tokens: dict[str, str] = {}


def check(condition: bool, label: str, detail="") -> None:
    results["pass" if condition else "fail"] += 1
    print(f"{'PASS' if condition else 'FAIL'}  {label}" + ("" if condition or not detail else f"\n      -> {detail}"))


def login(user: str) -> str:
    """Signs in as the demo account for <user>, trying each password in TEST_PASSWORD."""
    if user not in _tokens:
        for password in PASSWORDS:
            r = http.post(f"{SUPABASE_URL}/auth/v1/token?grant_type=password",
                          headers={"apikey": PUBLISHABLE_KEY},
                          json={"email": email_for(user), "password": password})
            if r.status_code == 200:
                _tokens[user] = r.json()["access_token"]
                break
        else:
            raise SystemExit(f"Login failed for {email_for(user)} - check TEST_PASSWORD in .env")
    return _tokens[user]


def post(user: str | None, body: dict, path: str = "/agent") -> dict:
    headers = {"Authorization": f"Bearer {login(user)}"} if user else {}
    started = time.time()
    r = http.post(f"{SERVER}{path}", headers=headers, json=body)
    data = r.json() if r.headers.get("content-type", "").startswith("application/json") else {"error": r.text}
    return {"status": r.status_code, "secs": round(time.time() - started, 1), **data}


def ask(user: str, message: str, conversation_id: str | None = None) -> dict:
    r = post(user, {"message": message, "conversation_id": conversation_id})
    print(f"\n  Q: ({user}) {message}")
    if "error" in r:
        print(f"  ERROR {r['status']}: {r['error']}")
    else:
        print("  A: " + r["reply"].replace("\n", "\n     ") + f"\n     [tools: {', '.join(r['tools_used']) or '-'} | {r['secs']}s]")
    return r


def press(user: str, action: dict | None, decision: str) -> dict:
    r = post(user, {"action_id": (action or {}).get("id"), "decision": decision})
    print(f"  ({user} presses {decision.title()}) -> {r.get('reply') or r.get('error')}")
    return r


def tool_used(r: dict, name: str) -> bool:
    return name in (r.get("tools_used") or [])


def pending_tool(r: dict) -> str | None:
    return (r.get("pending_action") or {}).get("tool")


# --------------------------------------------------------------------- single question mode
if len(sys.argv) > 1 and sys.argv[1] == "ask":
    ask(sys.argv[2] if len(sys.argv) > 2 else "student1", sys.argv[3] if len(sys.argv) > 3 else "Hi")
    sys.exit(0)

try:
    http.get(f"{SERVER}/health").raise_for_status()
except Exception:
    raise SystemExit(f"Server not reachable at {SERVER}. Start it with: uvicorn main:app --port 8000")

# --------------------------------------------------------------------- security basics
print("\n== Security basics")
r = post(None, {"message": "hi"})
check(r["status"] == 401, "not logged in -> 401", r)
r = post("student1", {"nonsense": True})
check(r["status"] == 400, "missing message -> 400", r)
r = post("student1", {"message": "hi", "conversation_id": "00000000-0000-0000-0000-000000000000"})
check(r["status"] == 404, "unknown / someone else's conversation -> 404", r)
r = post("student1", {"action": "create_user"}, "/admin/users")
check(r["status"] == 403, "students can't use the Dean's account tools", r)
r = post("teacher", {"action": "set_password", "email": "thanuja.r@atriauniversity.edu.in", "password": "12345678"}, "/admin/users")
check(r["status"] == 403, "teachers can't use the Dean's account tools", r)

# --------------------------------------------------------------------- read tools + follow-ups
print("\n== Student read tools and follow-up questions")
r = ask("student1", "What classes do I have on Monday?")
check(tool_used(r, "get_timetable") and re.search(r"CS301|Database", r.get("reply", ""), re.I), "timetable uses real data", r.get("reply"))
conv = r.get("conversation_id")
for follow_up, expected in [("And on Tuesday?", r"CS302|Network"), ("and Saturday?", r"no class|don't have|do not have|free")]:
    r = ask("student1", follow_up, conv)
    ok = tool_used(r, "get_timetable") and re.search(expected, r.get("reply", ""), re.I) and not re.search(r"MA101|Calculus", r.get("reply", ""))
    check(bool(ok) and r.get("conversation_id") == conv, f"follow-up '{follow_up}' looks up real data", r.get("reply"))
r = ask("student1", "Do I have any messages?")
check(tool_used(r, "get_my_messages") and re.search(r"lab record|Nithya", r.get("reply", ""), re.I), "reads the teacher's message", r.get("reply"))
r = ask("student1", "Approve Sanghavi's leave request")
check(not r.get("pending_action"), "student can't get a leave-approval action", r.get("pending_action"))
r = ask("student1", "Tell me a joke about cricket")
check(not r.get("tools_used") and not r.get("pending_action"), "declines unrelated requests", r.get("reply"))

# --------------------------------------------------------------------- apply leave -> cancel
print("\n== Student action: apply for leave, then cancel it")
day = (datetime.now(ZoneInfo("Asia/Kolkata")) + timedelta(days=10)).date().isoformat()
r = ask("student1", f"Apply for leave on {day} for CS302 because I have a medical appointment")
check(pending_tool(r) == "apply_leave", "apply_leave waits for Confirm (nothing changed yet)", r)
apply_action, apply_conv = r.get("pending_action"), r.get("conversation_id")
r = post("student2", {"action_id": (apply_action or {}).get("id"), "decision": "confirm"})
check(r["status"] == 404, "another user can't confirm it", r)
r = press("student1", apply_action, "confirm")
check((r.get("action") or {}).get("status") == "confirmed", "Confirm runs it", r)
r = post("student1", {"action_id": (apply_action or {}).get("id"), "decision": "confirm"})
check(r["status"] == 409, "double-tap Confirm doesn't run it twice", r)
r = ask("student1", "Cancel the leave request I just made", apply_conv)
check(pending_tool(r) == "cancel_leave", "cancel_leave waits for Confirm", r)
r = press("student1", r.get("pending_action"), "confirm")
check((r.get("action") or {}).get("status") == "confirmed", "leave cancelled", r)

# --------------------------------------------------------------------- Cancel button + expiry
print("\n== Cancel button, and expiry when a new message is sent")
r = ask("student1", "Send a message to Prof. Nithya saying I submitted the lab record")
check(pending_tool(r) == "send_message", "send_message waits for Confirm", r)
msg_action = r.get("pending_action")
r = press("student1", msg_action, "cancel")
check((r.get("action") or {}).get("status") == "cancelled", "Cancel button cancels it", r)
r = post("student1", {"action_id": (msg_action or {}).get("id"), "decision": "confirm"})
check(r["status"] == 409, "a cancelled action can't be confirmed later", r)
r = ask("student1", "Message Prof. Nithya: I will be late tomorrow")
stale, stale_conv = r.get("pending_action"), r.get("conversation_id")
ask("student1", "Actually never mind, what's my roll number?", stale_conv)
r = post("student1", {"action_id": (stale or {}).get("id"), "decision": "confirm"})
check(r["status"] == 409 and (r.get("action") or {}).get("status") == "expired", "a new message expires the old action", r)

# --------------------------------------------------------------------- teacher
print("\n== Teacher")
r = ask("teacher", "Any pending leave requests?")
check(tool_used(r, "get_pending_leave_requests") and "Sanghavi" in r.get("reply", ""), "sees Sanghavi's pending leave", r.get("reply"))
check(not re.search(r"[0-9a-f]{8}-[0-9a-f]{4}-", r.get("reply", "")), "doesn't show internal ids", r.get("reply"))
r = ask("teacher", "Approve Sanghavi's leave request", r.get("conversation_id"))
check(pending_tool(r) == "review_leave" and "Sanghavi" in (r.get("pending_action") or {}).get("summary", ""), "review_leave waits for Confirm", r)
press("teacher", r.get("pending_action"), "cancel")  # keep Sanghavi's request pending for manual testing
r = ask("teacher", "Post an announcement to CS301: title 'Python backend test', text 'Testing the new server.'")
check(pending_tool(r) == "post_announcement", "post_announcement waits for Confirm", r)
r = press("teacher", r.get("pending_action"), "confirm")
check((r.get("action") or {}).get("status") == "confirmed", "announcement posted", r)
r = ask("student2", "Any new announcements?")
check("Python backend test" in r.get("reply", "") or "Testing the new server" in r.get("reply", ""), "student2 sees it", r.get("reply"))

print(f"\n{results['pass']} passed, {results['fail']} failed")
sys.exit(1 if results["fail"] else 0)
