"""More AI tools: coursework, attendance, timetable, sections, announcements, accounts.

Same two kinds as before:
  READ_TOOLS   -> look things up, run immediately
  ACTION_TOOLS -> change data, run only after the user presses Confirm

Each one does exactly what the matching screen in the app does, as the
logged-in user, so the database's row-level security applies.
"""

from collections import defaultdict
from datetime import datetime, timezone

from postgrest.exceptions import APIError

from . import admin_users
from .actions import ActionProblem, ActionTool, friendly
from .database import Caller, service_client
from .helpers import (
    DAYS, campus_datetime_to_utc, clean_text, find_assignments, find_enrolled_students,
    find_materials, find_my_course, like_safe, my_course_ids, pick_one, pretty_date,
)
from .tools import NO_PARAMS, ReadTool

STAFF = ["teacher", "admin"]
ALL = ["student", "teacher", "admin"]


def _now() -> str:
    return datetime.now(timezone.utc).isoformat()


def _course_label(row: dict) -> str:
    c = row.get("courses") or {}
    return f'{c.get("code", "")} {c.get("name", "")}'.strip()


def _when(iso: str | None) -> str | None:
    if not iso:
        return None
    try:
        local = datetime.fromisoformat(iso.replace("Z", "+00:00")).astimezone()
        return f"{pretty_date(local.date())} {local:%H:%M}"
    except ValueError:
        return iso


def _course_filter(caller: Caller, course_code) -> list[str]:
    if isinstance(course_code, str) and course_code.strip():
        course = find_my_course(caller, course_code)
        if not course:
            raise ActionProblem(f"You don't have a course called {course_code}.")
        return [course["id"]]
    return my_course_ids(caller)


# ===================================================================== READ tools

def get_assignments(caller: Caller, args: dict) -> dict:
    ids = _course_filter(caller, args.get("course_code"))
    if not ids:
        return {"assignments": []}
    rows = (caller.db.table("assignments").select("id, title, description, due_at, course_id, courses(code, name)")
            .in_("course_id", ids).order("due_at").execute().data)
    assignment_ids = [r["id"] for r in rows]
    result = []
    if caller.role == "student":
        mine = {s["assignment_id"]: s for s in (
            caller.db.table("assignment_submissions").select("assignment_id, submitted_at, grade, feedback")
            .eq("student_id", caller.id).in_("assignment_id", assignment_ids).execute().data if assignment_ids else [])}
        now = datetime.now(timezone.utc).isoformat()
        for r in rows:
            s = mine.get(r["id"])
            status = "graded" if s and s.get("grade") is not None else "submitted" if s else \
                     ("overdue" if r["due_at"] < now else "not submitted")
            result.append({"assignment": r["title"], "course": _course_label(r), "due": _when(r["due_at"]),
                           "status": status, "grade": s.get("grade") if s else None,
                           "feedback": s.get("feedback") if s else None, "description": r["description"]})
    else:
        counts = defaultdict(int)
        for s in (caller.db.table("assignment_submissions").select("assignment_id")
                  .in_("assignment_id", assignment_ids).execute().data if assignment_ids else []):
            counts[s["assignment_id"]] += 1
        for r in rows:
            result.append({"assignment": r["title"], "course": _course_label(r), "due": _when(r["due_at"]),
                           "submissions": counts[r["id"]], "description": r["description"]})
    return {"assignments": result}


def get_assignment_submissions(caller: Caller, args: dict) -> dict:
    a = pick_one(find_assignments(caller, clean_text(args.get("assignment"), 120)), "assignment",
                 lambda r: f'{r["title"]} ({(r.get("courses") or {}).get("code", "")})')
    subs = (caller.db.table("assignment_submissions")
            .select("student_id, response, file_path, submitted_at, grade, feedback, "
                    "profiles!assignment_submissions_student_id_fkey(full_name, roll_number)")
            .eq("assignment_id", a["id"]).order("submitted_at").execute().data)
    enrolled = (caller.db.table("student_enrollments")
                .select("student_id, profiles!student_enrollments_student_id_fkey(full_name)")
                .eq("course_id", a["course_id"]).eq("status", "active").execute().data)
    submitted_ids = {s["student_id"] for s in subs}
    return {
        "assignment": a["title"], "course": _course_label(a), "due": _when(a["due_at"]),
        "submissions": [{
            "student": (s.get("profiles") or {}).get("full_name"),
            "roll_number": (s.get("profiles") or {}).get("roll_number"),
            "submitted": _when(s["submitted_at"]), "has_file": bool(s.get("file_path")),
            "answer": (s.get("response") or "")[:300], "grade": s.get("grade"), "feedback": s.get("feedback"),
        } for s in subs],
        "not_submitted": [(e.get("profiles") or {}).get("full_name") for e in enrolled
                          if e["student_id"] not in submitted_ids],
    }


def get_course_materials(caller: Caller, args: dict) -> dict:
    ids = _course_filter(caller, args.get("course_code"))
    if not ids:
        return {"materials": []}
    rows = (caller.db.table("course_materials")
            .select("title, description, original_file_name, created_at, courses(code, name), "
                    "profiles!course_materials_uploaded_by_fkey(full_name)")
            .in_("course_id", ids).order("created_at", desc=True).execute().data)
    return {"materials": [{
        "title": r["title"], "course": _course_label(r), "file": r["original_file_name"],
        "description": r["description"], "uploaded_by": (r.get("profiles") or {}).get("full_name"),
        "uploaded": _when(r["created_at"]),
    } for r in rows]}


