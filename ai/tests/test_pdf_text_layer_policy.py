"""PDF text-layer coverage policy (R05): a sparse text layer must not hide scanned text."""

from __future__ import annotations

import io

from PIL import Image

from ava_ai.contracts import PreparedImage
from ava_ai.evaluation.synth import render_lines
from ava_ai.providers.ocr_tesseract import (
    TesseractOCR,
    missing_native_lines,
    native_text_sufficient,
)

from .conftest import requires_arabic_render, requires_tesseract

BODY = ["Quarterly maintenance report", "Pump station inspected on site", "Replace valve seal soon"]
LONG_BODY = [
    *BODY,
    "Pressure readings were normal",
    "Next visit planned for March",
    "Signed by the field team",
]


def _png(lines: list[str], kind: str = "latin") -> bytes:
    buf = io.BytesIO()
    render_lines(lines, font_kind=kind, font_size=34).convert("RGB").save(buf, "PNG")  # type: ignore[arg-type]
    return buf.getvalue()


def _doc(pages: list[bytes], native: list[str]) -> PreparedImage:
    first = Image.open(io.BytesIO(pages[0]))
    return PreparedImage(
        data=pages[0],
        mime_type="image/png",
        width=first.width,
        height=first.height,
        extra_pages=tuple(pages[1:]),
        native_text=tuple(native),
    )


def _ocr() -> TesseractOCR:
    from ava_ai.orchestrator import build_ocr_provider
    from ava_ai.settings import AISettings

    provider = build_ocr_provider(AISettings())
    assert isinstance(provider, TesseractOCR)
    return provider


def test_sparse_layer_is_not_sufficient() -> None:
    page = Image.open(io.BytesIO(_png([*BODY, "Page 1"])))
    assert native_text_sufficient("Page 1", page) is False
    assert native_text_sufficient("\n".join([*BODY, "Page 1"]), page) is True


def test_missing_lines_skip_duplicates_and_near_duplicates() -> None:
    ocr = ["Quarterly maintenance report", "Pump statlon inspected on site"]  # OCR typo
    native = "Quarterly maintenance report\nPump station inspected on site\nRef: AX-77 confidential"
    assert missing_native_lines(native, ocr) == ["Ref: AX-77 confidential"]


@requires_tesseract
async def test_native_only_page_uses_exact_text_layer() -> None:
    native = "\n".join(BODY)
    res = await _ocr().extract(_doc([_png(BODY)], [native]), language="en")
    assert [p.source for p in res.pages] == ["native_text"]
    assert res.full_text == native


@requires_tesseract
async def test_raster_only_page_is_ocred() -> None:
    res = await _ocr().extract(_doc([_png(BODY)], [""]), language="en")
    assert [p.source for p in res.pages] == ["ocr"]
    assert "maintenance" in (res.full_text or "")


@requires_tesseract
async def test_sparse_layer_page_number_does_not_hide_scanned_body() -> None:
    res = await _ocr().extract(_doc([_png([*BODY, "Page 1"])], ["Page 1"]), language="en")
    text = res.full_text or ""
    assert res.pages[0].source.startswith("ocr")
    assert "Pump station" in text and "valve" in text  # the scanned body is visible
    assert text.count("Page 1") == 1  # no duplicate from the text layer


@requires_tesseract
async def test_hybrid_page_keeps_layer_only_lines_once() -> None:
    # Text layer: a typed header the raster also shows + a line NOT visible in the raster
    native = "Quarterly maintenance report\nInternal ref AX-77"
    res = await _ocr().extract(_doc([_png(LONG_BODY)], [native]), language="en")
    text = res.full_text or ""
    assert res.pages[0].source == "ocr+native_text"
    assert text.count("Quarterly maintenance report") == 1
    assert text.rstrip().endswith("Internal ref AX-77")
    assert "Replace valve seal" in text


@requires_tesseract
async def test_mixed_pages_each_follow_the_policy() -> None:
    pages = [_png(BODY), _png(["Second page scanned", "No text layer here"])]
    res = await _ocr().extract(_doc(pages, ["\n".join(BODY), ""]), language="en")
    assert [p.source for p in res.pages] == ["native_text", "ocr"]
    assert "Second page" in (res.full_text or "")


@requires_tesseract
@requires_arabic_render
async def test_arabic_text_layer_is_kept_exactly() -> None:
    lines = ["تقرير الصيانة الفصلي", "تم فحص محطة الضخ في الموقع", "يجب استبدال حشوة الصمام قريبا"]
    native = "\n".join(lines)
    res = await _ocr().extract(_doc([_png(lines, "arabic")], [native]), language="ar")
    assert res.pages[0].source == "native_text"
    assert res.full_text == native
