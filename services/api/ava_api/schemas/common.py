from __future__ import annotations

from datetime import UTC, datetime
from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, PlainSerializer, WithJsonSchema

Language = Literal["ar", "en"]


def _iso_utc(value: datetime) -> str:
    """ISO-8601 UTC with a `Z` suffix and millisecond precision (stable across DBs)."""
    value = value.astimezone(UTC)
    return value.isoformat(timespec="milliseconds").replace("+00:00", "Z")


UTCTimestamp = Annotated[
    datetime,
    PlainSerializer(_iso_utc, return_type=str, when_used="json"),
    WithJsonSchema(
        {"type": "string", "format": "date-time", "examples": ["2026-11-28T09:30:00.000Z"]}
    ),
]


class APIModel(BaseModel):
    """Base for response models."""

    model_config = ConfigDict(from_attributes=True)


class RequestModel(BaseModel):
    """Base for request bodies: unknown fields are ignored (forward compatible)."""

    model_config = ConfigDict(extra="ignore", str_strip_whitespace=False)
