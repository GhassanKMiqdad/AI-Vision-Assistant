"""Pipelines with fake providers + the honesty contract (basic/demo never pretend)."""

from __future__ import annotations

import pydantic
import pytest

from ava_ai.contracts import (
    AnalysisKind,
    AnswerContext,
    PreparedImage,
    ProviderRef,
    ProviderStatus,
    ProviderUnavailable,
    TextBlock,
)
from ava_ai.orchestrator import Orchestrator, build_orchestrator
from ava_ai.providers.base import DescribeContext, NullOCR, OCRPage, OCRResult, VisionDescription
from ava_ai.providers.vision_basic import BasicVisionProvider
from ava_ai.providers.vision_demo import DemoVisionProvider
from ava_ai.settings import AISettings


class FakeOCR:
    ref = ProviderRef(provider="fake-ocr", model="v1", mode="live")

    def __init__(self, lines: list[str], conf: float = 0.9) -> None:
        self.lines = lines
        self.conf = conf

    def status(self) -> ProviderStatus:
        return ProviderStatus(provider="fake-ocr", model="v1", mode="live", languages=["ar", "en"])

    async def extract(self, image: PreparedImage, *, language) -> OCRResult:
        blocks = [
            TextBlock(text=t, confidence=self.conf, box=None, language="en", line_index=i)
            for i, t in enumerate(self.lines)
        ]
        return OCRResult(
            text_blocks=blocks,
            full_text="\n".join(self.lines) or None,
            mean_confidence=self.conf if self.lines else None,
            pages=[
                OCRPage(index=0, source="ocr", line_count=len(blocks), mean_confidence=self.conf)
            ],
            languages_used="eng",
        )


class FakeVLM:
    ref = ProviderRef(provider="fake-vlm", model="m", mode="live")

    def __init__(self) -> None:
        self.answers: list[str] = []

    def status(self) -> ProviderStatus:
        return ProviderStatus(provider="fake-vlm", model="m", mode="live", languages=["ar", "en"])

    async def describe(self, image, *, language, context: DescribeContext) -> VisionDescription:
        return VisionDescription(summary=f"live summary ({language})", tags=["t"])

    async def answer(self, image, *, question, context, language) -> str:
        self.answers.append(question)
        return "live answer"


def _basic_orch(lines: list[str] | None = None) -> Orchestrator:
    return Orchestrator(vision=BasicVisionProvider(), ocr=FakeOCR(lines or []))


async def test_basic_describe_is_honest(solid_image) -> None:
    out = await _basic_orch().analyse(AnalysisKind.DESCRIBE, solid_image, language="en")
    assert out.provider.mode == "basic"
    assert out.result.objects == []
    assert out.result.summary and "no vision model" in out.result.summary.lower()
    assert any("vision model" in w.lower() for w in out.result.warnings)
    assert out.result.measurements.width == 640


async def test_basic_describe_arabic_is_honest(solid_image) -> None:
    out = await _basic_orch().analyse(AnalysisKind.DESCRIBE, solid_image, language="ar")
    assert out.result.summary and "نموذج" in out.result.summary
    assert out.result.objects == []


async def test_basic_answer_quotes_text_but_never_claims_sight(solid_image) -> None:
    ctx = AnswerContext(full_text="Total: 125.50 SAR")
    out = await _basic_orch().answer(
        solid_image, question="What does the text say?", context=ctx, language="en"
    )
    assert out.provider.mode == "basic"
    assert "125.50" in out.content
    assert "no vision model" in out.content.lower()


async def test_live_vlm_is_used_and_stamped(solid_image) -> None:
    vlm = FakeVLM()
    orch = Orchestrator(vision=vlm, ocr=FakeOCR(["hello"]))
    out = await orch.analyse(AnalysisKind.DESCRIBE, solid_image, language="ar")
    assert out.provider.provider == "fake-vlm" and out.provider.mode == "live"
    assert out.result.summary == "live summary (ar)"
    assert out.result.full_text == "hello"  # OCR enriches describe
    ans = await orch.answer(solid_image, question="Q?", context=AnswerContext(), language="en")
    assert ans.content == "live answer" and ans.provider.mode == "live"
    assert ans.duration_ms >= 0


async def test_ocr_pipeline_and_low_confidence_warning(solid_image) -> None:
    orch = Orchestrator(vision=BasicVisionProvider(), ocr=FakeOCR(["a", "b"], conf=0.3))
    out = await orch.analyse(AnalysisKind.OCR, solid_image, language="en")
    assert out.provider.provider == "fake-ocr"
    assert [b.text for b in out.result.text_blocks] == ["a", "b"]
    assert out.result.quality.ocr_mean_confidence == pytest.approx(0.3)
    assert out.result.warnings, "low OCR confidence must be surfaced"


async def test_document_pipeline_extracts_fields(solid_image) -> None:
    orch = Orchestrator(vision=BasicVisionProvider(), ocr=FakeOCR(["Invoice", "Total: 99.00 USD"]))
    out = await orch.analyse(AnalysisKind.DOCUMENT, solid_image, language="en")
    assert out.result.document is not None
    assert out.result.document.doc_type == "invoice"
    assert any(f.kind == "amount" for f in out.result.document.fields)


async def test_ocr_unavailable_raises(solid_image) -> None:
    orch = Orchestrator(vision=BasicVisionProvider(), ocr=NullOCR())
    with pytest.raises(ProviderUnavailable):
        await orch.analyse(AnalysisKind.OCR, solid_image, language="en")


def test_capabilities_default_build() -> None:
    caps = build_orchestrator(AISettings()).capabilities()
    assert caps.vision.mode == "basic"
    assert caps.detection.mode == "unavailable"


def test_demo_requires_explicit_opt_in() -> None:
    with pytest.raises(pydantic.ValidationError):
        AISettings(vision_provider="demo", demo_mode=False)
    with pytest.raises(ProviderUnavailable):
        DemoVisionProvider(enabled=False)


async def test_demo_labels_itself(solid_image) -> None:
    orch = build_orchestrator(AISettings(vision_provider="demo", demo_mode=True))
    out = await orch.analyse(AnalysisKind.DESCRIBE, solid_image, language="en")
    assert out.provider.mode == "demo"
    assert out.result.summary and "demo" in out.result.summary.lower()


def test_settings_from_env() -> None:
    s = AISettings.from_env(
        {"AVA_VISION_PROVIDER": "ollama", "AVA_VISION_TIMEOUT_S": "12", "AVA_DEMO_MODE": "false"}
    )
    assert s.vision_provider == "ollama"
    assert s.resolved_vision_base_url == "http://localhost:11434"
    assert s.resolved_vision_model
    assert s.vision_timeout_s == 12
    with pytest.raises(ValueError):
        AISettings.from_env({"AVA_DEMO_MODE": "maybe"})


def test_live_provider_capability_note_does_not_probe_network() -> None:
    caps = build_orchestrator(
        AISettings(vision_provider="ollama", vision_base_url="http://127.0.0.1:9")
    ).capabilities()
    assert caps.vision.mode == "live"
    assert caps.vision.provider == "ollama"
