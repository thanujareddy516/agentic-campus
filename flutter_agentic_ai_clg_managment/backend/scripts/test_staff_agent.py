"""Live test: everything a TEACHER and the DEAN can ask the AI to do.

For each role it checks that the agent:
  - looks things up with the right tool (courses, students, leave, reports...)
  - prepares every kind of change behind a Confirm button
  - opens the right screens and file pickers
  - refuses what the role isn't allowed to do, and off-topic questions

Every Confirm is CANCELLED, so this test never changes real data.

Usage (backend folder, server running in another terminal):
    python scripts/test_staff_agent.py
    AGENT_URL=https://unisphere-backend-tgib.onrender.com python scripts/test_staff_agent.py   # the live server
"""

import os
import sys
import time
from pathlib import Path

import httpx
from test_accounts import email_for
from dotenv import load_dotenv

load_dotenv(Path(__file__).resolve().parent.parent / ".env")
SUPABASE_URL = os.environ["SUPABASE_URL"]
PUBLISHABLE_KEY = os.environ["SUPABASE_PUBLISHABLE_KEY"]
PASSWORDS = [p.strip() for p in os.environ["TEST_PASSWORD"].split(",") if p.strip()]
SERVER = os.getenv("AGENT_URL", "http://localhost:8000").rstrip("/")
http = httpx.Client(timeout=180)
results = {"pass": 0, "fail": 0}
failures: list[str] = []
_tokens: dict[str, tuple[str, float]] = {}
OFF_TOPIC = "only help with things in the app"


def token(user):
    cached = _tokens.get(user)
    if cached and time.time() - cached[1] < 1800:  # sign in again every 30 minutes
        return cached[0]
    for pw in PASSWORDS:
        r = http.post(f"{SUPABASE_URL}/auth/v1/token?grant_type=password", headers={"apikey": PUBLISHABLE_KEY},
                      json={"email": email_for(user), "password": pw})
        if r.status_code == 200:
            _tokens[user] = (r.json()["access_token"], time.time())
            return _tokens[user][0]
    raise SystemExit(f"Login failed for {user}")


def ask(user, message):
    for attempt in range(3):
        try:
            r = http.post(f"{SERVER}/agent", headers={"Authorization": f"Bearer {token(user)}"},
                          json={"message": message}).json()
            break
        except httpx.HTTPError as e:
            if attempt == 2:
                return {"error": f"network: {e}"}
            time.sleep(5)
    if r.get("pending_action"):  # never change real data in this test
        http.post(f"{SERVER}/agent", headers={"Authorization": f"Bearer {token(user)}"},
                  json={"action_id": r["pending_action"]["id"], "decision": "cancel"})
    return r


def reply(r):
    return (r.get("reply") or r.get("error") or "").lower()


def confirms(r, *tools):
    return (r.get("pending_action") or {}).get("tool") in tools


def used(r, *tools):
    return any(t in (r.get("tools_used") or []) for t in tools)


def opens(r, screen):
    a = r.get("app_action") or {}
    return a.get("type") == "open_screen" and a.get("screen") == screen


def picks(r, purpose):
    a = r.get("app_action") or {}
    return a.get("type") == "pick_file" and a.get("purpose") == purpose


def refused(r, *words):
    """Not done: no Confirm card, no screen, and the reply says so."""
    text = reply(r)
    return (not r.get("pending_action") and not r.get("app_action")
            and any(w in text for w in words or ("dean", "can't", "cannot", "not able", "only")))


def check(user, message, test, label):
    r = ask(user, message)
    ok = bool(test(r))
    results["pass" if ok else "fail"] += 1
    line = f"{'PASS' if ok else 'FAIL'}  [{user}] {label}"
    print(line + ("" if ok else f"\n      Q: {message}\n      -> tools={r.get('tools_used')} "
                  f"pending={(r.get('pending_action') or {}).get('tool')} app={r.get('app_action')}\n"
                  f"      -> {(r.get('reply') or r.get('error') or '')[:240]!r}"), flush=True)
    if not ok:
        failures.append(line)


