"""App-control tools: the AI operates the Univerze app for the user.

These don't change data on the server. The backend sends the app an
"app_action" and the app does it:

  {"type": "open_screen", "screen": "Attendance"}
  {"type": "pick_file", "purpose": "chat_document" | "assignment_submission" | "course_material", ...}
  {"type": "open_file", "file_path": "...", "file_name": "..."}

Opening a screen or a file is harmless, and every upload needs the user to
choose a file themselves, so no Confirm button is needed. Each role can only
open the screens it has in its own menu.
"""

from dataclasses import dataclass
from typing import Callable

from .actions import ActionProblem
from .database import Caller
from .helpers import clean_text, find_assignments, find_enrolled_students, find_materials, find_my_course, pick_one


def screens_for(role: str) -> list[str]:
    """The same screens as the app's side menu for this role (lib/main.dart)."""
    return [s for s, roles in [
        ("AI Assistant", "sta"), ("Overview", "sta"), ("My Courses", "sta"), ("My Students", "t"), ("Timetable", "sta"),
        ("Manage Timetable", "ta"), ("Attendance", "sta"), ("Announcements", "sta"),
        ("Coursework", "sta"), ("Apply for Leave", "s"), ("Leave", "sta"),
        ("Messages", "sta"), ("Profile", "sta"), ("Reset password", "sta"), ("Manage Accounts", "a"),
    ] if role[0] in roles]


@dataclass
class AppTool:
    roles: list[str]
    description: str
    parameters: Callable[[str], dict]                      # role -> JSON Schema (screen list differs per role)
    prepare: Callable[[Caller, dict], tuple[str, dict]]    # -> (reply shown in chat, app_action)


ANY_FILE = ["pdf", "doc", "docx", "ppt", "pptx", "txt", "png", "jpg", "jpeg"]


def open_screen(caller: Caller, args: dict) -> tuple[str, dict]:
    screen = args.get("screen")
    if screen not in screens_for(caller.role):
        raise ActionProblem(f"A {caller.role} doesn't have a '{screen}' screen.")
    return f"Opening **{screen}**…", {"type": "open_screen", "screen": screen}


def upload_document_to_chat(caller: Caller, args: dict) -> tuple[str, dict]:
    return ("📎 Choose the file to upload (PDF, Word or text). I'll read it, and then you can ask me anything about it.",
            {"type": "pick_file", "purpose": "chat_document", "extensions": ["pdf", "docx", "txt", "md", "csv"]})


def submit_assignment_file(caller: Caller, args: dict) -> tuple[str, dict]:
    a = pick_one(find_assignments(caller, clean_text(args.get("assignment"), 120)), "assignment",
                 lambda r: f'{r["title"]} ({(r.get("courses") or {}).get("code", "")})')
    mine = (caller.db.table("assignment_submissions").select("grade").eq("assignment_id", a["id"])
            .eq("student_id", caller.id).execute().data)
    if mine and mine[0].get("grade") is not None:
        raise ActionProblem("That assignment has already been graded, so it can't be changed.")
    return (f"📎 Choose the file to submit for **{a['title']}**.",
            {"type": "pick_file", "purpose": "assignment_submission", "extensions": ANY_FILE,
             "assignment_id": a["id"], "course_id": a["course_id"],
             "response": clean_text(args.get("note"), 2000), "label": a["title"]})


def upload_course_material(caller: Caller, args: dict) -> tuple[str, dict]:
    course = find_my_course(caller, clean_text(args.get("course_code"), 20))
    if not course:
        raise ActionProblem("You can only upload materials to courses you teach.")
    title = clean_text(args.get("title"), 160)
    if not title:
        raise ActionProblem("Ask for a title for the material (e.g. 'Unit 2 notes').")
    return (f"📎 Choose the file to upload as **{title}** for {course['code']}.",
            {"type": "pick_file", "purpose": "course_material", "extensions": ANY_FILE,
             "course_id": course["id"], "title": title,
             "description": clean_text(args.get("description"), 1000), "label": f"{title} ({course['code']})"})


