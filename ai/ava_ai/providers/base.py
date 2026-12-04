"""Provider protocols and the provider-level result types.

A provider wraps exactly one engine (a VLM endpoint, an OCR engine, a detector). Each
exposes `status()` (cheap, no network) and a `ref` used to stamp provenance on results.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Protocol, runtime_checkable

from ava_ai.contracts import (
    AnswerContext,
    DetectedObject,
    ImageMeasurements,
    Language,
    PreparedImage,
    ProviderRef,
    ProviderStatus,
    ProviderUnavailable,
    TextBlock,
)

# --------------------------------------------------------------------------- #
# Result types
# --------------------------------------------------------------------------- #


@dataclass(frozen=True, slots=True)
class DescribeContext:
    """Facts already measured by the engine that a describer may use.

    Live VLMs receive `ocr_text` as *data* to help with signs and labels; the basic
    provider builds its whole report from these values.
    """

    measurements: ImageMeasurements
    ocr_ran: bool = False  # False when OCR was unavailable/failed (text unknown)
    ocr_text: str | None = None
    ocr_line_count: int = 0
    ocr_language: str | None = None
    low_light: bool = False
    blurry: bool = False


@dataclass(frozen=True, slots=True)
class VisionDescription:
    summary: str
    objects: list[DetectedObject] = field(default_factory=list)
    tags: list[str] = field(default_factory=list)


@dataclass(frozen=True, slots=True)
class OCRPage:
    index: int
    source: str  # "ocr" | "native_text" | "ocr+native_text" (hybrid page)
    line_count: int
    mean_confidence: float | None


@dataclass(frozen=True, slots=True)
class OCRResult:
    text_blocks: list[TextBlock]
    full_text: str | None
    # Mean of per-line OCR confidences (0..1) over OCR'd pages; None if nothing OCR'd.
    mean_confidence: float | None
    pages: list[OCRPage] = field(default_factory=list)
    # The Tesseract language string actually used, e.g. "ara+eng".
    languages_used: str | None = None

    @property
    def used_ocr(self) -> bool:
        return any(p.source.startswith("ocr") for p in self.pages)

    @property
    def native_pages(self) -> list[int]:
        return [p.index for p in self.pages if p.source == "native_text"]


# --------------------------------------------------------------------------- #
# Protocols
# --------------------------------------------------------------------------- #


@runtime_checkable
class VisionLanguageProvider(Protocol):
    @property
    def ref(self) -> ProviderRef: ...

    def status(self) -> ProviderStatus: ...

    async def describe(
        self, image: PreparedImage, *, language: Language, context: DescribeContext
    ) -> VisionDescription: ...

    async def answer(
        self,
        image: PreparedImage,
        *,
        question: str,
        context: AnswerContext,
        language: Language,
    ) -> str: ...


@runtime_checkable
class OCRProvider(Protocol):
    @property
    def ref(self) -> ProviderRef: ...

    def status(self) -> ProviderStatus: ...

    async def extract(self, image: PreparedImage, *, language: Language) -> OCRResult: ...


@runtime_checkable
class ObjectDetector(Protocol):
    def status(self) -> ProviderStatus: ...

    async def detect(self, image: PreparedImage) -> list[DetectedObject]: ...


# --------------------------------------------------------------------------- #
# Null implementations
# --------------------------------------------------------------------------- #


class NullDetector:
    """No object detector in the MVP. Reports `unavailable` and refuses to run."""

    def status(self) -> ProviderStatus:
        return ProviderStatus(
            provider="none",
            model=None,
            mode="unavailable",
            languages=[],
            note="No object detector is configured; object boxes come only from a vision model.",
        )

    async def detect(self, image: PreparedImage) -> list[DetectedObject]:
        raise ProviderUnavailable("No object detector is configured.", provider="none")


class NullOCR:
    """OCR disabled by configuration (`AVA_OCR_PROVIDER=none`)."""

    ref = ProviderRef(provider="none", model=None, mode="basic")

    def __init__(self, note: str = "OCR is disabled by configuration.") -> None:
        self._note = note

    def status(self) -> ProviderStatus:
        return ProviderStatus(
            provider="none", model=None, mode="unavailable", languages=[], note=self._note
        )

    async def extract(self, image: PreparedImage, *, language: Language) -> OCRResult:
        raise ProviderUnavailable("Text recognition is not available.", provider="none")
