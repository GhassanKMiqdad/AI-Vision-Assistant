"""Application factory. Run with ``uvicorn ava_api.main:app``."""

from __future__ import annotations

import asyncio
import logging
import os
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from typing import Any

from fastapi import APIRouter, FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.openapi.utils import get_openapi

from ava_api import __version__
from ava_api.api import agent, auth, me, recovery, sessions, system
from ava_api.db.session import create_engine, create_sessionmaker
from ava_api.errors import install_error_handlers
from ava_api.logs import configure_logging
from ava_api.middleware import (
    BodySizeLimitMiddleware,
    RequestContextMiddleware,
    SecurityHeadersMiddleware,
)
from ava_api.ratelimit import RateLimiter
from ava_api.security import PasswordService, TokenService
from ava_api.services import cleanup
from ava_api.settings import Settings
from ava_api.storage import LocalStorage, Storage

API_PREFIX = "/api/v1"

log = logging.getLogger("ava_api")

TAGS = [
    {"name": "auth", "description": "Registration, login and token rotation (bearer or cookie)."},
    {"name": "me", "description": "The authenticated account."},
    {"name": "sessions", "description": "Images/documents, their analyses and conversation."},
    {"name": "system", "description": "Health and AI capabilities (no auth)."},
]

DESCRIPTION = """
AI Vision Assistant API — contract v1 (`docs/architecture/API_SPECIFICATION.md`).

* **Mobile**: `Authorization: Bearer <access_token>`.
* **Web** (`X-AVA-Client: web`): httpOnly cookies `ava_access` / `ava_refresh`; every
  cookie-authenticated state-changing request must send `X-AVA-CSRF: 1`.
* Every error body is `{"error": {code, message, details, request_id}}`; every response
  carries `X-Request-ID`.
"""


def create_app(settings: Settings | None = None, *, storage: Storage | None = None) -> FastAPI:
    settings = settings or Settings()
    configure_logging(settings.log_level, json_output=settings.log_json)

    db_engine = create_engine(settings.database_url, echo=settings.database_echo)

    @asynccontextmanager
    async def lifespan(app_: FastAPI) -> AsyncIterator[None]:
        log.info("startup", extra={"env": settings.env, "version": __version__})
        workers = int(os.environ.get("WEB_CONCURRENCY", "1") or 1)
        if workers > 1 and settings.rate_limit_enabled:
            log.warning(
                "rate_limit_per_process",
                extra={"workers": workers, "note": "in-process limits multiply by worker count"},
            )
        # Durable deletion: retry pending storage cleanup now (crash recovery) and periodically.
        sweeper = asyncio.create_task(
            cleanup.sweeper(
                app_.state.sessionmaker, app_.state.storage, settings.cleanup_interval_seconds
            )
        )
        try:
            yield
        finally:
            sweeper.cancel()
            await asyncio.gather(sweeper, return_exceptions=True)
            await db_engine.dispose()

    app = FastAPI(
        title="AI Vision Assistant API",
        version=__version__,
        description=DESCRIPTION,
        openapi_tags=TAGS,
        openapi_url=f"{API_PREFIX}/openapi.json",
        docs_url=f"{API_PREFIX}/docs" if settings.show_docs else None,
        redoc_url=None,
        lifespan=lifespan,
    )
    app.state.settings = settings
    app.state.db_engine = db_engine
    app.state.sessionmaker = create_sessionmaker(db_engine)
    app.state.storage = storage or LocalStorage(settings.storage_dir)
    app.state.tokens = TokenService(settings)
    app.state.passwords = PasswordService(settings)
    app.state.limiter = RateLimiter(enabled=settings.rate_limit_enabled)

    install_error_handlers(app)
    _customise_openapi(app)

    api = APIRouter(prefix=API_PREFIX)
    for module in (auth, recovery, me, sessions, agent, system):
        api.include_router(module.router)
    app.include_router(api)

    # Order: last added = outermost. Request context must wrap everything so even
    # body-limit rejections and CORS preflights get an X-Request-ID.
    app.add_middleware(
        BodySizeLimitMiddleware,
        multipart_limit=settings.max_multipart_body_bytes,
        default_limit=settings.max_json_body_bytes,
    )
    if settings.cors_origins:
        app.add_middleware(
            CORSMiddleware,
            allow_origins=settings.cors_origins,
            allow_credentials=True,
            allow_methods=["GET", "POST", "PATCH", "DELETE", "OPTIONS"],
            allow_headers=[
                "Authorization",
                "Content-Type",
                "X-AVA-Client",
                "X-AVA-CSRF",
                "X-Request-ID",
                "If-None-Match",
            ],
            expose_headers=["X-Request-ID", "Retry-After", "Content-Disposition", "ETag"],
            max_age=600,
        )
    app.add_middleware(SecurityHeadersMiddleware, hsts=settings.env == "prod")
    app.add_middleware(RequestContextMiddleware)
    return app


def _customise_openapi(app: FastAPI) -> None:
    """Make the generated document match the contract: our error envelope everywhere."""

    def openapi() -> dict[str, Any]:
        if app.openapi_schema:
            return app.openapi_schema
        schema = get_openapi(
            title=app.title,
            version=app.version,
            description=app.description,
            routes=app.routes,
            tags=app.openapi_tags,
        )
        renames = {
            "#/components/schemas/HTTPValidationError": "#/components/schemas/ErrorResponse",
            "#/components/schemas/Body_create_session_api_v1_sessions_post": (
                "#/components/schemas/CreateSessionForm"
            ),
        }

        def walk(node: Any) -> Any:
            if isinstance(node, dict):
                if isinstance(node.get("$ref"), str) and node["$ref"] in renames:
                    node["$ref"] = renames[node["$ref"]]
                for value in node.values():
                    walk(value)
            elif isinstance(node, list):
                for value in node:
                    walk(value)
            return node

        walk(schema)
        schemas = schema.get("components", {}).get("schemas", {})
        schemas.pop("HTTPValidationError", None)
        schemas.pop("ValidationError", None)
        form = schemas.pop("Body_create_session_api_v1_sessions_post", None)
        if form is not None:
            form["title"] = "CreateSessionForm"
            schemas["CreateSessionForm"] = form
        for path in schema.get("paths", {}).values():
            for op in path.values():
                if "422" in op.get("responses", {}):
                    op["responses"]["422"]["description"] = (
                        "`validation_error` (details: [{loc, msg}]) or `invalid_image`"
                    )
        app.openapi_schema = schema
        return schema

    app.openapi = openapi  # type: ignore[method-assign]


app = create_app()