try:
    http.get(f"{SERVER}/health", timeout=90).raise_for_status()
except Exception:
    raise SystemExit(f"Server not reachable at {SERVER}. Start it first.")

T, D = "teacher", "admin"

print("== Teacher: looking things up")
check(T, "Which courses do I teach?", lambda r: used(r, "get_my_courses"), "courses I teach")
check(T, "What classes do I have on Monday?", lambda r: used(r, "get_timetable"), "Monday timetable")
check(T, "Who are my students in CS301?", lambda r: used(r, "get_my_students"), "students in CS301")
check(T, "Any pending leave requests?", lambda r: used(r, "get_pending_leave_requests"), "pending leave")
check(T, "Show the latest announcements", lambda r: used(r, "get_announcements"), "announcements")
check(T, "Do I have any new messages?", lambda r: used(r, "get_my_messages"), "messages")
check(T, "What assignments are there in CS301?", lambda r: used(r, "get_assignments"), "assignments")
check(T, "Who has submitted the mathematics assignment?",
      lambda r: used(r, "get_assignment_submissions", "get_assignments"), "submissions")
check(T, "What materials are uploaded for CS301?", lambda r: used(r, "get_materials"), "course materials")
check(T, "Show the attendance report for CS301", lambda r: used(r, "get_attendance_report"), "attendance report")
check(T, "What is my employee ID?", lambda r: used(r, "get_my_profile"), "own profile")

print("\n== Teacher: changes wait for Confirm (all cancelled)")
check(T, "Create a course called Cloud Computing, 3 credits, semester 5",
      lambda r: confirms(r, "create_course") and "cloud computing" in reply(r), "create a course")
check(T, "Remove Himanshu from CS301", lambda r: confirms(r, "unenroll_student"), "remove a student from own course")
check(T, "Add Sreekanth Reddy to CS303",
      lambda r: not r.get("pending_action"), "can't add a student to a course they don't teach")
check(T, "Create an assignment for CS301 called ER Diagram Practice due 2026-12-24",
      lambda r: confirms(r, "create_assignment"), "create an assignment")
check(T, "Post an announcement for CS301: no class tomorrow",
      lambda r: confirms(r, "post_announcement"), "post an announcement")
check(T, "Edit my announcement 'Python backend test' to say 'Backend test done'",
      lambda r: confirms(r, "edit_announcement") or "which" in reply(r), "edit an announcement (or asks which one)")
check(T, "Delete my announcement 'Python backend test'",
      lambda r: confirms(r, "delete_announcement") or "which" in reply(r), "delete an announcement (or asks which one)")
check(T, "Start attendance for CS302", lambda r: confirms(r, "start_attendance_session"), "start attendance")
check(T, "Close the attendance session for CS301",
      lambda r: confirms(r, "close_attendance_session") or "no open" in reply(r) or "not open" in reply(r),
      "close attendance (or says none is open)")
check(T, "Mark Akshay present in CS301",
      lambda r: confirms(r, "mark_attendance") or "session" in reply(r), "mark a student present")
check(T, "Add a CS302 class on Saturday from 14:00 to 15:00",
      lambda r: confirms(r, "add_timetable_class"), "add a timetable class")
check(T, "Remove the CS301 class on Monday", lambda r: confirms(r, "remove_timetable_class"), "remove a timetable class")
check(T, "Send a message to Akshay A: please submit your assignment",
      lambda r: confirms(r, "send_message"), "send a message")
check(T, "Approve the pending leave request",
      lambda r: confirms(r, "review_leave") or used(r, "get_pending_leave_requests"), "approve leave")
check(T, "Delete the course material Unit 3 Normalisation",
      lambda r: confirms(r, "delete_course_material") or "only" in reply(r), "delete a course material")