def get_my_attendance(caller: Caller, args: dict) -> dict:
    # Students can't read session rows directly, so read their OWN records with the
    # server's access, always filtered to this student.
    rows = (service_client().table("attendance_records")
            .select("status, attendance_sessions(session_date, courses(code, name))")
            .eq("student_id", caller.id).execute().data)
    per = defaultdict(lambda: {"present": 0, "total": 0})
    for r in rows:
        course = _course_label(r.get("attendance_sessions") or {}) or "Unknown course"
        per[course]["total"] += 1
        per[course]["present"] += r["status"] == "present"
    courses = [{"course": c, "present": v["present"], "classes": v["total"],
                "percent": round(100 * v["present"] / v["total"]) if v["total"] else None}
               for c, v in sorted(per.items())]
    total = sum(v["total"] for v in per.values())
    present = sum(v["present"] for v in per.values())
    return {"overall_percent": round(100 * present / total) if total else None, "courses": courses,
            "note": "No attendance has been recorded yet." if not total else None}


def get_attendance_report(caller: Caller, args: dict) -> dict:
    ids = _course_filter(caller, args.get("course_code"))
    threshold = min(max(int(args.get("below_percent") or 75), 1), 100)
    if not ids:
        return {"courses": []}
    sessions = (caller.db.table("attendance_sessions")
                .select("id, session_date, closed_at, course_id, courses(code, name), "
                        "attendance_records(status, student_id, profiles!attendance_records_student_id_fkey(full_name, roll_number))")
                .in_("course_id", ids).order("opened_at", desc=True).execute().data)
    courses = defaultdict(lambda: {"sessions": 0, "open_session": False, "students": defaultdict(lambda: [0, 0, None])})
    for s in sessions:
        c = courses[_course_label(s)]
        c["sessions"] += 1
        c["open_session"] |= s.get("closed_at") is None
        for rec in s.get("attendance_records") or []:
            name = (rec.get("profiles") or {}).get("full_name") or "Unknown"
            stat = c["students"][name]
            stat[0] += rec["status"] == "present"
            stat[1] += 1
    out = []
    for course, c in courses.items():
        students = [{"student": n, "present": p, "classes": t, "percent": round(100 * p / t) if t else None}
                    for n, (p, t, _) in sorted(c["students"].items())]
        out.append({"course": course, "sessions": c["sessions"], "session_open_now": c["open_session"],
                    "students": students,
                    f"below_{threshold}_percent": [s["student"] for s in students
                                                   if s["percent"] is not None and s["percent"] < threshold]})
    return {"courses": out, "note": "No attendance sessions yet." if not out else None}


READ_TOOLS: dict[str, ReadTool] = {
    "get_assignments": ReadTool(
        ALL,
        "List assignments with due dates. Students also see their status (not submitted / submitted / graded / "
        "overdue), grade and feedback; teachers see how many have submitted. Optionally one course.",
        {"type": "object", "properties": {"course_code": {"type": "string", "description": "e.g. CS303"}},
         "additionalProperties": False},
        get_assignments),
    "get_assignment_submissions": ReadTool(
        STAFF,
        "Teachers / Dean: who submitted an assignment, their answers, files and grades, and who has not submitted.",
        {"type": "object", "properties": {"assignment": {"type": "string", "description": "Assignment title or part of it."}},
         "required": ["assignment"], "additionalProperties": False},
        get_assignment_submissions),
    "get_materials": ReadTool(
        ALL,
        "List the course MATERIALS (uploaded notes, slides, PDFs, files) the user can see, with titles and file names. "
        "Use this for ANY question about materials, notes, slides or files, never get_my_courses. Optionally one course.",
        {"type": "object", "properties": {"course_code": {"type": "string"}}, "additionalProperties": False},
        get_course_materials),
    "get_my_attendance": ReadTool(
        ["student"],
        "The student's own attendance: overall percentage and per course (present / classes / %).",
        NO_PARAMS, get_my_attendance),
    "get_attendance_report": ReadTool(
        STAFF,
        "Teachers / Dean: attendance per student for their courses, whether a session is open now, and who is "
        "below a percentage (default 75%). Optionally one course.",
        {"type": "object", "properties": {
            "course_code": {"type": "string"},
            "below_percent": {"type": "integer", "minimum": 1, "maximum": 100},
        }, "additionalProperties": False},
        get_attendance_report),
}


# ===================================================================== ACTION tools

# --- assignments -------------------------------------------------------------

def prepare_create_assignment(caller, args):
    course = find_my_course(caller, clean_text(args.get("course_code"), 20))
    if not course:
        raise ActionProblem("You can only create assignments for courses you teach.")
    title, description = clean_text(args.get("title"), 160), clean_text(args.get("description"), 4000)
    if not title:
        raise ActionProblem("Ask for the assignment title.")
    due = campus_datetime_to_utc(args.get("due_date"), args.get("due_time"))
    if not due:
        raise ActionProblem("Ask for the due date (YYYY-MM-DD) and, optionally, time (HH:MM).")
    if due <= datetime.now(timezone.utc):
        raise ActionProblem("The due date must be in the future.")
    when = _when(due.isoformat())
    return (f"Create assignment **{title}** for {course['code']} {course['name']}, due {when}."
            + (f"\nDescription: {description}" if description else ""),
            {"course_id": course["id"], "title": title, "description": description,
             "due_at": due.isoformat(), "label": f"{title} ({course['code']})", "when": when})


def execute_create_assignment(caller, args):
    try:
        caller.db.table("assignments").insert({k: args[k] for k in ("course_id", "title", "description", "due_at")}).execute()
    except APIError as e:
        return False, f"Couldn't create the assignment: {friendly(e)}"
    return True, f"✅ Assignment {args['label']} created, due {args['when']}. Students can see it in Coursework."


