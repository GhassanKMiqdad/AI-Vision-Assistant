"""Session export: ``txt`` / ``md`` (localised, human-readable) and ``json`` (Analysis objects).

* ``txt``/``md`` render one analysis — ``analysis_id`` if given, else the latest
  completed one — with localised headings (analysis language), provenance (provider,
  model, mode stamp), summary, extracted text, document fields, objects and tags.
* ``json`` renders ``{"session": SessionSummary, "analyses": Analysis[]}`` — all
  analyses oldest → newest, or just the one named by ``analysis_id``.
"""

from __future__ import annotations

import json
from datetime import UTC, datetime
from typing import Literal

from ava_api.db import models as m
from ava_api.schemas import sessions as s
from ava_api.services.serializers import analysis_out, session_summary

ExportFormat = Literal["txt", "md", "json"]

MEDIA_TYPES: dict[str, str] = {
    "txt": "text/plain; charset=utf-8",
    "md": "text/markdown; charset=utf-8",
    "json": "application/json",
}

_L: dict[str, dict[str, str]] = {
    "ar": {
        "session": "الجلسة",
        "created": "تاريخ الإنشاء",
        "analysis": "التحليل",
        "provider": "المزوّد",
        "summary": "الملخص",
        "text": "النص المستخرج",
        "fields": "الحقول",
        "objects": "العناصر",
        "tags": "الوسوم",
        "warnings": "ملاحظات",
        "none": "لا يوجد تحليل مكتمل بعد.",
        "failed": "فشل التحليل",
        "basic": "وضع أساسي — لا يوجد نموذج رؤية مهيأ",
        "demo": "عرض توضيحي — بيانات توضيحية غير مستخرجة من الصورة",
        "kind.describe": "وصف",
        "kind.ocr": "استخراج النص",
        "kind.document": "مستند",
    },
    "en": {
        "session": "Session",
        "created": "Created",
        "analysis": "Analysis",
        "provider": "Provider",
        "summary": "Summary",
        "text": "Extracted text",
        "fields": "Fields",
        "objects": "Objects",
        "tags": "Tags",
        "warnings": "Notes",
        "none": "No completed analysis yet.",
        "failed": "Analysis failed",
        "basic": "BASIC mode — no vision model configured",
        "demo": "DEMO — illustrative data, not derived from this image",
        "kind.describe": "Description",
        "kind.ocr": "Text extraction",
        "kind.document": "Document",
    },
}


def pick_analysis(analyses: list[m.Analysis], analysis_id: object | None) -> m.Analysis | None:
    if analysis_id is not None:
        return next((a for a in analyses if a.id == analysis_id), None)
    completed = [a for a in analyses if a.status == "completed"]
    return completed[-1] if completed else None


def filename(session: m.Session, fmt: ExportFormat) -> str:
    return f"ava-session-{session.id.hex[:8]}.{fmt}"


def render(
    fmt: ExportFormat,
    session: m.Session,
    analyses: list[m.Analysis],
    message_count: int,
    analysis_id: object | None,
) -> str:
    if fmt == "json":
        chosen = [a for a in analyses if analysis_id is None or a.id == analysis_id]
        doc = {
            "exported_at": datetime.now(UTC).isoformat(timespec="seconds").replace("+00:00", "Z"),
            "session": session_summary(session, len(analyses), message_count).model_dump(
                mode="json"
            ),
            "analyses": [analysis_out(a).model_dump(mode="json") for a in chosen],
        }
        return json.dumps(doc, ensure_ascii=False, indent=2) + "\n"
    analysis = pick_analysis(analyses, analysis_id)
    out = analysis_out(analysis) if analysis else None
    lang = out.language if out else session.language
    return _render_text(fmt, session, out, _L.get(lang, _L["en"]))


def _render_text(
    fmt: ExportFormat, session: m.Session, a: s.Analysis | None, t: dict[str, str]
) -> str:
    md = fmt == "md"
    lines: list[str] = []

    def heading(text: str, level: int = 2) -> None:
        if lines:
            lines.append("")
        if md:
            lines.append(f"{'#' * level} {text}")
        else:
            lines.append(text)
            lines.append(("=" if level == 1 else "-") * max(len(text), 3))

    def bullet(text: str) -> None:
        lines.append(f"- {text}" if md else f"  • {text}")

    heading(session.title, 1)
    lines.append(f"{t['created']}: {session.created_at.astimezone(UTC):%Y-%m-%d %H:%M} UTC")
    if a is None:
        lines.append("")
        lines.append(t["none"])
        return "\n".join(lines) + "\n"

    kind_label = t.get(f"kind.{a.kind}", a.kind)
    model = f" · {a.provider.model}" if a.provider.model else ""
    lines.append(f"{t['analysis']}: {kind_label}")
    lines.append(f"{t['provider']}: {a.provider.provider}{model} ({a.provider.mode})")
    if a.provider.mode in ("basic", "demo"):
        stamp = t[a.provider.mode]
        lines.append(f"**{stamp}**" if md else f"[{stamp}]")

    if a.status == "failed" or a.result is None:
        lines.append("")
        lines.append(f"{t['failed']}: {a.error.message if a.error else ''}".rstrip(": "))
        return "\n".join(lines) + "\n"

    r = a.result
    if r.summary:
        heading(t["summary"])
        lines.append(r.summary)
    if r.full_text:
        heading(t["text"])
        if md:
            lines.append("```text")
            lines.append(r.full_text.replace("```", "ˋˋˋ"))
            lines.append("```")
        else:
            lines.append(r.full_text)
    if r.document and r.document.fields:
        heading(t["fields"])
        for f in r.document.fields:
            bullet(f"{f.key}: {f.value}")
    if r.objects:
        heading(t["objects"])
        for o in r.objects:
            conf = f" ({o.confidence:.0%})" if o.confidence is not None else ""
            bullet(f"{o.label}{conf}")
    if r.tags:
        heading(t["tags"])
        lines.append(", ".join(r.tags))
    if r.warnings:
        heading(t["warnings"])
        for w in r.warnings:
            bullet(w)
    return "\n".join(lines) + "\n"
