"""ORM rows → API schemas (single place, so every endpoint renders resources identically)."""

from __future__ import annotations

from ava_ai.contracts import AnalysisResult, ProviderRef
from ava_api.db import models as m
from ava_api.errors import ErrorBody
from ava_api.schemas import sessions as s


def preview_url(session_id: object) -> str:
    return f"/api/v1/sessions/{session_id}/image"


def analysis_out(row: m.Analysis) -> s.Analysis:
    return s.Analysis(
        id=row.id,
        session_id=row.session_id,
        kind=row.kind,  # type: ignore[arg-type]
        status=row.status,  # type: ignore[arg-type]
        language=row.language,  # type: ignore[arg-type]
        provider=ProviderRef(provider=row.provider, model=row.model, mode=row.mode),  # type: ignore[arg-type]
        result=AnalysisResult.model_validate(row.result) if row.result is not None else None,
        error=ErrorBody.model_validate(row.error) if row.error is not None else None,
        created_at=row.created_at,
        completed_at=row.completed_at,
        duration_ms=row.duration_ms,
    )


def message_out(row: m.Message) -> s.Message:
    provider = (
        ProviderRef(provider=row.provider, model=row.model, mode=row.mode)  # type: ignore[arg-type]
        if row.provider and row.mode
        else None
    )
    return s.Message(
        id=row.id,
        session_id=row.session_id,
        role=row.role,  # type: ignore[arg-type]
        content=row.content,
        provider=provider,
        status=row.status,  # type: ignore[arg-type]
        error=ErrorBody.model_validate(row.error) if row.error is not None else None,
        grounding_analysis_id=row.grounding_analysis_id,
        created_at=row.created_at,
    )


def _summary_fields(row: m.Session, analysis_count: int, message_count: int) -> dict[str, object]:
    return {
        "id": row.id,
        "title": row.title,
        "pinned": row.pinned,
        "tags": list(row.tags or []),
        "source_kind": row.source_kind,
        "preview_url": preview_url(row.id),
        "snippet": row.snippet,
        "analysis_count": analysis_count,
        "message_count": message_count,
        "created_at": row.created_at,
        "updated_at": row.updated_at,
    }


def session_summary(row: m.Session, analysis_count: int, message_count: int) -> s.SessionSummary:
    return s.SessionSummary.model_validate(_summary_fields(row, analysis_count, message_count))


def image_asset(row: m.Session) -> s.ImageAsset:
    return s.ImageAsset(
        mime_type=row.preview_mime,
        original_mime_type=row.original_mime,
        width=row.width,
        height=row.height,
        size_bytes=row.size_bytes,
        page_count=row.page_count,
        sha256=row.sha256,
        exif_stripped=True,
    )


def session_detail(
    row: m.Session, analyses: list[m.Analysis], messages: list[m.Message]
) -> s.SessionDetail:
    return s.SessionDetail.model_validate(
        {
            **_summary_fields(row, len(analyses), len(messages)),
            "image": image_asset(row),
            "analyses": [analysis_out(a) for a in analyses],
            "messages": [message_out(msg) for msg in messages],
        }
    )
