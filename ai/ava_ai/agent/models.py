"""Tool-calling chat models behind one protocol.

* `OllamaChatModel` — Ollama `/api/chat` with `tools` (local, free; default).
* `OpenAICompatibleChatModel` — `/v1/chat/completions` with `tools` (vLLM, LM Studio,
  llama.cpp server; a paid OpenAI-compatible API only if the founder configures one).

Errors map onto the engine's contract exceptions so the API can report them uniformly:
connection → ProviderUnavailable, timeout → ProviderTimeout, bad status/body → ProviderFailed.
"""

from __future__ import annotations

import json
import logging
import time
import uuid
from typing import Any, Protocol, runtime_checkable

import httpx
from pydantic import SecretStr

from ava_ai.agent.types import ChatMessage, ModelReply, ToolCall, ToolSchema
from ava_ai.contracts import (
    AIError,
    ProviderFailed,
    ProviderRef,
    ProviderStatus,
    ProviderTimeout,
    ProviderUnavailable,
)
from ava_ai.providers.health import ProviderHealth
from ava_ai.settings import DEFAULT_OLLAMA_NUM_CTX

logger = logging.getLogger(__name__)


@runtime_checkable
class ChatModel(Protocol):
    @property
    def ref(self) -> ProviderRef: ...

    def status(self) -> ProviderStatus: ...

    async def chat(self, messages: list[ChatMessage], tools: list[ToolSchema]) -> ModelReply: ...


class _HTTPChatModel:
    provider_name = "http"

    def __init__(
        self,
        *,
        base_url: str,
        model: str,
        timeout_s: float = 120.0,
        api_key: SecretStr | None = None,
        transport: httpx.AsyncBaseTransport | None = None,
        temperature: float = 0.1,
    ) -> None:
        self._base_url = base_url.rstrip("/")
        self._model = model
        self._timeout_s = timeout_s
        self._api_key = api_key
        self._transport = transport
        self._temperature = temperature
        self._client: httpx.AsyncClient | None = None
        self.health = ProviderHealth()

    def __repr__(self) -> str:  # never include the API key
        return f"{type(self).__name__}(base_url={self._base_url!r}, model={self._model!r})"

    @property
    def ref(self) -> ProviderRef:
        return ProviderRef(provider=self.provider_name, model=self._model, mode="live")

    def status(self) -> ProviderStatus:
        return ProviderStatus(
            provider=self.provider_name,
            model=self._model,
            mode="live",
            languages=["ar", "en"],
            note=self.health.note("Agent model configured; reachability is verified on first use."),
            verified=self.health.verified,
            checked_at=self.health.checked_at,
        )

    async def probe(self) -> None:
        """Cheap reachability check (no generation): lists the server's models."""
        url = (
            f"{self._base_url}/api/tags"
            if self.provider_name == "ollama"
            else f"{self._base_url}/models"
        )
        try:
            response = await self._http().get(url)
        except httpx.HTTPError:
            self.health.record_error("The agent model server could not be reached.")
            return
        if response.status_code >= 400:
            self.health.record_error(
                f"The agent model server returned HTTP {response.status_code}."
            )
        else:
            self.health.record_ok()

    def _http(self) -> httpx.AsyncClient:
        if self._client is None:
            headers = {}
            if self._api_key is not None:
                headers["Authorization"] = f"Bearer {self._api_key.get_secret_value()}"
            self._client = httpx.AsyncClient(
                timeout=httpx.Timeout(self._timeout_s, connect=10.0),
                transport=self._transport,
                headers=headers,
            )
        return self._client

    async def _post(self, url: str, payload: dict[str, Any]) -> Any:
        try:
            data = await self._post_raw(url, payload)
        except AIError as exc:
            if isinstance(exc, ProviderFailed):
                self.health.record_ok()  # reachable; the answer was bad
            else:
                self.health.record_error(exc.message)
            raise
        self.health.record_ok()
        return data

    async def _post_raw(self, url: str, payload: dict[str, Any]) -> Any:
        name = self.provider_name
        started = time.perf_counter()
        try:
            response = await self._http().post(url, json=payload)
        except (httpx.ConnectError, httpx.ConnectTimeout):
            raise ProviderUnavailable(
                "The agent model server could not be reached.", provider=name
            ) from None
        except httpx.TimeoutException:
            raise ProviderTimeout(
                "The agent model took too long to respond.", provider=name
            ) from None
        except httpx.HTTPError:
            raise ProviderFailed("The agent model request failed.", provider=name) from None
        logger.info(
            "agent_model_response",
            extra={
                "provider": name,
                "status_code": response.status_code,
                "duration_ms": int((time.perf_counter() - started) * 1000),
            },
        )
        if response.status_code in (401, 403):
            raise ProviderUnavailable(
                "The agent model server rejected the credentials.", provider=name
            )
        if response.status_code == 404:
            raise ProviderUnavailable(
                f"Model '{self._model}' is not available on the agent model server.", provider=name
            )
        if response.status_code >= 400:
            raise ProviderFailed(
                f"The agent model server returned HTTP {response.status_code}.", provider=name
            )
        try:
            return response.json()
        except ValueError:
            raise ProviderFailed("The agent model returned invalid JSON.", provider=name) from None

    async def aclose(self) -> None:
        if self._client is not None:
            await self._client.aclose()
            self._client = None


