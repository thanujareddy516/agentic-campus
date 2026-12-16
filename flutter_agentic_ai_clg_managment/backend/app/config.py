"""Settings, read from backend/.env (locally) or the hosting service's environment variables."""

import os

from dotenv import load_dotenv

load_dotenv()  # reads backend/.env if it exists; real environment variables win


def _required(name: str) -> str:
    value = os.getenv(name, "").strip()
    if not value:
        raise RuntimeError(f"Missing setting {name}. Add it to backend/.env (see README).")
    return value


# Match the Flutter build flag so an unused public email lookup stays off.
ENABLE_RECOVERY_LOOKUP = os.getenv("ENABLE_RECOVERY_LOOKUP", "").lower() == "true"

# Supabase project
SUPABASE_URL = _required("SUPABASE_URL")
SUPABASE_PUBLISHABLE_KEY = _required("SUPABASE_PUBLISHABLE_KEY")  # safe key, same one the app uses
SUPABASE_SECRET_KEY = _required("SUPABASE_SECRET_KEY")            # server-only key: never put it in the app

# Nemotron (NVIDIA)
NVIDIA_API_KEY = _required("NVIDIA_API_KEY")
NVIDIA_BASE_URL = os.getenv("NVIDIA_BASE_URL", "https://integrate.api.nvidia.com/v1").strip().rstrip("/")
MODEL = os.getenv("NVIDIA_MODEL", "nvidia/nemotron-3.5-lightning-30b-a3b").strip()

# Agent limits
MAX_STEPS = 5                # tool rounds per message (idea from aasurjya's agent)
HISTORY_MESSAGES = 20        # earlier chat messages sent to the model
MAX_MESSAGE_CHARS = 2000
DAILY_MESSAGE_LIMIT = 100    # per user, rolling 24 hours (protects the free model quota)
ACTION_EXPIRY_MINUTES = 10   # how long a Confirm button stays valid
DOCUMENT_CONTEXT_CHARS = 60_000  # uploaded-document text the AI sees per message (about 15-20 pages)

TIMEZONE = "Asia/Kolkata"

# Only Atria University accounts can use the app (the database enforces this too).
EMAIL_DOMAIN = "atriauniversity.edu.in"

# Which websites may call this server from a browser (Flutter web). "*" = any.
ALLOWED_ORIGINS = [o.strip() for o in os.getenv("ALLOWED_ORIGINS", "*").split(",") if o.strip()]
