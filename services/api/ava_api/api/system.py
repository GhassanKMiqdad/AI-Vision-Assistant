"""/health and /capabilities (no auth)."""

from __future__ import annotations

import logging
from typing import Annotated

from fastapi import APIRouter, Depends, Request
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
from ava_api.schemas.system import Capabilities, Health, Limits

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
    "/capabilities",
    response_model=Capabilities,
    summary="What the configured AI stack can actually do, plus upload limits",
)
async def capabilities(
    settings: SettingsDep,
    engine: Annotated[AnalysisEngine, Depends(get_engine)],
    runtime: Annotated[AgentRuntime | None, Depends(get_agent_runtime)],
) -> Capabilities:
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
        limits=Limits(
            max_upload_bytes=settings.max_upload_bytes,
            accepted_mime_types=settings.accepted_mime_types,
            max_pdf_pages=settings.max_pdf_pages,
            max_question_chars=settings.max_question_chars,
        ),
    )
