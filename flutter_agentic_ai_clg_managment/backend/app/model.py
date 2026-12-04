"""Talking to Nemotron.

NVIDIA's API is "OpenAI-compatible", so we use the normal `openai` Python
library and just point it at NVIDIA (same as the example on build.nvidia.com).
"""

from openai import OpenAI

from . import config

client = OpenAI(
    base_url=config.NVIDIA_BASE_URL,
    api_key=config.NVIDIA_API_KEY,
    timeout=45,       # seconds
    max_retries=1,    # one retry on rate limit / server error
)


def call_model(messages: list[dict], tools: list[dict], tool_choice: str = "auto"):
    """Sends the conversation to Nemotron and returns its reply message.

    tool_choice="required" forces the model to call some tool (we use it on the
    first step, so it can't answer data questions from memory); "auto" lets it choose.
    """
    extra = {"tools": tools, "tool_choice": tool_choice} if tools else {}
    response = client.chat.completions.create(
        model=config.MODEL,
        messages=messages,
        **extra,
        temperature=0.2,
        max_tokens=1024,
        extra_body={"chat_template_kwargs": {"enable_thinking": False}},  # faster replies for chat
    )
    return response.choices[0].message
