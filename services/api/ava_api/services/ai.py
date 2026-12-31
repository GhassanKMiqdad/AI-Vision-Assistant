"""Analyses and conversation: call the engine, persist outcomes (including failures).

Error mapping decision (also in DATABASE_DESIGN.md §"Failed AI calls"):

* ``ProviderUnavailable`` during an **analysis** → nothing is stored and the request
  fails with **503 ``provider_unavailable``**: the capability is not configured /
  reachable, so there is no analysis to show and the UI should disable the feature
  (consistent with ``/capabilities`` reporting ``mode: "unavailable"``).
* Any other ``AIError`` (``ProviderFailed`` → ``provider_error``, ``ProviderTimeout`` →
  ``provider_timeout``, ``InvalidInput`` → ``invalid_image``), an API-side timeout, or an
  unexpected engine exception → the analysis **is stored** with ``status: "failed"``
  and an ``error`` body, and returned with **201** (v1 processing is synchronous and the
  returned status is final; the failure is part of the session's history).
* **Messages** never fail the request on AI errors (including ``ProviderUnavailable``):
  the user message is committed *before* the engine is called and a ``failed``
  assistant message carrying the error is stored and returned with 201, so the
  user's question is never lost.
"""

from __future__ import annotations

import asyncio
import logging
import time
from datetime import UTC, datetime, timedelta
from typing import Any

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from ava_ai.contracts import (
    AIError,
    AnalysisEngine,
    AnalysisKind,
    AnswerContext,
    ChatTurn,
    ImageMeasurements,
    ProviderRef,
    ProviderStatus,
    ProviderUnavailable,
)
from ava_api.context import request_id_var
from ava_api.db import models as m
from ava_api.errors import ErrorCode, ProviderUnavailableError, ValidationFailed
from ava_api.schemas.sessions import CreateAnalysisRequest, CreateMessageRequest
from ava_api.services.sessions import load_prepared_image, snippet_from
from ava_api.settings import Settings
from ava_api.storage import Storage

log = logging.getLogger("ava_api.ai")

HISTORY_TURNS = 12
_KNOWN_CODES: set[str] = {
    "provider_error",
    "provider_timeout",
    "provider_unavailable",
    "invalid_image",
}


def _error_body(code: str, message: str, details: dict[str, Any] | None = None) -> dict[str, Any]:
    safe_code: ErrorCode = code if code in _KNOWN_CODES else "provider_error"  # type: ignore[assignment]
    return {
        "code": safe_code,
        "message": message,
        "details": details,
        "request_id": request_id_var.get(),
    }


def _capability(engine: AnalysisEngine, kind: str) -> ProviderStatus | None:
    try:
        report = engine.capabilities()
    except Exception:
        return None
    return report.vision if kind in ("describe", "answer") else report.ocr


def _failed_provider(engine: AnalysisEngine, kind: str, provider: str | None) -> ProviderRef:
    status = _capability(engine, kind)
    mode = status.mode if status and status.mode != "unavailable" else "basic"
    return ProviderRef(
        provider=provider or (status.provider if status else "unknown"),
        model=status.model if status else None,
        mode=mode,  # type: ignore[arg-type]
    )


def _classify(exc: BaseException) -> tuple[str, str, str | None]:
    """(error code, user-safe message, provider) for a failed engine call."""
    if isinstance(exc, AIError):
        return exc.code, exc.message, exc.provider
    if isinstance(exc, TimeoutError):
        return "provider_timeout", "The AI provider did not respond in time", None
    return "provider_error", "The AI provider failed unexpectedly", None


def _elapsed_ms(started: float) -> int:
    return int((time.perf_counter() - started) * 1000)


async def run_analysis(
    db: AsyncSession,
    storage: Storage,
    engine: AnalysisEngine,
    settings: Settings,
    session: m.Session,
    body: CreateAnalysisRequest,
) -> m.Analysis:
    language = body.language or session.language
    image = await load_prepared_image(storage, session)
    created_at = datetime.now(UTC)
    started = time.perf_counter()
    try:
        async with asyncio.timeout(settings.engine_timeout_seconds):
            outcome = await engine.analyse(AnalysisKind(body.kind), image, language=language)  # type: ignore[arg-type]
    except ProviderUnavailable as exc:
        log.info("analysis_unavailable", extra={"session_id": str(session.id), "kind": body.kind})
        raise ProviderUnavailableError(exc.message, details={"provider": exc.provider}) from exc
    except Exception as exc:
        code, message, provider = _classify(exc)
        if not isinstance(exc, AIError | TimeoutError):
            log.exception("analysis_engine_crashed", extra={"session_id": str(session.id)})
        ref = _failed_provider(engine, body.kind, provider)
        now = datetime.now(UTC)
        row = m.Analysis(
            session_id=session.id,
            kind=body.kind,
            status="failed",
            language=language,
            provider=ref.provider,
            model=ref.model,
            mode=ref.mode,
            result=None,
            error=_error_body(code, message),
            duration_ms=_elapsed_ms(started),
            created_at=created_at,
            completed_at=now,
        )
        session.updated_at = now
        db.add(row)
        await db.commit()
        log.info(
            "analysis_failed",
            extra={"session_id": str(session.id), "kind": body.kind, "code": code},
        )
        return row

    now = datetime.now(UTC)
    result = outcome.result
    row = m.Analysis(
        session_id=session.id,
        kind=body.kind,
        status="completed",
        language=language,
        provider=outcome.provider.provider,
        model=outcome.provider.model,
        mode=outcome.provider.mode,
        result=result.model_dump(mode="json"),
        error=None,
        summary_text=result.summary,
        full_text=result.full_text,
        duration_ms=outcome.duration_ms,
        created_at=created_at,
        completed_at=now,
    )
    session.snippet = snippet_from(result.summary, result.full_text) or session.snippet
    session.updated_at = now
    db.add(row)
    await db.commit()
    log.info(
        "analysis_completed",
        extra={
            "session_id": str(session.id),
            "kind": body.kind,
            "provider": outcome.provider.provider,
            "mode": outcome.provider.mode,
            "duration_ms": outcome.duration_ms,
        },
    )
    return row


