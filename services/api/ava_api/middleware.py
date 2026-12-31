"""Pure-ASGI middleware: request id + access log, security headers, body limits.

Pure ASGI (not ``BaseHTTPMiddleware``) so the inner app runs in the same task and
``scope["state"]`` written by dependencies (e.g. the authenticated user id) is
visible to the access log.
"""

from __future__ import annotations

import logging
import time
import uuid
from typing import Any

from starlette.datastructures import Headers, MutableHeaders
from starlette.types import ASGIApp, Message, Receive, Scope, Send

from ava_api.context import request_id_var, user_id_var
from ava_api.errors import BodyTooLarge, error_payload

access_log = logging.getLogger("ava_api.access")

REQUEST_ID_HEADER = "X-Request-ID"


def _valid_request_id(value: str | None) -> str | None:
    if not value:
        return None
    try:
        return str(uuid.UUID(value.strip()))
    except (ValueError, AttributeError):
        return None


class RequestContextMiddleware:
    """Assigns ``X-Request-ID`` (accepts a valid incoming UUID) and logs each request."""

    def __init__(self, app: ASGIApp) -> None:
        self.app = app

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        headers = Headers(scope=scope)
        request_id = _valid_request_id(headers.get(REQUEST_ID_HEADER)) or str(uuid.uuid4())
        rid_token = request_id_var.set(request_id)
        uid_token = user_id_var.set(None)
        state: dict[str, Any] = scope.setdefault("state", {})
        state["request_id"] = request_id
        started = time.perf_counter()
        status_holder = {"status": 500}

        async def send_wrapper(message: Message) -> None:
            if message["type"] == "http.response.start":
                status_holder["status"] = message["status"]
                MutableHeaders(scope=message)[REQUEST_ID_HEADER] = request_id
            await send(message)

        response_started = False

        async def tracking_send(message: Message) -> None:
            nonlocal response_started
            if message["type"] == "http.response.start":
                response_started = True
            await send_wrapper(message)

        try:
            await self.app(scope, receive, tracking_send)
        except Exception:
            # Handle here (not in Starlette's outermost ServerErrorMiddleware) so the
            # generic 500 still carries the request id in body and header.
            logging.getLogger("ava_api.errors").exception("unhandled_exception")
            if response_started:
                raise
            status_holder["status"] = 500
            await _send_json(
                send_wrapper, 500, error_payload("internal_error", "Internal server error")
            )
        finally:
            latency_ms = round((time.perf_counter() - started) * 1000, 2)
            # Path only — query strings may carry search terms.
            access_log.info(
                "request",
                extra={
                    "method": scope.get("method"),
                    "path": scope.get("path"),
                    "status": status_holder["status"],
                    "latency_ms": latency_ms,
                    "user_id": state.get("user_id"),
                },
            )
            request_id_var.reset(rid_token)
            user_id_var.reset(uid_token)


_DOC_PATHS = ("/api/v1/docs", "/api/v1/redoc")


class SecurityHeadersMiddleware:
    def __init__(self, app: ASGIApp, *, hsts: bool = False) -> None:
        self.app = app
        self.hsts = hsts

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return
        is_docs = str(scope.get("path", "")).startswith(_DOC_PATHS)

        async def send_wrapper(message: Message) -> None:
            if message["type"] == "http.response.start":
                h = MutableHeaders(scope=message)
                h.setdefault("X-Content-Type-Options", "nosniff")
                h.setdefault("Referrer-Policy", "no-referrer")
                h.setdefault("X-Frame-Options", "DENY")
                h.setdefault("Cross-Origin-Resource-Policy", "same-origin")
                if not is_docs:  # Swagger UI needs scripts; the JSON API needs nothing.
                    h.setdefault(
                        "Content-Security-Policy", "default-src 'none'; frame-ancestors 'none'"
                    )
                if self.hsts:
                    h.setdefault("Strict-Transport-Security", "max-age=63072000; includeSubDomains")
            await send(message)

        await self.app(scope, receive, send_wrapper)


class BodySizeLimitMiddleware:
    """Rejects oversized bodies before they are buffered/spooled.

    * Declared ``Content-Length`` above the limit → immediate 413.
    * Streamed (chunked) bodies are counted as they arrive; crossing the limit raises
      :class:`BodyTooLarge` inside the parser, which the error handlers turn into 413.
    Multipart requests get ``max_upload_bytes`` + overhead; everything else gets
    ``max_json_body_bytes``. The per-file limit is enforced again in media ingest.
    """

    def __init__(self, app: ASGIApp, *, multipart_limit: int, default_limit: int) -> None:
        self.app = app
        self.multipart_limit = multipart_limit
        self.default_limit = default_limit

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return
        headers = Headers(scope=scope)
        ctype = headers.get("content-type", "")
        limit = (
            self.multipart_limit if ctype.startswith("multipart/form-data") else self.default_limit
        )
        declared = headers.get("content-length")
        if declared is not None:
            try:
                too_big = int(declared) > limit
            except ValueError:
                too_big = False
            if too_big:
                await _send_json(
                    send,
                    413,
                    error_payload(
                        "file_too_large", "Request body is too large", {"max_bytes": limit}
                    ),
                )
                return

        received = 0

        async def limited_receive() -> Message:
            nonlocal received
            message = await receive()
            if message["type"] == "http.request":
                received += len(message.get("body", b""))
                if received > limit:
                    raise BodyTooLarge()
            return message

        await self.app(scope, limited_receive, send)


async def _send_json(send: Send, status: int, payload: dict[str, Any]) -> None:
    import json

    body = json.dumps(payload).encode()
    await send(
        {
            "type": "http.response.start",
            "status": status,
            "headers": [
                (b"content-type", b"application/json"),
                (b"content-length", str(len(body)).encode()),
                (b"connection", b"close"),
            ],
        }
    )
    await send({"type": "http.response.body", "body": body})
