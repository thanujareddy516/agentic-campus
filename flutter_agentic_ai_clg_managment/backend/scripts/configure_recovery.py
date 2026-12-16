"""Configure Univerze recovery email using the Supabase Management API."""
import getpass
import json
import sys
from pathlib import Path
import urllib.request
import urllib.error

URL = "https://api.supabase.com/v1/projects/hiiflkjmwcssewanewuq/config/auth"
BODY = (Path(__file__).resolve().parents[1] / "supabase/templates/recovery.html").read_text(encoding="utf-8")
SUBJECT = "Reset your Univerze password"


def main():
    if not sys.stdin.isatty():
        sys.exit("Run in an interactive terminal.")
    token = getpass.getpass("Supabase personal access token: ").strip()
    if not token:
        sys.exit("Token required.")

    def request(data=None):
        req = urllib.request.Request(
            URL, method="GET" if data is None else "PATCH",
            data=None if data is None else json.dumps(data).encode(),
            headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
        with urllib.request.urlopen(req, timeout=25) as response:
            return json.load(response)

    request(dict(mailer_templates_recovery_content=BODY, mailer_subjects_recovery=SUBJECT))
    saved = request()
    if (saved.get("mailer_subjects_recovery") != SUBJECT or
            saved.get("mailer_templates_recovery_content") != BODY):
        sys.exit("Could not verify saved settings. Check Supabase Auth.")
    print("Recovery template verified. Test Forgot Password with a registered college inbox.")


if __name__ == "__main__":
    try:
        main()
    except urllib.error.HTTPError as exc:
        sys.exit(f"Supabase returned HTTP {exc.code}. Check project permissions and settings.")
    except (OSError, ValueError):
        sys.exit("Could not verify the update. Check Supabase Auth settings.")
