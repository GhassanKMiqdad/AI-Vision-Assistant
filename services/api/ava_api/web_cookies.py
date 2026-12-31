"""Web cookie transport (``X-AVA-Client: web``).

* ``ava_access``  — access JWT, ``Path=/``, lifetime = access TTL.
* ``ava_refresh`` — opaque refresh token, ``Path=/api/v1/auth`` so it is only sent to
  the refresh/logout endpoints, lifetime = refresh TTL.

Both are ``HttpOnly; SameSite=Lax`` and ``Secure`` unless ``AVA_COOKIE_SECURE=false``.
"""

from __future__ import annotations

from typing import TYPE_CHECKING

from fastapi import Response

from ava_api.deps import ACCESS_COOKIE, REFRESH_COOKIE
from ava_api.settings import Settings

if TYPE_CHECKING:
    from ava_api.services.auth import IssuedTokens

REFRESH_COOKIE_PATH = "/api/v1/auth"


def set_auth_cookies(response: Response, issued: IssuedTokens, settings: Settings) -> None:
    common = {
        "httponly": True,
        "secure": settings.cookie_secure,
        "samesite": "lax",
        "domain": settings.cookie_domain,
    }
    response.set_cookie(
        ACCESS_COOKIE,
        issued.access_token,
        max_age=settings.access_token_ttl_seconds,
        path="/",
        **common,  # type: ignore[arg-type]
    )
    response.set_cookie(
        REFRESH_COOKIE,
        issued.refresh_token,
        max_age=settings.refresh_token_ttl_days * 86400,
        path=REFRESH_COOKIE_PATH,
        **common,  # type: ignore[arg-type]
    )


def clear_auth_cookies(response: Response, settings: Settings) -> None:
    for name, path in ((ACCESS_COOKIE, "/"), (REFRESH_COOKIE, REFRESH_COOKIE_PATH)):
        response.delete_cookie(
            name,
            path=path,
            domain=settings.cookie_domain,
            secure=settings.cookie_secure,
            httponly=True,
            samesite="lax",
        )
