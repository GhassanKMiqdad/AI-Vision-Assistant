"""Session lifecycle: upload/ingest, list/search/paginate, update, delete, image bytes."""

from __future__ import annotations

import asyncio
import base64
import binascii
import io
import json
import logging
import uuid
from dataclasses import dataclass
from datetime import UTC, datetime
from pathlib import PurePosixPath, PureWindowsPath
from typing import Literal

import anyio.to_thread
from fastapi import UploadFile
from sqlalchemy import and_, func, or_, select, type_coerce
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.ext.asyncio import AsyncSession

from ava_ai.contracts import PreparedImage
from ava_api.db import models as m
from ava_api.errors import BadRequest, IncompleteMedia, NotFound
from ava_api.media.ingest import IngestedMedia, extension_for, ingest, read_upload
from ava_api.schemas.common import Language
from ava_api.schemas.sessions import MAX_TITLE_CHARS, UpdateSessionRequest, clean_text
from ava_api.services import cleanup
from ava_api.settings import Settings
from ava_api.storage import ObjectNotFound, Storage, session_prefix

log = logging.getLogger("ava_api.sessions")

PREVIEW_NAME = "preview.jpg"
TEXT_NAME = "text.json"
SNIPPET_CHARS = 280

_DEFAULT_TITLES = {
    ("image", "ar"): "صورة",
    ("image", "en"): "Image",
    ("pdf", "ar"): "مستند",
    ("pdf", "en"): "Document",
}


# --------------------------------------------------------------------------- #
# Keys
# --------------------------------------------------------------------------- #


def preview_key(row: m.Session) -> str:
    return f"{row.storage_prefix}/{PREVIEW_NAME}"


def original_key(row: m.Session) -> str:
    return f"{row.storage_prefix}/original.{extension_for(row.stored_original_mime)}"


def page_key(row: m.Session, page_number: int) -> str:
    return f"{row.storage_prefix}/pages/{page_number:04d}.jpg"


def text_key(row: m.Session) -> str:
    return f"{row.storage_prefix}/{TEXT_NAME}"


# --------------------------------------------------------------------------- #
# Create
# --------------------------------------------------------------------------- #


def _title_from(raw_title: str | None, filename: str | None, kind: str, language: str) -> str:
    for candidate in (raw_title, _filename_stem(filename)):
        if candidate:
            cleaned = " ".join(clean_text(candidate).split())[:MAX_TITLE_CHARS]
            if cleaned:
                return cleaned
    return _DEFAULT_TITLES[(kind, language)]


def _filename_stem(filename: str | None) -> str | None:
    if not filename:
        return None
    # Basename only (clients may send full paths); the name is display text, never a path.
    name = PureWindowsPath(PurePosixPath(filename).name).name
    return PurePosixPath(name).stem or None


async def create_session(
    db: AsyncSession,
    storage: Storage,
    settings: Settings,
    user: m.User,
    upload: UploadFile,
    *,
    title: str | None,
    language: Language | None,
) -> m.Session:
    data = await read_upload(upload, settings.max_upload_bytes)
    media: IngestedMedia = await anyio.to_thread.run_sync(ingest, data, settings)
    del data

    lang = language or user.locale
    session_id = uuid.uuid4()
    prefix = session_prefix(user.id, session_id)
    now = datetime.now(UTC)
    row = m.Session(
        id=session_id,
        owner_id=user.id,
        title=_title_from(title, upload.filename, media.source_kind, lang),
        pinned=False,
        tags=[],
        language=lang,
        source_kind=media.source_kind,
        snippet=None,
        storage_prefix=prefix,
        preview_mime=media.preview_mime,
        original_mime=media.original_mime,
        stored_original_mime=media.stored_original_mime,
        width=media.width,
        height=media.height,
        preview_width=media.preview_width,
        preview_height=media.preview_height,
        size_bytes=media.size_bytes,
        page_count=media.page_count,
        sha256=media.sha256,
        created_at=now,
        updated_at=now,
    )
    try:
        await storage.put(preview_key(row), media.preview, content_type=media.preview_mime)
        await storage.put(
            original_key(row), media.original, content_type=media.stored_original_mime
        )
        for offset, page in enumerate(media.extra_pages, start=2):
            await storage.put(page_key(row, offset), page, content_type="image/jpeg")
        if media.source_kind == "pdf":
            payload = json.dumps({"pages": media.native_text}, ensure_ascii=False).encode()
            await storage.put(text_key(row), payload, content_type="application/json")
        db.add(row)
        await db.commit()
    except BaseException:
        await db.rollback()
        # Files may already be written: record a durable cleanup job, then try it now.
        job = cleanup.enqueue(db, prefix, "upload_aborted")
        await db.commit()
        await cleanup.attempt(db, storage, job)
        raise
    log.info(
        "session_created",
        extra={
            "session_id": str(row.id),
            "source_kind": row.source_kind,
            "mime": row.original_mime,
            "size_bytes": row.size_bytes,
            "pages": row.page_count,
        },
    )
    return row


