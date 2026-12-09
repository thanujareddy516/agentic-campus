"""Calls NVIDIA Nemotron from the backend only."""

import time

import httpx
from openai.types.chat import ChatCompletion

from . import config

REQUEST_TIMEOUT_SECONDS = 45
POLL_INTERVAL_SECONDS = 1

http_client = httpx.Client(
    headers={
        "Authorization": f"Bearer {config.NVIDIA_API_KEY}",
        "Content-Type": "application/json",
        "Accept": "application/json",
    },
)


class ModelServiceError(Exception):
    """A safe error that the API can return without exposing provider details."""

    def __init__(self, status: int, message: str):
        super().__init__(message)
        self.status = status
        self.message = message


def _raise_safe_http_error(response: httpx.Response) -> None:
    """Turn provider errors into short messages safe to show in the app."""
    if response.status_code == 429:
        raise ModelServiceError(503, "The AI is busy right now. Please try again in a minute.")
    if response.status_code in (401, 403):
        raise ModelServiceError(503, "The AI service is not configured correctly. Please contact the administrator.")
    if response.status_code >= 400:
        raise ModelServiceError(502, "The AI service could not complete the request. Please try again.")


def _read_completion(response: httpx.Response):
    _raise_safe_http_error(response)
    try:
        return ChatCompletion.model_validate(response.json()).choices[0].message
    except (ValueError, IndexError, KeyError, TypeError):
        raise ModelServiceError(502, "The AI service returned an empty response. Please try again.") from None


def call_model(messages: list[dict], tools: list[dict], tool_choice: str = "auto"):
    """Send a chat to Nemotron and return its answer or native tool calls.

    NVIDIA may accept a request with status 202 and finish it later. In that
    case, keep checking its documented status URL until the result is ready.
    """
    request_body = {
        "model": config.MODEL,
        "messages": messages,
        "temperature": 0.2,
        "max_tokens": 1024,
        "stream": False,
        "chat_template_kwargs": {"enable_thinking": False},
    }
    if tools:
        request_body["tools"] = tools
        request_body["tool_choice"] = tool_choice

    deadline = time.monotonic() + REQUEST_TIMEOUT_SECONDS
    completions_url = f"{config.NVIDIA_BASE_URL}/chat/completions"

    try:
        response = http_client.post(
            completions_url,
            json=request_body,
            timeout=REQUEST_TIMEOUT_SECONDS,
        )

        while response.status_code == 202:
            request_id = response.headers.get("NVCF-REQID")
            if not request_id:
                raise ModelServiceError(502, "The AI service did not return a request ID. Please try again.")
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise ModelServiceError(504, "The AI took too long to respond. Please try again.")

            time.sleep(min(POLL_INTERVAL_SECONDS, remaining))
            response = http_client.get(
                f"{config.NVIDIA_BASE_URL}/status/{request_id}",
                timeout=max(0.1, deadline - time.monotonic()),
            )

    except httpx.TimeoutException as error:
        raise ModelServiceError(504, "The AI took too long to respond. Please try again.") from error
    except httpx.RequestError as error:
        raise ModelServiceError(503, "The AI service could not be reached. Please try again shortly.") from error

    return _read_completion(response)
