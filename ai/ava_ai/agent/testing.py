"""Deterministic, scripted chat model for tests and offline evaluation replays.

NOT a model: it returns pre-written replies so the agent loop, tools and permissions can
be tested exactly. It is never selectable through configuration, and its provenance mode
is `demo` so it can never be mistaken for a live model.
"""

from __future__ import annotations

from collections.abc import Callable, Sequence
from dataclasses import dataclass, field

from ava_ai.agent.types import ChatMessage, ModelReply, ToolCall, ToolSchema
from ava_ai.contracts import ProviderRef, ProviderStatus

Step = ModelReply | Exception | Callable[[list[ChatMessage], list[ToolSchema]], ModelReply]


def call(name: str, call_id: str | None = None, **arguments: object) -> ToolCall:
    return ToolCall(id=call_id or f"c-{name}", name=name, arguments=dict(arguments))


def reply(content: str = "", *calls: ToolCall) -> ModelReply:
    return ModelReply(content=content, tool_calls=tuple(calls))


@dataclass
class ScriptedChatModel:
    steps: Sequence[Step]
    seen_messages: list[list[ChatMessage]] = field(default_factory=list)
    seen_tools: list[list[str]] = field(default_factory=list)
    _index: int = 0

    @property
    def ref(self) -> ProviderRef:
        return ProviderRef(provider="scripted", model="test-script", mode="demo")

    def status(self) -> ProviderStatus:
        return ProviderStatus(
            provider="scripted", model="test-script", mode="demo", languages=["ar", "en"]
        )

    async def chat(self, messages: list[ChatMessage], tools: list[ToolSchema]) -> ModelReply:
        self.seen_messages.append(list(messages))
        self.seen_tools.append([t.name for t in tools])
        if self._index >= len(self.steps):
            raise AssertionError("ScriptedChatModel ran out of scripted steps")
        step = self.steps[self._index]
        self._index += 1
        if isinstance(step, Exception):
            raise step
        if callable(step):
            return step(messages, tools)
        return step
