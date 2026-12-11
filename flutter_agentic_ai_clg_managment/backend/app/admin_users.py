"""Account management for the Dean (admin only).

  create_user   -> make a student / teacher / admin account (already confirmed)
  set_password  -> reset someone's password
  set_active    -> deactivate / reactivate an account

Pattern adapted from finalproject (UniSmart)'s admin_create_user function.
Uses the server's own access (service_client), because creating logins is
something normal users must never be able to do.
"""

import re

from postgrest.exceptions import APIError

from .database import ApiError, Caller, service_client

EMAIL_RE = re.compile(r"^[^\s@]+@[^\s@]+\.[^\s@]+$")
ROLES = ("student", "teacher", "admin")


def _text(value, max_len: int = 200) -> str:
    return value.strip()[:max_len] if isinstance(value, str) else ""


def _find_user_id(email: str) -> str | None:
    rows = service_client().table("profiles").select("id").eq("email", email).execute().data
    return rows[0]["id"] if rows else None


def create_user(body: dict) -> dict:
    svc = service_client()
    email = _text(body.get("email")).lower()
    password = body.get("password") if isinstance(body.get("password"), str) else ""
    full_name = _text(body.get("full_name"), 120)
    role = _text(body.get("role"))
    if not EMAIL_RE.match(email):
        raise ApiError(400, "A valid email is required")
    if len(password) < 8:
        raise ApiError(400, "Password must be at least 8 characters")
    if not full_name:
        raise ApiError(400, "full_name is required")
    if role not in ROLES:
        raise ApiError(400, "role must be student, teacher or admin")

    department_id = None
    if _text(body.get("department_code")):
        rows = svc.table("departments").select("id").ilike("code", _text(body["department_code"])).execute().data
        if not rows:
            raise ApiError(400, f"Unknown department {body['department_code']}")
        department_id = rows[0]["id"]

    course_ids: list[str] = []
    codes = [_text(c, 20).upper() for c in body.get("course_codes") or [] if _text(c, 20)]
    if codes:
        if role != "student":
            raise ApiError(400, "course_codes is only for students")
        rows = svc.table("courses").select("id, code").in_("code", codes).execute().data
        missing = set(codes) - {r["code"].upper() for r in rows}
        if missing:
            raise ApiError(400, f"Unknown course(s): {', '.join(sorted(missing))}")
        course_ids = [r["id"] for r in rows]

    try:
        created = svc.auth.admin.create_user({
            "email": email, "password": password, "email_confirm": True,
            "user_metadata": {"full_name": full_name},
        })
    except Exception as e:  # noqa: BLE001
        msg = str(e)
        raise ApiError(400, "An account with this email already exists" if "already" in msg.lower() else msg)
    user_id = created.user.id

    # The signup trigger made a 'student' profile; now set the real details.
    try:
        svc.table("profiles").update({
            "full_name": full_name, "role": role, "department_id": department_id,
            "semester": body.get("semester") if isinstance(body.get("semester"), int) else None,
            "roll_number": (_text(body.get("roll_number"), 40) or None) if role == "student" else None,
            "employee_id": (_text(body.get("employee_id"), 40) or None) if role != "student" else None,
        }).eq("id", user_id).execute()
        if course_ids:
            # auto_enrolled=False: the Dean chose these, so a department change never removes them.
            svc.table("student_enrollments").upsert(
                [{"student_id": user_id, "course_id": c, "status": "active", "auto_enrolled": False}
                 for c in course_ids],
                on_conflict="student_id,course_id",
            ).execute()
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
    svc.table("profiles").update({"is_active": active}).eq("id", user_id).execute()
    svc.auth.admin.update_user_by_id(user_id, {"ban_duration": "none" if active else "876000h"})  # block sign-in
    return {"success": True, "active": active}


def handle(caller: Caller, body: dict) -> dict:
    """Entry point for POST /admin/users."""
    if caller.role != "admin":
        raise ApiError(403, "Only the Dean (admin) can manage accounts")
    action = body.get("action")
    if action == "create_user":
        return create_user(body)
    if action == "set_password":
        return set_password(body)
    if action == "set_active":
        return set_active(caller, body)
    raise ApiError(400, "action must be create_user, set_password or set_active")
