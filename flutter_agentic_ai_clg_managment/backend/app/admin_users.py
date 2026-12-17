"""Account management for the Dean (admin only).

  create_user   -> make a student / teacher / admin account (already confirmed)
  get_user      -> current details of an account (to fill the update form)
  update_user   -> edit profile details, email, and student course enrolments
  set_password  -> reset someone's password
  set_active    -> deactivate / reactivate an account (also approves a new sign-up)
  list_pending  -> new sign-ups waiting for approval
  list_users    -> browse existing accounts
  review_signup -> approve or reject a pending sign-up

Pattern adapted from finalproject (UniSmart)'s admin_create_user function.
Uses the server's own access (service_client), because creating logins is
something normal users must never be able to do.
"""

import re

from postgrest.exceptions import APIError

from . import config
from .database import ApiError, Caller, service_client

EMAIL_RE = re.compile(r"^[^\s@]+@[^\s@]+\.[^\s@]+$")
ROLES = ("student", "teacher", "admin")


def _text(value, max_len: int = 200) -> str:
    return value.strip()[:max_len] if isinstance(value, str) else ""


def _find_user_id(email: str) -> str | None:
    rows = service_client().table("profiles").select("id").eq("email", email).execute().data
    return rows[0]["id"] if rows else None


def is_college_email(email: str) -> bool:
    return email.lower().endswith("@" + config.EMAIL_DOMAIN)


COLLEGE_EMAIL_ONLY = f"Only Atria University emails (@{config.EMAIL_DOMAIN}) can be used"


def _course_ids_for_codes(svc, values: object) -> set[str]:
    """Validate a course selection and return its IDs."""
    if not isinstance(values, list) or any(not isinstance(code, str) for code in values):
        raise ApiError(400, "course_codes must be a list of course codes")
    codes = {_text(code, 20) for code in values}
    if not codes:
        return set()
    if "" in codes:
        raise ApiError(400, "Course codes cannot be empty")
    lookups = codes | {code.upper() for code in codes}
    rows = svc.table("courses").select("id, code").in_("code", sorted(lookups)).execute().data
    missing = {code.upper() for code in codes} - {row["code"].upper() for row in rows}
    if missing:
        raise ApiError(400, f"Unknown course(s): {', '.join(sorted(missing))}")
    return {row["id"] for row in rows}


def _set_student_courses(svc, user_id: str, selected_ids: set[str]) -> None:
    """Make the selected courses the student's active enrolments.

    A dropped row stays in place so automatic enrolment does not silently add
    back a course that the Dean removed.
    """
    existing = (svc.table("student_enrollments")
                .select("id, course_id, status, auto_enrolled")
                .eq("student_id", user_id).execute().data)
    seen: set[str] = set()
    for row in existing:
        course_id = row["course_id"]
        seen.add(course_id)
        if course_id in selected_ids:
            if row["status"] != "active" or row["auto_enrolled"]:
                svc.table("student_enrollments").update({
                    "status": "active", "auto_enrolled": False,
                }).eq("id", row["id"]).execute()
        elif row["status"] == "active":
            svc.table("student_enrollments").update({
                "status": "dropped", "auto_enrolled": False,
            }).eq("id", row["id"]).execute()
    new_ids = selected_ids - seen
    if new_ids:
        svc.table("student_enrollments").insert([
            {"student_id": user_id, "course_id": course_id,
             "status": "active", "auto_enrolled": False}
            for course_id in sorted(new_ids)
        ]).execute()


def create_user(body: dict) -> dict:
    svc = service_client()
    email = _text(body.get("email")).lower()
    password = body.get("password") if isinstance(body.get("password"), str) else ""
    full_name = _text(body.get("full_name"), 120)
    role = _text(body.get("role"))
    if not EMAIL_RE.match(email):
        raise ApiError(400, "A valid email is required")
    if not is_college_email(email):
        raise ApiError(400, COLLEGE_EMAIL_ONLY)
    if len(password) < 8:
        raise ApiError(400, "Password must be at least 8 characters")
    if not full_name:
        raise ApiError(400, "full_name is required")
    if role not in ROLES:
        raise ApiError(400, "role must be student, teacher or admin")
    if role == "student" and not _text(body.get("roll_number"), 40):
        raise ApiError(400, "Roll number is required for a student")
    if role == "teacher" and not _text(body.get("employee_id"), 40):
        raise ApiError(400, "Employee ID is required for a teacher")

    department_id = None
    if _text(body.get("department_code")):
        rows = svc.table("departments").select("id").ilike("code", _text(body["department_code"])).execute().data
        if not rows:
            raise ApiError(400, f"Unknown department {body['department_code']}")
        department_id = rows[0]["id"]

    course_ids: set[str] | None = None
    if "course_codes" in body:
        if role != "student":
            raise ApiError(400, "course_codes is only for students")
        course_ids = _course_ids_for_codes(svc, body["course_codes"])

    try:
        created = svc.auth.admin.create_user({
            "email": email, "password": password, "email_confirm": True,
            "user_metadata": {"full_name": full_name},
            # Marks a Dean-made account so the database starts it active.
            # Public sign-ups don't have this and wait for approval.
            "app_metadata": {"created_by": "dean"},
        })
    except Exception as e:  # noqa: BLE001
        msg = str(e)
        raise ApiError(400, "An account with this email already exists" if "already" in msg.lower() else msg)
    user_id = created.user.id

    # The signup trigger made a 'student' profile; now set the real details.
    try:
        svc.table("profiles").update({
            "full_name": full_name, "role": role, "department_id": department_id, "is_active": True,
            "semester": body.get("semester") if isinstance(body.get("semester"), int) else None,
            "roll_number": (_text(body.get("roll_number"), 40) or None) if role == "student" else None,
            "employee_id": (_text(body.get("employee_id"), 40) or None) if role != "student" else None,
        }).eq("id", user_id).execute()
        if course_ids is not None:
            _set_student_courses(svc, user_id, course_ids)
    except APIError as e:
        svc.auth.admin.delete_user(user_id)  # roll back: no half-made accounts
        msg = e.message or str(e)
        raise ApiError(400, "That roll number or employee ID is already used"
                       if "duplicate" in msg or "unique" in msg else msg)

    return {"success": True, "user_id": user_id, "email": email, "role": role}


