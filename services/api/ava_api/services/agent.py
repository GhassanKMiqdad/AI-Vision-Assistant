"""Agent runs: persistence, execution log and the Server-Sent Events stream.

A run is executed by a producer task that owns its own DB session (the request-scoped
session cannot outlive a streaming response). The producer persists every event as an
`AgentStep` *before* publishing it, so the execution log is complete even if the client
disconnects. The consumer turns events into SSE frames and sends keep-alive comments while
a slow local model is thinking.

SSE events (`event:` name → `data:` JSON):
  run_started  {run, user_message}
  model_reply  {step, tool_calls, content}
  tool_call    {step, id, name, arguments}
  tool_result  {step, id, name, preview, duration_ms, duplicate}
  tool_error   {step, id, name, code, message, duration_ms}
  final        {run, assistant_message}
  error        {run, assistant_message, code, message}
"""

from __future__ import annotations

import asyncio
import json
import logging
import time
import uuid
from collections.abc import AsyncIterator
from datetime import UTC, datetime
from typing import Any, get_args

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from ava_ai.agent import DEFAULT_PERMISSIONS, AgentEvent, AgentRunner, Permission
from ava_ai.contracts import AnalysisEngine, ChatTurn
from ava_api.db import models as m
from ava_api.engine import AgentRuntime
from ava_api.errors import ErrorCode
from ava_api.schemas import agent as s
from ava_api.schemas.agent import CreateAgentRunRequest
from ava_api.services.agent_tools import ToolContext, build_registry, session_facts
from ava_api.services.serializers import message_out
from ava_api.settings import Settings
from ava_api.storage.base import Storage

log = logging.getLogger("ava_api.agent")

KEEPALIVE_SECONDS = 15.0
_MESSAGE_ERROR_CODES = frozenset(get_args(ErrorCode))
HISTORY_TURNS = 12

_FAILED_TEXT = {
    "en": "The agent could not finish this request.",
    "ar": "تعذّر على الوكيل إكمال هذا الطلب.",
}


def run_out(row: m.AgentRun) -> s.AgentRun:
    return s.AgentRun.model_validate(row, from_attributes=True)


def run_detail_out(row: m.AgentRun, steps: list[m.AgentStep]) -> s.AgentRunDetail:
    return s.AgentRunDetail(
        **run_out(row).model_dump(),
        steps=[s.AgentStep.model_validate(st, from_attributes=True) for st in steps],
    )


def _sse(event: str, data: dict[str, Any]) -> bytes:
    return f"event: {event}\ndata: {json.dumps(data, ensure_ascii=False, default=str)}\n\n".encode()


def _log_data(event: AgentEvent) -> dict[str, Any]:
    """What is stored in the execution log (bounded: observations are already clipped)."""
    d = dict(event.data)
    d.pop("result", None)  # raw tool payload; the clipped `observation` is kept instead
    return d


def _client_data(event: AgentEvent) -> dict[str, Any]:
    d = event.data
    base: dict[str, Any] = {"step": event.step}
    if event.type == "model_reply":
        return {**base, "tool_calls": d.get("tool_calls", []), "content": d.get("content", "")}
    if event.type == "tool_call":
        return {**base, "id": d["id"], "name": d["name"], "arguments": d["arguments"]}
    if event.type == "tool_result":
        return {
            **base,
            "id": d["id"],
            "name": d["name"],
            "preview": str(d.get("observation", ""))[:400],
            "duplicate": bool(d.get("duplicate")),
            "duration_ms": event.duration_ms,
        }
    if event.type == "tool_error":
        return {
            **base,
            "id": d["id"],
            "name": d["name"],
            "code": d["code"],
            "message": d["message"],
            "duration_ms": event.duration_ms,
        }
    return {**base, **d}


async def list_runs(db: AsyncSession, session: m.Session, limit: int = 20) -> list[m.AgentRun]:
    rows = await db.execute(
        select(m.AgentRun)
        .where(m.AgentRun.session_id == session.id)
        .order_by(m.AgentRun.created_at.desc())
        .limit(limit)
    )
    return list(rows.scalars())


