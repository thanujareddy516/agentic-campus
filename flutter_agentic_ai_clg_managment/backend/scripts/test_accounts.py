"""Login emails of the demo accounts used by the test scripts."""

EMAILS = {
    "admin": "anupama.s@atriauniversity.edu.in",
    "teacher": "nithya.s@atriauniversity.edu.in",
    "teacher2": "buradavenkata.r@atriauniversity.edu.in",
    "student1": "thanuja.r@atriauniversity.edu.in",
    "student2": "sanghavi.s@atriauniversity.edu.in",
    "student3": "akshay.a@atriauniversity.edu.in",
    "student4": "jashan.s@atriauniversity.edu.in",
}


def email_for(user: str) -> str:
    return EMAILS[user]
