"""Real Tesseract OCR — no mocks. Skipped only if the binary is absent."""

from __future__ import annotations

from ava_ai.evaluation.metrics import cer
from ava_ai.providers.ocr_tesseract import TesseractOCR
from ava_ai.settings import AISettings

from .conftest import requires_arabic_render, requires_tesseract, save_ocr_artifact, text_image


def _ocr() -> TesseractOCR:
    from ava_ai.orchestrator import build_ocr_provider

    provider = build_ocr_provider(AISettings())
    assert isinstance(provider, TesseractOCR)
    return provider


@requires_tesseract
def test_status_reports_live_with_both_languages() -> None:
    status = _ocr().status()
    assert status.mode == "live"
    assert set(status.languages) == {"ar", "en"}
    assert "tesseract" in (status.model or "")


@requires_tesseract
async def test_english_text_is_extracted_accurately() -> None:
    truth = ["Total amount due", "Invoice number 48213"]
    image = text_image(truth)
    result = await _ocr().extract(image, language="en")
    save_ocr_artifact("english_lines", image, result.full_text)
    assert result.full_text is not None
    assert cer("\n".join(truth), result.full_text.replace("\n\n", "\n")) < 0.1
    assert result.mean_confidence is not None and result.mean_confidence > 0.6
    assert all(b.box is not None for b in result.text_blocks)
    for b in result.text_blocks:
        assert b.box is not None
        assert 0 <= b.box.x <= 1 and 0 <= b.box.y <= 1
        assert b.language == "en"
    assert [b.line_index for b in result.text_blocks] == sorted(
        b.line_index for b in result.text_blocks
    )


@requires_tesseract
@requires_arabic_render
async def test_arabic_text_is_extracted_in_logical_order() -> None:
    truth = ["مرحبا بكم في المكتبة", "الفاتورة رقم ١٢"]
    image = text_image(truth, kind="arabic")
    result = await _ocr().extract(image, language="ar")
    save_ocr_artifact("arabic_lines", image, result.full_text)
    assert result.full_text is not None
    text = result.full_text
    # Logical (reading) order: the first word of the first line comes first.
    assert text.index("مرحبا") < text.index("المكتبة")
    assert cer("\n".join(truth), text.replace("\n\n", "\n")) < 0.25
    assert result.text_blocks[0].language in {"ar", "mixed"}


@requires_tesseract
async def test_blank_image_yields_no_text(solid_image) -> None:
    result = await _ocr().extract(solid_image, language="en")
    assert result.text_blocks == []
    assert not result.full_text
