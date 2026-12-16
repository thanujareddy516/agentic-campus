"""University password recovery for signed-out users."""
from collections import Counter
from threading import Lock
from time import monotonic

import httpx

from . import admin_users, config
from .database import ApiError

_lock = Lock()
_counts = Counter()
_window = 0
_redirect = "https://thanujareddy516.github.io/agentic-campus/reset.html"


def request_reset(address: str, email: str):
    global _window
    with _lock:
        window = int(monotonic() // 60)
        if window != _window:
            _counts.clear()
            _window = window
        _counts[address] += 1
        if _counts[address] > 5 or len(_counts) > 1000:
            raise ApiError(429, "Please wait a minute before trying again.")

    email = email.strip().lower()
    if (len(email) > 254 or not admin_users.EMAIL_RE.fullmatch(email)
            or not admin_users.is_college_email(email)):
        raise ApiError(400, admin_users.COLLEGE_EMAIL_ONLY)
    if not admin_users._find_user_id(email):
        return {"registered": False}
    response = httpx.post(
        config.SUPABASE_URL.rstrip("/") + "/auth/v1/recover",
        headers={"apikey": config.SUPABASE_PUBLISHABLE_KEY},
        params={"redirect_to": _redirect}, json={"email": email}, timeout=15,
    )
    if response.status_code == 429:
        raise ApiError(429, "Too many reset requests. Please try again later.")
    if not response.is_success:
        raise ApiError(502, "Could not send the reset link. Please try again.")
    return {"registered": True}
