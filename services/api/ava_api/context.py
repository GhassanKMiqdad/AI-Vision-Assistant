"""Per-request context shared by middleware, logging and error handlers."""

from __future__ import annotations

from contextvars import ContextVar

request_id_var: ContextVar[str | None] = ContextVar("ava_request_id", default=None)
user_id_var: ContextVar[str | None] = ContextVar("ava_user_id", default=None)
