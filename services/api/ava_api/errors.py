"""Uniform error model (API_SPECIFICATION.md §4).

Every non-2xx response body is ``{"error": {code, message, details, request_id}}``.
Raise :class:`AppError` subclasses from services/routers; the handlers registered by
:func:`install_error_handlers` translate them (and framework / unexpected errors).
"""

from __future__ import annotations

import logging
from typing import Any, Literal

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from pydantic import BaseModel, ConfigDict
from starlette.exceptions import HTTPException as StarletteHTTPException

from ava_api.context import request_id_var

log = logging.getLogger("ava_api.errors")

ErrorCode = Literal[
    "bad_request",
    "unauthorized",
    "forbidden",
    "not_found",
    "conflict",
    "file_too_large",
    "unsupported_media_type",
    "validation_error",
    "invalid_image",
    "rate_limited",
    "provider_error",
    "provider_unavailable",
    "provider_timeout",
    "internal_error",
    "incomplete_media",
]


class ErrorBody(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "code": "not_found",
                "message": "Session not found",
                "details": None,
                "request_id": "6f1c1f9e-6a8e-4b8e-9a59-0f1f2a6b7c3d",
            }
        }
    )

    code: ErrorCode
    message: str
    # Object for most errors; for `validation_error` a list of {loc, msg}.
    details: dict[str, Any] | list[dict[str, Any]] | None = None
    request_id: str | None = None


class ErrorResponse(BaseModel):
    error: ErrorBody


class AppError(Exception):
    status_code: int = 400
    code: ErrorCode = "bad_request"
    message: str = "Bad request"

    def __init__(
        self,
        message: str | None = None,
        *,
        details: dict[str, Any] | list[dict[str, Any]] | None = None,
        headers: dict[str, str] | None = None,
    ) -> None:
        self.message = message or type(self).message
        self.details = details
        self.headers = headers or {}
        super().__init__(self.message)


class BadRequest(AppError):
    status_code, code, message = 400, "bad_request", "Bad request"


class Unauthorized(AppError):
    status_code, code, message = 401, "unauthorized", "Authentication required"

    def __init__(self, message: str | None = None, **kw: Any) -> None:
        super().__init__(message, **kw)
        self.headers.setdefault("WWW-Authenticate", "Bearer")


class Forbidden(AppError):
    status_code, code, message = 403, "forbidden", "Forbidden"


class NotFound(AppError):
    status_code, code, message = 404, "not_found", "Not found"


class Conflict(AppError):
    status_code, code, message = 409, "conflict", "Conflict"


class FileTooLarge(AppError):
    status_code, code, message = 413, "file_too_large", "File is too large"


class UnsupportedMediaType(AppError):
    status_code, code, message = 415, "unsupported_media_type", "Unsupported file type"


class ValidationFailed(AppError):
    status_code, code, message = 422, "validation_error", "Request validation failed"


class InvalidImage(AppError):
    status_code, code, message = 422, "invalid_image", "The file could not be processed"


class RateLimited(AppError):
    status_code, code, message = 429, "rate_limited", "Too many requests"

    def __init__(self, retry_after: int, message: str | None = None) -> None:
        super().__init__(
            message,
            details={"retry_after_seconds": retry_after},
            headers={"Retry-After": str(retry_after)},
        )


class IncompleteMedia(AppError):
    """Stored derivatives of a session are missing (e.g. a PDF page file was lost)."""

    status_code, code = 500, "incomplete_media"
    message = (
        "Some pages of this document are missing from storage, so it cannot be analysed completely."
    )


class ProviderUnavailableError(AppError):
    status_code, code, message = 503, "provider_unavailable", "AI capability is not available"


class BodyTooLarge(StarletteHTTPException):
    """Raised from the ASGI receive channel when a streamed body exceeds the limit.

    Subclasses Starlette's HTTPException so FastAPI's body parser re-raises it
    unchanged instead of converting it into a generic 400.
    """

    def __init__(self) -> None:
        super().__init__(status_code=413, detail="Request body is too large")


_STATUS_TO_CODE: dict[int, ErrorCode] = {
    400: "bad_request",
    401: "unauthorized",
    403: "forbidden",
    404: "not_found",
    405: "bad_request",
    409: "conflict",
    413: "file_too_large",
    415: "unsupported_media_type",
    422: "validation_error",
    429: "rate_limited",
    502: "provider_error",
    503: "provider_unavailable",
    504: "provider_timeout",
}


