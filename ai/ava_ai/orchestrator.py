"""The engine facade the API depends on (`contracts.AnalysisEngine`).

Pipelines
---------
describe   measurements -> OCR (if available; not in demo mode) -> vision provider
           (live VLM, demo, or the model-free basic report). Provenance = vision provider.
ocr        measurements -> OCR provider (or the PDF text layer) -> text blocks + summary.
           Provenance = OCR provider; `pdf_text_layer`/basic when no page needed OCR.
document   the ocr pipeline -> heuristic field extraction + document type.

Every result carries real measurements, a quality report and localised warnings about
its limitations. Logs carry timings, counts and provenance — never image bytes,
extracted text, questions or answers.
"""

from __future__ import annotations

import asyncio
import logging
import time

from ava_ai.contracts import (
    AIError,
    AnalysisKind,
    AnalysisOutcome,
    AnalysisResult,
    AnswerContext,
    AnswerOutcome,
    CapabilitiesReport,
    ImageMeasurements,
    InvalidInput,
    Language,
    PreparedImage,
    ProviderRef,
    ProviderUnavailable,
    QualityReport,
)
from ava_ai.documents.structure import extract_structure
from ava_ai.i18n import DOC_TYPE_NAMES, language_phrase, t
from ava_ai.measure import assess_quality, measure_image
from ava_ai.providers.base import (
    DescribeContext,
    NullDetector,
    NullOCR,
    ObjectDetector,
    OCRProvider,
    OCRResult,
    VisionLanguageProvider,
)
from ava_ai.providers.native_text import NATIVE_TEXT_REF, native_text_result
from ava_ai.providers.vision_basic import BasicVisionProvider
from ava_ai.settings import AISettings
from ava_ai.text_utils import dominant_language

logger = logging.getLogger(__name__)

OCR_LOW_CONFIDENCE = 0.6
DOC_TYPE_MIN_CONFIDENCE = 0.5


def _quality_warnings(quality: QualityReport, language: Language) -> list[str]:
    warnings: list[str] = []
    if quality.low_light:
        warnings.append(t("warn.low_light", language))
    if quality.blurry:
        warnings.append(t("warn.blurry", language))
    if quality.low_resolution:
        warnings.append(t("warn.low_resolution", language))
    return warnings


def _ocr_warnings(ocr: OCRResult, language: Language) -> list[str]:
    if not ocr.text_blocks:
        return [t("warn.no_text", language)]
    if ocr.mean_confidence is not None and ocr.mean_confidence < OCR_LOW_CONFIDENCE:
        return [
            t("warn.ocr_low_confidence", language, confidence=round(ocr.mean_confidence * 100)),
            t("warn.handwriting", language),
        ]
    return []


def _text_pages(ocr: OCRResult | None) -> list[int]:
    return [p.index + 1 for p in ocr.pages] if ocr else []


def _native_notes(ocr: OCRResult, language: Language) -> list[str]:
    notes = [t("note.native_text", language, page=i + 1) for i in ocr.native_pages]
    notes += [
        t("note.native_merged", language, page=p.index + 1)
        for p in ocr.pages
        if p.source == "ocr+native_text"
    ]
    return notes


