"""Live test: the AI OPERATES the app and can do what each role can do.

Checks, for student / teacher / Dean, that the agent:
  - opens screens when asked ("go to attendance") instead of giving directions
  - opens the file picker for uploads and submissions
  - can't open screens its role doesn't have
  - looks up assignments, materials and attendance
  - prepares changes (assignments, attendance, timetable...) behind a Confirm button

Every Confirm is CANCELLED, so this test never changes real data.

Usage (backend folder, server running in another terminal):
    python scripts/test_agent_controls.py
"""

import os
import sys
from pathlib import Path

import httpx
from test_accounts import email_for
from dotenv import load_dotenv

load_dotenv(Path(__file__).resolve().parent.parent / ".env")
SUPABASE_URL = os.environ["SUPABASE_URL"]
PUBLISHABLE_KEY = os.environ["SUPABASE_PUBLISHABLE_KEY"]
PASSWORDS = [p.strip() for p in os.environ["TEST_PASSWORD"].split(",") if p.strip()]
SERVER = os.getenv("AGENT_URL", "http://localhost:8000").rstrip("/")
STUDENT = os.getenv("TEST_USER", "student2")
http = httpx.Client(timeout=120)
results = {"pass": 0, "fail": 0}
_tokens: dict[str, str] = {}


def check(ok, label, detail=""):
    results["pass" if ok else "fail"] += 1
    print(f"{'PASS' if ok else 'FAIL'}  {label}" + ("" if ok else f"\n      -> {str(detail)[:300]}"))


def token(user):
    if user not in _tokens:
        for pw in PASSWORDS:
            r = http.post(f"{SUPABASE_URL}/auth/v1/token?grant_type=password", headers={"apikey": PUBLISHABLE_KEY},
                          json={"email": email_for(user), "password": pw})
            if r.status_code == 200:
                _tokens[user] = r.json()["access_token"]
                break
        else:
            raise SystemExit(f"Login failed for {user}")
    return _tokens[user]


def ask(user, message):
    r = http.post(f"{SERVER}/agent", headers={"Authorization": f"Bearer {token(user)}"}, json={"message": message}).json()
    if r.get("pending_action"):  # never change real data in this test
        http.post(f"{SERVER}/agent", headers={"Authorization": f"Bearer {token(user)}"},
                  json={"action_id": r["pending_action"]["id"], "decision": "cancel"})
    return r


def opens(r, screen):
    a = r.get("app_action") or {}
    return a.get("type") == "open_screen" and a.get("screen") == screen


def picks(r, purpose):
    a = r.get("app_action") or {}
    return a.get("type") == "pick_file" and a.get("purpose") == purpose


def confirms(r, tool):
    return (r.get("pending_action") or {}).get("tool") == tool


def used(r, tool):
    return tool in (r.get("tools_used") or [])


try:
    http.get(f"{SERVER}/health").raise_for_status()
except Exception:
    raise SystemExit(f"Server not reachable at {SERVER}. Start it first.")

print(f"== Student ({STUDENT}): the agent operates the app")
for msg, screen in [("go to the attendance dashboard", "Attendance"), ("open my timetable", "Timetable"),
                    ("take me to coursework", "Coursework"), ("show me my messages screen", "Messages"),
                    ("I want to apply for leave, open the form", "Apply for Leave")]:
    r = ask(STUDENT, msg)
    check(opens(r, screen), f"'{msg}' -> opens {screen}", r)
r = ask(STUDENT, "I want to upload a document")
check(picks(r, "chat_document"), "'upload a document' -> opens the file picker", r)
r = ask(STUDENT, "open manage accounts")
check(not r.get("app_action"), "student can't open Manage Accounts (Dean only)", r)

print("\n== Student: new lookups")
r = ask(STUDENT, "what is my attendance?")
check(used(r, "get_my_attendance"), "attendance question uses get_my_attendance", r)
r = ask(STUDENT, "show my assignments")
check(used(r, "get_assignments"), "assignments question uses get_assignments", r)
r = ask(STUDENT, "list the course materials")
check((used(r, "get_materials") or used(r, "get_my_courses"))
      and not any(w in (r.get("reply") or "").lower() for w in (".pdf", "slides.", "unit 1 notes")),
      "materials question uses real data (no invented files)", r)

print("\n== Teacher: the agent operates the app and prepares changes")
r = ask("teacher", "take me to create announcement")
check(opens(r, "Announcements"), "teacher opens Announcements to post", r)
r = ask("teacher", "open manage timetable")
check(opens(r, "Manage Timetable"), "teacher opens Manage Timetable", r)
r = ask("teacher", "start attendance for CS301")
check(confirms(r, "start_attendance_session"), "start attendance waits for Confirm", r)
r = ask("teacher", "create an assignment for CS301 called SQL Joins Worksheet due 2026-12-20")
check(confirms(r, "create_assignment") and "SQL Joins" in r["pending_action"]["summary"], "create assignment waits for Confirm", r)
r = ask("teacher", "upload notes for CS301 titled Unit 3 Normalization")
check(picks(r, "course_material"), "upload notes opens the file picker", r)
r = ask("teacher", "attendance report for CS301")
check(used(r, "get_attendance_report"), "attendance report uses get_attendance_report", r)
r = ask("teacher", "add a CS301 class on Saturday from 10:00 to 11:00")
check(confirms(r, "add_timetable_class"), "add timetable class waits for Confirm", r)

print("\n== Dean")
r = ask("admin", "open manage accounts")
check(opens(r, "Manage Accounts"), "Dean opens Manage Accounts", r)
r = ask("admin", "deactivate jashan's account")
check(confirms(r, "set_account_active"), "deactivate account waits for Confirm (cancelled)", r)
r = ask("admin", "add a course named system design and add akshay to that course")
check(confirms(r, "create_course") and "Akshay" in r["pending_action"]["summary"]
      and "System Design" in r["pending_action"]["summary"], "create course + enrol in one Confirm", r)
r = ask("admin", "enrol Sanghavi in CS305")
check(confirms(r, "enroll_student"), "enrol a student waits for Confirm", r)
r = ask("admin", "attendance report for all courses")
check(used(r, "get_attendance_report"), "Dean sees the attendance report", r)

print(f"\n{results['pass']} passed, {results['fail']} failed")
sys.exit(1 if results["fail"] else 0)
