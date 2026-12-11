"""Read-only AI tools: they look things up and run immediately.

Each tool is a normal Python function `(caller, args) -> dict`, plus a small
description that tells the AI when to use it and what arguments it takes
(the "parameters" are JSON Schema, the format the AI understands).

Every query uses caller.db, i.e. runs AS THE LOGGED-IN USER, so the database's
row-level security limits what each tool can return.
"""

from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from typing import Callable

from .database import Caller
from .helpers import DAYS, find_my_course, like_safe, my_course_ids

NO_PARAMS = {"type": "object", "properties": {}, "additionalProperties": False}


@dataclass
class ReadTool:
    roles: list[str]           # who may use it: "student", "teacher", "admin"
    description: str           # tells the AI when to use it
    parameters: dict           # JSON Schema of the arguments
    run: Callable[[Caller, dict], dict]


# ----------------------------------------------------------------- the tools

def get_my_profile(caller: Caller, args: dict) -> dict:
    rows = (
        caller.db.table("profiles")
        .select("full_name, email, role, roll_number, employee_id, semester, departments(name, code)")
        .eq("id", caller.id).execute().data
    )
    return rows[0] if rows else {}


def get_my_courses(caller: Caller, args: dict) -> dict:
    ids = my_course_ids(caller)
    if not ids:
        return {"courses": []}
    rows = caller.db.table("courses").select("id, code, name, credits, semester").in_("id", ids).order("code").execute().data
    # Include each course's materials too: people often ask "course materials" and the
    # model may pick this tool, so it must have the real materials to answer from.
    materials: dict[str, list] = {}
    for m in (caller.db.table("course_materials").select("course_id, title, original_file_name")
              .in_("course_id", ids).order("created_at", desc=True).execute().data):
        materials.setdefault(m["course_id"], []).append(f'{m["title"]} ({m["original_file_name"]})')
    return {"courses": [{
        "code": r["code"], "name": r["name"], "credits": r["credits"], "semester": r["semester"],
        "materials": materials.get(r["id"], []),
    } for r in rows]}


def get_timetable(caller: Caller, args: dict) -> dict:
    ids = my_course_ids(caller)
    if isinstance(args.get("course_code"), str) and args["course_code"].strip():
        course = find_my_course(caller, args["course_code"])
        ids = [course["id"]] if course else []
    if not ids:
        return {"classes": []}

    query = (
        caller.db.table("timetable_entries")
        .select("day_of_week, start_time, end_time, courses(code, name), classrooms(name, building), profiles(full_name)")
        .in_("course_id", ids)
        .order("day_of_week").order("start_time")
    )
    if caller.role == "teacher":
        query = query.eq("faculty_id", caller.id)
    if args.get("day") in DAYS[1:]:
        query = query.eq("day_of_week", DAYS.index(args["day"]))

    classes = []
    for r in query.execute().data:
        room = r.get("classrooms") or {}
        classes.append({
            "day": DAYS[r["day_of_week"]],
            "start": str(r["start_time"])[:5],
            "end": str(r["end_time"])[:5],
            "course": f'{r["courses"]["code"]} {r["courses"]["name"]}' if r.get("courses") else None,
            "room": ", ".join(x for x in [room.get("name"), room.get("building")] if x) or None,
            "teacher": (r.get("profiles") or {}).get("full_name"),
        })
    return {"classes": classes}


def get_announcements(caller: Caller, args: dict) -> dict:
    limit = min(max(int(args.get("limit") or 5), 1), 20)
    rows = (
        caller.db.table("announcements")
        .select("title, body, created_at, courses(code), profiles(full_name)")
        .order("created_at", desc=True).limit(limit).execute().data
    )
    return {"announcements": [{
        "title": a["title"],
        "body": a["body"],
        "for": (a.get("courses") or {}).get("code", "everyone"),
        "by": (a.get("profiles") or {}).get("full_name"),
        "posted": a["created_at"],
    } for a in rows]}


