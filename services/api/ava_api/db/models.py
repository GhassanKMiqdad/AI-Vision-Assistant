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
    email_verified_at: Mapped[datetime | None] = mapped_column(UTCDateTime)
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
    owner_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("users.id", ondelete="CASCADE"))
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
    # The completed analysis whose summary/text grounded this answer (assistant only).
    # Set by the server from what it actually sent to the model; never inferred later.
    grounding_analysis_id: Mapped[uuid.UUID | None] = mapped_column(Uuid)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utcnow)

    session: Mapped[Session] = relationship(back_populates="messages")

    __table_args__ = (
        Index("ix_messages_session_created", "session_id", "created_at"),
        CheckConstraint("role IN ('user', 'assistant')", name="role"),
        CheckConstraint("status IN ('completed', 'failed')", name="status"),
    )


class AgentRun(Base):
    """One agent request: the user's task, the outcome and its step log."""

    __tablename__ = "agent_runs"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=new_id)
    session_id: Mapped[uuid.UUID] = mapped_column(
        Uuid, ForeignKey("sessions.id", ondelete="CASCADE")
    )
    task: Mapped[str] = mapped_column(Text)
    language: Mapped[str] = mapped_column(String(2))
    status: Mapped[str] = mapped_column(String(16))  # running | completed | step_limit | failed
    provider: Mapped[str] = mapped_column(String(64))
    model: Mapped[str | None] = mapped_column(String(128))
    mode: Mapped[str] = mapped_column(String(16))
    permissions: Mapped[list[str]] = mapped_column(JSONType, default=list)
    answer: Mapped[str | None] = mapped_column(Text)
    error: Mapped[dict[str, Any] | None] = mapped_column(JSONType)
    step_count: Mapped[int] = mapped_column(Integer, default=0)
    tool_call_count: Mapped[int] = mapped_column(Integer, default=0)
    user_message_id: Mapped[uuid.UUID | None] = mapped_column(Uuid)
    assistant_message_id: Mapped[uuid.UUID | None] = mapped_column(Uuid)
    duration_ms: Mapped[int | None] = mapped_column(Integer)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utcnow)
    completed_at: Mapped[datetime | None] = mapped_column(UTCDateTime)

    steps: Mapped[list[AgentStep]] = relationship(
        back_populates="run",
        cascade="all, delete-orphan",
        passive_deletes=True,
        order_by="AgentStep.seq",
    )

    __table_args__ = (
        Index("ix_agent_runs_session_created", "session_id", "created_at"),
        CheckConstraint(
            "status IN ('running', 'completed', 'step_limit', 'failed')", name="status"
        ),
    )


class AgentStep(Base):
    """Tool execution log: one row per agent event (model reply, tool call/result/error)."""

    __tablename__ = "agent_steps"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=new_id)
    run_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("agent_runs.id", ondelete="CASCADE"))
    seq: Mapped[int] = mapped_column(Integer)
    step: Mapped[int] = mapped_column(Integer)
    type: Mapped[str] = mapped_column(String(16))
    tool: Mapped[str | None] = mapped_column(String(64))
    data: Mapped[dict[str, Any]] = mapped_column(JSONType, default=dict)
    duration_ms: Mapped[int | None] = mapped_column(Integer)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utcnow)

    run: Mapped[AgentRun] = relationship(back_populates="steps")

    __table_args__ = (Index("ix_agent_steps_run_seq", "run_id", "seq"),)


class StorageCleanup(Base):
    """Durable outbox for file deletion (R06).

    Written in the SAME transaction that deletes the database rows, so a crash or a
    storage failure after the commit can never orphan files permanently: pending jobs are
    retried with backoff by the background sweeper and at every start-up. Deleting a
    prefix is idempotent.
    """

    __tablename__ = "storage_cleanup"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=new_id)
    prefix: Mapped[str] = mapped_column(String(300))
    reason: Mapped[str] = mapped_column(String(32))
    attempts: Mapped[int] = mapped_column(Integer, default=0)
    last_error: Mapped[str | None] = mapped_column(String(200))
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utcnow)
    next_attempt_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utcnow)

    __table_args__ = (Index("ix_storage_cleanup_next_attempt", "next_attempt_at"),)


class AuthToken(Base):
    """Single-use e-mail tokens (password reset, e-mail verification). Only a SHA-256 hash
    of the token is stored; the raw token exists only in the delivered link."""

    __tablename__ = "auth_tokens"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=new_id)
    user_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("users.id", ondelete="CASCADE"))
    purpose: Mapped[str] = mapped_column(String(16))  # reset_password | verify_email
    token_hash: Mapped[str] = mapped_column(String(64), unique=True)
    expires_at: Mapped[datetime] = mapped_column(UTCDateTime)
    used_at: Mapped[datetime | None] = mapped_column(UTCDateTime)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utcnow)

    __table_args__ = (
        Index("ix_auth_tokens_user_purpose", "user_id", "purpose"),
        CheckConstraint("purpose IN ('reset_password', 'verify_email')", name="purpose"),
    )
