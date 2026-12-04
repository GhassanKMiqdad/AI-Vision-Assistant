"""FastAPI dependencies: settings, DB session, storage, auth (bearer + cookie/CSRF), limits."""

from __future__ import annotations

import ipaddress
from collections.abc import AsyncIterator
from typing import Annotated, Literal

from fastapi import Depends, Request
from fastapi.security import APIKeyCookie, HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.ext.asyncio import AsyncSession

from ava_api.context import user_id_var
from ava_api.db import models as m
from ava_api.errors import Forbidden, RateLimited, Unauthorized
from ava_api.ratelimit import RateLimiter, Rule
from ava_api.security import PasswordService, TokenError, TokenService
from ava_api.settings import Settings
from ava_api.storage import Storage

ACCESS_COOKIE = "ava_access"
REFRESH_COOKIE = "ava_refresh"
CSRF_HEADER = "X-AVA-CSRF"
CLIENT_HEADER = "X-AVA-Client"
SAFE_METHODS = frozenset({"GET", "HEAD", "OPTIONS"})

ClientKind = Literal["web", "mobile"]


async def get_settings(request: Request) -> Settings:
    return request.app.state.settings


async def get_db(request: Request) -> AsyncIterator[AsyncSession]:
    async with request.app.state.sessionmaker() as session:
        yield session


async def get_storage(request: Request) -> Storage:
    return request.app.state.storage


async def get_tokens(request: Request) -> TokenService:
    return request.app.state.tokens


async def get_passwords(request: Request) -> PasswordService:
    return request.app.state.passwords


async def get_limiter(request: Request) -> RateLimiter:
    return request.app.state.limiter


async def client_kind(request: Request) -> ClientKind:
    return "web" if request.headers.get(CLIENT_HEADER, "").strip().lower() == "web" else "mobile"


def require_csrf(request: Request) -> None:
    """Cookie-authenticated unsafe requests must carry ``X-AVA-CSRF: 1``."""
    if request.method not in SAFE_METHODS and request.headers.get(CSRF_HEADER) != "1":
        raise Forbidden(f"Missing CSRF header {CSRF_HEADER}: 1", details={"header": CSRF_HEADER})


def _parse_ip(value: str) -> ipaddress.IPv4Address | ipaddress.IPv6Address | None:
    try:
        return ipaddress.ip_address(value.strip())
    except ValueError:
        return None


def client_ip(request: Request, settings: Settings) -> str:
    """The client address used for per-IP rate limits.

    The leftmost X-Forwarded-For entry is client-controlled and is never trusted. The chain
    is walked from the right (closest hop first), skipping addresses of trusted proxies;
    the first untrusted address is the client. Headers from an untrusted peer are ignored.
    """
    peer = request.client.host if request.client else "unknown"
    if not settings.trust_proxy_headers:
        return peer
    networks = [ipaddress.ip_network(n, strict=False) for n in settings.trusted_proxies]

    def trusted(ip: ipaddress.IPv4Address | ipaddress.IPv6Address | None) -> bool:
        return ip is not None and any(ip in net for net in networks)

    if not trusted(_parse_ip(peer)):
        return peer
    hops = [h for h in request.headers.get("x-forwarded-for", "").split(",") if h.strip()]
    client = peer
    for raw in reversed(hops):
        ip = _parse_ip(raw)
        if ip is None:
            return client  # malformed hop: stop at the last address we could trust
        client = str(ip)
        if not trusted(ip):
            return client
    return client


# Declared for OpenAPI security schemes; parsing is done in get_current_user.
_bearer = HTTPBearer(auto_error=False, description="Mobile: `Authorization: Bearer <access_token>`")
_cookie = APIKeyCookie(
    name=ACCESS_COOKIE,
    auto_error=False,
    description="Web: httpOnly cookie; unsafe methods also need `X-AVA-CSRF: 1`",
)

DB = Annotated[AsyncSession, Depends(get_db)]
SettingsDep = Annotated[Settings, Depends(get_settings)]
StorageDep = Annotated[Storage, Depends(get_storage)]


async def get_current_user(
    request: Request,
    db: DB,
    tokens: Annotated[TokenService, Depends(get_tokens)],
    bearer: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer)],
    cookie: Annotated[str | None, Depends(_cookie)],
) -> m.User:
    raw_auth = request.headers.get("authorization")
    if raw_auth is not None:
        if bearer is None or not bearer.credentials:
            raise Unauthorized("Invalid Authorization header")
        token, via_cookie = bearer.credentials, False
    elif cookie:
        token, via_cookie = cookie, True
    else:
        raise Unauthorized()
    try:
        claims = tokens.decode_access(token)
    except TokenError as exc:
        raise Unauthorized("Invalid or expired access token") from exc
    if via_cookie:
        require_csrf(request)
    user = await db.get(m.User, claims.user_id)
    if user is None:
        raise Unauthorized("Invalid or expired access token")
    request.state.user_id = str(user.id)
    user_id_var.set(str(user.id))
    return user


CurrentUser = Annotated[m.User, Depends(get_current_user)]


# Rate-limit dependencies are `async` so they run on the event loop (the limiter is
# not thread-safe); sync dependencies would run in the threadpool.
def _enforce(limiter: RateLimiter, rule: Rule, key: str) -> None:
    retry_after = limiter.hit(rule, key)
    if retry_after is not None:
        raise RateLimited(retry_after)


async def limit_auth(request: Request, settings: SettingsDep) -> None:
    _enforce(
        request.app.state.limiter,
        Rule("auth", settings.rate_limit_auth_per_minute, 60),
        client_ip(request, settings),
    )


async def limit_uploads(request: Request, user: CurrentUser, settings: SettingsDep) -> None:
    _enforce(
        request.app.state.limiter,
        Rule("uploads", settings.rate_limit_uploads_per_hour, 3600),
        str(user.id),
    )


async def limit_ai(request: Request, user: CurrentUser, settings: SettingsDep) -> None:
    _enforce(
        request.app.state.limiter, Rule("ai", settings.rate_limit_ai_per_hour, 3600), str(user.id)
    )