# --------------------------------------------------------------------------- #
# Read
# --------------------------------------------------------------------------- #


async def get_owned(db: AsyncSession, user: m.User, session_id: uuid.UUID) -> m.Session:
    """Return the session if it exists **and** belongs to ``user``; else 404 (no enumeration)."""
    row = await db.scalar(
        select(m.Session).where(m.Session.id == session_id, m.Session.owner_id == user.id)
    )
    if row is None:
        raise NotFound("Session not found")
    return row


async def load_children(
    db: AsyncSession, row: m.Session
) -> tuple[list[m.Analysis], list[m.Message]]:
    analyses = list(
        await db.scalars(
            select(m.Analysis)
            .where(m.Analysis.session_id == row.id)
            .order_by(m.Analysis.created_at, m.Analysis.id)
        )
    )
    messages = list(
        await db.scalars(
            select(m.Message)
            .where(m.Message.session_id == row.id)
            .order_by(m.Message.created_at, m.Message.id)
        )
    )
    return analyses, messages


async def counts_for(db: AsyncSession, row: m.Session) -> tuple[int, int]:
    a = await db.scalar(select(func.count()).where(m.Analysis.session_id == row.id))
    msg = await db.scalar(select(func.count()).where(m.Message.session_id == row.id))
    return int(a or 0), int(msg or 0)


@dataclass(frozen=True, slots=True)
class ListedSession:
    row: m.Session
    analysis_count: int
    message_count: int


def encode_cursor(updated_at: datetime, session_id: uuid.UUID) -> str:
    raw = json.dumps([updated_at.astimezone(UTC).isoformat(), session_id.hex]).encode()
    return base64.urlsafe_b64encode(raw).decode().rstrip("=")


def decode_cursor(cursor: str) -> tuple[datetime, uuid.UUID]:
    try:
        padded = cursor + "=" * (-len(cursor) % 4)
        payload = json.loads(base64.urlsafe_b64decode(padded.encode()))
        # Validate the shape and types *before* parsing: a client-crafted cursor must
        # never reach datetime/UUID parsing with the wrong types (that used to be a 500).
        if not (
            isinstance(payload, list)
            and len(payload) == 2
            and all(isinstance(part, str) for part in payload)
        ):
            raise ValueError("cursor must be [iso_time, uuid]")
        ts, sid = payload
        parsed = datetime.fromisoformat(ts)
        if parsed.tzinfo is None:
            raise ValueError("naive")
        return parsed.astimezone(UTC), uuid.UUID(hex=sid)
    except (ValueError, TypeError, binascii.Error, json.JSONDecodeError, UnicodeDecodeError) as exc:
        raise BadRequest("Invalid cursor", details={"param": "cursor"}) from exc


def _like_pattern(q: str) -> str:
    escaped = q.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
    return f"%{escaped}%"


def _tag_filter(db: AsyncSession, tag: str):
    dialect = db.get_bind().dialect.name
    if dialect == "postgresql":
        return type_coerce(m.Session.tags, JSONB).contains([tag])
    each = func.json_each(m.Session.tags).table_valued("value")
    return select(1).select_from(each).where(each.c.value == tag).exists()