async def _answer_context(
    db: AsyncSession, session: m.Session, before: m.Message
) -> tuple[AnswerContext, m.Analysis | None]:
    latest = await db.scalar(
        select(m.Analysis)
        .where(m.Analysis.session_id == session.id, m.Analysis.status == "completed")
        .order_by(m.Analysis.created_at.desc(), m.Analysis.id.desc())
        .limit(1)
    )
    history_rows = list(
        await db.scalars(
            select(m.Message)
            .where(
                m.Message.session_id == session.id,
                m.Message.status == "completed",
                m.Message.id != before.id,
            )
            .order_by(m.Message.created_at.desc(), m.Message.id.desc())
            .limit(HISTORY_TURNS)
        )
    )
    history = tuple(
        ChatTurn(role=r.role, content=r.content)  # type: ignore[arg-type]
        for r in reversed(history_rows)
    )
    measurements = None
    if latest is not None and latest.result:
        raw = latest.result.get("measurements")
        if raw:
            measurements = ImageMeasurements.model_validate(raw)
    context = AnswerContext(
        summary=latest.summary_text if latest else None,
        full_text=latest.full_text if latest else None,
        measurements=measurements,
        history=history,
    )
    return context, latest


async def send_message(
    db: AsyncSession,
    storage: Storage,
    engine: AnalysisEngine,
    settings: Settings,
    session: m.Session,
    body: CreateMessageRequest,
) -> tuple[m.Message, m.Message]:
    if len(body.content) > settings.max_question_chars:
        raise ValidationFailed(
            details=[
                {
                    "loc": ["body", "content"],
                    "msg": f"String should have at most {settings.max_question_chars} characters",
                }
            ]
        )
    language = body.language or session.language
    asked_at = datetime.now(UTC)
    user_msg = m.Message(
        session_id=session.id,
        role="user",
        content=body.content,
        language=language,
        status="completed",
        created_at=asked_at,
    )
    session.updated_at = asked_at
    db.add(user_msg)
    await db.commit()  # the question is persisted before any model call

    context, grounding = await _answer_context(db, session, user_msg)
    image = await load_prepared_image(storage, session)
    started = time.perf_counter()
    try:
        async with asyncio.timeout(settings.engine_timeout_seconds):
            outcome = await engine.answer(
                image,
                question=body.content,
                context=context,
                language=language,  # type: ignore[arg-type]
            )
    except Exception as exc:
        code, message, provider = _classify(exc)
        if not isinstance(exc, AIError | TimeoutError):
            log.exception("answer_engine_crashed", extra={"session_id": str(session.id)})
        ref = (
            None
            if isinstance(exc, ProviderUnavailable)
            else _failed_provider(engine, "answer", provider)
        )
        assistant = m.Message(
            session_id=session.id,
            role="assistant",
            # The safe error text doubles as content so naive renderers show something true.
            content=message,
            language=language,
            provider=ref.provider if ref else None,
            model=ref.model if ref else None,
            mode=ref.mode if ref else None,
            status="failed",
            error=_error_body(code, message),
            duration_ms=_elapsed_ms(started),
            created_at=_after(asked_at),
        )
        log.info("answer_failed", extra={"session_id": str(session.id), "code": code})
    else:
        assistant = m.Message(
            session_id=session.id,
            role="assistant",
            content=outcome.content,
            language=language,
            provider=outcome.provider.provider,
            model=outcome.provider.model,
            mode=outcome.provider.mode,
            status="completed",
            error=None,
            duration_ms=outcome.duration_ms,
            grounding_analysis_id=grounding.id if grounding is not None else None,
            created_at=_after(asked_at),
        )
        log.info(
            "answer_completed",
            extra={
                "session_id": str(session.id),
                "provider": outcome.provider.provider,
                "mode": outcome.provider.mode,
                "duration_ms": outcome.duration_ms,
            },
        )
    session.updated_at = assistant.created_at
    db.add(assistant)
    await db.commit()
    return user_msg, assistant


def _after(previous: datetime) -> datetime:
    """A timestamp strictly after ``previous`` at the API's millisecond precision."""
    return max(datetime.now(UTC), previous + timedelta(milliseconds=1))