class Orchestrator:
    """Selects providers per pipeline and assembles honest `AnalysisResult`s."""

    def __init__(
        self,
        *,
        vision: VisionLanguageProvider,
        ocr: OCRProvider,
        detector: ObjectDetector | None = None,
        basic: BasicVisionProvider | None = None,
    ) -> None:
        self._vision = vision
        self._ocr = ocr
        self._detector: ObjectDetector = detector or NullDetector()
        self._basic = basic or BasicVisionProvider()

    # ------------------------------------------------------------------ status

    @property
    def vision(self) -> VisionLanguageProvider:
        return self._vision

    @property
    def ocr(self) -> OCRProvider:
        return self._ocr

    @property
    def vision_mode(self) -> str:
        return self._vision.status().mode

    def _ocr_live(self) -> bool:
        return self._ocr.status().mode == "live"

    async def refresh_health(self, *, max_age_s: float = 60.0, timeout_s: float = 3.0) -> None:
        """Bounded, cached probe of remote providers before reporting capabilities."""
        probe = getattr(self._vision, "probe", None)
        health = getattr(self._vision, "health", None)
        if probe is not None and health is not None:
            await health.refresh(probe, max_age_s=max_age_s, timeout_s=timeout_s)

    def capabilities(self) -> CapabilitiesReport:
        """What the configured stack can do. No network calls: a configured remote VLM is
        reported `live` with a note that reachability is checked on first use (`probe`)."""
        return CapabilitiesReport(
            vision=self._vision.status(),
            ocr=self._ocr.status(),
            detection=self._detector.status(),
        )

    async def probe(self) -> CapabilitiesReport:
        """Like `capabilities()`, but actively checks a remote VLM (server + model)."""
        report = self.capabilities()
        probe = getattr(self._vision, "probe", None)
        if probe is not None:
            report = report.model_copy(update={"vision": await probe()})
        return report

    async def aclose(self) -> None:
        close = getattr(self._vision, "aclose", None)
        if close is not None:
            await close()

    # ---------------------------------------------------------------- analyse

    async def analyse(
        self, kind: AnalysisKind, image: PreparedImage, *, language: Language
    ) -> AnalysisOutcome:
        started = time.perf_counter()
        kind = AnalysisKind(kind)
        if not image.data:
            raise InvalidInput("The image is empty.")
        measurements = await asyncio.to_thread(measure_image, image.data)
        try:
            if kind is AnalysisKind.DESCRIBE:
                result, ref = await self._describe(image, measurements, language)
            elif kind is AnalysisKind.OCR:
                result, ref = await self._ocr_pipeline(image, measurements, language)
            else:
                result, ref = await self._document(image, measurements, language)
        except AIError as exc:
            logger.warning(
                "analysis_failed",
                extra={
                    "kind": kind.value,
                    "error_code": exc.code,
                    "provider": exc.provider,
                    "duration_ms": int((time.perf_counter() - started) * 1000),
                },
            )
            raise
        duration_ms = int((time.perf_counter() - started) * 1000)
        logger.info(
            "analysis_completed",
            extra={
                "kind": kind.value,
                "language": language,
                "provider": ref.provider,
                "model": ref.model,
                "mode": ref.mode,
                "duration_ms": duration_ms,
                "text_lines": len(result.text_blocks),
                "objects": len(result.objects),
                "pages": 1 + len(image.extra_pages),
                "warnings": len(result.warnings),
            },
        )
        return AnalysisOutcome(result=result, provider=ref, duration_ms=duration_ms)

    async def _extract_text(
        self, image: PreparedImage, language: Language
    ) -> tuple[OCRResult, ProviderRef]:
        """OCR (preferring a PDF text layer per page), or the text layer alone."""
        if self._ocr_live():
            ocr = await self._ocr.extract(image, language=language)
            return ocr, (self._ocr.ref if ocr.used_ocr else NATIVE_TEXT_REF)
        native = native_text_result(image)
        if native is not None:
            return native, NATIVE_TEXT_REF
        raise ProviderUnavailable(
            "Text recognition is not available.", provider=self._ocr.ref.provider
        )

    async def _describe(
        self, image: PreparedImage, m: ImageMeasurements, language: Language
    ) -> tuple[AnalysisResult, ProviderRef]:
        quality = assess_quality(m)
        warnings: list[str] = []
        mode = self.vision_mode

        if mode == "demo":
            # Demo output is never mixed with real OCR; measurements are required by the
            # contract and stay real.
            desc = await self._vision.describe(
                image, language=language, context=DescribeContext(measurements=m)
            )
            warnings.append(t("warn.demo", language))
            warnings.extend(_quality_warnings(quality, language))
            result = AnalysisResult(
                summary=desc.summary,
                objects=desc.objects,
                tags=desc.tags,
                measurements=m,
                quality=quality,
                warnings=warnings,
            )
            return result, self._vision.ref

        ocr: OCRResult | None = None
        if self._ocr_live() or native_text_result(image) is not None:
            try:
                ocr, ocr_ref = await self._extract_text(image, language)
                if ocr_ref.model:
                    quality.notes.append(t("note.text_source", language, model=ocr_ref.model))
            except AIError as exc:
                logger.info("describe_ocr_skipped", extra={"error_code": exc.code})
                warnings.append(t("warn.ocr_failed", language))
        else:
            warnings.append(t("warn.ocr_unavailable", language))

        lines = [b.text for b in ocr.text_blocks] if ocr else []
        context = DescribeContext(
            measurements=m,
            ocr_ran=ocr is not None,
            ocr_text=ocr.full_text if ocr else None,
            ocr_line_count=len(lines),
            ocr_language=dominant_language(lines) if lines else None,
            low_light=quality.low_light,
            blurry=quality.blurry,
        )
        if mode == "live":
            desc = await self._vision.describe(image, language=language, context=context)
            ref = self._vision.ref
        else:
            desc = await self._basic.describe(image, language=language, context=context)
            ref = self._basic.ref
            warnings.insert(0, t("warn.vision_not_configured", language))
        warnings.extend(_quality_warnings(quality, language))
        if ocr is not None:
            quality.ocr_mean_confidence = ocr.mean_confidence
            quality.notes.extend(_native_notes(ocr, language))
            if (
                ocr.text_blocks
                and ocr.mean_confidence is not None
                and ocr.mean_confidence < OCR_LOW_CONFIDENCE
            ):
                warnings.append(
                    t(
                        "warn.ocr_low_confidence",
                        language,
                        confidence=round(ocr.mean_confidence * 100),
                    )
                )
        if m.sharpness is None:
            quality.notes.append(t("note.sharpness_unmeasured", language))
        n_pages = 1 + len(image.extra_pages)
        if mode == "live" and n_pages > 1:
            warnings.append(t("warn.visual_scope", language, pages=n_pages))
        result = AnalysisResult(
            summary=desc.summary,
            objects=desc.objects,
            text_blocks=ocr.text_blocks if ocr else [],
            full_text=ocr.full_text if ocr else None,
            tags=desc.tags,
            measurements=m,
            quality=quality,
            warnings=warnings,
            # Vision providers receive only the first page's image (PreparedImage.data).
            visual_pages=[1] if mode == "live" else [],
            text_pages=_text_pages(ocr),
        )
        return result, ref

    async def _ocr_pipeline(
        self, image: PreparedImage, m: ImageMeasurements, language: Language
    ) -> tuple[AnalysisResult, ProviderRef]:
        ocr, ref = await self._extract_text(image, language)
        quality = assess_quality(m, ocr_mean_confidence=ocr.mean_confidence)
        quality.notes.extend(_native_notes(ocr, language))
        lines = [b.text for b in ocr.text_blocks]
        if lines:
            summary = t(
                "summary.ocr",
                language,
                count=len(lines),
                plural="" if len(lines) == 1 else "s",
                lang_phrase=language_phrase(dominant_language(lines), language),
            )
        else:
            summary = t("summary.ocr_none", language)
        warnings = _quality_warnings(quality, language) + _ocr_warnings(ocr, language)
        result = AnalysisResult(
            summary=summary,
            text_blocks=ocr.text_blocks,
            full_text=ocr.full_text,
            text_pages=_text_pages(ocr),
            measurements=m,
            quality=quality,
            warnings=warnings,
        )
        return result, ref

    async def _document(
        self, image: PreparedImage, m: ImageMeasurements, language: Language
    ) -> tuple[AnalysisResult, ProviderRef]:
        ocr, ref = await self._extract_text(image, language)
        quality = assess_quality(m, ocr_mean_confidence=ocr.mean_confidence)
        quality.notes.extend(_native_notes(ocr, language))
        pages = 1 + len(image.extra_pages)
        structured = await asyncio.to_thread(
            extract_structure,
            [b.text for b in ocr.text_blocks],
            pages=pages,
            confidences=[b.confidence for b in ocr.text_blocks],
        )
        doc = structured.structure
        warnings = _quality_warnings(quality, language) + _ocr_warnings(ocr, language)
        if doc.doc_type and doc.doc_type != "unknown":
            quality.notes.append(
                t(
                    "note.doc_type",
                    language,
                    doc_type=doc.doc_type,
                    confidence=f"{structured.doc_type_confidence:.2f}",
                )
            )
        if ocr.text_blocks and (
            doc.doc_type in (None, "unknown")
            or structured.doc_type_confidence < DOC_TYPE_MIN_CONFIDENCE
        ):
            warnings.append(t("warn.doc_type_uncertain", language))
        if doc.fields:
            warnings.append(t("warn.fields_heuristic", language))
        if doc.doc_type in DOC_TYPE_NAMES:
            doc_phrase = t(
                "summary.document_type", language, doc_type=DOC_TYPE_NAMES[doc.doc_type][language]
            )
        else:
            doc_phrase = t("summary.document_unknown", language)
        summary = t(
            "summary.document", language, doc_phrase=doc_phrase, pages=pages, fields=len(doc.fields)
        )
        result = AnalysisResult(
            summary=summary,
            text_blocks=ocr.text_blocks,
            full_text=ocr.full_text,
            text_pages=_text_pages(ocr),
            document=doc,
            measurements=m,
            quality=quality,
            warnings=warnings,
        )
        return result, ref

    # ----------------------------------------------------------------- answer

    async def answer(
        self,
        image: PreparedImage,
        *,
        question: str,
        context: AnswerContext,
        language: Language,
    ) -> AnswerOutcome:
        started = time.perf_counter()
        question = question.strip()
        if self.vision_mode in ("live", "demo"):
            content = await self._vision.answer(
                image, question=question, context=context, language=language
            )
            ref = self._vision.ref
        else:
            content = await self._basic.answer(
                image, question=question, context=context, language=language
            )
            ref = self._basic.ref
        duration_ms = int((time.perf_counter() - started) * 1000)
        logger.info(
            "answer_completed",
            extra={
                "language": language,
                "provider": ref.provider,
                "model": ref.model,
                "mode": ref.mode,
                "duration_ms": duration_ms,
                "history_turns": len(context.history),
            },
        )
        return AnswerOutcome(content=content, provider=ref, duration_ms=duration_ms)


