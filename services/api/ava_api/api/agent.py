"""Agent runs on a session: start (SSE stream) and read execution logs."""

from __future__ import annotations

import uuid
from typing import Annotated

from fastapi import APIRouter, Depends, Request
from fastapi.responses import StreamingResponse

from ava_ai.contracts import AnalysisEngine
from ava_api.deps import DB, CurrentUser, SettingsDep, StorageDep, limit_ai
from ava_api.engine import AgentRuntime, get_agent_runtime, get_engine
from ava_api.errors import NotFound, ProviderUnavailableError, responses
from ava_api.schemas.agent import AgentRun, AgentRunDetail, CreateAgentRunRequest
from ava_api.services import agent as svc_agent
from ava_api.services import sessions as svc

router = APIRouter(prefix="/sessions", tags=["agent"], responses=responses(401, 403))

Engine = Annotated[AnalysisEngine, Depends(get_engine)]
Runtime = Annotated[AgentRuntime | None, Depends(get_agent_runtime)]


@router.post(
    "/{session_id}/agent/runs",
    summary="Run the tool-using agent on this session (Server-Sent Events)",
    description=(
        "Streams `text/event-stream` events: `run_started`, `model_reply`, `tool_call`, "
        "`tool_result`, `tool_error`, then exactly one of `final` or `error`. Keep-alive "
        "comments are sent while the model is working. Every event is stored in the run's "
        "execution log before it is sent. Tools run with the `read` and `analyze` "
        "permissions; `write` (set tags, rename) only when `allow_write` is true. "
        "503 `provider_unavailable` when no agent model is configured."
    ),
    response_class=StreamingResponse,
    responses={
        200: {"content": {"text/event-stream": {}}, "description": "Event stream"},
        **responses(404, 422, 429, 503),
    },
    dependencies=[Depends(limit_ai)],
)
async def start_run(
    session_id: uuid.UUID,
    body: CreateAgentRunRequest,
    request: Request,
    user: CurrentUser,
    db: DB,
    storage: StorageDep,
    settings: SettingsDep,
    engine: Engine,
    runtime: Runtime,
) -> StreamingResponse:
    row = await svc.get_owned(db, user, session_id)
    if runtime is None:
        raise ProviderUnavailableError(
            "No agent model is configured. Start a local model (Ollama) and set "
            "AVA_AGENT_PROVIDER=ollama.",
            details={"provider": "none"},
        )
    stream = svc_agent.stream_run(
        sessionmaker=request.app.state.sessionmaker,
        user_id=user.id,
        session_id=row.id,
        body=body,
        runtime=runtime,
        engine=engine,
        storage=storage,
        settings=settings,
    )
    return StreamingResponse(
        stream,
        media_type="text/event-stream",
        headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no"},
    )


@router.get(
    "/{session_id}/agent/runs",
    response_model=list[AgentRun],
    summary="Recent agent runs on this session (newest first)",
    responses=responses(404),
)
async def list_runs(session_id: uuid.UUID, user: CurrentUser, db: DB) -> list[AgentRun]:
    row = await svc.get_owned(db, user, session_id)
    return [svc_agent.run_out(r) for r in await svc_agent.list_runs(db, row)]


@router.get(
    "/{session_id}/agent/runs/{run_id}",
    response_model=AgentRunDetail,
    summary="One agent run with its full tool execution log",
    responses=responses(404),
)
async def get_run(
    session_id: uuid.UUID, run_id: uuid.UUID, user: CurrentUser, db: DB
) -> AgentRunDetail:
    row = await svc.get_owned(db, user, session_id)
    found = await svc_agent.get_run(db, row, run_id)
    if found is None:
        raise NotFound("Agent run not found")
    return svc_agent.run_detail_out(*found)
