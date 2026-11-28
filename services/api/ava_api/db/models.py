"""ORM models. See docs/architecture/DATABASE_DESIGN.md for the as-built design.

Deletion semantics: every child FK is ``ON DELETE CASCADE`` (enforced by the database,
including SQLite via ``PRAGMA foreign_keys=ON``); ORM relationships use
``passive_deletes=True`` so the database does the work. Stored files are removed by
the service layer after the transaction commits.
"""

from __future__ import annotations

import uuid
from datetime import datetime
from typing import Any

from sqlalchemy import (
    Boolean,
    CheckConstraint,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
    Uuid,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from ava_api.db.base import Base, JSONType, UTCDateTime, new_id, utcnow


class User(Base):
    __tablename__ = "users"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=new_id)
    email: Mapped[str] = mapped_column(String(254), unique=True)
    password_hash: Mapped[str] = mapped_column(String(255))
    display_name: Mapped[str | None] = mapped_column(String(100))
    locale: Mapped[str] = mapped_column(String(2), default="ar", server_default="ar")
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utcnow, onupdate=utcnow)

    sessions: Mapped[list[Session]] = relationship(
        back_populates="owner", passive_deletes=True, cascade="all, delete-orphan"
    )

    __table_args__ = (CheckConstraint("locale IN ('ar', 'en')", name="locale"),)


class RefreshToken(Base):
    """Opaque refresh tokens; only the SHA-256 of the token is stored.

    ``family_id`` groups every token produced by rotation from one login. Presenting
    a token whose ``revoked_at`` is set (i.e. already rotated) is treated as theft:
    the whole family is revoked.
    """

    __tablename__ = "refresh_tokens"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=new_id)
    user_id: Mapped[uuid.UUID] = mapped_column(
        Uuid, ForeignKey("users.id", ondelete="CASCADE"), index=True
    )
    family_id: Mapped[uuid.UUID] = mapped_column(Uuid, index=True)
    token_hash: Mapped[str] = mapped_column(String(64), unique=True)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utcnow)
    expires_at: Mapped[datetime] = mapped_column(UTCDateTime)
    revoked_at: Mapped[datetime | None] = mapped_column(UTCDateTime)
    revoked_reason: Mapped[str | None] = mapped_column(String(32))

    __table_args__ = (Index("ix_refresh_tokens_expires_at", "expires_at"),)


class Session(Base):
    """One uploaded image/document plus everything derived from it."""

    __tablename__ = "sessions"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=new_id)
    owner_id: Mapped[uuid.UUID] = mapped_column(
        Uuid, ForeignKey("users.id", ondelete="CASCADE")
    )
    title: Mapped[str] = mapped_column(String(200))
    pinned: Mapped[bool] = mapped_column(Boolean, default=False, server_default=text("false"))
    tags: Mapped[list[str]] = mapped_column(JSONType, default=list)
    language: Mapped[str] = mapped_column(String(2), default="ar", server_default="ar")
    source_kind: Mapped[str] = mapped_column(String(8))
    # Search-friendly first line of the latest summary / extracted text.
    snippet: Mapped[str | None] = mapped_column(String(300))

    # --- stored asset metadata -------------------------------------------
    storage_prefix: Mapped[str] = mapped_column(String(200))
    preview_mime: Mapped[str] = mapped_column(String(32))
    original_mime: Mapped[str] = mapped_column(String(32))  # as uploaded (sniffed)
    stored_original_mime: Mapped[str] = mapped_column(String(32))  # served as `original`
    width: Mapped[int] = mapped_column(Integer)
    height: Mapped[int] = mapped_column(Integer)
    preview_width: Mapped[int] = mapped_column(Integer)
    preview_height: Mapped[int] = mapped_column(Integer)
    size_bytes: Mapped[int] = mapped_column(Integer)
    page_count: Mapped[int | None] = mapped_column(Integer)
    sha256: Mapped[str] = mapped_column(String(64))

    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utcnow)

    owner: Mapped[User] = relationship(back_populates="sessions")
    analyses: Mapped[list[Analysis]] = relationship(
        back_populates="session",
        passive_deletes=True,
        cascade="all, delete-orphan",
        order_by="(Analysis.created_at, Analysis.id)",
    )
    messages: Mapped[list[Message]] = relationship(
        back_populates="session",
        passive_deletes=True,
        cascade="all, delete-orphan",
        order_by="(Message.created_at, Message.id)",
    )

    __table_args__ = (
        Index("ix_sessions_owner_updated", "owner_id", "updated_at", "id"),
        Index("ix_sessions_owner_pinned", "owner_id", "pinned"),
        Index("ix_sessions_tags_gin", "tags", postgresql_using="gin"),
        CheckConstraint("source_kind IN ('image', 'pdf')", name="source_kind"),
        CheckConstraint("language IN ('ar', 'en')", name="language"),
    )


class Analysis(Base):
    __tablename__ = "analyses"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=new_id)
    session_id: Mapped[uuid.UUID] = mapped_column(
        Uuid, ForeignKey("sessions.id", ondelete="CASCADE")
    )
    kind: Mapped[str] = mapped_column(String(16))
    status: Mapped[str] = mapped_column(String(16))
    language: Mapped[str] = mapped_column(String(2))
    provider: Mapped[str] = mapped_column(String(64))
    model: Mapped[str | None] = mapped_column(String(128))
    mode: Mapped[str] = mapped_column(String(16))
    result: Mapped[dict[str, Any] | None] = mapped_column(JSONType)
    error: Mapped[dict[str, Any] | None] = mapped_column(JSONType)
    # Denormalised copies of result.summary / result.full_text for portable search.
    summary_text: Mapped[str | None] = mapped_column(Text)
    full_text: Mapped[str | None] = mapped_column(Text)
    duration_ms: Mapped[int | None] = mapped_column(Integer)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utcnow)
    completed_at: Mapped[datetime | None] = mapped_column(UTCDateTime)

    session: Mapped[Session] = relationship(back_populates="analyses")

    __table_args__ = (
        Index("ix_analyses_session_created", "session_id", "created_at"),
        CheckConstraint("kind IN ('describe', 'ocr', 'document')", name="kind"),
        CheckConstraint(
            "status IN ('pending', 'processing', 'completed', 'failed')", name="status"
        ),
    )


class Message(Base):
    __tablename__ = "messages"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=new_id)
    session_id: Mapped[uuid.UUID] = mapped_column(
        Uuid, ForeignKey("sessions.id", ondelete="CASCADE")
    )
    role: Mapped[str] = mapped_column(String(16))
    content: Mapped[str] = mapped_column(Text)
    language: Mapped[str] = mapped_column(String(2))
    provider: Mapped[str | None] = mapped_column(String(64))
    model: Mapped[str | None] = mapped_column(String(128))
    mode: Mapped[str | None] = mapped_column(String(16))
    status: Mapped[str] = mapped_column(String(16))
    error: Mapped[dict[str, Any] | None] = mapped_column(JSONType)
    duration_ms: Mapped[int | None] = mapped_column(Integer)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utcnow)

    session: Mapped[Session] = relationship(back_populates="messages")

    __table_args__ = (
        Index("ix_messages_session_created", "session_id", "created_at"),
        CheckConstraint("role IN ('user', 'assistant')", name="role"),
        CheckConstraint("status IN ('completed', 'failed')", name="status"),
    )