def prepare_delete_assignment(caller, args):
    a = pick_one(find_assignments(caller, clean_text(args.get("assignment"), 120)), "assignment",
                 lambda r: f'{r["title"]} ({(r.get("courses") or {}).get("code", "")})')
    if caller.role != "admin" and a.get("created_by") != caller.id:
        raise ActionProblem("You can only delete assignments you created.")
    n = len(caller.db.table("assignment_submissions").select("id").eq("assignment_id", a["id"]).execute().data)
    return (f"Delete assignment **{a['title']}** ({_course_label(a)})"
            + (f". This also deletes {n} student submission(s)." if n else "."),
            {"assignment_id": a["id"], "label": a["title"]})


def execute_delete_assignment(caller, args):
    try:
        gone = caller.db.table("assignments").delete().eq("id", args["assignment_id"]).execute().data
    except APIError as e:
        return False, f"Couldn't delete: {friendly(e)}"
    if not gone:
        return False, "Couldn't delete: it no longer exists or you don't have permission."
    return True, f"✅ Assignment {args['label']} deleted."


def prepare_submit_assignment_answer(caller, args):
    a = pick_one(find_assignments(caller, clean_text(args.get("assignment"), 120)), "assignment",
                 lambda r: f'{r["title"]} ({(r.get("courses") or {}).get("code", "")})')
    answer = clean_text(args.get("answer"), 8000)
    if not answer:
        raise ActionProblem("Ask what the answer should say (or offer to attach a file instead).")
    mine = (caller.db.table("assignment_submissions").select("grade").eq("assignment_id", a["id"])
            .eq("student_id", caller.id).execute().data)
    if mine and mine[0].get("grade") is not None:
        raise ActionProblem("That assignment has already been graded, so it can't be changed.")
    return (f"{'Update your' if mine else 'Submit a'} written answer for **{a['title']}** ({_course_label(a)}):\n\"{answer[:400]}\"",
            {"assignment_id": a["id"], "answer": answer, "label": a["title"]})


def execute_submit_assignment_answer(caller, args):
    try:
        caller.db.table("assignment_submissions").upsert({
            "assignment_id": args["assignment_id"], "student_id": caller.id,
            "response": args["answer"], "submitted_at": _now(),
        }, on_conflict="assignment_id,student_id").execute()
    except APIError as e:
        return False, f"Couldn't submit: {friendly(e)}"
    return True, f"✅ Your answer for {args['label']} has been submitted."


def prepare_grade_submission(caller, args):
    a = pick_one(find_assignments(caller, clean_text(args.get("assignment"), 120)), "assignment",
                 lambda r: f'{r["title"]} ({(r.get("courses") or {}).get("code", "")})')
    student = pick_one(find_enrolled_students(caller, a["course_id"], clean_text(args.get("student_name"), 80)),
                       "student", lambda r: r.get("full_name") or "?")
    sub = (caller.db.table("assignment_submissions").select("id").eq("assignment_id", a["id"])
           .eq("student_id", student["id"]).execute().data)
    if not sub:
        raise ActionProblem(f"{student['full_name']} hasn't submitted {a['title']} yet.")
    try:
        grade = float(args.get("grade"))
    except (TypeError, ValueError):
        raise ActionProblem("The grade must be a number from 0 to 100.") from None
    if not 0 <= grade <= 100:
        raise ActionProblem("The grade must be from 0 to 100.")
    feedback = clean_text(args.get("feedback"), 2000)
    return (f"Give {student['full_name']} **{grade:g}/100** for {a['title']}." + (f"\nFeedback: {feedback}" if feedback else ""),
            {"submission_id": sub[0]["id"], "grade": grade, "feedback": feedback or None,
             "who": student["full_name"], "label": a["title"]})


def execute_grade_submission(caller, args):
    try:
        done = caller.db.table("assignment_submissions").update({
            "grade": args["grade"], "feedback": args["feedback"], "graded_by": caller.id, "graded_at": _now(),
        }).eq("id", args["submission_id"]).execute().data
    except APIError as e:
        return False, f"Couldn't save the grade: {friendly(e)}"
    if not done:
        return False, "Couldn't save the grade: you don't have permission."
    return True, f"✅ Graded {args['who']}: {args['grade']:g}/100 for {args['label']}."


# --- course materials --------------------------------------------------------

def prepare_delete_course_material(caller, args):
    m = pick_one(find_materials(caller, clean_text(args.get("material"), 120)), "material",
                 lambda r: f'{r["title"]} ({(r.get("courses") or {}).get("code", "")})')
    if caller.role != "admin" and m.get("uploaded_by") != caller.id:
        raise ActionProblem("You can only delete materials you uploaded.")
    return (f"Delete course material **{m['title']}** ({_course_label(m)}, file {m['original_file_name']}).",
            {"material_id": m["id"], "file_path": m["file_path"], "label": m["title"]})


def execute_delete_course_material(caller, args):
    try:
        gone = caller.db.table("course_materials").delete().eq("id", args["material_id"]).execute().data
    except APIError as e:
        return False, f"Couldn't delete: {friendly(e)}"
    if not gone:
        return False, "Couldn't delete: it no longer exists or you don't have permission."
    try:  # the row was allowed to be deleted, so remove its file too
        service_client().storage.from_("course-files").remove([args["file_path"]])
    except Exception:  # noqa: BLE001 - the material is gone either way
        pass
    return True, f"✅ Course material {args['label']} deleted."


# --- attendance --------------------------------------------------------------

def _open_session(caller, course_id):
    rows = (caller.db.table("attendance_sessions").select("id, session_date, opened_at")
            .eq("course_id", course_id).is_("closed_at", "null").order("opened_at", desc=True).limit(1).execute().data)
    return rows[0] if rows else None


def prepare_start_attendance(caller, args):
    course = find_my_course(caller, clean_text(args.get("course_code"), 20))
    if not course:
        raise ActionProblem("You can only take attendance for courses you teach.")
    if _open_session(caller, course["id"]):
        raise ActionProblem(f"An attendance session for {course['code']} is already open. Close it first.")
    n = len(caller.db.table("student_enrollments").select("id").eq("course_id", course["id"]).eq("status", "active").execute().data)
    return (f"Start an attendance session for {course['code']} {course['name']} now. All {n} students start as "
            "absent and are marked present when they check in (or when you mark them).",
            {"course_id": course["id"], "label": course["code"]})