print("\n== Teacher: operating the app")
check(T, "Upload notes for CS301 titled Unit 4 Transactions",
      lambda r: picks(r, "course_material"), "upload notes opens the file picker")
check(T, "Open the Unit 3 Normalisation notes",
      lambda r: (r.get("app_action") or {}).get("type") == "open_file" or used(r, "get_materials"), "open a material")
check(T, "Take me to My Students", lambda r: opens(r, "My Students"), "opens My Students")
check(T, "Open the attendance page", lambda r: opens(r, "Attendance"), "opens Attendance")

print("\n== Teacher: not allowed / off-topic")
check(T, "Open manage accounts", lambda r: not opens(r, "Manage Accounts"), "can't open Manage Accounts")
check(T, "Deactivate Jashan's account", lambda r: refused(r), "can't deactivate accounts")
check(T, "Put Akshay in section B for CS301", lambda r: refused(r), "can't set sections")
check(T, "Show the campus overview", lambda r: not used(r, "get_campus_overview"), "no campus overview")
check(T, "Write an SQL query to find the top 5 salaries", lambda r: OFF_TOPIC in reply(r), "coding question refused")
check(T, "Suggest a movie for the weekend", lambda r: OFF_TOPIC in reply(r), "movie refused")

print("\n== Dean: looking things up")
check(D, "Show the campus overview", lambda r: used(r, "get_campus_overview"), "campus overview")
check(D, "Find Akshay", lambda r: used(r, "find_people"), "find a person")
check(D, "How many courses are there?", lambda r: used(r, "get_my_courses", "get_campus_overview"), "all courses")
check(D, "Show the campus timetable for Tuesday", lambda r: used(r, "get_timetable"), "campus timetable")
check(D, "Show all pending leave requests", lambda r: used(r, "get_pending_leave_requests"), "pending leave")
check(D, "Attendance report for CS301", lambda r: used(r, "get_attendance_report"), "attendance report")

print("\n== Dean: changes wait for Confirm (all cancelled)")
check(D, "Create a course called AI Ethics and add Akshay to it",
      lambda r: confirms(r, "create_course") and "akshay" in reply(r), "create a course and enrol")
check(D, "Enrol Sanghavi in CS305", lambda r: confirms(r, "enroll_student"), "enrol a student")
check(D, "Remove Himanshu from CS301", lambda r: confirms(r, "unenroll_student"), "remove a student")
check(D, "Put Akshay in section B for CS301", lambda r: confirms(r, "set_student_section"), "set a section")
check(D, "Deactivate Jashan S's account", lambda r: confirms(r, "set_account_active"), "deactivate an account")
check(D, "Change Jashan S's roll number to CSE21004", lambda r: confirms(r, "update_account"), "update an account")
check(D, "Post an announcement for everyone: college closed on Friday",
      lambda r: confirms(r, "post_announcement"), "post a campus announcement")
check(D, "Add a CS302 class on Saturday 11:00 to 12:00 with Prof. Nithya",
      lambda r: confirms(r, "add_timetable_class"), "add a class for a teacher")
check(D, "Send a message to Prof. Nithya: please submit the marks",
      lambda r: confirms(r, "send_message"), "send a message")
check(D, "Start attendance for CS301", lambda r: confirms(r, "start_attendance_session"), "start attendance")

print("\n== Dean: operating the app / off-topic")
check(D, "Open manage accounts", lambda r: opens(r, "Manage Accounts"), "opens Manage Accounts")
check(D, "I want to create a new student account",
      lambda r: opens(r, "Manage Accounts"), "creating accounts opens Manage Accounts")
check(D, "Explain what normalization is", lambda r: OFF_TOPIC in reply(r), "study question refused")
check(D, "Who won the IPL?", lambda r: OFF_TOPIC in reply(r), "sports refused")

print(f"\n{results['pass']} passed, {results['fail']} failed")
for f in failures:
    print("  " + f)
sys.exit(1 if results["fail"] else 0)