async def list_sessions(
    db: AsyncSession,
    user: m.User,
    *,
    q: str | None,
    pinned: bool | None,
    tag: str | None,
    limit: int,
    cursor: str | None,
) -> tuple[list[ListedSession], str | None]:
    analysis_count = (
        select(func.count(m.Analysis.id))
        .where(m.Analysis.session_id == m.Session.id)
        .correlate(m.Session)
        .scalar_subquery()
    )
    message_count = (
        select(func.count(m.Message.id))
        .where(m.Message.session_id == m.Session.id)
        .correlate(m.Session)
        .scalar_subquery()
    )
    stmt = select(m.Session, analysis_count, message_count).where(m.Session.owner_id == user.id)

    if q and (needle := " ".join(clean_text(q).split())):
        pattern = _like_pattern(needle)
        in_analyses = (
            select(1)
            .where(
                m.Analysis.session_id == m.Session.id,
                or_(
                    m.Analysis.summary_text.ilike(pattern, escape="\\"),
                    m.Analysis.full_text.ilike(pattern, escape="\\"),
                ),
            )
            .correlate(m.Session)
            .exists()
        )
        stmt = stmt.where(
            or_(
                m.Session.title.ilike(pattern, escape="\\"),
                m.Session.snippet.ilike(pattern, escape="\\"),
                in_analyses,
            )
        )
    if pinned is not None:
        stmt = stmt.where(m.Session.pinned.is_(pinned))
    if tag and (tag_clean := " ".join(clean_text(tag).split())):
        stmt = stmt.where(_tag_filter(db, tag_clean))
    if cursor:
        c_ts, c_id = decode_cursor(cursor)
        stmt = stmt.where(
            or_(
                m.Session.updated_at < c_ts,
                and_(m.Session.updated_at == c_ts, m.Session.id < c_id),
            )
        )
    stmt = stmt.order_by(m.Session.updated_at.desc(), m.Session.id.desc()).limit(limit + 1)
    rows = (await db.execute(stmt)).all()
    items = [ListedSession(r[0], int(r[1] or 0), int(r[2] or 0)) for r in rows[:limit]]
    next_cursor = None
    if len(rows) > limit and items:
        last = items[-1].row
        next_cursor = encode_cursor(last.updated_at, last.id)
    return items, next_cursor


# --------------------------------------------------------------------------- #
# Update / delete
# --------------------------------------------------------------------------- #


async def update_session(db: AsyncSession, row: m.Session, body: UpdateSessionRequest) -> m.Session:
    fields = body.model_fields_set
    changed = False
    if "title" in fields and body.title is not None:
        row.title, changed = body.title, True
    if "pinned" in fields and body.pinned is not None:
        row.pinned, changed = body.pinned, True
    if "tags" in fields and body.tags is not None:
        row.tags, changed = list(body.tags), True
    if changed:
        row.updated_at = datetime.now(UTC)
        await db.commit()
    return row


async def delete_session(db: AsyncSession, storage: Storage, row: m.Session) -> None:
    # Row deletion and the cleanup job commit together (durable deletion, R06).
    job = cleanup.enqueue(db, row.storage_prefix, "session_deleted")
    await db.delete(row)
    await db.commit()
    await cleanup.attempt(db, storage, job)
    log.info("session_deleted", extra={"session_id": str(row.id)})


# --------------------------------------------------------------------------- #
# Image bytes
# --------------------------------------------------------------------------- #


THUMB_MAX_EDGE = 320


def thumb_key(row: m.Session) -> str:
    return f"{row.storage_prefix}/thumb.jpg"


def _make_thumb(preview: bytes) -> bytes:
    from PIL import Image

    with Image.open(io.BytesIO(preview)) as img:
        img = img.convert("RGB")
        img.thumbnail((THUMB_MAX_EDGE, THUMB_MAX_EDGE), Image.Resampling.LANCZOS)
        buf = io.BytesIO()
        img.save(buf, "JPEG", quality=80, optimize=True)
        return buf.getvalue()


