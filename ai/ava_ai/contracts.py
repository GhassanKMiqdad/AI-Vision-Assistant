"""Stable contracts between the AI engine (`ava_ai`) and the product (`ava_api`).

Everything the API needs from the AI layer goes through these types and the
`Orchestrator` facade in `ava_ai.orchestrator`. Business logic must never import a
concrete provider directly — that is what makes models replaceable.

Honesty contract (see docs/architecture/API_SPECIFICATION.md §2):
  * mode="live"   — a real model processed the input.
  * mode="basic"  — no model; deterministic measurements only.
  * mode="demo"   — fixed illustrative data, never derived from the input. Opt-in only.
Providers MUST NOT return mode="live" unless a model actually produced the output.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from datetime import datetime
from enum import StrEnum
from typing import Literal, Protocol, runtime_checkable

from pydantic import BaseModel, ConfigDict, Field

Language = Literal["ar", "en"]
ProviderMode = Literal["live", "basic", "demo"]
CapabilityMode = Literal["live", "basic", "demo", "unavailable"]


class AnalysisKind(StrEnum):
    DESCRIBE = "describe"
    OCR = "ocr"
    DOCUMENT = "document"


# --------------------------------------------------------------------------- #
# Output models (serialised into the API as-is)
# --------------------------------------------------------------------------- #


class _Model(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=False)


class Box(_Model):
    """Normalised (0..1) box, origin top-left of the *preview* image."""

    x: float = Field(ge=0, le=1)
    y: float = Field(ge=0, le=1)
    w: float = Field(ge=0, le=1)
    h: float = Field(ge=0, le=1)


class DetectedObject(_Model):
    label: str
    confidence: float | None = Field(default=None, ge=0, le=1)
    box: Box | None = None
    source: Literal["vlm", "detector"]


class TextBlock(_Model):
    text: str
    confidence: float | None = Field(default=None, ge=0, le=1)
    box: Box | None = None
    language: Literal["ar", "en", "mixed"] | None = None
    line_index: int = Field(ge=0)
    # 1-based page this line belongs to; `box` is relative to THAT page's image.
    page: int = Field(default=1, ge=1)


class DocumentField(_Model):
    key: str
    value: str
    kind: Literal["date", "amount", "email", "phone", "url", "number", "text"]
    confidence: float | None = Field(default=None, ge=0, le=1)


class DocumentStructure(_Model):
    doc_type: str | None = None
    fields: list[DocumentField] = Field(default_factory=list)
    pages: int = 1


class DominantColor(_Model):
    hex: str = Field(pattern=r"^#[0-9A-F]{6}$")
    ratio: float = Field(ge=0, le=1)


class ImageMeasurements(_Model):
    width: int
    height: int
    aspect_ratio: float
    mean_brightness: float = Field(ge=0, le=1)
    contrast: float = Field(ge=0, le=1)
    sharpness: float | None = Field(default=None, ge=0, le=1)
    dominant_colors: list[DominantColor] = Field(default_factory=list, max_length=5)
    orientation: Literal["landscape", "portrait", "square"]


class QualityReport(_Model):
    ocr_mean_confidence: float | None = Field(default=None, ge=0, le=1)
    low_light: bool = False
    blurry: bool = False
    low_resolution: bool = False
    notes: list[str] = Field(default_factory=list)


class AnalysisResult(_Model):
    summary: str | None = None
    objects: list[DetectedObject] = Field(default_factory=list)
    text_blocks: list[TextBlock] = Field(default_factory=list)
    full_text: str | None = None
    document: DocumentStructure | None = None
    tags: list[str] = Field(default_factory=list)
    measurements: ImageMeasurements
    quality: QualityReport = Field(default_factory=QualityReport)
    warnings: list[str] = Field(default_factory=list)
    # Scope honesty for multi-page documents (1-based page numbers):
    # pages whose IMAGE a vision model actually saw, and pages whose TEXT was read.
    visual_pages: list[int] = Field(default_factory=list)
    text_pages: list[int] = Field(default_factory=list)


class ProviderRef(_Model):
    """Provenance stamped on every analysis and assistant message."""

    provider: str
    model: str | None = None
    mode: ProviderMode


class ProviderStatus(_Model):
    provider: str
    model: str | None = None
    # The CONFIGURED mode. A remote provider configured as "live" is only known to work
    # when `verified` is True (see below).
    mode: CapabilityMode
    languages: list[Language] = Field(default_factory=list)
    note: str | None = None
    # Remote providers only: None = configured but not yet verified; True = the latest
    # request or probe succeeded; False = it failed. `checked_at` = when (UTC).
    verified: bool | None = None
    checked_at: datetime | None = None


class CapabilitiesReport(_Model):
    vision: ProviderStatus
    ocr: ProviderStatus
    detection: ProviderStatus


# --------------------------------------------------------------------------- #
# Inputs
# --------------------------------------------------------------------------- #


@dataclass(frozen=True, slots=True)
class PreparedImage:
    """A validated, EXIF-stripped, orientation-corrected raster ready for models.

    Produced by `ava_ai.preprocessing.prepare_image` (or by the API's ingest step,
    which uses the same function). `data` is the encoded preview (JPEG/PNG/WEBP).
    """

    data: bytes
    mime_type: str
    width: int
    height: int
    # Extra pages for multi-page documents (PDF), already rasterised, in order.
    extra_pages: tuple[bytes, ...] = ()
    # Native text layer extracted from a PDF, if any (per page, in order).
    native_text: tuple[str, ...] = ()


@dataclass(frozen=True, slots=True)
class ChatTurn:
    role: Literal["user", "assistant"]
    content: str


@dataclass(frozen=True, slots=True)
class AnswerContext:
    """Grounding the assistant may quote: the latest completed analysis, if any."""

    summary: str | None = None
    full_text: str | None = None
    measurements: ImageMeasurements | None = None
    history: tuple[ChatTurn, ...] = field(default_factory=tuple)


@dataclass(frozen=True, slots=True)
class AnalysisOutcome:
    result: AnalysisResult
    provider: ProviderRef
    duration_ms: int


@dataclass(frozen=True, slots=True)
class AnswerOutcome:
    content: str
    provider: ProviderRef
    duration_ms: int


# --------------------------------------------------------------------------- #
# Errors — the API maps these to 503 / 502 / 504 / 422.
# --------------------------------------------------------------------------- #


class AIError(Exception):
    """Base class. `message` is safe to show users; never include secrets."""

    code = "provider_error"

    def __init__(self, message: str, *, provider: str | None = None) -> None:
        super().__init__(message)
        self.message = message
        self.provider = provider


class ProviderUnavailable(AIError):
    code = "provider_unavailable"


class ProviderFailed(AIError):
    code = "provider_error"


class ProviderTimeout(AIError):
    code = "provider_timeout"


class InvalidInput(AIError):
    code = "invalid_image"


# --------------------------------------------------------------------------- #
# Facade protocol the API depends on (implemented by ava_ai.orchestrator.Orchestrator)
# --------------------------------------------------------------------------- #


@runtime_checkable
class AnalysisEngine(Protocol):
    def capabilities(self) -> CapabilitiesReport: ...

    async def analyse(
        self, kind: AnalysisKind, image: PreparedImage, *, language: Language
    ) -> AnalysisOutcome: ...

    async def answer(
        self,
        image: PreparedImage,
        *,
        question: str,
        context: AnswerContext,
        language: Language,
    ) -> AnswerOutcome: ...