def set_password(body: dict) -> dict:
    password = body.get("password") if isinstance(body.get("password"), str) else ""
    if len(password) < 8:
        raise ApiError(400, "Password must be at least 8 characters")
    user_id = _find_user_id(_text(body.get("email")).lower())
    if not user_id:
        raise ApiError(404, "No account with that email")
    service_client().auth.admin.update_user_by_id(user_id, {"password": password})
    return {"success": True}


def set_active(caller: Caller, body: dict) -> dict:
    active = body.get("active")
    if not isinstance(active, bool):
        raise ApiError(400, "active must be true or false")
    user_id = _find_user_id(_text(body.get("email")).lower())
    if not user_id:
        raise ApiError(404, "No account with that email")
    if user_id == caller.id and not active:
        raise ApiError(400, "You can't deactivate yourself")
    svc = service_client()
    if active:
        svc.auth.admin.update_user_by_id(user_id, {"ban_duration": "none"})
    svc.table("profiles").update({
        "is_active": active,
        "approval_status": "approved" if active else "deactivated",
    }).eq("id", user_id).execute()
    if not active:
        svc.auth.admin.update_user_by_id(user_id, {"ban_duration": "876000h"})  # block sign-in
    return {"success": True, "active": active}


def review_signup(body: dict) -> dict:
    """Resolve a public sign-up once, without mixing rejected users into pending."""
    email = _text(body.get("email")).lower()
    decision = _text(body.get("decision"))
    if decision not in ("approve", "reject"):
        raise ApiError(400, "decision must be approve or reject")
    rows = (service_client().table("profiles")
            .select("id, approval_status")
            .eq("email", email).limit(1).execute().data)
    if not rows:
        raise ApiError(404, "No account with that email")
    if rows[0]["approval_status"] != "pending":
        raise ApiError(409, "This sign-up has already been reviewed")
    svc = service_client()
    user_id = rows[0]["id"]
    if decision == "approve":
        svc.auth.admin.update_user_by_id(user_id, {"ban_duration": "none"})
    result = (svc.table("profiles").update({
        "is_active": decision == "approve",
        "approval_status": "approved" if decision == "approve" else "rejected",
    }).eq("id", user_id).eq("approval_status", "pending").select("id").execute())
    if not result.data:
        raise ApiError(409, "This sign-up has already been reviewed")
    # Rejected users can still sign in to see the decision, but is_active=False
    # keeps them out of the app and protected backend routes.
    return {"success": True, "decision": decision}


def get_user(body: dict) -> dict:
    """Current details of an account, so the Dean's form can show them before editing."""
    email = _text(body.get("email")).lower()
    rows = (service_client().table("profiles")
            .select("id, full_name, email, role, roll_number, employee_id, semester, is_active, approval_status, departments(code)")
            .eq("email", email).limit(1).execute().data)
    if not rows:
        raise ApiError(404, "No account with that email")
    p = rows[0]
    course_codes: list[str] = []
    if p["role"] == "student":
        enrollments = (service_client().table("student_enrollments")
                       .select("course_id").eq("student_id", p["id"])
                       .eq("status", "active").execute().data)
        course_ids = [row["course_id"] for row in enrollments]
        if course_ids:
            courses = (service_client().table("courses")
                       .select("code").in_("id", course_ids).execute().data)
            course_codes = sorted(row["code"] for row in courses)
    return {"success": True, "user": {
        "email": p["email"], "full_name": p.get("full_name"), "role": p["role"],
        "department_code": (p.get("departments") or {}).get("code"), "semester": p.get("semester"),
        "roll_number": p.get("roll_number"), "employee_id": p.get("employee_id"), "is_active": p.get("is_active"),
        "approval_status": p.get("approval_status"), "course_codes": course_codes,
    }}


