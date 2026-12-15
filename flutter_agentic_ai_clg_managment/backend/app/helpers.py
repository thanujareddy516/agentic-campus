"""Small helpers shared by the AI tools: dates, text cleaning, finding courses."""

import re
from datetime import date, datetime
from zoneinfo import ZoneInfo

from . import config
from .database import Caller

DAYS = ["", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
UUID_RE = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", re.I)


def today() -> date:
    """Today's date on campus (India time), not the server's time zone."""
    return datetime.now(ZoneInfo(config.TIMEZONE)).date()


def parse_date(value) -> date | None:
    """'2026-12-05' -> date, anything else -> None."""
    if not isinstance(value, str) or not re.fullmatch(r"\d{4}-\d{2}-\d{2}", value):
        return None
    try:
        return date.fromisoformat(value)
    except ValueError:
        return None


def pretty_date(d: date | str) -> str:
    """2026-12-05 -> 'Sat 5 Dec 2026'"""
    if isinstance(d, str):
        d = date.fromisoformat(d)
    return f"{d:%a} {d.day} {d:%b %Y}"


def pretty_range(start: date | str, end: date | str) -> str:
    return pretty_date(start) if str(start) == str(end) else f"{pretty_date(start)} to {pretty_date(end)}"


def clean_text(value, max_len: int) -> str:
    return value.strip()[:max_len] if isinstance(value, str) else ""


def like_safe(value: str) -> str:
    """Removes characters that have a special meaning in database search patterns."""
    return re.sub(r"[%_\\,()]", " ", value).strip()


def is_uuid(value) -> bool:
    return isinstance(value, str) and bool(UUID_RE.match(value))


def my_course_ids(caller: Caller) -> list[str]:
    """Courses the student takes, the teacher teaches, or every course for the Dean."""
    if caller.role == "admin":
        rows = caller.db.table("courses").select("id").execute().data
        return [r["id"] for r in rows]
    if caller.role == "teacher":
        rows = caller.db.table("timetable_entries").select("course_id").eq("faculty_id", caller.id).execute().data
        created = caller.db.table("courses").select("id").eq("created_by", caller.id).execute().data
        return list({r["course_id"] for r in rows} | {r["id"] for r in created})
    rows = (
        caller.db.table("student_enrollments").select("course_id")
        .eq("student_id", caller.id).eq("status", "active").execute().data
    )
    return [r["course_id"] for r in rows]


def find_my_course(caller: Caller, code: str) -> dict | None:
    """Finds one of the user's own courses by code, e.g. 'cs301' -> {id, code, name}."""
    ids = my_course_ids(caller)
    if not ids:
        return None
    rows = (
        caller.db.table("courses").select("id, code, name")
        .ilike("code", like_safe(code)).in_("id", ids).limit(1).execute().data
    )
    return rows[0] if rows else None


# ----------------------------------------------------------------- finding things by name
# The AI refers to things the way people do ("the OS assignment", "Unit 1 notes",
# "Sanghavi"), never by database id. These helpers turn that into rows.
# They query as the logged-in user, so row-level security limits the results.

def find_assignments(caller: Caller, query: str) -> list[dict]:
    """Assignments whose title contains the query, or whose course code is the query."""
    q = like_safe(query or "")
    base = caller.db.table("assignments").select("id, title, due_at, course_id, created_by, courses(code, name)")
    rows = base.ilike("title", f"%{q}%").order("due_at").limit(10).execute().data if q else []
    if not rows and q:
        course = find_my_course(caller, q)
        if course:
            rows = (caller.db.table("assignments").select("id, title, due_at, course_id, created_by, courses(code, name)")
                    .eq("course_id", course["id"]).order("due_at").limit(10).execute().data)
    return rows


def find_materials(caller: Caller, query: str) -> list[dict]:
    """Course materials whose title or file name contains the query, or in the course with that code."""
    # "the Unit 3 Normalisation notes" -> "Unit 3 Normalisation" (people add words that aren't in the title)
    words = re.sub(r"\b(the|my|notes?|slides?|materials?|files?|pdf|document|doc|ppt)\b", " ", query or "", flags=re.I)
    q = like_safe(" ".join(words.split()))
    cols = "id, title, original_file_name, file_path, course_id, uploaded_by, courses(code, name)"
    if not q:
        return []
    rows = caller.db.table("course_materials").select(cols).ilike("title", f"%{q}%").limit(10).execute().data
    if not rows:
        rows = caller.db.table("course_materials").select(cols).ilike("original_file_name", f"%{q}%").limit(10).execute().data
    if not rows:
        course = find_my_course(caller, q)
        if course:
            rows = caller.db.table("course_materials").select(cols).eq("course_id", course["id"]).limit(10).execute().data
    return rows


def find_enrolled_students(caller: Caller, course_id: str, name: str) -> list[dict]:
    """Active students in a course whose name contains `name` -> [{id, full_name, roll_number}]."""
    q = like_safe(name or "")
    rows = (
        caller.db.table("student_enrollments")
        .select("student_id, profiles!student_enrollments_student_id_fkey(full_name, roll_number)")
        .eq("course_id", course_id).eq("status", "active").execute().data
    )
    people = [{"id": r["student_id"], **(r.get("profiles") or {})} for r in rows]
    return [p for p in people if q.lower() in (p.get("full_name") or "").lower()
            or q.lower() == (p.get("roll_number") or "").lower()]


def pick_one(rows: list[dict], what: str, label) -> dict:
    """Exactly one match, or a clear problem for the AI to explain to the user."""
    from .actions import ActionProblem  # local import: avoids a circular import
    if not rows:
        raise ActionProblem(f"I couldn't find that {what}.")
    if len(rows) > 1:
        names = ", ".join(sorted({label(r) for r in rows}))
        raise ActionProblem(f"Several {what}s match: {names}. Ask the user which one.")
    return rows[0]


def campus_datetime_to_utc(day: str, time_text: str | None, default_time: str = "23:59") -> datetime | None:
    """'2026-12-20' + '17:00' (campus time) -> aware UTC datetime, or None if invalid."""
    d = parse_date(day)
    t = (time_text or default_time).strip()
    if not d or not re.fullmatch(r"\d{1,2}:\d{2}", t):
        return None
    hour, minute = map(int, t.split(":"))
    if hour > 23 or minute > 59:
        return None
    local = datetime(d.year, d.month, d.day, hour, minute, tzinfo=ZoneInfo(config.TIMEZONE))
    return local.astimezone(ZoneInfo("UTC"))