def build_vision_provider(settings: AISettings) -> VisionLanguageProvider:
    if settings.vision_provider == "ollama":
        from ava_ai.providers.vision_ollama import OllamaVisionProvider

        return OllamaVisionProvider(
            base_url=settings.resolved_vision_base_url or "",
            model=settings.resolved_vision_model or "",
            timeout_s=settings.vision_timeout_s,
            api_key=settings.vision_api_key,
            num_ctx=settings.ollama_num_ctx,
        )
    if settings.vision_provider == "openai_compatible":
        from ava_ai.providers.vision_openai_compatible import OpenAICompatibleVisionProvider

        return OpenAICompatibleVisionProvider(
            base_url=settings.resolved_vision_base_url or "",
            model=settings.resolved_vision_model or "",
            timeout_s=settings.vision_timeout_s,
            api_key=settings.vision_api_key,
        )
    if settings.vision_provider == "demo":
        from ava_ai.providers.vision_demo import DemoVisionProvider

        return DemoVisionProvider(enabled=settings.demo_mode)
    return BasicVisionProvider()


def build_ocr_provider(settings: AISettings) -> OCRProvider:
    if settings.ocr_provider == "tesseract":
        from ava_ai.providers.ocr_tesseract import TesseractOCR

        return TesseractOCR(
            cmd=settings.tesseract_cmd,
            timeout_s=settings.ocr_timeout_s,
            max_concurrency=settings.ocr_max_concurrency,
        )
    return NullOCR()


def build_orchestrator(settings: AISettings | None = None) -> Orchestrator:
    """Build the engine from settings (default: `AISettings.from_env()`)."""
    settings = settings or AISettings.from_env()
    orchestrator = Orchestrator(
        vision=build_vision_provider(settings),
        ocr=build_ocr_provider(settings),
        detector=NullDetector(),
    )
    caps = orchestrator.capabilities()
    logger.info(
        "ai_engine_configured",
        extra={
            "vision_provider": caps.vision.provider,
            "vision_model": caps.vision.model,
            "vision_mode": caps.vision.mode,
            "ocr_provider": caps.ocr.provider,
            "ocr_model": caps.ocr.model,
            "ocr_mode": caps.ocr.mode,
        },
    )
    return orchestrator