async def get_run(
    db: AsyncSession, session: m.Session, run_id: uuid.UUID
) -> tuple[m.AgentRun, list[m.AgentStep]] | None:
    run = await db.get(m.AgentRun, run_id)
    if run is None or run.session_id != session.id:
        return None
    steps = await db.execute(
        select(m.AgentStep).where(m.AgentStep.run_id == run.id).order_by(m.AgentStep.seq)
    )
    return run, list(steps.scalars())


async def stream_run(
    *,
    sessionmaker: async_sessionmaker[AsyncSession],
    user_id: uuid.UUID,
    session_id: uuid.UUID,
    body: CreateAgentRunRequest,
    runtime: AgentRuntime,
    engine: AnalysisEngine,
    storage: Storage,
    settings: Settings,
) -> AsyncIterator[bytes]:
    queue: asyncio.Queue[bytes | None] = asyncio.Queue()
    producer = asyncio.create_task(
        _produce(queue, sessionmaker, user_id, session_id, body, runtime, engine, storage, settings)
    )
    try:
        while True:
            try:
                frame = await asyncio.wait_for(queue.get(), timeout=KEEPALIVE_SECONDS)
            except TimeoutError:
                yield b": keep-alive\n\n"
                continue
            if frame is None:
                break
            yield frame
    finally:
        if not producer.done():
            producer.cancel()  # client went away: the producer records the cancellation
        await asyncio.gather(producer, return_exceptions=True)


async def _produce(
    queue: asyncio.Queue[bytes | None],
    sessionmaker: async_sessionmaker[AsyncSession],
    user_id: uuid.UUID,
    session_id: uuid.UUID,
    body: CreateAgentRunRequest,
    runtime: AgentRuntime,
    engine: AnalysisEngine,
    storage: Storage,
    settings: Settings,
) -> None:
    started = time.perf_counter()
    async with sessionmaker() as db:
        user = await db.get(m.User, user_id)
        session = await db.get(m.Session, session_id)
        assert user is not None and session is not None  # checked by the route
        language = body.language or session.language
        granted: frozenset[Permission] = (
            DEFAULT_PERMISSIONS | {"write"} if body.allow_write else DEFAULT_PERMISSIONS
        )
        history_rows = (
            await db.execute(
                select(m.Message)
                .where(m.Message.session_id == session.id, m.Message.status == "completed")
                .order_by(m.Message.created_at.desc())
                .limit(HISTORY_TURNS)
            )
        ).scalars()
        history = [ChatTurn(r.role, r.content) for r in reversed(list(history_rows))]  # type: ignore[arg-type]

        now = datetime.now(UTC)
        ref = runtime.model.ref
        user_msg = m.Message(
            session_id=session.id,
            role="user",
            content=body.task,
            language=language,
            status="completed",
            created_at=now,
        )
        db.add(user_msg)
        await db.flush()
        run = m.AgentRun(
            session_id=session.id,
            task=body.task,
            language=language,
            status="running",
            provider=ref.provider,
            model=ref.model,
            mode=ref.mode,
            permissions=sorted(granted),
            step_count=0,
            tool_call_count=0,
            user_message_id=user_msg.id,
            created_at=now,
        )
        db.add(run)
        session.updated_at = now
        await db.commit()
        await queue.put(
            _sse(
                "run_started",
                {
                    "run": run_out(run).model_dump(mode="json"),
                    "user_message": message_out(user_msg).model_dump(mode="json"),
                },
            )
        )

        ctx = ToolContext(db, storage, engine, settings, user, session, language)  # type: ignore[arg-type]
        runner = AgentRunner(runtime.model, build_registry(ctx), runtime.limits)
        seq = 0
        try:
            facts = await session_facts(ctx)
            async for event in runner.run(
                body.task,
                language=language,
                history=history,
                facts=facts,
                granted=granted,  # type: ignore[arg-type]
            ):
                if event.type == "run_started":
                    continue
                seq += 1
                db.add(
                    m.AgentStep(
                        run_id=run.id,
                        seq=seq,
                        step=event.step,
                        type=event.type,
                        tool=event.data.get("name") if event.type.startswith("tool") else None,
                        data=_log_data(event),
                        duration_ms=event.duration_ms,
                    )
                )
                run.step_count = max(run.step_count, event.step)
                if event.type == "tool_call":
                    run.tool_call_count += 1
                if event.type in ("final", "error"):
                    await _finish(db, run, session, event, language, started)
                    await queue.put(_terminal_frame(run, event))
                    return
                await db.commit()
                await queue.put(_sse(event.type, _client_data(event)))
            # The runner always ends with final/error; reaching here is a bug.
            raise RuntimeError("agent loop ended without a terminal event")
        except asyncio.CancelledError:
            await asyncio.shield(_cancelled(sessionmaker, run.id, started))
            raise
        except Exception:
            log.exception("agent_run_crashed", extra={"run_id": str(run.id)})
            await db.rollback()
            event = AgentEvent(
                "error",
                seq,
                {"code": "internal_error", "message": "The agent failed unexpectedly."},
            )
            await _finish(db, run, session, event, language, started)
            await queue.put(_terminal_frame(run, event))
        finally:
            await queue.put(None)


