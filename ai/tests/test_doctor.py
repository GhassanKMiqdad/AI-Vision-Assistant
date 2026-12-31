"""`python -m ava_ai.doctor` server checks against a mocked Ollama."""

from __future__ import annotations

import httpx

from ava_ai.doctor import check_server
from ava_ai.settings import AISettings


def _ollama(models: list[str]) -> httpx.MockTransport:
    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.path == "/api/version":
            return httpx.Response(200, json={"version": "0.12.0"})
        if request.url.path == "/api/tags":
            return httpx.Response(200, json={"models": [{"name": m} for m in models]})
        return httpx.Response(404)

    return httpx.MockTransport(handler)


def test_pulled_model_passes() -> None:
    checks = check_server(AISettings(agent_provider="ollama"), _ollama(["qwen3:8b"]))
    assert [c.ok for c in checks] == [True, True]


def test_missing_model_gives_pull_command() -> None:
    checks = check_server(AISettings(agent_provider="ollama"), _ollama(["llama3:8b"]))
    assert checks[1].ok is False and "ollama pull qwen3:8b" in checks[1].detail


def test_unreachable_server_gives_start_hint() -> None:
    def down(request: httpx.Request) -> httpx.Response:
        raise httpx.ConnectError("refused", request=request)

    checks = check_server(AISettings(agent_provider="ollama"), httpx.MockTransport(down))
    assert checks[0].ok is False and "ollama serve" in checks[0].detail
