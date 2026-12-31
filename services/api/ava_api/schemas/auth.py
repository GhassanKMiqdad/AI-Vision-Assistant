from __future__ import annotations

import uuid
from typing import Annotated, Literal

from pydantic import BeforeValidator, ConfigDict, EmailStr, Field, StringConstraints

from ava_api.schemas.common import APIModel, Language, RequestModel, UTCTimestamp


def _normalise_email(value: object) -> object:
    return value.strip().lower() if isinstance(value, str) else value


def _blank_to_none(value: object) -> object:
    if isinstance(value, str):
        value = value.strip()
        return value or None
    return value


Email = Annotated[EmailStr, BeforeValidator(_normalise_email), Field(max_length=254)]
Password = Annotated[str, Field(min_length=10, max_length=128)]
DisplayName = Annotated[
    Annotated[str, StringConstraints(max_length=100)] | None,
    BeforeValidator(_blank_to_none),
]


class RegisterRequest(RequestModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "email": "layla@example.com",
                "password": "correct horse battery",
                "display_name": "Layla",
                "locale": "ar",
            }
        }
    )

    email: Email
    password: Password
    display_name: DisplayName = None
    locale: Language = "ar"


class LoginRequest(RequestModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {"email": "layla@example.com", "password": "correct horse battery"}
        }
    )

    email: Email
    # Length is not validated on login beyond the hard cap: never hint at the policy.
    password: Annotated[str, Field(min_length=1, max_length=128)]


class RefreshRequest(RequestModel):
    refresh_token: Annotated[str, Field(min_length=16, max_length=256)]


class UpdateUserRequest(RequestModel):
    model_config = ConfigDict(
        json_schema_extra={"example": {"display_name": "Layla", "locale": "en"}}
    )

    display_name: DisplayName = None
    locale: Language | None = None


class User(APIModel):
    id: uuid.UUID
    email: str
    display_name: str | None
    locale: Language
    created_at: UTCTimestamp
    email_verified_at: UTCTimestamp | None = None


class PasswordResetRequest(APIModel):
    email: str = Field(min_length=3, max_length=254)


class PasswordResetConfirm(APIModel):
    token: str = Field(min_length=20, max_length=200)
    password: Password


class EmailVerifyConfirm(APIModel):
    token: str = Field(min_length=20, max_length=200)


class RecoveryAccepted(APIModel):
    status: Literal["accepted"] = "accepted"
    delivery: Literal["outbox", "smtp"]


class AuthResponse(APIModel):
    user: User
    access_token: str
    refresh_token: str | None = Field(
        description="null for web clients: the refresh token lives only in the httpOnly cookie"
    )
    token_type: Literal["bearer"] = "bearer"  # noqa: S105 - not a secret
    expires_in: int = Field(description="Access token lifetime in seconds")
