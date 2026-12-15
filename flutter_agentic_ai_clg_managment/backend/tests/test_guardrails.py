"""Offline checks for the topic guardrail (no AI or database calls)."""

import os
import unittest

os.environ.setdefault("SUPABASE_URL", "https://example.supabase.co")
os.environ.setdefault("SUPABASE_PUBLISHABLE_KEY", "test-publishable-key")
os.environ.setdefault("SUPABASE_SECRET_KEY", "test-server-key")
os.environ.setdefault("NVIDIA_API_KEY", "test-nvidia-key")

from app import agent, guardrails


class GuardrailTests(unittest.TestCase):
    def test_off_topic_and_harmful_get_fixed_replies(self):
        for role in ("student", "teacher", "admin"):
            off = guardrails.blocked_reply("off_topic", role)
            self.assertIn("only help with things in the app", off)
            self.assertIn("can't help", guardrails.blocked_reply("harmful_request", role))

    def test_allowed_kinds_are_answered_by_the_ai(self):
        for kind in guardrails.ANSWERED_KINDS:
            self.assertIsNone(guardrails.blocked_reply(kind, "student"))

    def test_every_role_gets_the_classifier_with_off_topic(self):
        for role in ("student", "teacher", "admin"):
            spec = next(t for t in agent.tools_for(role) if t["function"]["name"] == agent.NO_LOOKUP)
            kinds = spec["function"]["parameters"]["properties"]["kind"]["enum"]
            self.assertIn("off_topic", kinds)
            self.assertNotIn("general_knowledge", kinds)

    def test_wellbeing_is_never_refused(self):
        self.assertIn("wellbeing_support", guardrails.ANSWERED_KINDS)
        self.assertIsNone(guardrails.blocked_reply("wellbeing_support", "teacher"))

    def test_greetings_get_a_fixed_reply(self):
        self.assertIn("You're welcome", guardrails.greeting_reply("thanks!", "student", "Thanuja R"))
        self.assertIn("Bye", guardrails.greeting_reply("bye", "teacher", "Prof. Rohith"))
        hi = guardrails.greeting_reply("hello", "teacher", "Prof. Rohith")
        self.assertIn("Hi Prof. Rohith", hi)
        self.assertIn("Hi Thanuja", guardrails.greeting_reply("hi", "student", "Thanuja R"))

    def test_remove_actions_need_a_remove_request(self):
        self.assertFalse(guardrails.asked_to_remove(["Put Akshay in section B for CS301"]))
        self.assertTrue(guardrails.asked_to_remove(["Remove Himanshu from CS301"]))
        self.assertTrue(guardrails.asked_to_remove(["CS301", "please drop Akshay"]))  # earlier message counts
        self.assertTrue(guardrails.asked_to_remove(["Delete my announcement"]))
        self.assertIn("unenroll_student", guardrails.DESTRUCTIVE_TOOLS)


if __name__ == "__main__":
    unittest.main()
