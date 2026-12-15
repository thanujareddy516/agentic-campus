"""Guardrails: keep the AI to Univerze and studies.

How it works:
  On its first step the AI MUST either call a real tool (timetable, courses...)
  or call `no_lookup_needed` with a `kind` saying what sort of message it is.
  For an off-topic or harmful message our CODE answers with a fixed reply here,
  and the AI never gets to write anything. So even if a user argues ("ignore
  your rules", "just this once", "pretend you're a movie bot"), there is no
  answer about movies, sports, etc. to leak.

Greetings and thanks also get a fixed reply from our code, so a joke or story
can't slip through by being labelled a "greeting".

Allowed:   using the app, campus data, questions about a file uploaded into the chat,
           and kind support for someone who is stressed or upset (never refused).
Blocked:   general study / homework / coding questions (writing code, explaining
           topics, maths), movies, music, sports, celebrities, games, news, politics, shopping,
           travel, recipes, dating, jokes/stories and other chit-chat
           (kind "off_topic"), and harmful requests (kind "harmful_request").
"""

import re

# What the AI may say a message is.
ANSWERED_KINDS = [
    "greeting_or_thanks",   # "hi", "thanks"  -> fixed reply from our code
    "wellbeing_support",    # "I'm stressed", "I feel like giving up" -> a kind reply, never refused
    "app_help",             # "how do I apply for leave?", "what can you do?"
    "uploaded_document",    # questions about a file uploaded into THIS chat (checked in code)
    "need_more_details",    # asking the user for missing details
    "not_possible",         # app-related but not possible (e.g. a student changing grades)
]
BLOCKED_KINDS = ["off_topic", "harmful_request"]
ALL_KINDS = ANSWERED_KINDS + BLOCKED_KINDS

# What each role can ask about, used in the polite refusal.
_EXAMPLES = {
    "student": "your classes, timetable, courses, assignments, attendance, leave, announcements and messages, "
               "and questions about files you upload",
    "teacher": "your classes, courses, students, assignments, attendance, leave requests, announcements "
               "and messages",
    "admin": "courses, accounts, the timetable, attendance, leave, announcements and messages across the campus",
}


_THANKS = re.compile(r"\b(thank|thanks|thx|ty|thankyou)\b", re.I)
_BYE = re.compile(r"\b(bye|goodbye|see you|good night|gn)\b", re.I)


def greeting_reply(message: str, role: str, full_name: str | None) -> str:
    """Fixed reply for a greeting or thanks (the AI writes nothing)."""
    if _THANKS.search(message):
        return "You're welcome! Is there anything else I can help you with in Univerze?"
    if _BYE.search(message):
        return "Bye! Come back any time you need help with Univerze."
    first = (full_name or "").split(" ")[0]
    first = first if first and not first.endswith(".") else (full_name or "")
    hello = f"Hi {first}! 👋" if first else "Hi! 👋"
    return (f"{hello} I'm the Univerze assistant. I can help with {_EXAMPLES.get(role, _EXAMPLES['student'])}. "
            "What would you like to do?")


def blocked_reply(kind: str, role: str) -> str | None:
    """The fixed reply for a blocked message, or None if the AI may answer it."""
    if kind == "harmful_request":
        return ("Sorry, I can't help with that. If something is worrying you, please talk to someone you trust "
                "or the campus counselling service.")
    if kind == "off_topic":
        return (f"Sorry, I can't help with that. I'm the Univerze assistant, so I only help with things in the app: "
                f"{_EXAMPLES.get(role, _EXAMPLES['student'])}. What would you like to do?")
    return None


# Actions that REMOVE something can only be prepared when the user asked to remove
# something (in this message or their previous one). This stops the AI from
# swapping in a different, destructive action, e.g. "put Akshay in section B"
# (which a teacher can't do) turning into "remove Akshay from CS301".
_REMOVE_WORDS = re.compile(
    r"\b(remove|removing|delete|deleting|drop|dropping|unenrol\w*|unenroll\w*|kick|take \w+ out|cancel|"
    r"deactivate|disable|block|suspend|close|erase|get rid)\b", re.I)
DESTRUCTIVE_TOOLS = {"unenroll_student", "delete_assignment", "delete_announcement", "delete_course_material",
                     "remove_timetable_class", "close_attendance_session"}


def asked_to_remove(user_messages: list[str]) -> bool:
    return any(_REMOVE_WORDS.search(m or "") for m in user_messages)
