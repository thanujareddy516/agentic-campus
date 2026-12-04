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
        return list({r["course_id"] for r in rows})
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
