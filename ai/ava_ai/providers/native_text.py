"""Text taken from a PDF's embedded text layer (exact, no OCR, no model)."""

from __future__ import annotations

from ava_ai.contracts import PreparedImage, ProviderRef, TextBlock
from ava_ai.providers.base import OCRPage, OCRResult
from ava_ai.text_utils import clean_ocr_text, detect_language

NATIVE_TEXT_REF = ProviderRef(provider="pdf_text_layer", model=None, mode="basic")


def page_native_text(image: PreparedImage, index: int) -> str | None:
    if index < len(image.native_text) and image.native_text[index].strip():
        return image.native_text[index]
    return None


def native_text_blocks(text: str, *, first_index: int) -> list[TextBlock]:
    lines = [line for line in (clean_ocr_text(raw) for raw in text.splitlines()) if line]
    return [
        TextBlock(
            text=line,
            confidence=None,
            box=None,
            language=detect_language(line),
            line_index=first_index + i,
        )
        for i, line in enumerate(lines)
    ]


def native_text_result(image: PreparedImage) -> OCRResult | None:
    """An `OCRResult` built only from the text layer, if *every* page has one."""
    n_pages = 1 + len(image.extra_pages)
    if any(page_native_text(image, i) is None for i in range(n_pages)):
        return None
    blocks: list[TextBlock] = []
    pages: list[OCRPage] = []
    chunks: list[str] = []
    for i in range(n_pages):
        page_blocks = native_text_blocks(page_native_text(image, i) or "", first_index=len(blocks))
        blocks.extend(page_blocks)
        pages.append(OCRPage(i, "native_text", len(page_blocks), None))
        if page_blocks:
            chunks.append("\n".join(b.text for b in page_blocks))
    return OCRResult(
        text_blocks=blocks,
        full_text="\n\n".join(chunks) or None,
        mean_confidence=None,
        pages=pages,
        languages_used=None,
    )
