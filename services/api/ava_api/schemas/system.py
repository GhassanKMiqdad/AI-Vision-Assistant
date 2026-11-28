from __future__ import annotations

from typing import Literal

from ava_ai.contracts import ProviderStatus
from pydantic import BaseModel


class Health(BaseModel):
    status: Literal["ok"] = "ok"
    version: str
    database: Literal["ok", "unavailable"]


class Limits(BaseModel):
    max_upload_bytes: int
    accepted_mime_types: list[str]
    max_pdf_pages: int
    max_question_chars: int


class Capabilities(BaseModel):
    vision: ProviderStatus
    ocr: ProviderStatus
    detection: ProviderStatus
    limits: Limits
