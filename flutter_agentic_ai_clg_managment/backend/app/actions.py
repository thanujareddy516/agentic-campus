"""Action tools: they CHANGE data, so the AI never runs them directly.

Each action has two steps:

  prepare(caller, args) -> checks everything and returns a plain-English
                           summary + cleaned arguments. The agent saves this as
                           a "pending action" and the app shows Confirm / Cancel.
                           If something is wrong it raises ActionProblem, and the
                           AI explains the problem to the user instead.

  execute(caller, args) -> runs ONLY after the user presses Confirm.
                           Returns (ok, message shown in the chat).

Both run as the logged-in user, so the database's own rules apply on top.
"""

from dataclasses import dataclass
from typing import Callable

from postgrest.exceptions import APIError

from .database import Caller
from .helpers import (
    clean_text, find_my_course, is_uuid, like_safe, parse_date, pretty_range, today,
)


class ActionProblem(Exception):
    """Something is wrong with the request; the message goes back to the AI."""


@dataclass
class ActionTool:
    roles: list[str]
    description: str
    parameters: dict
    prepare: Callable[[Caller, dict], tuple[str, dict]]   # -> (summary, cleaned args)
    execute: Callable[[Caller, dict], tuple[bool, str]]   # -> (ok, message)


def friendly(error: Exception) -> str:
    """Turns a database error into something a student or teacher understands."""
    text = error.message if isinstance(error, APIError) and error.message else str(error)
    if "row-level security" in text or "permission denied" in text:
        return "You don't have permission to do that."
    return text


# ----------------------------------------------------------------- apply_leave (students)

def prepare_apply_leave(caller: Caller, args: dict) -> tuple[str, dict]:
    start, end = parse_date(args.get("from_date")), parse_date(args.get("to_date"))
    reason = clean_text(args.get("reason"), 500)
    if not start or not end:
        raise ActionProblem("Dates must be in YYYY-MM-DD format.")
    if start < today():
        raise ActionProblem("Leave cannot start in the past.")
    if end < start:
        raise ActionProblem("The last day is before the first day.")
    if (end - start).days > 30:
        raise ActionProblem("Leave cannot be longer than 31 days.")
    if len(reason) < 3:
        raise ActionProblem("Ask the student for a reason for the leave.")

    course = None
    if isinstance(args.get("course_code"), str) and args["course_code"].strip():
        course = find_my_course(caller, args["course_code"])
        if not course:
            raise ActionProblem(f"The student is not enrolled in {args['course_code']}.")

    for_what = f"{course['code']} {course['name']}" if course else "all classes"
    summary = f"Apply for leave on {pretty_range(start, end)} for {for_what}.\nReason: {reason}"
    return summary, {
        "from_date": start.isoformat(), "to_date": end.isoformat(), "reason": reason,
        "course_id": course["id"] if course else None,
        "course_label": course["code"] if course else "all classes",
    }


def execute_apply_leave(caller: Caller, args: dict) -> tuple[bool, str]:
    try:
        caller.db.table("leave_requests").insert({
            "from_date": args["from_date"], "to_date": args["to_date"],
            "reason": args["reason"], "course_id": args["course_id"],
        }).execute()
    except APIError as e:
        return False, f"Couldn't apply for leave: {friendly(e)}"
    return True, (f"✅ Leave request sent for {pretty_range(args['from_date'], args['to_date'])} "
                  f"({args['course_label']}). You'll see the teacher's decision in your leave requests.")


# ----------------------------------------------------------------- cancel_leave (students)

def prepare_cancel_leave(caller: Caller, args: dict) -> tuple[str, dict]:
    if not is_uuid(args.get("leave_id")):
        raise ActionProblem("Invalid leave_id. Call get_my_leave_requests to find it.")
    rows = (
        caller.db.table("leave_requests").select("id, from_date, to_date, status, courses(code)")
        .eq("id", args["leave_id"]).eq("student_id", caller.id).execute().data
    )
    if not rows:
        raise ActionProblem("No leave request with that id. Call get_my_leave_requests to find it.")
    leave = rows[0]
    if leave["status"] != "pending":
        raise ActionProblem(f"That request is already {leave['status']} and can't be cancelled.")
    when = pretty_range(leave["from_date"], leave["to_date"])
    course = (leave.get("courses") or {}).get("code", "all classes")
    return f"Cancel your leave request for {when} ({course}).", {"leave_id": leave["id"], "label": when}