def _tool_defs(tools: list[ToolSchema]) -> list[dict[str, Any]]:
    return [
        {
            "type": "function",
            "function": {"name": t.name, "description": t.description, "parameters": t.parameters},
        }
        for t in tools
    ]


def _parse_arguments(raw: Any, provider: str) -> dict[str, Any]:
    if isinstance(raw, dict):
        return raw
    if isinstance(raw, str):
        try:
            value = json.loads(raw) if raw.strip() else {}
        except json.JSONDecodeError:
            raise ProviderFailed(
                "The model produced malformed tool arguments.", provider=provider
            ) from None
        if isinstance(value, dict):
            return value
    raise ProviderFailed("The model produced malformed tool arguments.", provider=provider)


class OllamaChatModel(_HTTPChatModel):
    provider_name = "ollama"

    def __init__(self, *, num_ctx: int = DEFAULT_OLLAMA_NUM_CTX, **kwargs: Any) -> None:
        super().__init__(**kwargs)
        self._num_ctx = num_ctx

    def _messages(self, messages: list[ChatMessage]) -> list[dict[str, Any]]:
        out: list[dict[str, Any]] = []
        for m in messages:
            item: dict[str, Any] = {"role": m.role, "content": m.content}
            if m.tool_calls:
                item["tool_calls"] = [
                    {"function": {"name": c.name, "arguments": c.arguments}} for c in m.tool_calls
                ]
            if m.role == "tool" and m.name:
                item["tool_name"] = m.name
            out.append(item)
        return out

    async def chat(self, messages: list[ChatMessage], tools: list[ToolSchema]) -> ModelReply:
        payload: dict[str, Any] = {
            "model": self._model,
            "messages": self._messages(messages),
            "stream": False,
            # Qwen3 "thinking" adds latency and tokens; the loop already reasons step-wise.
            "think": False,
            "options": {"temperature": self._temperature, "num_ctx": self._num_ctx},
        }
        if tools:
            payload["tools"] = _tool_defs(tools)
        data = await self._post(f"{self._base_url}/api/chat", payload)
        message = data.get("message") if isinstance(data, dict) else None
        if not isinstance(message, dict):
            raise ProviderFailed(
                "The agent model returned no message.", provider=self.provider_name
            )
        calls = []
        for raw in message.get("tool_calls") or []:
            fn = raw.get("function", {}) if isinstance(raw, dict) else {}
            if not isinstance(fn.get("name"), str):
                raise ProviderFailed(
                    "The model produced a malformed tool call.", provider=self.provider_name
                )
            calls.append(
                ToolCall(
                    id=str(raw.get("id") or uuid.uuid4().hex[:12]),
                    name=fn["name"],
                    arguments=_parse_arguments(fn.get("arguments", {}), self.provider_name),
                )
            )
        return ModelReply(content=str(message.get("content") or ""), tool_calls=tuple(calls))


class OpenAICompatibleChatModel(_HTTPChatModel):
    provider_name = "openai_compatible"

    def _messages(self, messages: list[ChatMessage]) -> list[dict[str, Any]]:
        out: list[dict[str, Any]] = []
        for m in messages:
            item: dict[str, Any] = {"role": m.role, "content": m.content}
            if m.tool_calls:
                item["tool_calls"] = [
                    {
                        "id": c.id,
                        "type": "function",
                        "function": {"name": c.name, "arguments": json.dumps(c.arguments)},
                    }
                    for c in m.tool_calls
                ]
            if m.role == "tool":
                item["tool_call_id"] = m.tool_call_id
            out.append(item)
        return out

    async def chat(self, messages: list[ChatMessage], tools: list[ToolSchema]) -> ModelReply:
        payload: dict[str, Any] = {
            "model": self._model,
            "messages": self._messages(messages),
            "temperature": self._temperature,
        }
        if tools:
            payload["tools"] = _tool_defs(tools)
        data = await self._post(f"{self._base_url}/chat/completions", payload)
        try:
            message = data["choices"][0]["message"]
        except (KeyError, IndexError, TypeError):
            raise ProviderFailed(
                "The agent model returned no message.", provider=self.provider_name
            ) from None
        calls = []
        for raw in message.get("tool_calls") or []:
            fn = raw.get("function", {})
            if not isinstance(fn.get("name"), str):
                raise ProviderFailed(
                    "The model produced a malformed tool call.", provider=self.provider_name
                )
            calls.append(
                ToolCall(
                    id=str(raw.get("id") or uuid.uuid4().hex[:12]),
                    name=fn["name"],
                    arguments=_parse_arguments(fn.get("arguments"), self.provider_name),
                )
            )
        return ModelReply(content=str(message.get("content") or ""), tool_calls=tuple(calls))
