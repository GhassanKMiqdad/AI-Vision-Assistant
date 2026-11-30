"""The agent loop.

    task ─► model ─┬─► tool calls ─► permission check ─► validate args ─► run (timeout)
                   │        ▲                                              │
                   │        └──────────── observations (truncated) ◄───────┘
                   └─► final answer   (or step limit ─► finalisation call without tools)

Guarantees (all tested in ai/tests/test_agent_runner.py):
* Tools outside the granted permissions are neither offered nor executed.
* Tool failures, invalid arguments and unknown tools become observations the model can
  react to; they never crash the run.
* Transient model failures (timeout, bad response) are retried once; an unreachable model
  ends the run with a structured error.
* Identical repeated tool calls are answered from the first result instead of re-running.
* Every step is emitted as an `AgentEvent` (persisted by the API as the execution log).
"""

from __future__ import annotations

import asyncio
import json
import logging
import time
from collections.abc import AsyncIterator, Sequence
from dataclasses import dataclass
from typing import Any

from ava_ai.agent.models import ChatModel
from ava_ai.agent.prompts import finalize_prompt, system_prompt
from ava_ai.agent.tools import ToolFailure, ToolRegistry
from ava_ai.agent.types import (
    DEFAULT_PERMISSIONS,
    AgentEvent,
    AgentResult,
    ChatMessage,
    ModelReply,
    Permission,
    ToolCall,
)
from ava_ai.contracts import (
    AIError,
    ChatTurn,
    Language,
    ProviderFailed,
    ProviderTimeout,
)

logger = logging.getLogger(__name__)


@dataclass(frozen=True, slots=True)
class AgentLimits:
    max_steps: int = 6  # model turns that may request tools
    max_calls_per_step: int = 4
    tool_timeout_s: float = 90.0
    max_tool_output_chars: int = 4000
    history_budget_chars: int = 6000
    context_budget_chars: int = 24000
    model_retries: int = 1


def _ms(started: float) -> int:
    return int((time.perf_counter() - started) * 1000)


def _clip(text: str, limit: int) -> str:
    return text if len(text) <= limit else text[: limit - 20] + " …[truncated]"


def _observation(payload: dict[str, Any], limit: int) -> str:
    return _clip(json.dumps(payload, ensure_ascii=False, default=str), limit)


def _history_messages(history: Sequence[ChatTurn], budget: int) -> list[ChatMessage]:
    """Most recent turns that fit the character budget, oldest first."""
    kept: list[ChatMessage] = []
    used = 0
    for turn in reversed(history):
        text = turn.content.strip()
        if not text:
            continue
        if used + len(text) > budget:
            break
        kept.append(ChatMessage(role=turn.role, content=text))
        used += len(text)
    return list(reversed(kept))


def _compact(messages: list[ChatMessage], budget: int) -> list[ChatMessage]:
    """Shrink old tool observations (oldest first) until the context fits the budget."""
    total = sum(len(m.content) for m in messages)
    if total <= budget:
        return messages
    out = list(messages)
    for i, m in enumerate(out):
        if total <= budget:
            break
        if m.role == "tool" and len(m.content) > 200:
            total -= len(m.content) - 120
            out[i] = ChatMessage(
                role="tool",
                content=m.content[:100] + " …[compacted]",
                tool_call_id=m.tool_call_id,
                name=m.name,
            )
    return out