def execute_cancel_leave(caller: Caller, args: dict) -> tuple[bool, str]:
    try:
        deleted = (
            caller.db.table("leave_requests").delete()
            .eq("id", args["leave_id"]).eq("status", "pending").execute().data
        )
    except APIError as e:
        return False, f"Couldn't cancel: {friendly(e)}"
    if not deleted:
        return False, "That request was already reviewed, so it can't be cancelled now."
    return True, f"✅ Your leave request for {args['label']} has been cancelled."


# ----------------------------------------------------------------- review_leave (teachers, Dean)

def prepare_review_leave(caller: Caller, args: dict) -> tuple[str, dict]:
    if not is_uuid(args.get("leave_id")):
        raise ActionProblem("Invalid leave_id. Call get_pending_leave_requests to find it.")
    decision = args.get("decision")
    if decision not in ("approved", "rejected"):
        raise ActionProblem("decision must be 'approved' or 'rejected'.")
    rows = (
        caller.db.table("leave_requests")
        .select("id, from_date, to_date, reason, status, courses(code), "
                "student:profiles!leave_requests_student_id_fkey(full_name, roll_number)")
        .eq("id", args["leave_id"]).execute().data
    )
    if not rows:
        raise ActionProblem("No leave request with that id that you can review.")
    leave = rows[0]
    if leave["status"] != "pending":
        raise ActionProblem(f"That request was already {leave['status']}.")

    student = leave.get("student") or {}
    who = student.get("full_name", "the student") + (f" ({student['roll_number']})" if student.get("roll_number") else "")
    note = clean_text(args.get("note"), 500)
    summary = (f"{'Approve' if decision == 'approved' else 'Reject'} {who}'s leave for "
               f"{pretty_range(leave['from_date'], leave['to_date'])} "
               f"({(leave.get('courses') or {}).get('code', 'all classes')}).\nReason given: {leave['reason']}")
    if note:
        summary += f"\nYour note: {note}"
    return summary, {"leave_id": leave["id"], "decision": decision, "note": note or None, "who": who}


def execute_review_leave(caller: Caller, args: dict) -> tuple[bool, str]:
    try:
        result = caller.db.rpc("review_leave_request", {
            "p_leave_id": args["leave_id"], "p_decision": args["decision"], "p_note": args["note"],
        }).execute().data
    except APIError as e:
        return False, f"Couldn't review: {friendly(e)}"
    if not (result or {}).get("success"):
        reasons = {"already_reviewed": "it was already reviewed", "not_allowed": "you can't review this request",
                   "not_found": "it no longer exists"}
        return False, f"Couldn't review: {reasons.get((result or {}).get('error'), 'unknown error')}."
    verb = "Approved" if args["decision"] == "approved" else "Rejected"
    return True, f"✅ {verb} {args['who']}'s leave request."


# ----------------------------------------------------------------- post_announcement (teachers, Dean)

def prepare_post_announcement(caller: Caller, args: dict) -> tuple[str, dict]:
    title, body = clean_text(args.get("title"), 120), clean_text(args.get("body"), 2000)
    if not title or not body:
        raise ActionProblem("An announcement needs a title and some text.")
    course = None
    if isinstance(args.get("course_code"), str) and args["course_code"].strip():
        course = find_my_course(caller, args["course_code"])
        if not course:
            raise ActionProblem(f"You don't teach {args['course_code']}, so you can't post to it.")
    audience = f"{course['code']} students" if course else "everyone"
    return (f"Post this announcement to {audience}:\n**{title}**\n{body}",
            {"title": title, "body": body, "course_id": course["id"] if course else None, "audience": audience})


def execute_post_announcement(caller: Caller, args: dict) -> tuple[bool, str]:
    try:
        caller.db.table("announcements").insert({
            "title": args["title"], "body": args["body"], "course_id": args["course_id"],
        }).execute()
    except APIError as e:
        return False, f"Couldn't post: {friendly(e)}"
    return True, f"✅ Announcement \"{args['title']}\" posted to {args['audience']}."


# ----------------------------------------------------------------- send_message (everyone)