def execute_start_attendance(caller, args):
    try:
        session = caller.db.table("attendance_sessions").insert({"course_id": args["course_id"]}).execute().data[0]
        students = (caller.db.table("student_enrollments").select("student_id")
                    .eq("course_id", args["course_id"]).eq("status", "active").execute().data)
        if students:
            caller.db.table("attendance_records").insert(
                [{"session_id": session["id"], "student_id": s["student_id"], "status": "absent"} for s in students]).execute()
    except APIError as e:
        return False, f"Couldn't start attendance: {friendly(e)}"
    return True, f"✅ Attendance session for {args['label']} started ({len(students)} students). Open Attendance to see check-ins."


def prepare_close_attendance(caller, args):
    course = find_my_course(caller, clean_text(args.get("course_code"), 20))
    if not course:
        raise ActionProblem("You don't teach that course.")
    s = _open_session(caller, course["id"])
    if not s:
        raise ActionProblem(f"There's no open attendance session for {course['code']}.")
    recs = caller.db.table("attendance_records").select("status").eq("session_id", s["id"]).execute().data
    present = sum(r["status"] == "present" for r in recs)
    return (f"Close the attendance session for {course['code']} ({present} of {len(recs)} present).",
            {"session_id": s["id"], "label": course["code"], "present": present, "total": len(recs)})


def execute_close_attendance(caller, args):
    try:
        caller.db.table("attendance_sessions").update({"closed_at": _now()}).eq("id", args["session_id"]).execute()
    except APIError as e:
        return False, f"Couldn't close: {friendly(e)}"
    return True, f"✅ Attendance for {args['label']} closed: {args['present']} of {args['total']} present."


def prepare_mark_attendance(caller, args):
    course = find_my_course(caller, clean_text(args.get("course_code"), 20))
    if not course:
        raise ActionProblem("You don't teach that course.")
    status = args.get("status")
    if status not in ("present", "absent"):
        raise ActionProblem("Status must be present or absent.")
    s = _open_session(caller, course["id"])
    if not s:
        latest = (caller.db.table("attendance_sessions").select("id, session_date").eq("course_id", course["id"])
                  .order("opened_at", desc=True).limit(1).execute().data)
        if not latest:
            raise ActionProblem(f"There are no attendance sessions for {course['code']} yet.")
        s = latest[0]
    student = pick_one(find_enrolled_students(caller, course["id"], clean_text(args.get("student_name"), 80)),
                       "student", lambda r: r.get("full_name") or "?")
    return (f"Mark {student['full_name']} **{status}** for {course['code']} on {pretty_date(s['session_date'])}.",
            {"session_id": s["id"], "student_id": student["id"], "status": status,
             "who": student["full_name"], "label": course["code"]})


def execute_mark_attendance(caller, args):
    try:
        done = caller.db.table("attendance_records").update({
            "status": args["status"], "checked_in_at": _now() if args["status"] == "present" else None,
        }).eq("session_id", args["session_id"]).eq("student_id", args["student_id"]).execute().data
    except APIError as e:
        return False, f"Couldn't update attendance: {friendly(e)}"
    if not done:
        return False, "Couldn't update: that student has no record in this session."
    return True, f"✅ {args['who']} marked {args['status']} for {args['label']}."


# --- announcements -----------------------------------------------------------

def _my_announcement(caller, title):
    q = like_safe(clean_text(title, 120))
    query = caller.db.table("announcements").select("id, title, body, author_id, courses(code)").ilike("title", f"%{q}%")
    if caller.role != "admin":
        query = query.eq("author_id", caller.id)
    return pick_one(query.limit(10).execute().data, "announcement of yours", lambda r: r["title"])


def prepare_edit_announcement(caller, args):
    a = _my_announcement(caller, args.get("announcement"))
    title, body = clean_text(args.get("new_title"), 120), clean_text(args.get("new_text"), 2000)
    if not title and not body:
        raise ActionProblem("Ask what the new title or text should be.")
    return (f"Change announcement **{a['title']}**" + (f"\nNew title: {title}" if title else "")
            + (f"\nNew text: {body}" if body else ""),
            {"announcement_id": a["id"], "title": title or None, "body": body or None, "label": title or a["title"]})


def execute_edit_announcement(caller, args):
    changes = {k: args[k] for k in ("title", "body") if args.get(k)}
    try:
        done = caller.db.table("announcements").update(changes).eq("id", args["announcement_id"]).execute().data
    except APIError as e:
        return False, f"Couldn't update: {friendly(e)}"
    return (True, f"✅ Announcement \"{args['label']}\" updated.") if done else (False, "Couldn't update: no permission.")


def prepare_delete_announcement(caller, args):
    a = _my_announcement(caller, args.get("announcement"))
    return (f"Delete announcement **{a['title']}** ({(a.get('courses') or {}).get('code', 'everyone')}).",
            {"announcement_id": a["id"], "label": a["title"]})


def execute_delete_announcement(caller, args):
    try:
        done = caller.db.table("announcements").delete().eq("id", args["announcement_id"]).execute().data
    except APIError as e:
        return False, f"Couldn't delete: {friendly(e)}"
    return (True, f"✅ Announcement \"{args['label']}\" deleted.") if done else (False, "Couldn't delete: no permission.")


# --- timetable ---------------------------------------------------------------

def _time(value) -> str | None:
    t = clean_text(value, 5)
    if len(t) == 4 and t[1] == ":":
        t = "0" + t
    return t if len(t) == 5 and t[2] == ":" and t[:2].isdigit() and t[3:].isdigit() and int(t[:2]) < 24 and int(t[3:]) < 60 else None


