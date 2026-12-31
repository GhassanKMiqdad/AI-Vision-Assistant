"""Page-aware OCR and honest visual scope for multi-page documents."""

from __future__ import annotations

import io

from PIL import Image

from ava_ai.contracts import AnalysisKind, PreparedImage
from ava_ai.evaluation.synth import render_lines
from ava_ai.orchestrator import Orchestrator
from ava_ai.providers.vision_basic import BasicVisionProvider

from .conftest import requires_tesseract
from .test_orchestrator_and_honesty import FakeOCR, FakeVLM


def _png(lines: list[str]) -> bytes:
    buf = io.BytesIO()
    render_lines(lines, font_kind="latin", font_size=34).convert("RGB").save(buf, "PNG")
    return buf.getvalue()


def _two_pages() -> PreparedImage:
    p1, p2 = _png(["First page heading", "Alpha line"]), _png(["Second page heading", "Beta line"])
    img = Image.open(io.BytesIO(p1))
    return PreparedImage(
        data=p1,
        mime_type="image/png",
        width=img.width,
        height=img.height,
        extra_pages=(p2,),
        native_text=("", ""),
    )


@requires_tesseract
async def test_text_blocks_carry_their_page_and_boxes_on_every_page() -> None:
    from ava_ai.orchestrator import build_ocr_provider
    from ava_ai.settings import AISettings

    res = await build_ocr_provider(AISettings()).extract(_two_pages(), language="en")
    pages = {b.page for b in res.text_blocks}
    assert pages == {1, 2}
    second = [b for b in res.text_blocks if b.page == 2]
    assert any("Second" in b.text for b in second)
    assert all(b.box is not None for b in second)  # boxes relative to page 2


async def test_live_vision_on_pdf_reports_page_one_only() -> None:
    orch = Orchestrator(vision=FakeVLM(), ocr=FakeOCR(["a"]))
    out = await orch.analyse(AnalysisKind.DESCRIBE, _two_pages(), language="en")
    assert out.result.visual_pages == [1]
    assert any("page 1 only" in w for w in out.result.warnings)


async def test_basic_mode_claims_no_visual_pages() -> None:
    orch = Orchestrator(vision=BasicVisionProvider(), ocr=FakeOCR(["a"]))
    out = await orch.analyse(AnalysisKind.DESCRIBE, _two_pages(), language="ar")
    assert out.result.visual_pages == []
    assert out.result.text_pages == [1]  # FakeOCR reports one page