def prepare_send_message(caller: Caller, args: dict) -> tuple[str, dict]:
    name = like_safe(clean_text(args.get("recipient_name"), 100))
    body = clean_text(args.get("body"), 2000)
    if not name:
        raise ActionProblem("Who should the message go to?")
    if not body:
        raise ActionProblem("What should the message say?")

    matches = (
        caller.db.table("profiles").select("id, full_name, role")
        .ilike("full_name", f"%{name}%").neq("id", caller.id).limit(10).execute().data
    )
    # Keep only people this user is allowed to message (database rule can_message).
    allowed = [p for p in matches if caller.db.rpc("can_message", {"p_recipient": p["id"]}).execute().data is True]
    if not allowed:
        raise ActionProblem(f'There\'s no one called "{name}" that you can message.')
    if len(allowed) > 1:
        raise ActionProblem(f"Several people match: {', '.join(p['full_name'] for p in allowed)}. Ask which one.")
    to = allowed[0]
    return (f"Send a message to {to['full_name']} ({to['role']}):\n\"{body}\"",
            {"recipient_id": to["id"], "recipient_name": to["full_name"], "body": body})


def execute_send_message(caller: Caller, args: dict) -> tuple[bool, str]:
    try:
        caller.db.table("messages").insert({"recipient_id": args["recipient_id"], "body": args["body"]}).execute()
    except APIError as e:
        return False, f"Couldn't send: {friendly(e)}"
    return True, f"✅ Message sent to {args['recipient_name']}."


# ----------------------------------------------------------------- the list the AI sees

ACTION_TOOLS: dict[str, ActionTool] = {
    "apply_leave": ActionTool(
        ["student"],
        "Apply for leave. Dates must be YYYY-MM-DD (work out 'tomorrow' etc. from today's date). "
        "Give course_code for one course, or omit it for all classes. Needs the user's confirmation.",
        {"type": "object", "properties": {
            "from_date": {"type": "string", "description": "First day of leave, YYYY-MM-DD."},
            "to_date": {"type": "string", "description": "Last day of leave, YYYY-MM-DD (same as from_date for one day)."},
            "reason": {"type": "string", "description": "Why the student needs leave."},
            "course_code": {"type": "string", "description": "Optional course code, e.g. CS301."},
        }, "required": ["from_date", "to_date", "reason"], "additionalProperties": False},
        prepare_apply_leave, execute_apply_leave),
    "cancel_leave": ActionTool(
        ["student"],
        "Cancel one of the student's own PENDING leave requests. Get the leave_id from get_my_leave_requests "
        "first. Needs the user's confirmation.",
        {"type": "object", "properties": {
            "leave_id": {"type": "string", "description": "The leave_id from get_my_leave_requests."},
        }, "required": ["leave_id"], "additionalProperties": False},
        prepare_cancel_leave, execute_cancel_leave),
    "review_leave": ActionTool(
        ["teacher", "admin"],
        "Approve or reject a pending leave request. Get the leave_id from get_pending_leave_requests first. "
        "Needs the user's confirmation.",
        {"type": "object", "properties": {
            "leave_id": {"type": "string", "description": "The leave_id from get_pending_leave_requests."},
            "decision": {"type": "string", "enum": ["approved", "rejected"]},
            "note": {"type": "string", "description": "Optional note to the student."},
        }, "required": ["leave_id", "decision"], "additionalProperties": False},
        prepare_review_leave, execute_review_leave),
    "post_announcement": ActionTool(
        ["teacher", "admin"],
        "Post an announcement. Give course_code to send it only to that course's students, or omit it for "
        "everyone. Needs the user's confirmation.",
        {"type": "object", "properties": {
            "title": {"type": "string", "description": "Short title."},
            "body": {"type": "string", "description": "The announcement text."},
            "course_code": {"type": "string", "description": "Optional course code, e.g. CS301."},
        }, "required": ["title", "body"], "additionalProperties": False},
        prepare_post_announcement, execute_post_announcement),
    "send_message": ActionTool(
        ["student", "teacher", "admin"],
        "Send a direct message. Students can message their own teachers and the Dean; teachers can message "
        "their students, other teachers and the Dean; the Dean can message anyone. Needs the user's confirmation.",
        {"type": "object", "properties": {
            "recipient_name": {"type": "string", "description": "Full or partial name of the person."},
            "body": {"type": "string", "description": "The message text."},
        }, "required": ["recipient_name", "body"], "additionalProperties": False},
        prepare_send_message, execute_send_message),
}