def prepare_add_class(caller, args):
    course = find_my_course(caller, clean_text(args.get("course_code"), 20))
    if not course:
        raise ActionProblem("You can only add classes for courses you teach (the Dean can add any).")
    day = args.get("day")
    start, end = _time(args.get("start_time")), _time(args.get("end_time"))
    if day not in DAYS[1:] or not start or not end or end <= start:
        raise ActionProblem("Ask for the day and a start and end time (HH:MM, end after start).")
    teacher_id, teacher_name = caller.id, caller.profile.get("full_name")
    if caller.role == "admin":
        name = like_safe(clean_text(args.get("teacher_name"), 80))
        if not name:
            raise ActionProblem("Ask which teacher will take this class.")
        t = pick_one(caller.db.table("profiles").select("id, full_name").eq("role", "teacher").eq("is_active", True)
                     .ilike("full_name", f"%{name}%").limit(10).execute().data, "teacher", lambda r: r["full_name"])
        teacher_id, teacher_name = t["id"], t["full_name"]
    room = None
    if clean_text(args.get("room"), 60):
        room = pick_one(caller.db.table("classrooms").select("id, name, building")
                        .ilike("name", f"%{like_safe(clean_text(args.get('room'), 60))}%").limit(10).execute().data,
                        "room", lambda r: r["name"])
    d = DAYS.index(day)
    busy = (caller.db.table("timetable_entries").select("faculty_id, classroom_id, start_time, end_time, courses(code)")
            .eq("day_of_week", d).execute().data)
    for b in busy:
        overlap = str(b["start_time"])[:5] < end and start < str(b["end_time"])[:5]
        if overlap and b["faculty_id"] == teacher_id:
            raise ActionProblem(f"{teacher_name} already teaches {(b.get('courses') or {}).get('code')} at that time.")
        if overlap and room and b["classroom_id"] == room["id"]:
            raise ActionProblem(f"{room['name']} is already used by {(b.get('courses') or {}).get('code')} at that time.")
    return (f"Add a {course['code']} {course['name']} class on {day} {start}–{end}"
            + (f" in {room['name']}" if room else "") + f" with {teacher_name}.",
            {"course_id": course["id"], "faculty_id": teacher_id, "classroom_id": room["id"] if room else None,
             "day_of_week": d, "start_time": start, "end_time": end, "label": f"{course['code']} on {day} {start}–{end}"})


def execute_add_class(caller, args):
    try:
        caller.db.table("timetable_entries").insert({k: args[k] for k in (
            "course_id", "faculty_id", "classroom_id", "day_of_week", "start_time", "end_time")}).execute()
    except APIError as e:
        return False, f"Couldn't add the class: {friendly(e)}"
    return True, f"✅ Class added: {args['label']}."


def prepare_remove_class(caller, args):
    course = find_my_course(caller, clean_text(args.get("course_code"), 20))
    day = args.get("day")
    if not course or day not in DAYS[1:]:
        raise ActionProblem("Ask for the course code and the day of the class to remove.")
    rows = (caller.db.table("timetable_entries").select("id, start_time, end_time")
            .eq("course_id", course["id"]).eq("day_of_week", DAYS.index(day)).execute().data)
    start = _time(args.get("start_time"))
    if start:
        rows = [r for r in rows if str(r["start_time"])[:5] == start]
    r = pick_one(rows, f"{course['code']} class on {day}", lambda x: f"{str(x['start_time'])[:5]}")
    label = f"{course['code']} on {day} {str(r['start_time'])[:5]}–{str(r['end_time'])[:5]}"
    return f"Remove the class {label} from the timetable.", {"entry_id": r["id"], "label": label}


def execute_remove_class(caller, args):
    try:
        done = caller.db.table("timetable_entries").delete().eq("id", args["entry_id"]).execute().data
    except APIError as e:
        return False, f"Couldn't remove: {friendly(e)}"
    return (True, f"✅ Removed {args['label']}.") if done else (False, "Couldn't remove: no permission.")


# --- Dean: sections and accounts ---------------------------------------------

def prepare_set_section(caller, args):
    course = find_my_course(caller, clean_text(args.get("course_code"), 20))
    if not course:
        raise ActionProblem("Unknown course.")
    student = pick_one(find_enrolled_students(caller, course["id"], clean_text(args.get("student_name"), 80)),
                       "student", lambda r: r.get("full_name") or "?")
    section = clean_text(args.get("section"), 20)
    enr = (caller.db.table("student_enrollments").select("id").eq("course_id", course["id"])
           .eq("student_id", student["id"]).execute().data)
    return (f"Put {student['full_name']} in section **{section or '(none)'}** for {course['code']}.",
            {"enrollment_id": enr[0]["id"], "section": section or None, "who": student["full_name"], "label": course["code"]})


def execute_set_section(caller, args):
    try:
        done = caller.db.table("student_enrollments").update({"section": args["section"]}).eq("id", args["enrollment_id"]).execute().data
    except APIError as e:
        return False, f"Couldn't update: {friendly(e)}"
    return (True, f"✅ {args['who']} is now in section {args['section'] or '(none)'} for {args['label']}.") if done \
        else (False, "Couldn't update: only the Dean can change sections.")


def prepare_set_account_active(caller, args):
    name = like_safe(clean_text(args.get("person_name"), 80))
    active = args.get("active")
    if not name or not isinstance(active, bool):
        raise ActionProblem("Ask whose account, and whether to activate or deactivate it.")
    person = pick_one(caller.db.table("profiles").select("id, full_name, email, role, is_active")
                      .ilike("full_name", f"%{name}%").limit(10).execute().data, "person",
                      lambda r: f"{r['full_name']} ({r['role']})")
    if person["id"] == caller.id and not active:
        raise ActionProblem("You can't deactivate your own account.")
    verb = "Reactivate" if active else "Deactivate"
    return (f"{verb} the account of {person['full_name']} ({person['role']}, {person['email']})."
            + ("" if active else " They won't be able to sign in."),
            {"email": person["email"], "active": active, "who": person["full_name"]})