class AgentRunner:
    def __init__(
        self, model: ChatModel, registry: ToolRegistry, limits: AgentLimits | None = None
    ) -> None:
        self.model = model
        self.registry = registry
        self.limits = limits or AgentLimits()

    async def _chat(self, messages: list[ChatMessage], tools: list[Any]) -> ModelReply:
        attempt = 0
        while True:
            try:
                return await self.model.chat(
                    _compact(messages, self.limits.context_budget_chars), tools
                )
            except (ProviderTimeout, ProviderFailed):
                if attempt >= self.limits.model_retries:
                    raise
                attempt += 1
                logger.warning("agent_model_retry", extra={"attempt": attempt})
                await asyncio.sleep(0.2 * attempt)

    async def run(
        self,
        task: str,
        *,
        language: Language,
        history: Sequence[ChatTurn] = (),
        facts: str | None = None,
        granted: frozenset[Permission] = DEFAULT_PERMISSIONS,
    ) -> AsyncIterator[AgentEvent]:
        lim = self.limits
        tools = self.registry.schemas(granted)
        messages: list[ChatMessage] = [
            ChatMessage(role="system", content=system_prompt(language, facts)),
            *_history_messages(history, lim.history_budget_chars),
            ChatMessage(role="user", content=task),
        ]
        seen: dict[str, str] = {}  # call signature -> observation (duplicate guard)
        yield AgentEvent(
            "run_started",
            0,
            {
                "tools": [t.name for t in tools],
                "granted": sorted(granted),
                "model": self.model.ref.model,
            },
        )
        step = 0
        while True:
            step += 1
            final_turn = step > lim.max_steps
            started = time.perf_counter()
            try:
                if final_turn:
                    messages.append(ChatMessage(role="user", content=finalize_prompt(language)))
                    reply = await self._chat(messages, [])
                else:
                    reply = await self._chat(messages, tools)
            except AIError as exc:
                yield AgentEvent(
                    "error", step, {"code": exc.code, "message": exc.message}, _ms(started)
                )
                return
            calls = () if final_turn else reply.tool_calls[: lim.max_calls_per_step]
            yield AgentEvent(
                "model_reply",
                step,
                {"content": _clip(reply.content, 500), "tool_calls": [c.name for c in calls]},
                _ms(started),
            )
            if not calls:
                answer = reply.content.strip()
                if not answer:
                    yield AgentEvent(
                        "error",
                        step,
                        {"code": "empty_answer", "message": "The model returned an empty answer."},
                    )
                    return
                yield AgentEvent(
                    "final",
                    step,
                    {"answer": answer, "status": "step_limit" if final_turn else "completed"},
                )
                return
            messages.append(ChatMessage(role="assistant", content=reply.content, tool_calls=calls))
            for call in calls:
                async for event in self._execute(call, step, granted, seen):
                    if event.type in ("tool_result", "tool_error"):
                        messages.append(
                            ChatMessage(
                                role="tool",
                                content=event.data["observation"],
                                tool_call_id=call.id,
                                name=call.name,
                            )
                        )
                    yield event

    async def _execute(
        self,
        call: ToolCall,
        step: int,
        granted: frozenset[Permission],
        seen: dict[str, str],
    ) -> AsyncIterator[AgentEvent]:
        lim = self.limits
        yield AgentEvent(
            "tool_call", step, {"id": call.id, "name": call.name, "arguments": call.arguments}
        )
        started = time.perf_counter()
        signature = f"{call.name}:{json.dumps(call.arguments, sort_keys=True, ensure_ascii=False)}"
        if signature in seen:
            obs = _clip(
                json.dumps({"note": "duplicate call; same result as before"})
                + " "
                + seen[signature],
                lim.max_tool_output_chars,
            )
            yield AgentEvent(
                "tool_result",
                step,
                {"id": call.id, "name": call.name, "duplicate": True, "observation": obs},
                _ms(started),
            )
            return
        tool = self.registry.get(call.name)
        try:
            if tool is None:
                raise ToolFailure("unknown_tool", f"There is no tool named '{call.name}'.")
            if tool.permission not in granted:
                raise ToolFailure(
                    "permission_denied",
                    f"'{call.name}' needs the '{tool.permission}' permission, which the user "
                    "has not granted for this request.",
                )
            args = ToolRegistry.parse_args(tool, call.arguments)
            try:
                result = await asyncio.wait_for(tool.handler(args), timeout=lim.tool_timeout_s)
            except TimeoutError:
                raise ToolFailure("tool_timeout", f"'{call.name}' took too long.") from None
            except ToolFailure:
                raise
            except AIError as exc:
                raise ToolFailure(exc.code, exc.message) from None
        except ToolFailure as fail:
            obs = _observation(
                {"error": fail.code, "message": fail.message}, lim.max_tool_output_chars
            )
            yield AgentEvent(
                "tool_error",
                step,
                {
                    "id": call.id,
                    "name": call.name,
                    "code": fail.code,
                    "message": fail.message,
                    "observation": obs,
                },
                _ms(started),
            )
            return
        except Exception:  # a bug in a tool must not crash the run or leak internals
            logger.exception("agent_tool_crashed", extra={"tool": call.name})
            obs = _observation(
                {"error": "tool_failed", "message": "The tool failed unexpectedly."},
                lim.max_tool_output_chars,
            )
            yield AgentEvent(
                "tool_error",
                step,
                {
                    "id": call.id,
                    "name": call.name,
                    "code": "tool_failed",
                    "message": "The tool failed unexpectedly.",
                    "observation": obs,
                },
                _ms(started),
            )
            return
        obs = _observation(result, lim.max_tool_output_chars)
        seen[signature] = obs
        yield AgentEvent(
            "tool_result",
            step,
            {"id": call.id, "name": call.name, "result": result, "observation": obs},
            _ms(started),
        )


async def run_to_completion(
    runner: AgentRunner,
    task: str,
    *,
    language: Language,
    history: Sequence[ChatTurn] = (),
    facts: str | None = None,
    granted: frozenset[Permission] = DEFAULT_PERMISSIONS,
) -> AgentResult:
    """Convenience for tests and evaluation: collect events into an `AgentResult`."""
    events: list[AgentEvent] = []
    async for event in runner.run(
        task, language=language, history=history, facts=facts, granted=granted
    ):
        events.append(event)
    last = events[-1]
    steps = max(e.step for e in events)
    calls = sum(1 for e in events if e.type == "tool_call")
    if last.type == "final":
        return AgentResult(last.data["status"], last.data["answer"], steps, calls, events)
    return AgentResult("failed", "", steps, calls, events, error=dict(last.data))