def open_course_material(caller: Caller, args: dict) -> tuple[str, dict]:
    m = pick_one(find_materials(caller, clean_text(args.get("material"), 120)), "course material",
                 lambda r: f'{r["title"]} ({(r.get("courses") or {}).get("code", "")})')
    return (f"Opening **{m['title']}** ({m['original_file_name']})…",
            {"type": "open_file", "file_path": m["file_path"], "file_name": m["original_file_name"]})


def open_submission_file(caller: Caller, args: dict) -> tuple[str, dict]:
    a = pick_one(find_assignments(caller, clean_text(args.get("assignment"), 120)), "assignment",
                 lambda r: f'{r["title"]} ({(r.get("courses") or {}).get("code", "")})')
    if caller.role == "student":
        student_id, who = caller.id, "your"
    else:
        s = pick_one(find_enrolled_students(caller, a["course_id"], clean_text(args.get("student_name"), 80)),
                     "student", lambda r: r.get("full_name") or "?")
        student_id, who = s["id"], f"{s['full_name']}'s"
    sub = (caller.db.table("assignment_submissions").select("file_path").eq("assignment_id", a["id"])
           .eq("student_id", student_id).execute().data)
    if not sub or not sub[0].get("file_path"):
        raise ActionProblem(f"There's no file in {who} submission for {a['title']}.")
    return (f"Opening {who} file for **{a['title']}**…",
            {"type": "open_file", "file_path": sub[0]["file_path"], "file_name": sub[0]["file_path"].rsplit("/", 1)[-1]})


APP_TOOLS: dict[str, AppTool] = {
    "open_screen": AppTool(
        ["student", "teacher", "admin"],
        "Open a screen of the Univerze app for the user (e.g. 'go to attendance', 'open my timetable', "
        "'show messages', 'take me to coursework'). Use this whenever the user wants to GO somewhere in the app.",
        lambda role: {"type": "object", "properties": {"screen": {"type": "string", "enum": screens_for(role)}},
                      "required": ["screen"], "additionalProperties": False},
        open_screen),
    "upload_document_to_chat": AppTool(
        ["student", "teacher", "admin"],
        "Open the file picker so the user can upload a PDF / Word / text document into this chat, to ask "
        "questions about it or get a summary. Use when they say 'upload a doc', 'I want to share a file', etc.",
        lambda role: {"type": "object", "properties": {}, "additionalProperties": False},
        upload_document_to_chat),
    "submit_assignment_file": AppTool(
        ["student"],
        "Student: open the file picker to submit a FILE for an assignment (e.g. 'submit my OS assignment', "
        "'upload my lab record'). Optional note goes with it.",
        lambda role: {"type": "object", "properties": {
            "assignment": {"type": "string", "description": "Assignment title or part of it, or its course code"},
            "note": {"type": "string", "description": "Optional message with the file"},
        }, "required": ["assignment"], "additionalProperties": False},
        submit_assignment_file),
    "upload_course_material": AppTool(
        ["teacher", "admin"],
        "Teacher / Dean: open the file picker to upload notes, slides or other files as course material.",
        lambda role: {"type": "object", "properties": {
            "course_code": {"type": "string"}, "title": {"type": "string"}, "description": {"type": "string"},
        }, "required": ["course_code", "title"], "additionalProperties": False},
        upload_course_material),
    "open_course_material": AppTool(
        ["student", "teacher", "admin"],
        "Open (view / download) a course material file, e.g. 'open the Unit 1 notes', 'open CS301 slides'.",
        lambda role: {"type": "object", "properties": {
            "material": {"type": "string", "description": "Material title, file name, or course code"},
        }, "required": ["material"], "additionalProperties": False},
        open_course_material),
    "open_submission_file": AppTool(
        ["student", "teacher", "admin"],
        "Open the file attached to an assignment submission: the student's own, or (teacher / Dean) a "
        "named student's.",
        lambda role: {"type": "object", "properties": {
            "assignment": {"type": "string"},
            **({} if role == "student" else {"student_name": {"type": "string"}}),
        }, "required": ["assignment"] + ([] if role == "student" else ["student_name"]),
            "additionalProperties": False},
        open_submission_file),
}
