from __future__ import annotations

from typing import Literal

from pydantic import BaseModel

from ava_ai.contracts import ProviderStatus


class Health(BaseModel):
    status: Literal["ok"] = "ok"
    version: str
    database: Literal["ok", "unavailable"]


class Limits(BaseModel):
    max_upload_bytes: int
    accepted_mime_types: list[str]
    max_pdf_pages: int
    max_question_chars: int


class AccountCapabilities(BaseModel):
    # disabled: recovery mail unavailable (hide the flows) · outbox: development only, mail
    # is written to the server's local outbox, not delivered · smtp: real delivery.
    email_delivery: Literal["disabled", "outbox", "smtp"]


class Capabilities(BaseModel):
    vision: ProviderStatus
    ocr: ProviderStatus
    detection: ProviderStatus
    agent: ProviderStatus
    account: AccountCapabilities
    limits: Limits


class Readiness(BaseModel):
    """`/ready`: 200 only when every critical dependency works (503 otherwise)."""

    status: Literal["ready", "not_ready"]
    checks: dict[str, Literal["ok", "unavailable"]]
