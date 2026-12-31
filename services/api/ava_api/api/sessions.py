"""/sessions — uploads, history, analyses, conversation, export, image bytes."""

from __future__ import annotations

import uuid
from typing import Annotated, Literal

from fastapi import (
    APIRouter,
    Depends,
    File,
    Form,
    Path,
    Query,
    Request,
    Response,
    UploadFile,
    status,
)

from ava_ai.contracts import AnalysisEngine
from ava_api.deps import DB, CurrentUser, SettingsDep, StorageDep, limit_ai, limit_uploads
from ava_api.engine import get_engine
from ava_api.errors import NotFound, responses
from ava_api.schemas.common import Language
from ava_api.schemas.sessions import (
    Analysis,
    CreateAnalysisRequest,
    CreateMessageRequest,
    MessageExchange,
    SessionDetail,
    SessionPage,
    SessionSummary,
    UpdateSessionRequest,
)
from ava_api.services import ai, export
from ava_api.services import sessions as svc
from ava_api.services.serializers import (
    analysis_out,
    message_out,
    session_detail,
    session_summary,
)

router = APIRouter(prefix="/sessions", tags=["sessions"], responses=responses(401, 403))

Engine = Annotated[AnalysisEngine, Depends(get_engine)]


@router.post(
    "",
    status_code=status.HTTP_201_CREATED,
    response_model=SessionDetail,
    summary="Upload an image or PDF and start a session",
    description=(
        "The file type is determined from magic bytes (JPEG, PNG, WEBP, PDF); the client's "
        "Content-Type and filename are ignored. Images are orientation-corrected and all "
        "metadata (EXIF/GPS/XMP/ICC) is stripped. No analysis is run automatically."
    ),
    responses=responses(413, 415, 422, 429),
    dependencies=[Depends(limit_uploads)],
)
async def create_session(
    user: CurrentUser,
    db: DB,
    storage: StorageDep,
    settings: SettingsDep,
    file: Annotated[UploadFile, File(description="JPEG, PNG, WEBP or PDF")],
    title: Annotated[str | None, Form(max_length=200)] = None,
    language: Annotated[Language | None, Form()] = None,
) -> SessionDetail:
    try:
        row = await svc.create_session(
            db, storage, settings, user, file, title=title, language=language
        )
    finally:
        await file.close()
    return session_detail(row, [], [])


@router.get(
    "",
    response_model=SessionPage,
    summary="List / search the caller's sessions (history)",
    description=(
        "Newest activity first (`updated_at` desc). `q` matches title, snippet and analysis "
        "summaries / extracted text (case-insensitive substring)."
    ),
    responses=responses(400, 422),
)
async def list_sessions(
    user: CurrentUser,
    db: DB,
    q: Annotated[str | None, Query(max_length=200)] = None,
    pinned: bool | None = None,
    tag: Annotated[str | None, Query(max_length=32)] = None,
    limit: Annotated[int, Query(ge=1, le=50)] = 20,
    cursor: Annotated[str | None, Query(max_length=512)] = None,
) -> SessionPage:
    items, next_cursor = await svc.list_sessions(
        db, user, q=q, pinned=pinned, tag=tag, limit=limit, cursor=cursor
    )
    return SessionPage(
        items=[session_summary(i.row, i.analysis_count, i.message_count) for i in items],
        next_cursor=next_cursor,
    )


@router.get(
    "/{session_id}",
    response_model=SessionDetail,
    summary="Session with its analyses and messages",
    responses=responses(404),
)
async def get_session(session_id: uuid.UUID, user: CurrentUser, db: DB) -> SessionDetail:
    row = await svc.get_owned(db, user, session_id)
    analyses, messages = await svc.load_children(db, row)
    return session_detail(row, analyses, messages)


@router.patch(
    "/{session_id}",
    response_model=SessionSummary,
    summary="Rename, pin/unpin or tag a session",
    responses=responses(404, 422),
)
async def patch_session(
    session_id: uuid.UUID, body: UpdateSessionRequest, user: CurrentUser, db: DB
) -> SessionSummary:
    row = await svc.update_session(db, await svc.get_owned(db, user, session_id), body)
    a, msg = await svc.counts_for(db, row)
    return session_summary(row, a, msg)


