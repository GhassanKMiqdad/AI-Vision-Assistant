"""Service configuration (environment variables prefixed with ``AVA_``).

Every limit from API_SPECIFICATION.md §5 is configurable here. Secrets are never
given defaults: in ``prod`` a missing ``AVA_JWT_SECRET`` is a startup error; in
``dev``/``test`` an ephemeral secret is generated (tokens die with the process).
"""

from __future__ import annotations

import logging
import secrets
from functools import cached_property
from pathlib import Path
from typing import Annotated, Literal

from pydantic import Field, SecretStr, field_validator, model_validator
from pydantic_settings import BaseSettings, NoDecode, SettingsConfigDict

from ava_ai.settings import runtime_env

log = logging.getLogger("ava_api.settings")

ACCEPTED_MIME_TYPES: tuple[str, ...] = (
    "image/jpeg",
    "image/png",
    "image/webp",
    "application/pdf",
)

MiB = 1024 * 1024


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_prefix="AVA_",
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    env: Literal["dev", "test", "prod"] = "dev"
    log_level: str = "INFO"
    log_json: bool = True

    # --- database / storage ------------------------------------------------
    # Default is a local SQLite file so `uvicorn` works with zero setup; use
    # PostgreSQL (see .env.example) for real development and production.
    database_url: str = "sqlite+aiosqlite:///./var/ava_dev.sqlite3"
    database_echo: bool = False
    storage_dir: Path = Path("./var/storage")

    # --- auth ----------------------------------------------------------------
    jwt_secret: SecretStr | None = None
    jwt_issuer: str = "ava-api"
    access_token_ttl_seconds: int = Field(default=15 * 60, ge=60)
    refresh_token_ttl_days: int = Field(default=30, ge=1)
    cookie_secure: bool = True
    cookie_domain: str | None = None
    # Argon2id cost (defaults = argon2-cffi / RFC 9106 "low memory" profile).
    argon2_time_cost: int = Field(default=3, ge=1)
    argon2_memory_kib: int = Field(default=64 * 1024, ge=8)
    argon2_parallelism: int = Field(default=4, ge=1)

    # --- HTTP ----------------------------------------------------------------
    cors_origins: Annotated[list[str], NoDecode] = Field(default_factory=list)
    # Only enable behind a reverse proxy. X-Forwarded-For is then read from the RIGHT,
    # skipping hops whose address is in `trusted_proxies` (IPs or CIDRs); the first
    # untrusted address is the client. Required when trust_proxy_headers is true.
    trust_proxy_headers: bool = False
    trusted_proxies: Annotated[list[str], NoDecode] = Field(default_factory=list)
    # Analyses and answers run synchronously inside the request (bounded by
    # engine_timeout_seconds). A slow self-hosted vision model in a PUBLIC deployment needs
    # background jobs first; until then prod start-up refuses a live vision provider unless
    # this explicit acknowledgement is set.
    allow_sync_vision_in_prod: bool = False

    # --- account recovery mail ---------------------------------------------------
    # disabled: no recovery mail (UI hides the flows) · outbox: write .eml files to
    # mail_outbox_dir (local development/testing; nothing leaves the machine) · smtp: real
    # delivery (needs smtp_host + mail_from). Default: outbox in dev/test, disabled in prod.
    mail_delivery: Literal["disabled", "outbox", "smtp"] | None = None
    mail_outbox_dir: Path = Path("./var/mail")
    mail_from: str | None = None
    smtp_host: str | None = None
    smtp_port: int = 587
    smtp_username: str | None = None
    smtp_password: SecretStr | None = None
    smtp_starttls: bool = True
    public_web_url: str = "http://localhost:3000"
    reset_token_ttl_minutes: int = Field(default=30, ge=5, le=24 * 60)
    verify_token_ttl_hours: int = Field(default=48, ge=1, le=24 * 30)
    # Background retry interval for storage cleanup jobs (durable deletion).
    cleanup_interval_seconds: float = Field(default=60.0, gt=0)
    docs_enabled: bool | None = None  # default: enabled unless env == prod

    # --- limits (spec §5) ------------------------------------------------------
    max_upload_bytes: int = Field(default=15 * MiB, ge=1024)
    max_image_pixels: int = Field(default=50_000_000, ge=1)
    max_pdf_pages: int = Field(default=10, ge=1)
    # Cumulative bounds for one PDF (R08): rendered pixels across pages, encoded output
    # bytes, and wall-clock time. Exceeding any → 422 invalid_image with details.
    max_pdf_total_pixels: int = Field(default=60_000_000, ge=1)
    max_pdf_output_bytes: int = Field(default=60 * MiB, ge=1)
    max_pdf_processing_seconds: float = Field(default=60.0, gt=0)
    max_question_chars: int = Field(default=2000, ge=1, le=2000)
    max_json_body_bytes: int = Field(default=1 * MiB, ge=1024)
    preview_max_edge: int = Field(default=2048, ge=64)
    preview_jpeg_quality: int = Field(default=88, ge=1, le=95)
    original_jpeg_quality: int = Field(default=92, ge=1, le=95)
    pdf_render_dpi: int = Field(default=150, ge=36, le=600)
    engine_timeout_seconds: float = Field(default=120.0, gt=0)

    # --- rate limits (single-instance, in-memory) -----------------------------
    rate_limit_enabled: bool = True
    rate_limit_auth_per_minute: int = Field(default=10, ge=1)
    rate_limit_uploads_per_hour: int = Field(default=30, ge=1)
    rate_limit_ai_per_hour: int = Field(default=60, ge=1)

    @field_validator("trusted_proxies", mode="before")
    @classmethod
    def _split_proxies(cls, value: object) -> object:
        if isinstance(value, str):
            return [p.strip() for p in value.split(",") if p.strip()]
        return value

    @field_validator("trusted_proxies")
    @classmethod
    def _valid_networks(cls, value: list[str]) -> list[str]:
        import ipaddress

        for item in value:
            ipaddress.ip_network(item, strict=False)  # raises ValueError on bad input
        return value

    @field_validator("cors_origins", mode="before")
    @classmethod
    def _split_origins(cls, value: object) -> object:
        if isinstance(value, str):
            value = value.strip()
            if value.startswith("["):
                import json

                return json.loads(value)
            return [o.strip() for o in value.split(",") if o.strip()]
        return value

    @model_validator(mode="after")
    def _check_secrets(self) -> Settings:
        if self.jwt_secret is None or not self.jwt_secret.get_secret_value():
            if self.env == "prod":
                raise ValueError("AVA_JWT_SECRET is required when AVA_ENV=prod")
        elif len(self.jwt_secret.get_secret_value()) < 32:
            raise ValueError("AVA_JWT_SECRET must be at least 32 characters")
        if self.mail_delivery == "smtp" and not (self.smtp_host and self.mail_from):
            raise ValueError("AVA_MAIL_DELIVERY=smtp requires AVA_SMTP_HOST and AVA_MAIL_FROM")
        if (
            self.env == "prod"
            and not self.allow_sync_vision_in_prod
            and runtime_env().get("AVA_VISION_PROVIDER", "none").strip().lower() not in ("", "none")
        ):
            raise ValueError(
                "A live vision provider in production runs analyses synchronously in the request. "
                "Set AVA_ALLOW_SYNC_VISION_IN_PROD=true to accept that for a private/small "
                "deployment (see DEPLOYMENT_GUIDE.md); public use needs background jobs first."
            )
        if self.trust_proxy_headers and not self.trusted_proxies:
            raise ValueError(
                "AVA_TRUST_PROXY_HEADERS=true requires AVA_TRUSTED_PROXIES (IPs/CIDRs of your "
                "reverse proxies); forwarding headers from other peers are never trusted"
            )
        if self.env == "prod" and "*" in self.cors_origins:
            raise ValueError("AVA_CORS_ORIGINS must not contain '*' in prod (credentials)")
        return self

    @cached_property
    def jwt_key(self) -> str:
        if self.jwt_secret is not None and self.jwt_secret.get_secret_value():
            return self.jwt_secret.get_secret_value()
        log.warning(
            "AVA_JWT_SECRET not set: generated an ephemeral signing key "
            "(dev/test only; all tokens become invalid on restart)"
        )
        return secrets.token_urlsafe(48)

    @property
    def show_docs(self) -> bool:
        return self.docs_enabled if self.docs_enabled is not None else self.env != "prod"

    @property
    def accepted_mime_types(self) -> list[str]:
        return list(ACCEPTED_MIME_TYPES)

    @property
    def max_multipart_body_bytes(self) -> int:
        # Allow for multipart boundaries and the small text fields.
        return self.max_upload_bytes + 64 * 1024

    @property
    def resolved_mail_delivery(self) -> Literal["disabled", "outbox", "smtp"]:
        if self.mail_delivery is not None:
            return self.mail_delivery
        return "disabled" if self.env == "prod" else "outbox"
