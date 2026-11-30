"""Agent data types: chat messages, tool calls, events and results.

The agent is a loop (see `runner.py`): the model either requests tool calls or gives a
final answer; tools run in Python with permission checks; every step is an `AgentEvent`
that the API persists (tool execution log) and streams to clients.
"""

from __future__ import annotations

import time
from dataclasses import dataclass, field
from typing import Any, Literal

Permission = Literal["read", "analyze", "write"]
"""read: read the user's data · analyze: run engines (may store derived analyses) ·
write: change user content (tags, title). `write` is never granted by default."""

DEFAULT_PERMISSIONS: frozenset[Permission] = frozenset({"read", "analyze"})

Role = Literal["system", "user", "assistant", "tool"]


@dataclass(frozen=True, slots=True)
class ToolCall:
    id: str
    name: str
    arguments: dict[str, Any]


@dataclass(frozen=True, slots=True)
class ChatMessage:
    role: Role
    content: str = ""
    tool_calls: tuple[ToolCall, ...] = ()
    # role == "tool" only:
    tool_call_id: str | None = None
    name: str | None = None


@dataclass(frozen=True, slots=True)
class ModelReply:
    content: str
    tool_calls: tuple[ToolCall, ...] = ()


@dataclass(frozen=True, slots=True)
class ToolSchema:
    """Model-facing description of a tool (JSON Schema parameters)."""

    name: str
    description: str
    parameters: dict[str, Any]


EventType = Literal[
    "run_started",
    "model_reply",
    "tool_call",
    "tool_result",
    "tool_error",
    "final",
    "error",
]


@dataclass(frozen=True, slots=True)
class AgentEvent:
    type: EventType
    step: int
    data: dict[str, Any] = field(default_factory=dict)
    duration_ms: int | None = None
    at: float = field(default_factory=time.time)


RunStatus = Literal["completed", "step_limit", "failed"]


@dataclass(slots=True)
class AgentResult:
    status: RunStatus
    answer: str
    steps: int
    tool_calls: int
    events: list[AgentEvent] = field(default_factory=list)
    error: dict[str, Any] | None = None