async def _finish(
    db: AsyncSession,
    run: m.AgentRun,
    session: m.Session,
    event: AgentEvent,
    language: str,
    started: float,
) -> None:
    now = datetime.now(UTC)
    elapsed = int((time.perf_counter() - started) * 1000)
    if event.type == "final":
        content, status, error = event.data["answer"], "completed", None
        run.status = event.data.get("status", "completed")
        run.answer = content
    else:
        content = _FAILED_TEXT.get(language, _FAILED_TEXT["en"])
        code = str(event.data.get("code") or "internal_error")
        message = str(event.data.get("message") or "The agent failed.")
        run.status, run.error = "failed", {"code": code, "message": message}
        # Session messages use the public ErrorCode set; agent-specific codes (e.g.
        # empty_answer) stay in the run record and in details.
        status = "failed"
        if code in _MESSAGE_ERROR_CODES:
            error = {"code": code, "message": message}
        else:
            error = {"code": "provider_error", "message": message, "details": {"agent_code": code}}
    msg = m.Message(
        session_id=run.session_id,
        role="assistant",
        content=content,
        language=language,
        provider="agent",
        model=run.model,
        mode=run.mode,
        status=status,
        error=error,
        duration_ms=elapsed,
        created_at=now,
    )
    db.add(msg)
    await db.flush()
    run.assistant_message_id = msg.id
    run.completed_at = now
    run.duration_ms = elapsed
    session.updated_at = now
    await db.commit()
    run._assistant_msg = msg  # type: ignore[attr-defined]
    log.info(
        "agent_run_finished",
        extra={
            "run_id": str(run.id),
            "status": run.status,
            "steps": run.step_count,
            "tool_calls": run.tool_call_count,
            "duration_ms": elapsed,
        },
    )


def _terminal_frame(run: m.AgentRun, event: AgentEvent) -> bytes:
    msg = getattr(run, "_assistant_msg", None)
    data: dict[str, Any] = {
        "run": run_out(run).model_dump(mode="json"),
        "assistant_message": message_out(msg).model_dump(mode="json") if msg else None,
    }
    if event.type == "error":
        data |= {"code": event.data.get("code"), "message": event.data.get("message")}
    return _sse(event.type, data)


async def _cancelled(
    sessionmaker: async_sessionmaker[AsyncSession], run_id: uuid.UUID, started: float
) -> None:
    async with sessionmaker() as db:
        run = await db.get(m.AgentRun, run_id)
        if run is not None and run.status == "running":
            run.status = "failed"
            run.error = {"code": "cancelled", "message": "The client disconnected."}
            run.completed_at = datetime.now(UTC)
            run.duration_ms = int((time.perf_counter() - started) * 1000)
            await db.commit()
