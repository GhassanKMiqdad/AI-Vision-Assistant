"""The agent's tools, bound to one user and one session.

Every tool wraps an existing product capability (OCR/document/describe pipelines, the
archive search, stored analyses, session updates) — nothing here invents data. Results
are plain JSON for the model and the execution log.

Permissions (see ava_ai.agent.types.Permission):
  read    — read the user's stored data            (search_archive, get_session_text, …)
  analyze — run an engine; may store an analysis   (read_text, extract_fields, …)
  write   — change user content                    (set_tags, rename_session)

Ownership: every tool that takes a `session_id` resolves it through `get_owned`, so another
user's session is indistinguishable from a missing one.
"""

from __future__ import annotations

import io
import uuid
from dataclasses import dataclass
from decimal import Decimal
from typing import Any, Literal

from pydantic import Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from ava_ai.agent import Tool, ToolArgs, ToolFailure, ToolRegistry, compute_tool
from ava_ai.agent.tools import parse_amount
from ava_ai.contracts import AnalysisEngine, AnalysisKind, AnalysisResult, PreparedImage
from ava_ai.measure import measure_image
from ava_api.db import models as m
from ava_api.errors import AppError
from ava_api.schemas.sessions import CreateAnalysisRequest, UpdateSessionRequest
from ava_api.services import ai
from ava_api.services import sessions as svc
from ava_api.settings import Settings
from ava_api.storage.base import Storage

TEXT_LIMIT = 3000


def _clip(text: str | None, limit: int = TEXT_LIMIT) -> str | None:
    if text is None:
        return None
    return text if len(text) <= limit else text[:limit] + " …[truncated]"


@dataclass
class ToolContext:
    db: AsyncSession
    storage: Storage
    engine: AnalysisEngine
    settings: Settings
    user: m.User
    session: m.Session
    language: Literal["ar", "en"]

    async def latest(self, session: m.Session, kinds: tuple[str, ...]) -> m.Analysis | None:
        rows = await self.db.execute(
            select(m.Analysis)
            .where(
                m.Analysis.session_id == session.id,
                m.Analysis.status == "completed",
                m.Analysis.kind.in_(kinds),
            )
            .order_by(m.Analysis.created_at.desc())
            .limit(1)
        )
        return rows.scalar_one_or_none()

    async def analysis(self, kind: str) -> tuple[m.Analysis, bool]:
        """Latest completed analysis of `kind` for the current session, running it if needed.
        Returns (row, newly_run)."""
        existing = await self.latest(self.session, (kind,))
        if existing is not None:
            return existing, False
        try:
            row = await ai.run_analysis(
                self.db,
                self.storage,
                self.engine,
                self.settings,
                self.session,
                CreateAnalysisRequest(kind=kind, language=self.language),  # type: ignore[arg-type]
            )
        except AppError as exc:  # e.g. provider_unavailable
            raise ToolFailure(exc.code, exc.message) from None
        if row.status != "completed":
            err = row.error or {}
            raise ToolFailure(
                err.get("code", "provider_error"), err.get("message", "Analysis failed.")
            )
        return row, True

    async def owned(self, session_id: str) -> m.Session:
        try:
            sid = uuid.UUID(session_id)
        except ValueError:
            raise ToolFailure("not_found", "No such session.") from None
        try:
            return await svc.get_owned(self.db, self.user, sid)
        except AppError:
            raise ToolFailure("not_found", "No such session.") from None


def _result(row: m.Analysis) -> AnalysisResult:
    return AnalysisResult.model_validate(row.result or {})


def _provenance(row: m.Analysis) -> dict[str, Any]:
    return {
        "analysis_id": str(row.id),
        "provider": row.provider,
        "model": row.model,
        "mode": row.mode,
    }


# --------------------------------------------------------------------------- args


class NoArgs(ToolArgs):
    pass


class BoxArgs(ToolArgs):
    x: float = Field(ge=0, le=1, description="Left edge, 0..1 of image width")
    y: float = Field(ge=0, le=1, description="Top edge, 0..1 of image height")
    w: float = Field(gt=0, le=1, description="Width, 0..1")
    h: float = Field(gt=0, le=1, description="Height, 0..1")


class SearchArgs(ToolArgs):
    query: str = Field(min_length=1, max_length=100, description="Words to find in titles/text")
    limit: int = Field(default=5, ge=1, le=10)


class SessionRef(ToolArgs):
    session_id: str = Field(description="A session id returned by search_archive")


class TagsArgs(ToolArgs):
    tags: list[str] = Field(min_length=1, max_length=10)


class TitleArgs(ToolArgs):
    title: str = Field(min_length=1, max_length=200)


# --------------------------------------------------------------------------- tools


