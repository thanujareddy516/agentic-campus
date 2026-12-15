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


if __name__ == "__main__":
    unittest.main()