def error_payload(
    code: ErrorCode,
    message: str,
    details: dict[str, Any] | list[dict[str, Any]] | None = None,
) -> dict[str, Any]:
    return {
        "error": {
            "code": code,
            "message": message,
            "details": details,
            "request_id": request_id_var.get(),
        }
    }


def error_response(
    status: int,
    code: ErrorCode,
    message: str,
    details: dict[str, Any] | list[dict[str, Any]] | None = None,
    headers: dict[str, str] | None = None,
) -> JSONResponse:
    return JSONResponse(error_payload(code, message, details), status_code=status, headers=headers)


def _loc(loc: tuple[Any, ...] | list[Any]) -> list[str | int]:
    return [p if isinstance(p, int) else str(p) for p in loc]


def validation_details(errors: list[dict[str, Any]]) -> list[dict[str, Any]]:
    # Never echo `input` back: it can contain passwords.
    return [{"loc": _loc(e.get("loc", ())), "msg": str(e.get("msg", ""))} for e in errors]


async def _app_error_handler(_: Request, exc: Exception) -> JSONResponse:
    assert isinstance(exc, AppError)
    return error_response(exc.status_code, exc.code, exc.message, exc.details, exc.headers)


async def _validation_handler(_: Request, exc: Exception) -> JSONResponse:
    assert isinstance(exc, RequestValidationError)
    return error_response(
        422,
        "validation_error",
        "Request validation failed",
        validation_details(list(exc.errors())),
    )


async def _http_handler(_: Request, exc: Exception) -> JSONResponse:
    assert isinstance(exc, StarletteHTTPException)
    code = _STATUS_TO_CODE.get(
        exc.status_code, "internal_error" if exc.status_code >= 500 else "bad_request"
    )
    if exc.status_code == 404:
        message = "Not found"
    elif exc.status_code == 405:
        message = "Method not allowed"
    elif exc.status_code == 413:
        message = "Request body is too large"
    elif exc.status_code >= 500:
        message = "Internal server error"
    else:
        message = str(exc.detail) if isinstance(exc.detail, str) else "Bad request"
    return error_response(exc.status_code, code, message, None, dict(exc.headers or {}))


async def _unhandled_handler(_: Request, exc: Exception) -> JSONResponse:
    log.exception("unhandled_exception", exc_info=exc)
    return error_response(500, "internal_error", "Internal server error")


def install_error_handlers(app: FastAPI) -> None:
    app.add_exception_handler(AppError, _app_error_handler)
    app.add_exception_handler(RequestValidationError, _validation_handler)
    app.add_exception_handler(StarletteHTTPException, _http_handler)
    app.add_exception_handler(Exception, _unhandled_handler)


ERROR_RESPONSES: dict[int | str, dict[str, Any]] = {
    status: {"model": ErrorResponse, "description": desc}
    for status, desc in {
        400: "Malformed request",
        401: "Missing, invalid or expired credentials",
        403: "CSRF header missing",
        404: "Resource missing or not owned by the caller",
        409: "Conflict",
        413: "Upload exceeds max_upload_bytes",
        415: "File type not accepted (magic-byte check)",
        422: "Validation error / invalid image",
        429: "Rate limited (see Retry-After)",
        500: "incomplete_media: stored pages of the document are missing (or an unexpected error)",
        503: "AI capability unavailable",
    }.items()
}


def responses(*statuses: int) -> dict[int | str, dict[str, Any]]:
    """Subset of documented error responses for a route's OpenAPI entry."""
    return {s: ERROR_RESPONSES[s] for s in statuses}


__all__ = [
    "AppError",
    "BadRequest",
    "BodyTooLarge",
    "Conflict",
    "ErrorBody",
    "ErrorCode",
    "ErrorResponse",
    "FileTooLarge",
    "Forbidden",
    "InvalidImage",
    "NotFound",
    "ProviderUnavailableError",
    "RateLimited",
    "Unauthorized",
    "UnsupportedMediaType",
    "ValidationFailed",
    "error_response",
    "install_error_handlers",
    "responses",
]