def build_registry(ctx: ToolContext) -> ToolRegistry:
    reg = ToolRegistry()

    async def read_text(_: NoArgs) -> dict[str, Any]:
        row, fresh = await ctx.analysis("ocr")
        r = _result(row)
        return {
            **_provenance(row),
            "newly_run": fresh,
            "line_count": len(r.text_blocks),
            "mean_confidence": r.quality.ocr_mean_confidence,
            "text": _clip(r.full_text) or "",
            "warnings": r.warnings,
        }

    async def extract_fields(_: NoArgs) -> dict[str, Any]:
        row, fresh = await ctx.analysis("document")
        r = _result(row)
        doc = r.document
        return {
            **_provenance(row),
            "newly_run": fresh,
            "doc_type": doc.doc_type if doc else None,
            "fields": [f.model_dump() for f in doc.fields] if doc else [],
            "note": "Fields are found by pattern matching (deterministic), not by a model.",
        }

    async def describe_image(_: NoArgs) -> dict[str, Any]:
        vision = ctx.engine.capabilities().vision
        if vision.mode != "live":
            return {
                "available": False,
                "reason": "No vision-language model is configured, so the image content "
                "cannot be described. Use read_text, extract_fields or measure_image.",
            }
        row, fresh = await ctx.analysis("describe")
        r = _result(row)
        return {
            **_provenance(row),
            "newly_run": fresh,
            "available": True,
            "summary": r.summary,
            "objects": [o.model_dump() for o in r.objects],
            "tags": r.tags,
        }

    async def measure(_: NoArgs) -> dict[str, Any]:
        data, _mime = await svc.read_variant(ctx.storage, ctx.session, "preview")
        return {"measurements": measure_image(data).model_dump(), "engine": "deterministic"}

    async def zoom_and_read(args: BoxArgs) -> dict[str, Any]:
        from PIL import Image

        data, _mime = await svc.read_variant(ctx.storage, ctx.session, "preview")
        img = Image.open(io.BytesIO(data)).convert("RGB")
        x0, y0 = int(args.x * img.width), int(args.y * img.height)
        x1 = min(img.width, int((args.x + args.w) * img.width))
        y1 = min(img.height, int((args.y + args.h) * img.height))
        if x1 - x0 < 8 or y1 - y0 < 8:
            raise ToolFailure("invalid_arguments", "The region is too small to read.")
        crop = img.crop((x0, y0, x1, y1))
        scale = min(4.0, max(1.0, 1200 / max(crop.size)))
        crop = crop.resize((round(crop.width * scale), round(crop.height * scale)))
        buf = io.BytesIO()
        crop.save(buf, "PNG")
        prepared = PreparedImage(
            data=buf.getvalue(), mime_type="image/png", width=crop.width, height=crop.height
        )
        outcome = await ctx.engine.analyse(AnalysisKind.OCR, prepared, language=ctx.language)
        r = outcome.result
        return {
            "region": args.model_dump(),
            "text": _clip(r.full_text) or "",
            "mean_confidence": r.quality.ocr_mean_confidence,
            "provider": outcome.provider.provider,
            "stored": False,
        }

    async def search_archive(args: SearchArgs) -> dict[str, Any]:
        items, _ = await svc.list_sessions(
            ctx.db, ctx.user, q=args.query, pinned=None, tag=None, limit=args.limit, cursor=None
        )
        return {
            "query": args.query,
            "results": [
                {
                    "session_id": str(it.row.id),
                    "title": it.row.title,
                    "snippet": it.row.snippet,
                    "tags": it.row.tags,
                    "updated_at": it.row.updated_at.isoformat(),
                    "is_current": it.row.id == ctx.session.id,
                }
                for it in items
            ],
        }

    async def get_session_text(args: SessionRef) -> dict[str, Any]:
        other = await ctx.owned(args.session_id)
        row = await ctx.latest(other, ("ocr", "document", "describe"))
        if row is None:
            return {
                "session_id": str(other.id),
                "title": other.title,
                "available": False,
                "reason": "That session has no completed analysis yet.",
            }
        r = _result(row)
        doc = await ctx.latest(other, ("document",))
        return {
            **_provenance(row),
            "session_id": str(other.id),
            "title": other.title,
            "available": True,
            "summary": r.summary,
            "text": _clip(r.full_text),
            "fields": [f.model_dump() for f in _result(doc).document.fields]
            if doc and _result(doc).document
            else [],
        }

    async def compare_documents(args: SessionRef) -> dict[str, Any]:
        other = await ctx.owned(args.session_id)
        if other.id == ctx.session.id:
            raise ToolFailure("invalid_arguments", "Choose a different session to compare with.")
        here, _ = await ctx.analysis("document")
        there = await ctx.latest(other, ("document",))
        if there is None:
            raise ToolFailure(
                "not_analyzed",
                f"'{other.title}' has no document analysis yet; open it and run Document.",
            )

        def fields(row: m.Analysis) -> dict[str, list[str]]:
            out: dict[str, list[str]] = {}
            doc = _result(row).document
            for f in doc.fields if doc else []:
                out.setdefault(f.kind, []).append(f.value)
            return out

        a, b = fields(here), fields(there)
        amounts: dict[str, Any] = {}
        if a.get("amount") and b.get("amount"):
            try:
                ta = max(parse_amount(v) for v in a["amount"])
                tb = max(parse_amount(v) for v in b["amount"])
                amounts = {
                    "largest_here": str(ta),
                    "largest_other": str(tb),
                    "difference_other_minus_here": str((tb - ta).quantize(Decimal("0.01"))),
                    "engine": "decimal",
                }
            except ToolFailure:
                amounts = {"note": "Amounts could not be parsed as numbers."}
        kinds = sorted(set(a) | set(b))
        return {
            "current": {
                "title": ctx.session.title,
                "doc_type": _result(here).document.doc_type if _result(here).document else None,
            },
            "other": {"session_id": str(other.id), "title": other.title},
            "by_kind": {k: {"current": a.get(k, []), "other": b.get(k, [])} for k in kinds},
            "same": [k for k in kinds if set(a.get(k, [])) == set(b.get(k, []))],
            "amounts": amounts,
        }

    async def set_tags(args: TagsArgs) -> dict[str, Any]:
        cleaned = sorted({t.strip()[:32] for t in args.tags if t.strip()})
        await svc.update_session(ctx.db, ctx.session, UpdateSessionRequest(tags=cleaned))
        return {"session_id": str(ctx.session.id), "tags": ctx.session.tags}

    async def rename_session(args: TitleArgs) -> dict[str, Any]:
        await svc.update_session(
            ctx.db, ctx.session, UpdateSessionRequest(title=args.title.strip())
        )
        return {"session_id": str(ctx.session.id), "title": ctx.session.title}

    reg.add(
        Tool(
            "read_text",
            "Read the text in the current image (OCR, Arabic + English). "
            "Uses the latest OCR analysis or runs one.",
            NoArgs,
            "analyze",
            read_text,
        )
    )
    reg.add(
        Tool(
            "extract_fields",
            "Structured fields of the current document (dates, amounts, "
            "emails, phones, URLs) and its likely type.",
            NoArgs,
            "analyze",
            extract_fields,
        )
    )
    reg.add(
        Tool(
            "describe_image",
            "Describe what the current image shows (needs a vision "
            "model; reports when unavailable).",
            NoArgs,
            "analyze",
            describe_image,
        )
    )
    reg.add(
        Tool(
            "zoom_and_read",
            "Crop a region of the current image (normalised box) and "
            "read its text at higher magnification.",
            BoxArgs,
            "analyze",
            zoom_and_read,
        )
    )
    reg.add(
        Tool(
            "measure_image",
            "Measured image properties: size, brightness, contrast, sharpness, dominant colours.",
            NoArgs,
            "read",
            measure,
        )
    )
    reg.add(
        Tool(
            "search_archive",
            "Search the user's saved sessions by words in titles, summaries and extracted text.",
            SearchArgs,
            "read",
            search_archive,
        )
    )
    reg.add(
        Tool(
            "get_session_text",
            "Stored text, summary and fields of another of the user's sessions.",
            SessionRef,
            "read",
            get_session_text,
        )
    )
    reg.add(
        Tool(
            "compare_documents",
            "Compare the current document's fields with another "
            "session's (amount difference computed exactly).",
            SessionRef,
            "read",
            compare_documents,
        )
    )
    reg.add(compute_tool())
    reg.add(Tool("set_tags", "Replace the current session's tags.", TagsArgs, "write", set_tags))
    reg.add(
        Tool("rename_session", "Rename the current session.", TitleArgs, "write", rename_session)
    )
    return reg


async def session_facts(ctx: ToolContext) -> str:
    s = ctx.session
    rows = await ctx.db.execute(
        select(m.Analysis.kind).where(
            m.Analysis.session_id == s.id, m.Analysis.status == "completed"
        )
    )
    kinds = sorted(set(rows.scalars()))
    caps = ctx.engine.capabilities()
    return "\n".join(
        [
            f"- title: {s.title}",
            f"- session_id: {s.id}",
            f"- source: {s.source_kind}, {s.width}x{s.height}",
            f"- completed analyses: {', '.join(kinds) or 'none'}",
            f"- OCR: {caps.ocr.mode}; vision model: {caps.vision.mode}",
        ]
    )
