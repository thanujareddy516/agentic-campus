"""Database connections and the login check.

Two kinds of connection:

  user_client(token)  -> queries run AS THE LOGGED-IN USER. The database's
                         row-level security decides what they can see/change.
                         Used for almost everything, including all AI tools.

  service_client()    -> the server's own access (ignores row-level security).
                         Used ONLY for things users must not write themselves:
                         the AI action log and creating accounts.
"""

from dataclasses import dataclass

from supabase import Client, create_client
from supabase_auth.errors import AuthApiError, AuthInvalidJwtError, AuthSessionMissingError

from . import config


class ApiError(Exception):
    """Raise this anywhere to send {"error": message} with an HTTP status to the app."""

    def __init__(self, status: int, message: str, extra: dict | None = None):
        super().__init__(message)
        self.status = status
        self.message = message
        self.extra = extra or {}   # more fields to include in the error reply


@dataclass
class Caller:
    """The logged-in user making the request."""

    db: Client      # their own database connection (row-level security applies)
    profile: dict   # their row from the profiles table (id, full_name, role, ...)

    @property
    def id(self) -> str:
        return self.profile["id"]

    @property
    def role(self) -> str:
        return self.profile["role"]


def user_client(token: str) -> Client:
    client = create_client(config.SUPABASE_URL, config.SUPABASE_PUBLISHABLE_KEY)
    client.postgrest.auth(token)  # every query now carries the user's login
    return client


_service: Client | None = None


def service_client() -> Client:
    global _service
    if _service is None:
        _service = create_client(config.SUPABASE_URL, config.SUPABASE_SECRET_KEY)
    return _service


def get_caller(authorization: str | None) -> Caller:
    """Checks the 'Authorization: Bearer <token>' header and loads the user's profile."""
    if not authorization or not authorization.lower().startswith("bearer "):
        raise ApiError(401, "Not logged in")
    token = authorization[7:].strip()

    db = user_client(token)
    user = None
    for attempt in range(2):  # a network hiccup gets one retry
        try:
            user = db.auth.get_user(token).user
            break
        except (AuthApiError, AuthInvalidJwtError, AuthSessionMissingError):
            break  # Supabase says the login itself is not valid
        except Exception:
            if attempt == 1:  # couldn't reach Supabase: don't tell the user their login expired
                raise ApiError(503, "Couldn't check your login right now. Please try again.") from None
    if user is None:
        raise ApiError(401, "Login expired, please sign in again")

    rows = (
        db.table("profiles")
        .select("id, full_name, email, role, roll_number, employee_id, semester, is_active")
        .eq("id", user.id)
        .limit(1)
        .execute()
        .data
    )
    if not rows:
        raise ApiError(403, "Profile not found")
    if not (rows[0].get("email") or "").lower().endswith("@" + config.EMAIL_DOMAIN):
        raise ApiError(403, f"Only Atria University accounts (@{config.EMAIL_DOMAIN}) can use Univerze.")
    if not rows[0]["is_active"]:
        raise ApiError(403, "Your account is deactivated. Please contact the Dean's office.")
    return Caller(db=db, profile=rows[0])