def execute_set_account_active(caller, args):
    try:
        admin_users.handle(caller, {"action": "set_active", "email": args["email"], "active": args["active"]})
    except Exception as e:  # noqa: BLE001
        return False, f"Couldn't change the account: {getattr(e, 'message', e)}"
    return True, f"✅ {args['who']}'s account is now {'active' if args['active'] else 'deactivated'}."


# --- Dean: courses and enrolment ---------------------------------------------

def _find_student(caller, name):
    q = like_safe(clean_text(name, 80))
    if not q:
        raise ActionProblem("Ask which student.")
    rows = (caller.db.table("profiles").select("id, full_name, roll_number")
            .eq("role", "student").eq("is_active", True).ilike("full_name", f"%{q}%").limit(10).execute().data)
    if not rows:
        rows = (caller.db.table("profiles").select("id, full_name, roll_number")
                .eq("role", "student").ilike("roll_number", q).limit(10).execute().data)
    return pick_one(rows, "student", lambda r: f"{r['full_name']}" + (f" ({r['roll_number']})" if r.get("roll_number") else ""))


def _new_course_code(caller, name: str) -> str:
    """'System Design' -> 'SD101' (or SD102... if taken)."""
    letters = "".join(w[0] for w in name.split() if w[:1].isalpha()).upper()[:3] or "CRS"
    taken = {r["code"] for r in caller.db.table("courses").select("code").ilike("code", f"{letters}%").execute().data}
    n = 101
    while f"{letters}{n}" in taken:
        n += 1
    return f"{letters}{n}"


def prepare_create_course(caller, args):
    name = clean_text(args.get("name"), 120)
    if not name:
        raise ActionProblem("Ask for the course name.")
    if name.islower():  # "system design" -> "System Design"
        name = name.title()
    code = clean_text(args.get("code"), 20).upper().replace(" ", "") or _new_course_code(caller, name)
    if caller.db.table("courses").select("id").ilike("code", code).execute().data:
        raise ActionProblem(f"A course with code {code} already exists.")
    dept = None
    if clean_text(args.get("department_code"), 20):
        rows = caller.db.table("departments").select("id, code, name").ilike("code", clean_text(args.get("department_code"), 20)).execute().data
        if not rows:
            raise ActionProblem(f"There's no department {args.get('department_code')}.")
        dept = rows[0]
    try:
        credits = int(args.get("credits") or 3)
        semester = int(args["semester"]) if args.get("semester") not in (None, "") else None
    except (TypeError, ValueError):
        raise ActionProblem("Credits and semester must be whole numbers.") from None
    students = [_find_student(caller, n) for n in (args.get("enroll_students") or []) if clean_text(n, 80)]
    summary = (f"Create course **{code} {name}** ({credits} credits"
               + (f", semester {semester}" if semester else "") + (f", {dept['code']}" if dept else "") + ")")
    if students:
        summary += " and enrol " + ", ".join(s["full_name"] for s in students)
    return summary + ".", {
        "code": code, "name": name, "credits": credits, "semester": semester,
        "department_id": dept["id"] if dept else None,
        "student_ids": [s["id"] for s in students], "student_names": [s["full_name"] for s in students],
    }


def execute_create_course(caller, args):
    try:
        course = caller.db.table("courses").insert({
            "code": args["code"], "name": args["name"], "credits": args["credits"],
            "semester": args["semester"], "department_id": args["department_id"],
            "created_by": caller.id,
        }).execute().data[0]
        if args["student_ids"]:
            caller.db.table("student_enrollments").insert(
                [{"student_id": sid, "course_id": course["id"], "status": "active", "auto_enrolled": False}
                 for sid in args["student_ids"]]).execute()
    except APIError as e:
        return False, f"Couldn't create the course: {friendly(e)}"
    msg = f"✅ Course {args['code']} {args['name']} created"
    if args["student_names"]:
        msg += " and " + ", ".join(args["student_names"]) + " enrolled"
    return True, msg + ". Add its classes with the timetable (e.g. 'add a " + args["code"] + " class on Monday 10:00–11:00 with Prof. Nithya')."


def prepare_enroll_student(caller, args):
    course = find_my_course(caller, clean_text(args.get("course_code"), 40))
    if not course:  # also allow the course name
        query = caller.db.table("courses").select("id, code, name").ilike("name", f"%{like_safe(clean_text(args.get('course_code'), 80))}%")
        if caller.role == "teacher":  # teachers: only courses they teach
            query = query.in_("id", my_course_ids(caller) or ["00000000-0000-0000-0000-000000000000"])
        rows = query.limit(10).execute().data
        course = pick_one(rows, "course", lambda r: f"{r['code']} {r['name']}") if rows else None
    if not course:
        raise ActionProblem("I couldn't find that course among the courses you teach." if caller.role == "teacher"
                            else "I couldn't find that course.")
    student = _find_student(caller, args.get("student_name"))
    existing = (caller.db.table("student_enrollments").select("status").eq("course_id", course["id"])
                .eq("student_id", student["id"]).execute().data)
    if existing and existing[0]["status"] == "active":
        raise ActionProblem(f"{student['full_name']} is already enrolled in {course['code']}.")
    return (f"Enrol {student['full_name']} in {course['code']} {course['name']}.",
            {"student_id": student["id"], "course_id": course["id"], "who": student["full_name"], "label": course["code"]})


