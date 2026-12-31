"""/health and /capabilities (no auth)."""

from __future__ import annotations

import logging
from typing import Annotated

from fastapi import APIRouter, Depends, Request
from fastapi.responses import JSONResponse
from sqlalchemy import text

from ava_ai.contracts import AnalysisEngine
from ava_api import __version__
from ava_api.deps import SettingsDep
from ava_api.engine import (
    AgentRuntime,
    UnavailableEngine,
    agent_capability,
    get_agent_runtime,
    get_engine,
)
from ava_api.schemas.system import (
    AccountCapabilities,
    Capabilities,
    Health,
    Limits,
    Readiness,
)

router = APIRouter(tags=["system"])
log = logging.getLogger("ava_api.system")


@router.get("/health", response_model=Health, summary="Liveness + database check")
async def health(request: Request) -> Health:
    database = "ok"
    try:
        async with request.app.state.sessionmaker() as db:
            await db.execute(text("SELECT 1"))
    except Exception:
        log.warning("health_db_unavailable", exc_info=True)
        database = "unavailable"
    return Health(version=__version__, database=database)  # type: ignore[arg-type]


@router.get(
    "/ready",
    response_model=Readiness,
    summary="Readiness: database and storage must work (503 when not ready)",
    description=(
        "Unlike `/health` (liveness: the process answers), this fails with **503** when a "
        "critical dependency is down. Use it for load balancers and container health checks."
    ),
    responses={503: {"model": Readiness, "description": "A critical dependency failed"}},
)
async def ready(request: Request) -> JSONResponse:
    checks: dict[str, str] = {"database": "ok", "storage": "ok"}
    try:
        async with request.app.state.sessionmaker() as db:
            await db.execute(text("SELECT 1"))
    except Exception:
        log.warning("ready_db_unavailable", exc_info=True)
        checks["database"] = "unavailable"
    storage = request.app.state.storage
    try:
        ok = await storage.check() if hasattr(storage, "check") else True
    except Exception:
        ok = False
    if not ok:
        checks["storage"] = "unavailable"
    is_ready = all(v == "ok" for v in checks.values())
    body = Readiness(status="ready" if is_ready else "not_ready", checks=checks)  # type: ignore[arg-type]
    return JSONResponse(body.model_dump(), status_code=200 if is_ready else 503)


@router.get(
    "/capabilities",
    response_model=Capabilities,
    summary="What the configured AI stack can actually do, plus upload limits",
)
async def capabilities(
    settings: SettingsDep,
    engine: Annotated[AnalysisEngine, Depends(get_engine)],
    runtime: Annotated[AgentRuntime | None, Depends(get_agent_runtime)],
) -> Capabilities:
    # Bounded, cached reachability probes (≤3 s, ≤1 per 60 s per provider): configured
    # remote models report `verified` instead of being presumed to work.
    refresh = getattr(engine, "refresh_health", None)
    if refresh is not None:
        try:
            await refresh()
        except Exception:
            log.warning("capabilities_probe_failed", exc_info=True)
    if runtime is not None and hasattr(runtime.model, "health") and hasattr(runtime.model, "probe"):
        await runtime.model.health.refresh(runtime.model.probe)
    try:
        report = engine.capabilities()
    except Exception:
        log.exception("capabilities_failed")
        report = UnavailableEngine("AI engine error; see server logs").capabilities()
    return Capabilities(
        vision=report.vision,
        ocr=report.ocr,
        detection=report.detection,
        agent=agent_capability(runtime),
        account=AccountCapabilities(email_delivery=settings.resolved_mail_delivery),
        limits=Limits(
            max_upload_bytes=settings.max_upload_bytes,
            accepted_mime_types=settings.accepted_mime_types,
            max_pdf_pages=settings.max_pdf_pages,
            max_question_chars=settings.max_question_chars,
        ),
    )