async def read_variant(
    storage: Storage, row: m.Session, variant: Literal["preview", "original", "thumb"]
) -> tuple[bytes, str]:
    if variant == "thumb":
        # Created lazily from the preview on first request, then served from storage
        # (works for sessions uploaded before thumbnails existed).
        try:
            return await storage.get(thumb_key(row)), "image/jpeg"
        except ObjectNotFound:
            preview, _ = await read_variant(storage, row, "preview")
            data = await asyncio.to_thread(_make_thumb, preview)
            await storage.put(thumb_key(row), data, content_type="image/jpeg")
            return data, "image/jpeg"
    key, mime = (
        (preview_key(row), row.preview_mime)
        if variant == "preview"
        else (original_key(row), row.stored_original_mime)
    )
    try:
        return await storage.get(key), mime
    except ObjectNotFound as exc:
        log.error("session_file_missing", extra={"session_id": str(row.id), "variant": variant})
        raise NotFound("Image not found") from exc


def page_thumb_key(row: m.Session, page_number: int) -> str:
    return f"{row.storage_prefix}/pages/{page_number:04d}.thumb.jpg"


async def read_page(
    storage: Storage, row: m.Session, page: int, variant: Literal["preview", "thumb"]
) -> tuple[bytes, str]:
    """Image of one document page (1-based). Page 1 is the session preview."""
    if page < 1 or page > (row.page_count or 1):
        raise NotFound("Page not found")
    if page == 1:
        return await read_variant(storage, row, variant)
    try:
        if variant == "preview":
            return await storage.get(page_key(row, page)), "image/jpeg"
        try:
            return await storage.get(page_thumb_key(row, page)), "image/jpeg"
        except ObjectNotFound:
            data = await asyncio.to_thread(_make_thumb, await storage.get(page_key(row, page)))
            await storage.put(page_thumb_key(row, page), data, content_type="image/jpeg")
            return data, "image/jpeg"
    except ObjectNotFound as exc:
        log.error("session_page_missing", extra={"session_id": str(row.id), "page": page})
        raise IncompleteMedia(
            details={"missing_pages": [page], "page_count": row.page_count}
        ) from exc


async def load_prepared_image(storage: Storage, row: m.Session) -> PreparedImage:
    """Rebuild the engine input from stored derivatives (preview + PDF pages/text)."""
    try:
        preview = await storage.get(preview_key(row))
    except ObjectNotFound as exc:
        log.error("session_file_missing", extra={"session_id": str(row.id), "variant": "preview"})
        raise NotFound("Image not found") from exc
    extra: list[bytes] = []
    native_text: tuple[str, ...] = ()
    if row.source_kind == "pdf" and row.page_count:
        missing: list[int] = []
        for page_number in range(2, row.page_count + 1):
            try:
                extra.append(await storage.get(page_key(row, page_number)))
            except ObjectNotFound:
                missing.append(page_number)
        if missing:
            # Never analyse a silently truncated document.
            log.error(
                "session_pages_missing",
                extra={"session_id": str(row.id), "missing_pages": missing},
            )
            raise IncompleteMedia(details={"missing_pages": missing, "page_count": row.page_count})
        try:
            doc = json.loads(await storage.get(text_key(row)))
            native_text = tuple(str(t) for t in doc.get("pages", []))
        except (ObjectNotFound, ValueError):
            native_text = ()
    return PreparedImage(
        data=preview,
        mime_type=row.preview_mime,
        width=row.preview_width,
        height=row.preview_height,
        extra_pages=tuple(extra),
        native_text=native_text,
    )


def snippet_from(summary: str | None, full_text: str | None) -> str | None:
    for source in (summary, full_text):
        if not source:
            continue
        for line in source.splitlines():
            line = " ".join(line.split())
            if line:
                return line if len(line) <= SNIPPET_CHARS else line[: SNIPPET_CHARS - 1] + "…"
    return None