def get_my_leave_requests(caller: Caller, args: dict) -> dict:
    rows = (
        caller.db.table("leave_requests")
        .select("id, from_date, to_date, reason, status, review_note, courses(code)")
        .eq("student_id", caller.id).order("from_date", desc=True).execute().data
    )
    return {"leave_requests": [{
        "leave_id": l["id"], "from": l["from_date"], "to": l["to_date"], "reason": l["reason"],
        "for": (l.get("courses") or {}).get("code", "all classes"),
        "status": l["status"], "teacher_note": l["review_note"],
    } for l in rows]}


def get_pending_leave_requests(caller: Caller, args: dict) -> dict:
    rows = (
        caller.db.table("leave_requests")
        .select("id, from_date, to_date, reason, courses(code), "
                "student:profiles!leave_requests_student_id_fkey(full_name, roll_number)")
        .eq("status", "pending").order("from_date").execute().data
    )
    return {"pending": [{
        "leave_id": l["id"],
        "student": (l.get("student") or {}).get("full_name"),
        "roll_number": (l.get("student") or {}).get("roll_number"),
        "from": l["from_date"], "to": l["to_date"], "reason": l["reason"],
        "for": (l.get("courses") or {}).get("code", "all classes"),
    } for l in rows]}


def get_my_students(caller: Caller, args: dict) -> dict:
    ids = my_course_ids(caller)
    if isinstance(args.get("course_code"), str) and args["course_code"].strip():
        course = find_my_course(caller, args["course_code"])
        ids = [course["id"]] if course else []
    if not ids:
        return {"students": []}
    rows = (
        caller.db.table("student_enrollments")
        .select("section, courses(code, name), profiles(full_name, roll_number)")
        .in_("course_id", ids).eq("status", "active").execute().data
    )
    return {"students": [{
        "name": (e.get("profiles") or {}).get("full_name"),
        "roll_number": (e.get("profiles") or {}).get("roll_number"),
        "section": e.get("section"),
        "course": (e.get("courses") or {}).get("code"),
        "course_name": (e.get("courses") or {}).get("name"),
    } for e in rows]}


def get_my_messages(caller: Caller, args: dict) -> dict:
    limit = min(max(int(args.get("limit") or 10), 1), 20)
    query = (
        caller.db.table("messages")
        .select("id, body, created_at, read_at, sender_id, "
                "sender:profiles!messages_sender_id_fkey(full_name, role), "
                "recipient:profiles!messages_recipient_id_fkey(full_name, role)")
        .order("created_at", desc=True).limit(limit)
    )
    if args.get("unread_only") is True:
        query = query.eq("recipient_id", caller.id).is_("read_at", "null")
    rows = query.execute().data

    # Messages the user is now seeing for the first time get marked as read.
    newly_read = [m["id"] for m in rows if m["sender_id"] != caller.id and not m["read_at"]]
    if newly_read:
        caller.db.rpc("mark_messages_read", {"p_ids": newly_read}).execute()

    messages = []
    for m in rows:
        received = m["sender_id"] != caller.id
        messages.append({
            "direction": "received" if received else "sent",
            "from": (m.get("sender") or {}).get("full_name") if received else "you",
            "to": "you" if received else (m.get("recipient") or {}).get("full_name"),
            "body": m["body"],
            "sent_at": m["created_at"],
            "was_unread": received and not m["read_at"],
        })
    return {"messages": messages}


def get_campus_overview(caller: Caller, args: dict) -> dict:
    def count(table: str, **filters) -> int:
        query = caller.db.table(table).select("id", count="exact", head=True)
        for column, value in filters.items():
            query = query.eq(column, value)
        return query.execute().count or 0

    week_ago = (datetime.now(timezone.utc) - timedelta(days=7)).isoformat()
    recent = (
        caller.db.table("announcements").select("id", count="exact", head=True)
        .gte("created_at", week_ago).execute().count or 0
    )
    return {
        "active_students": count("profiles", role="student", is_active=True),
        "active_teachers": count("profiles", role="teacher", is_active=True),
        "courses": count("courses"),
        "pending_leave_requests": count("leave_requests", status="pending"),
        "announcements_last_7_days": recent,
    }