def update_user(caller: Caller, body: dict) -> dict:
    """Edit an existing account. Only the fields sent are changed; an empty text clears an optional field."""
    svc = service_client()
    email = _text(body.get("email")).lower()
    rows = (svc.table("profiles").select("id, role, roll_number, employee_id")
            .eq("email", email).limit(1).execute().data)
    if not rows:
        raise ApiError(404, "No account with that email")
    user_id, old_role = rows[0]["id"], rows[0]["role"]

    changes: dict = {}
    if "full_name" in body:
        name = _text(body.get("full_name"), 120)
        if not name:
            raise ApiError(400, "Full name can't be empty")
        changes["full_name"] = name
    role = old_role
    if "role" in body:
        role = _text(body.get("role"))
        if role not in ROLES:
            raise ApiError(400, "role must be student, teacher or admin")
        if user_id == caller.id and role != "admin":
            raise ApiError(400, "You can't remove your own Dean (admin) role")
        changes["role"] = role
    if "department_code" in body:
        code = _text(body.get("department_code"), 20)
        if code:
            dept = svc.table("departments").select("id").ilike("code", code).limit(1).execute().data
            if not dept:
                raise ApiError(400, f"Unknown department {code}")
            changes["department_id"] = dept[0]["id"]
        else:
            changes["department_id"] = None
    if "semester" in body:
        sem = body.get("semester")
        if sem in (None, ""):
            changes["semester"] = None
        elif isinstance(sem, int) and 1 <= sem <= 12:
            changes["semester"] = sem
        else:
            raise ApiError(400, "Semester must be a number from 1 to 12")
    if "roll_number" in body:
        changes["roll_number"] = _text(body.get("roll_number"), 40) or None
    if "employee_id" in body:
        changes["employee_id"] = _text(body.get("employee_id"), 40) or None
    # Keep the ID fields consistent with the role.
    if role == "student":
        changes["employee_id"] = None
    else:
        changes["roll_number"] = None
        changes["semester"] = None
    if role != old_role and role == "student" and not (
        changes.get("roll_number") or rows[0].get("roll_number")
    ):
        raise ApiError(400, "Roll number is required when changing to student")
    if role != old_role and role == "teacher" and not (
        changes.get("employee_id") or rows[0].get("employee_id")
    ):
        raise ApiError(400, "Employee ID is required when changing to teacher")

    selected_course_ids: set[str] | None = None
    if "course_codes" in body:
        if role != "student":
            raise ApiError(400, "course_codes is only for students")
        selected_course_ids = _course_ids_for_codes(svc, body["course_codes"])

    new_email = _text(body.get("new_email")).lower()
    if new_email and new_email != email:
        if not EMAIL_RE.match(new_email):
            raise ApiError(400, "The new email isn't valid")
        if not is_college_email(new_email):
            raise ApiError(400, COLLEGE_EMAIL_ONLY)
        if svc.table("profiles").select("id").eq("email", new_email).limit(1).execute().data:
            raise ApiError(400, "Another account already uses that email")
        try:
            svc.auth.admin.update_user_by_id(user_id, {"email": new_email, "email_confirm": True})
        except Exception as e:  # noqa: BLE001
            raise ApiError(400, f"Couldn't change the email: {e}") from e
        changes["email"] = new_email

    try:
        if changes:
            svc.table("profiles").update(changes).eq("id", user_id).execute()
        if selected_course_ids is not None:
            _set_student_courses(svc, user_id, selected_course_ids)
    except APIError as e:
        msg = e.message or str(e)
        raise ApiError(400, "That roll number or employee ID is already used"
                       if "duplicate" in msg or "unique" in msg else msg) from e
    return {"success": True, "email": changes.get("email", email), "role": role}


def list_users(body: dict) -> dict:
    """Browse accounts by page, with an optional email search."""
    page = body.get("page", 0)
    if type(page) is not int or page < 0 or page > 10000:
        raise ApiError(400, "page must be a non-negative number")
    email = _text(body.get("email"), 120).lower()
    query = (service_client().table("profiles")
             .select("full_name, email, role, roll_number, employee_id, is_active, approval_status")
             .order("created_at", desc=True))
    if email:
        query = query.ilike("email", f"%{email}%")
    rows = query.range(page * 50, page * 50 + 50).execute().data
    return {"success": True, "users": rows[:50], "has_more": len(rows) > 50}


def list_pending() -> dict:
    """Only new sign-ups waiting for an admin decision."""
    rows = (service_client().table("profiles")
            .select("full_name, email, role, created_at")
            .eq("approval_status", "pending").eq("is_active", False)
            .order("created_at", desc=True).limit(100).execute().data)
    return {"success": True, "users": rows}


def handle(caller: Caller, body: dict) -> dict:
    """Entry point for POST /admin/users."""
    if caller.role != "admin":
        raise ApiError(403, "Only the Dean (admin) can manage accounts")
    action = body.get("action")
    if action == "create_user":
        return create_user(body)
    if action == "get_user":
        return get_user(body)
    if action == "update_user":
        return update_user(caller, body)
    if action == "set_password":
        return set_password(body)
    if action == "set_active":
        return set_active(caller, body)
    if action == "list_pending":
        return list_pending()
    if action == "list_users":
        return list_users(body)
    if action == "review_signup":
        return review_signup(body)
    raise ApiError(400, "Unknown account action")
