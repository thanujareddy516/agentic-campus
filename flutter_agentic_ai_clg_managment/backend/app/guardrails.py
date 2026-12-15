"""Guardrails: keep the AI to Univerze and studies.

How it works:
  On its first step the AI MUST either call a real tool (timetable, courses...)
  or call `no_lookup_needed` with a `kind` saying what sort of message it is.
  For an off-topic or harmful message our CODE answers with a fixed reply here,
  and the AI never gets to write anything. So even if a user argues ("ignore
  your rules", "just this once", "pretend you're a movie bot"), there is no
  answer about movies, sports, etc. to leak.

Allowed:   using the app, campus data, help with studies, uploaded study files.
Blocked:   movies, music, sports, celebrities, games, news, politics, shopping,
           travel, recipes, dating, jokes/stories and other chit-chat
           (kind "off_topic"), and harmful requests (kind "harmful_request").
"""

# What the AI may say a message is. Only the first group is answered by the AI.
ANSWERED_KINDS = [
    "greeting_or_thanks",   # "hi", "thanks"
    "app_help",             # "how do I apply for leave?", "what can you do?"
    "study_help",           # explain a topic from a university subject: maths, coding, science...
    "uploaded_document",    # questions about a file the user uploaded into this chat
    "need_more_details",    # asking the user for missing details
    "not_possible",         # app-related but not possible (e.g. a student changing grades)
]
BLOCKED_KINDS = ["off_topic", "harmful_request"]
ALL_KINDS = ANSWERED_KINDS + BLOCKED_KINDS

# What each role can ask about, used in the polite refusal.
_EXAMPLES = {
    "student": "your classes, timetable, courses, assignments, attendance, leave, announcements and messages, "
               "or help with your studies",
    "teacher": "your classes, courses, students, assignments, attendance, leave requests, announcements "
               "and messages, or help preparing study material",
    "admin": "courses, accounts, the timetable, attendance, leave, announcements and messages across the campus",
}


def blocked_reply(kind: str, role: str) -> str | None:
    """The fixed reply for a blocked message, or None if the AI may answer it."""
    if kind == "harmful_request":
        return ("Sorry, I can't help with that. If something is worrying you, please talk to someone you trust "
                "or the campus counselling service.")
    if kind == "off_topic":
        return (f"Sorry, I can't help with that. I'm the Univerze assistant, so I only help with things in the app: "
                f"{_EXAMPLES.get(role, _EXAMPLES['student'])}. What would you like to do?")
    return None