def find_people(caller: Caller, args: dict) -> dict:
    query = (
        caller.db.table("profiles")
        .select("full_name, email, role, roll_number, employee_id, semester, is_active, departments(code)")
        .order("full_name").limit(25)
    )
    name = like_safe(args["name"]) if isinstance(args.get("name"), str) else ""
    if name:
        query = query.ilike("full_name", f"%{name}%")
    if args.get("role") in ("student", "teacher", "admin"):
        query = query.eq("role", args["role"])
    return {"people": query.execute().data}


# ----------------------------------------------------------------- the list the AI sees

ALL_ROLES = ["student", "teacher", "admin"]

READ_TOOLS: dict[str, ReadTool] = {
    "get_my_profile": ReadTool(
        ALL_ROLES,
        "Get the logged-in user's own profile: name, role, roll number or employee ID, semester, department.",
        NO_PARAMS, get_my_profile),
    "get_my_courses": ReadTool(
        ALL_ROLES,
        "List the user's COURSES only (code, name, credits): the ones the student takes, the ones the teacher "
        "teaches, or every course for the Dean, with each course's uploaded materials (titles and file names).",
        NO_PARAMS, get_my_courses),
    "get_timetable": ReadTool(
        ALL_ROLES,
        "Get the weekly class timetable (the user's own; every class for the Dean). Optionally filter by day "
        "and/or course code. Use for questions like 'what classes do I have today / tomorrow / on Monday'.",
        {"type": "object", "properties": {
            "day": {"type": "string", "enum": DAYS[1:], "description": "Day of the week. Omit for the whole week."},
            "course_code": {"type": "string", "description": "Only this course, e.g. CS301."},
        }, "additionalProperties": False},
        get_timetable),
    "get_announcements": ReadTool(
        ALL_ROLES,
        "Get the latest announcements the user can see (general ones and ones for their courses).",
        {"type": "object", "properties": {
            "limit": {"type": "integer", "minimum": 1, "maximum": 20, "description": "How many (default 5)."},
        }, "additionalProperties": False},
        get_announcements),
    "get_my_leave_requests": ReadTool(
        ["student"],
        "List the student's own leave requests with their id and status (pending, approved, rejected). "
        "Call this first to find the leave_id before cancelling a request.",
        NO_PARAMS, get_my_leave_requests),
    "get_pending_leave_requests": ReadTool(
        ["teacher", "admin"],
        "List leave requests waiting for review, with leave_id, student name and roll number. "
        "Call this first to find the leave_id before approving or rejecting.",
        NO_PARAMS, get_pending_leave_requests),
    "get_my_students": ReadTool(
        ["teacher"],
        "List students enrolled in the teacher's courses, including each student's section for that course. "
        "Optionally filter by course code (e.g. CS301).",
        {"type": "object", "properties": {
            "course_code": {"type": "string", "description": "Course code, e.g. CS301. Omit for all courses."},
        }, "additionalProperties": False},
        get_my_students),
    "get_my_messages": ReadTool(
        ALL_ROLES,
        "Get the user's recent messages (received and sent). Received messages shown are marked as read.",
        {"type": "object", "properties": {
            "unread_only": {"type": "boolean", "description": "Only unread received messages."},
            "limit": {"type": "integer", "minimum": 1, "maximum": 20, "description": "How many (default 10)."},
        }, "additionalProperties": False},
        get_my_messages),
    "get_campus_overview": ReadTool(
        ["admin"],
        "Dean only. Campus numbers: students, teachers, courses, pending leave requests, announcements in the last 7 days.",
        NO_PARAMS, get_campus_overview),
    "find_people": ReadTool(
        ["admin"],
        "Dean only. Search students, teachers and staff by name and/or role.",
        {"type": "object", "properties": {
            "name": {"type": "string", "description": "Part of the person's name."},
            "role": {"type": "string", "enum": ALL_ROLES},
        }, "additionalProperties": False},
        find_people),
}