@router.delete(
    "/{session_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Delete a session, its analyses, messages and stored files",
    responses=responses(404),
)
async def delete_session(
    session_id: uuid.UUID, user: CurrentUser, db: DB, storage: StorageDep
) -> Response:
    await svc.delete_session(db, storage, await svc.get_owned(db, user, session_id))
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get(
    "/{session_id}/image",
    summary="Image bytes (metadata-stripped)",
    description=(
        "`preview`: JPEG, longest edge ≤ 2048 px (what the models saw; boxes are relative "
        "to it). `original`: full-resolution re-encode with all metadata removed (for PDFs, "
        "page 1 rendered at the configured DPI). `thumb`: JPEG, longest edge ≤ 320 px, for "
        "lists (created on first request and cached in storage)."
    ),
    response_class=Response,
    responses={
        200: {
            "content": {"image/jpeg": {}, "image/png": {}, "image/webp": {}},
            "description": "Image",
        },
        304: {"description": "Not modified (ETag)"},
        **responses(404),
    },
)
async def get_image(
    session_id: uuid.UUID,
    request: Request,
    user: CurrentUser,
    db: DB,
    storage: StorageDep,
    variant: Literal["preview", "original", "thumb"] = "preview",
) -> Response:
    row = await svc.get_owned(db, user, session_id)
    etag = f'"{row.sha256[:32]}-{variant}"'
    headers = {
        "Cache-Control": "private, max-age=300",
        "ETag": etag,
        "Vary": "Authorization, Cookie",
    }
    if request.headers.get("if-none-match") == etag:
        return Response(status_code=status.HTTP_304_NOT_MODIFIED, headers=headers)
    data, mime = await svc.read_variant(storage, row, variant)
    return Response(content=data, media_type=mime, headers=headers)


@router.get(
    "/{session_id}/pages/{page}/image",
    summary="Image of one document page (1-based; page 1 is the session preview)",
    description=(
        "For PDFs: every rendered page. `thumb` is ≤ 320 px (created on first request). "
        "Text-block boxes with `page = n` are relative to this image. Images have 1 page."
    ),
    response_class=Response,
    responses={
        200: {"content": {"image/jpeg": {}}, "description": "Page image"},
        304: {"description": "Not modified (ETag)"},
        **responses(404, 500),
    },
)
async def get_page_image(
    session_id: uuid.UUID,
    page: Annotated[int, Path(ge=1, le=1000)],
    request: Request,
    user: CurrentUser,
    db: DB,
    storage: StorageDep,
    variant: Literal["preview", "thumb"] = "preview",
) -> Response:
    row = await svc.get_owned(db, user, session_id)
    etag = f'"{row.sha256[:32]}-p{page}-{variant}"'
    headers = {
        "Cache-Control": "private, max-age=300",
        "ETag": etag,
        "Vary": "Authorization, Cookie",
    }
    if request.headers.get("if-none-match") == etag:
        return Response(status_code=status.HTTP_304_NOT_MODIFIED, headers=headers)
    data, mime = await svc.read_page(storage, row, page, variant)
    return Response(content=data, media_type=mime, headers=headers)


@router.post(
    "/{session_id}/analyses",
    status_code=status.HTTP_201_CREATED,
    response_model=Analysis,
    summary="Run an analysis (synchronous in v1; returned status is final)",
    description=(
        'Provider failures are stored and returned as `status: "failed"` with an `error` '
        "(201). If the capability is not configured/reachable the request fails with 503 "
        "`provider_unavailable` and nothing is stored."
    ),
    responses=responses(404, 422, 429, 503),
    dependencies=[Depends(limit_ai)],
)
async def create_analysis(
    session_id: uuid.UUID,
    body: CreateAnalysisRequest,
    user: CurrentUser,
    db: DB,
    storage: StorageDep,
    settings: SettingsDep,
    engine: Engine,
) -> Analysis:
    row = await svc.get_owned(db, user, session_id)
    return analysis_out(await ai.run_analysis(db, storage, engine, settings, row, body))


@router.post(
    "/{session_id}/messages",
    status_code=status.HTTP_201_CREATED,
    response_model=MessageExchange,
    summary="Ask a question about the session's image",
    description=(
        "The user message is stored first. On any AI failure the assistant message is stored "
        'with `status: "failed"` and an `error` (still 201).'
    ),
    responses=responses(404, 422, 429),
    dependencies=[Depends(limit_ai)],
)
async def create_message(
    session_id: uuid.UUID,
    body: CreateMessageRequest,
    user: CurrentUser,
    db: DB,
    storage: StorageDep,
    settings: SettingsDep,
    engine: Engine,
) -> MessageExchange:
    row = await svc.get_owned(db, user, session_id)
    user_msg, assistant = await ai.send_message(db, storage, engine, settings, row, body)
    return MessageExchange(
        user_message=message_out(user_msg), assistant_message=message_out(assistant)
    )


@router.get(
    "/{session_id}/export",
    summary="Download the session as txt, md or json",
    response_class=Response,
    responses={
        200: {
            "content": {"text/plain": {}, "text/markdown": {}, "application/json": {}},
            "description": "File download (`Content-Disposition: attachment`)",
        },
        **responses(404, 422),
    },
)
async def export_session(
    session_id: uuid.UUID,
    user: CurrentUser,
    db: DB,
    format: export.ExportFormat = "txt",
    analysis_id: uuid.UUID | None = None,
) -> Response:
    row = await svc.get_owned(db, user, session_id)
    analyses, messages = await svc.load_children(db, row)
    if analysis_id is not None and not any(a.id == analysis_id for a in analyses):
        raise NotFound("Analysis not found")
    body = export.render(format, row, analyses, len(messages), analysis_id)
    return Response(
        content=body.encode("utf-8"),
        media_type=export.MEDIA_TYPES[format],
        headers={
            "Content-Disposition": f'attachment; filename="{export.filename(row, format)}"',
            "Cache-Control": "private, no-store",
        },
    )
