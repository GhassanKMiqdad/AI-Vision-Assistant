"""/auth — register, login, refresh, logout. Bearer (mobile) or cookie (web) transport."""

from __future__ import annotations

from typing import Annotated

from fastapi import APIRouter, Body, Depends, Request, Response, status

from ava_api.deps import (
    DB,
    REFRESH_COOKIE,
    ClientKind,
    SettingsDep,
    client_kind,
    get_passwords,
    get_tokens,
    limit_auth,
    require_csrf,
)
from ava_api.errors import Unauthorized, responses
from ava_api.schemas.auth import AuthResponse, LoginRequest, RefreshRequest, RegisterRequest, User
from ava_api.security import PasswordService, TokenService
from ava_api.services.auth import AuthService, IssuedTokens
from ava_api.web_cookies import clear_auth_cookies, set_auth_cookies

router = APIRouter(prefix="/auth", tags=["auth"], dependencies=[Depends(limit_auth)])

Client = Annotated[ClientKind, Depends(client_kind)]


def _service(
    db: DB,
    passwords: Annotated[PasswordService, Depends(get_passwords)],
    tokens: Annotated[TokenService, Depends(get_tokens)],
) -> AuthService:
    return AuthService(db, passwords, tokens)


Service = Annotated[AuthService, Depends(_service)]


def _respond(
    issued: IssuedTokens, client: ClientKind, response: Response, settings: SettingsDep
) -> AuthResponse:
    if client == "web":
        set_auth_cookies(response, issued, settings)
    return AuthResponse(
        user=User.model_validate(issued.user),
        access_token=issued.access_token,
        refresh_token=None if client == "web" else issued.refresh_token,
        expires_in=issued.expires_in,
    )


def _refresh_token_from(request: Request, body: RefreshRequest | None) -> str | None:
    if body is not None:
        return body.refresh_token
    cookie = request.cookies.get(REFRESH_COOKIE)
    if cookie:
        require_csrf(request)  # cookie-authenticated, state-changing
        return cookie
    return None


@router.post(
    "/register",
    status_code=status.HTTP_201_CREATED,
    response_model=AuthResponse,
    summary="Create an account",
    description=(
        "Web clients (`X-AVA-Client: web`) receive httpOnly cookies and `refresh_token: null`."
    ),
    responses=responses(409, 422, 429),
)
async def register(
    body: RegisterRequest,
    response: Response,
    service: Service,
    client: Client,
    settings: SettingsDep,
) -> AuthResponse:
    return _respond(await service.register(body), client, response, settings)


@router.post(
    "/login",
    response_model=AuthResponse,
    summary="Log in with e-mail and password",
    responses=responses(401, 422, 429),
)
async def login(
    body: LoginRequest, response: Response, service: Service, client: Client, settings: SettingsDep
) -> AuthResponse:
    return _respond(await service.login(body), client, response, settings)


@router.post(
    "/refresh",
    response_model=AuthResponse,
    summary="Rotate the refresh token",
    description=(
        "Mobile sends `RefreshRequest`; web sends no body and relies on the `ava_refresh` "
        "cookie (plus `X-AVA-CSRF: 1`). Every use rotates the token; presenting an already "
        "rotated token revokes the whole token family."
    ),
    responses=responses(401, 403, 422, 429),
)
async def refresh(
    request: Request,
    response: Response,
    service: Service,
    client: Client,
    settings: SettingsDep,
    body: Annotated[RefreshRequest | None, Body()] = None,
) -> AuthResponse:
    raw = _refresh_token_from(request, body)
    if not raw:
        raise Unauthorized("Refresh token required")
    return _respond(await service.refresh(raw), client, response, settings)


@router.post(
    "/logout",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Revoke the refresh token (family) and clear cookies",
    responses=responses(403, 429),
)
async def logout(
    request: Request,
    service: Service,
    client: Client,
    settings: SettingsDep,
    body: Annotated[RefreshRequest | None, Body()] = None,
) -> Response:
    raw = _refresh_token_from(request, body)
    await service.logout(raw)
    response = Response(status_code=status.HTTP_204_NO_CONTENT)
    clear_auth_cookies(response, settings)
    return response
