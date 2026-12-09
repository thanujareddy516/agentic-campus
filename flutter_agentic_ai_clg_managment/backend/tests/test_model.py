"""Offline checks for the NVIDIA model boundary; no provider or database calls."""

import os
import unittest
from unittest.mock import patch

# These values are only fallbacks for test imports when no local .env exists.
os.environ.setdefault("SUPABASE_URL", "https://example.supabase.co")
os.environ.setdefault("SUPABASE_PUBLISHABLE_KEY", "test-publishable-key")
os.environ.setdefault("SUPABASE_SECRET_KEY", "test-server-key")
os.environ.setdefault("NVIDIA_API_KEY", "test-nvidia-key")

import httpx

from app import model


def completion_response(text: str = "Hello") -> dict:
    return {
        "id": "test-completion",
        "object": "chat.completion",
        "created": 1,
        "model": model.config.MODEL,
        "choices": [{
            "index": 0,
            "message": {"role": "assistant", "content": text},
            "finish_reason": "stop",
        }],
    }


def response(status: int, body: dict | None = None, headers: dict | None = None) -> httpx.Response:
    request = httpx.Request("POST", "https://provider.invalid")
    return httpx.Response(status, json=body or {}, headers=headers, request=request)


class ModelBoundaryTests(unittest.TestCase):
    def test_sends_model_and_native_tools(self):
        tool = {"type": "function", "function": {"name": "example"}}

        with patch.object(model.http_client, "post", return_value=response(200, completion_response())) as post:
            result = model.call_model([{"role": "user", "content": "Hello"}], [tool], "required")

        self.assertEqual(result.content, "Hello")
        body = post.call_args.kwargs["json"]
        self.assertEqual(body["model"], model.config.MODEL)
        self.assertEqual(body["tools"], [tool])
        self.assertEqual(body["tool_choice"], "required")
        self.assertFalse(body["stream"])

    def test_polls_accepted_request_until_complete(self):
        pending = response(202, headers={"NVCF-REQID": "request-id"})
        finished = response(200, completion_response("Finished"))

        with patch.object(model.http_client, "post", return_value=pending):
            with patch.object(model.http_client, "get", return_value=finished) as get:
                with patch.object(model.time, "sleep"):
                    result = model.call_model([], [])

        self.assertEqual(result.content, "Finished")
        self.assertIn("/status/request-id", get.call_args.args[0])

    def test_empty_response_has_safe_error(self):
        with patch.object(model.http_client, "post", return_value=response(200)):
            with self.assertRaises(model.ModelServiceError) as caught:
                model.call_model([], [])

        self.assertEqual(caught.exception.status, 502)

    def test_timeout_has_safe_gateway_timeout(self):
        with patch.object(model.http_client, "post", side_effect=httpx.TimeoutException("private detail")):
            with self.assertRaises(model.ModelServiceError) as caught:
                model.call_model([], [])

        self.assertEqual(caught.exception.status, 504)
        self.assertNotIn("private detail", caught.exception.message)

    def test_rate_limit_has_safe_busy_message(self):
        with patch.object(model.http_client, "post", return_value=response(429, {"error": "private detail"})):
            with self.assertRaises(model.ModelServiceError) as caught:
                model.call_model([], [])

        self.assertEqual(caught.exception.status, 503)
        self.assertNotIn("private detail", caught.exception.message)

    def test_rejected_credentials_do_not_expose_provider_response(self):
        with patch.object(model.http_client, "post", return_value=response(401, {"error": "private detail"})):
            with self.assertRaises(model.ModelServiceError) as caught:
                model.call_model([], [])

        self.assertEqual(caught.exception.status, 503)
        self.assertNotIn("private detail", caught.exception.message)


if __name__ == "__main__":
    unittest.main()
