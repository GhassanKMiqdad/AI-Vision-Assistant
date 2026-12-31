"""Agent run request/response schemas."""

from __future__ import annotations

import uuid
from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field

from ava_api.schemas.common import Language

AgentRunStatus = Literal["running", "completed", "step_limit", "failed"]


class CreateAgentRunRequest(BaseModel):
    model_config = ConfigDict(
        extra="forbid",
        json_schema_extra={
            "example": {"task": "What is the total on this receipt?", "language": "en"}
        },
    )

    task: str = Field(min_length=1, max_length=2000)
    language: Language | None = None
    allow_write: bool = Field(
        default=False,
        description="Grant the agent the 'write' permission for this run (set tags, rename).",
    )


class AgentRun(BaseModel):
    id: uuid.UUID
    session_id: uuid.UUID
    task: str
    language: Language
    status: AgentRunStatus
    provider: str
    model: str | None
    mode: str
    permissions: list[str]
    answer: str | None
    error: dict[str, Any] | None
    step_count: int
    tool_call_count: int
    user_message_id: uuid.UUID | None
    assistant_message_id: uuid.UUID | None
    duration_ms: int | None
    created_at: datetime
    completed_at: datetime | None


class AgentStep(BaseModel):
    seq: int
    step: int
    type: str
    tool: str | None
    data: dict[str, Any]
    duration_ms: int | None
    created_at: datetime


class AgentRunDetail(AgentRun):
    steps: list[AgentStep]