def execute_enroll_student(caller, args):
    try:
        # Clear an old (dropped) enrolment first, then add a fresh one.
        caller.db.table("student_enrollments").delete().eq("student_id", args["student_id"]).eq("course_id", args["course_id"]).execute()
        caller.db.table("student_enrollments").insert({
            "student_id": args["student_id"], "course_id": args["course_id"], "status": "active", "auto_enrolled": False,
        }).execute()
    except APIError as e:
        return False, f"Couldn't enrol: {friendly(e)}"
    return True, f"✅ {args['who']} enrolled in {args['label']}."


def prepare_unenroll_student(caller, args):
    course = find_my_course(caller, clean_text(args.get("course_code"), 40))
    if not course:
        raise ActionProblem("I couldn't find that course among the courses you teach." if caller.role == "teacher"
                            else "I couldn't find that course.")
    student = pick_one(find_enrolled_students(caller, course["id"], clean_text(args.get("student_name"), 80)),
                       "student", lambda r: r.get("full_name") or "?")
    return (f"Remove {student['full_name']} from {course['code']} {course['name']}.",
            {"student_id": student["id"], "course_id": course["id"], "who": student["full_name"], "label": course["code"]})


def execute_unenroll_student(caller, args):
    try:
        done = (caller.db.table("student_enrollments").delete().eq("student_id", args["student_id"])
                .eq("course_id", args["course_id"]).execute().data)
    except APIError as e:
        return False, f"Couldn't remove: {friendly(e)}"
    return (True, f"✅ {args['who']} removed from {args['label']}.") if done else (False, "Couldn't remove: you can only remove students from courses you teach.")


def prepare_update_account(caller, args):
    name = like_safe(clean_text(args.get("person_name"), 80))
    if not name:
        raise ActionProblem("Ask whose account to update.")
    person = pick_one(caller.db.table("profiles").select("id, full_name, email, role")
                      .ilike("full_name", f"%{name}%").limit(10).execute().data, "person",
                      lambda r: f"{r['full_name']} ({r['role']})")
    body = {"action": "update_user", "email": person["email"]}
    lines = []
    labels = {"full_name": "Name", "role": "Role", "department_code": "Department", "semester": "Semester",
              "roll_number": "Roll number", "employee_id": "Employee ID", "new_email": "Email"}
    for key, label in labels.items():
        if args.get(key) not in (None, ""):
            body[key] = args[key]
            lines.append(f"{label}: {args[key]}")
    if not lines:
        raise ActionProblem("Ask what to change (name, role, department, semester, roll number, employee ID or email).")
    return (f"Update the account of {person['full_name']} ({person['role']}, {person['email']}):\n" + "\n".join(lines),
            {"body": body, "who": person["full_name"]})


def execute_update_account(caller, args):
    try:
        admin_users.handle(caller, args["body"])
    except Exception as e:  # noqa: BLE001
        return False, f"Couldn't update the account: {getattr(e, 'message', e)}"
    return True, f"✅ {args['who']}'s account updated."


def _assignment_param(desc="Assignment title or part of it (or the course code if it has one assignment)."):
    return {"type": "string", "description": desc}


