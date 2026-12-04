from __future__ import annotations

import unicodedata
import uuid
from typing import Annotated, Literal

from pydantic import AfterValidator, ConfigDict, Field

from ava_ai.contracts import AnalysisResult, ProviderRef
from ava_api.errors import ErrorBody
from ava_api.schemas.common import APIModel, Language, RequestModel, UTCTimestamp

AnalysisKindLiteral = Literal["describe", "ocr", "document"]
MAX_TAGS = 10
MAX_TAG_CHARS = 32
MAX_TITLE_CHARS = 200


def clean_text(value: str) -> str:
    """NFC-normalise and drop control characters (keeps Arabic, emoji, RTL marks)."""
    value = unicodedata.normalize("NFC", value)
    return "".join(
        ch for ch in value if ch in "\t" or unicodedata.category(ch) not in ("Cc", "Cs")
    ).strip()


def _title(value: str) -> str:
    value = " ".join(clean_text(value).split())
    if not value:
        raise ValueError("title must not be blank")
    return value


def _tags(values: list[str]) -> list[str]:
    seen: list[str] = []
    for raw in values:
        tag = " ".join(clean_text(raw).split())
        if not tag:
            raise ValueError("tags must not be blank")
        if len(tag) > MAX_TAG_CHARS:
            raise ValueError(f"each tag must be at most {MAX_TAG_CHARS} characters")
        if tag not in seen:
            seen.append(tag)
    return seen


def _question(value: str) -> str:
    value = unicodedata.normalize("NFC", value).strip()
    if not value:
        raise ValueError("content must not be blank")
    return value


Title = Annotated[str, Field(min_length=1, max_length=MAX_TITLE_CHARS), AfterValidator(_title)]
Tags = Annotated[list[str], Field(max_length=MAX_TAGS), AfterValidator(_tags)]


class UpdateSessionRequest(RequestModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {"title": "فاتورة الكهرباء", "pinned": True, "tags": ["bills"]}
        }
    )

    title: Title | None = None
    pinned: bool | None = None
    tags: Tags | None = Field(default=None, description="≤10 tags, each ≤32 characters")


class CreateAnalysisRequest(RequestModel):
    model_config = ConfigDict(json_schema_extra={"example": {"kind": "describe", "language": "ar"}})

    kind: AnalysisKindLiteral
    language: Language | None = Field(
        default=None, description="Defaults to the session language, then the user's locale"
    )


class CreateMessageRequest(RequestModel):
    model_config = ConfigDict(
        json_schema_extra={"example": {"content": "ما المكتوب في أعلى الصورة؟", "language": "ar"}}
    )

    content: Annotated[str, Field(min_length=1, max_length=2000), AfterValidator(_question)]
    language: Language | None = None


class ImageAsset(APIModel):
    mime_type: str = Field(description="Stored preview MIME type")
    original_mime_type: str = Field(description="MIME type of the upload, from magic bytes")
    width: int = Field(description="Width of the full-resolution (orientation-corrected) image")
    height: int
    size_bytes: int = Field(description="Size of the uploaded file")
    page_count: int | None = Field(description="PDFs only")
    sha256: str = Field(description="SHA-256 of the uploaded bytes")
    exif_stripped: bool = True


class Analysis(APIModel):
    id: uuid.UUID
    session_id: uuid.UUID
    kind: AnalysisKindLiteral
    status: Literal["completed", "failed"]
    language: Language
    provider: ProviderRef
    result: AnalysisResult | None
    error: ErrorBody | None
    created_at: UTCTimestamp
    completed_at: UTCTimestamp | None
    duration_ms: int | None


class Message(APIModel):
    id: uuid.UUID
    session_id: uuid.UUID
    role: Literal["user", "assistant"]
    content: str
    provider: ProviderRef | None
    status: Literal["completed", "failed"]
    error: ErrorBody | None
    # Assistant answers: the analysis whose summary/text was given to the model.
    grounding_analysis_id: uuid.UUID | None = None
    created_at: UTCTimestamp


class MessageExchange(APIModel):
    user_message: Message
    assistant_message: Message


class SessionSummary(APIModel):
    id: uuid.UUID
    title: str
    pinned: bool
    tags: list[str]
    source_kind: Literal["image", "pdf"]
    preview_url: str = Field(
        examples=["/api/v1/sessions/6f1c1f9e-6a8e-4b8e-9a59-0f1f2a6b7c3d/image"]
    )
    snippet: str | None
    analysis_count: int
    message_count: int
    created_at: UTCTimestamp
    updated_at: UTCTimestamp


class SessionDetail(SessionSummary):
    image: ImageAsset
    analyses: list[Analysis] = Field(description="Oldest → newest")
    messages: list[Message] = Field(description="Oldest → newest")


class SessionPage(APIModel):
    items: list[SessionSummary]
    next_cursor: str | None = Field(description="Opaque; pass back as `cursor`. null at the end")