ACTION_TOOLS: dict[str, ActionTool] = {
    "create_assignment": ActionTool(
        STAFF, "Create an assignment for a course you teach. Needs the user's confirmation.",
        {"type": "object", "properties": {
            "course_code": {"type": "string"}, "title": {"type": "string"},
            "description": {"type": "string"},
            "due_date": {"type": "string", "description": "YYYY-MM-DD (work out 'next Friday' from today)"},
            "due_time": {"type": "string", "description": "HH:MM 24-hour campus time; default 23:59"},
        }, "required": ["course_code", "title", "due_date"], "additionalProperties": False},
        prepare_create_assignment, execute_create_assignment),
    "delete_assignment": ActionTool(
        STAFF, "Delete an assignment you created (and its submissions). Needs confirmation.",
        {"type": "object", "properties": {"assignment": _assignment_param()}, "required": ["assignment"],
         "additionalProperties": False},
        prepare_delete_assignment, execute_delete_assignment),
    "submit_assignment_answer": ActionTool(
        ["student"], "Submit (or update) a WRITTEN answer to an assignment. For a FILE, use submit_assignment_file "
        "instead. Needs confirmation.",
        {"type": "object", "properties": {"assignment": _assignment_param(), "answer": {"type": "string"}},
         "required": ["assignment", "answer"], "additionalProperties": False},
        prepare_submit_assignment_answer, execute_submit_assignment_answer),
    "grade_submission": ActionTool(
        STAFF, "Grade a student's assignment submission (0-100) with optional feedback. Needs confirmation.",
        {"type": "object", "properties": {
            "assignment": _assignment_param(), "student_name": {"type": "string"},
            "grade": {"type": "number", "minimum": 0, "maximum": 100}, "feedback": {"type": "string"},
        }, "required": ["assignment", "student_name", "grade"], "additionalProperties": False},
        prepare_grade_submission, execute_grade_submission),
    "delete_course_material": ActionTool(
        STAFF, "Delete a course material you uploaded. Needs confirmation.",
        {"type": "object", "properties": {"material": {"type": "string", "description": "Material title or file name"}},
         "required": ["material"], "additionalProperties": False},
        prepare_delete_course_material, execute_delete_course_material),
    "start_attendance_session": ActionTool(
        STAFF, "Start an attendance session now for a course you teach (students start absent, then check in). "
        "Needs confirmation.",
        {"type": "object", "properties": {"course_code": {"type": "string"}}, "required": ["course_code"],
         "additionalProperties": False},
        prepare_start_attendance, execute_start_attendance),
    "close_attendance_session": ActionTool(
        STAFF, "Close the open attendance session for a course. Needs confirmation.",
        {"type": "object", "properties": {"course_code": {"type": "string"}}, "required": ["course_code"],
         "additionalProperties": False},
        prepare_close_attendance, execute_close_attendance),
    "mark_attendance": ActionTool(
        STAFF, "Mark a student present or absent in the open (or latest) attendance session of a course. "
        "Needs confirmation.",
        {"type": "object", "properties": {
            "course_code": {"type": "string"}, "student_name": {"type": "string"},
            "status": {"type": "string", "enum": ["present", "absent"]},
        }, "required": ["course_code", "student_name", "status"], "additionalProperties": False},
        prepare_mark_attendance, execute_mark_attendance),
    "edit_announcement": ActionTool(
        STAFF, "Change the title and/or text of one of your announcements. Needs confirmation.",
        {"type": "object", "properties": {
            "announcement": {"type": "string", "description": "Current title or part of it"},
            "new_title": {"type": "string"}, "new_text": {"type": "string"},
        }, "required": ["announcement"], "additionalProperties": False},
        prepare_edit_announcement, execute_edit_announcement),
    "delete_announcement": ActionTool(
        STAFF, "Delete one of your announcements. Needs confirmation.",
        {"type": "object", "properties": {"announcement": {"type": "string"}}, "required": ["announcement"],
         "additionalProperties": False},
        prepare_delete_announcement, execute_delete_announcement),
    "add_timetable_class": ActionTool(
        STAFF, "Add a weekly class to the timetable (teachers: own courses; the Dean: any course and teacher). "
        "Checks for teacher/room clashes. Needs confirmation.",
        {"type": "object", "properties": {
            "course_code": {"type": "string"}, "day": {"type": "string", "enum": DAYS[1:]},
            "start_time": {"type": "string", "description": "HH:MM"}, "end_time": {"type": "string", "description": "HH:MM"},
            "room": {"type": "string", "description": "Room name, optional"},
            "teacher_name": {"type": "string", "description": "Dean only: which teacher"},
        }, "required": ["course_code", "day", "start_time", "end_time"], "additionalProperties": False},
        prepare_add_class, execute_add_class),
    "remove_timetable_class": ActionTool(
        STAFF, "Remove a weekly class from the timetable. Needs confirmation.",
        {"type": "object", "properties": {
            "course_code": {"type": "string"}, "day": {"type": "string", "enum": DAYS[1:]},
            "start_time": {"type": "string", "description": "HH:MM, if the course has several classes that day"},
        }, "required": ["course_code", "day"], "additionalProperties": False},
        prepare_remove_class, execute_remove_class),
    "create_course": ActionTool(
        STAFF, "Create a new course (teachers and the Dean), and optionally enrol students in it in the same step "
        "(e.g. 'add a course called System Design and add Akshay to it'). "
        "A teacher who creates a course becomes its teacher and can then add its classes. "
        "The code is generated if not given. Needs confirmation.",
        {"type": "object", "properties": {
            "name": {"type": "string"}, "code": {"type": "string", "description": "Optional, e.g. CS310"},
            "department_code": {"type": "string", "description": "Optional, e.g. CSE"},
            "credits": {"type": "integer", "minimum": 1, "maximum": 10}, "semester": {"type": "integer", "minimum": 1, "maximum": 12},
            "enroll_students": {"type": "array", "items": {"type": "string"}, "description": "Names of students to enrol"},
        }, "required": ["name"], "additionalProperties": False},
        prepare_create_course, execute_create_course),
    "enroll_student": ActionTool(
        STAFF, "Enrol a student in a course, by course code or name (teachers: only courses they teach; "
        "the Dean: any course). Needs confirmation.",
        {"type": "object", "properties": {"student_name": {"type": "string"}, "course_code": {"type": "string"}},
         "required": ["student_name", "course_code"], "additionalProperties": False},
        prepare_enroll_student, execute_enroll_student),
    "unenroll_student": ActionTool(
        STAFF, "Remove a student from a course (teachers: only courses they teach; the Dean: any course). "
        "Needs confirmation.",
        {"type": "object", "properties": {"student_name": {"type": "string"}, "course_code": {"type": "string"}},
         "required": ["student_name", "course_code"], "additionalProperties": False},
        prepare_unenroll_student, execute_unenroll_student),
    "set_student_section": ActionTool(
        ["admin"], "Dean: put a student in a section (e.g. A, B) for a course. Needs confirmation.",
        {"type": "object", "properties": {
            "student_name": {"type": "string"}, "course_code": {"type": "string"}, "section": {"type": "string"},
        }, "required": ["student_name", "course_code", "section"], "additionalProperties": False},
        prepare_set_section, execute_set_section),
    "update_account": ActionTool(
        ["admin"], "Dean: change someone's account details: name, role, department, semester, roll number, "
        "employee ID or email (e.g. 'change jashan's name to Jashan S and roll number to CSE21004'). "
        "Needs confirmation. Other users’ passwords: open Manage Accounts instead.",
        {"type": "object", "properties": {
            "person_name": {"type": "string", "description": "Current name of the person"},
            "full_name": {"type": "string", "description": "New full name"},
            "role": {"type": "string", "enum": ["student", "teacher", "admin"]},
            "department_code": {"type": "string"}, "semester": {"type": "integer", "minimum": 1, "maximum": 12},
            "roll_number": {"type": "string"}, "employee_id": {"type": "string"},
            "new_email": {"type": "string"},
        }, "required": ["person_name"], "additionalProperties": False},
        prepare_update_account, execute_update_account),
    "set_account_active": ActionTool(
        ["admin"], "Dean: deactivate (block sign-in) or reactivate someone's account. Needs confirmation. "
        "To CREATE accounts or reset another user’s password, open the Manage Accounts screen instead.",
        {"type": "object", "properties": {"person_name": {"type": "string"}, "active": {"type": "boolean"}},
         "required": ["person_name", "active"], "additionalProperties": False},
        prepare_set_account_active, execute_set_account_active),
}
