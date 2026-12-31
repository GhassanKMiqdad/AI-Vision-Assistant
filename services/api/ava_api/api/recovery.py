"""Account recovery: password reset and e-mail verification."""

from __future__ import annotations

from typing import Annotated

from fastapi import APIRouter, Depends, Request, Response, status

from ava_api.deps import DB, CurrentUser, SettingsDep, get_passwords, limit_auth
from ava_api.errors import ProviderUnavailableError, responses
from ava_api.mail import Mailer, build_mailer
from ava_api.schemas.auth import (
    EmailVerifyConfirm,
    PasswordResetConfirm,
    PasswordResetRequest,
    RecoveryAccepted,
)
from ava_api.security import PasswordService
from ava_api.services import recovery

router = APIRouter(prefix="/auth", tags=["auth"], dependencies=[Depends(limit_auth)])


def get_mailer(request: Request, settings: SettingsDep) -> Mailer:
    mailer = getattr(request.app.state, "mailer", None) or build_mailer(settings)
    if mailer is None:
        raise ProviderUnavailableError(
            "Account e-mail is not configured on this server.",
            details={"feature": "email_delivery"},
        )
    return mailer


MailerDep = Annotated[Mailer, Depends(get_mailer)]
Passwords = Annotated[PasswordService, Depends(get_passwords)]


@router.post(
    "/password-reset/request",
    status_code=status.HTTP_202_ACCEPTED,
    response_model=RecoveryAccepted,
    summary="Send a password-reset link (same response whether or not the account exists)",
    description=(
        "`delivery: outbox` means development mode: the message was written to the server's "
        "local outbox, NOT delivered to an inbox. 503 when e-mail is not configured."
    ),
    responses=responses(422, 429, 503),
)
async def request_reset(
    body: PasswordResetRequest, db: DB, mailer: MailerDep, settings: SettingsDep
) -> RecoveryAccepted:
    await recovery.request_password_reset(db, mailer, settings, body.email)
    return RecoveryAccepted(delivery=mailer.mode)  # type: ignore[arg-type]


@router.post(
    "/password-reset/confirm",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Set a new password with a reset token (signs out every device)",
    responses=responses(400, 422, 429),
)
async def confirm_reset(body: PasswordResetConfirm, db: DB, passwords: Passwords) -> Response:
    await recovery.confirm_password_reset(db, passwords, body.token, body.password)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post(
    "/email/verify/request",
    status_code=status.HTTP_202_ACCEPTED,
    response_model=RecoveryAccepted,
    summary="Send an e-mail verification link to the signed-in user",
    responses=responses(401, 403, 429, 503),
)
async def request_verify(
    user: CurrentUser, db: DB, mailer: MailerDep, settings: SettingsDep
) -> RecoveryAccepted:
    await recovery.request_email_verification(db, mailer, settings, user)
    return RecoveryAccepted(delivery=mailer.mode)  # type: ignore[arg-type]


@router.post(
    "/email/verify/confirm",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Confirm an e-mail address with a verification token",
    responses=responses(400, 422, 429),
)
async def confirm_verify(body: EmailVerifyConfirm, db: DB) -> Response:
    await recovery.confirm_email_verification(db, body.token)
    return Response(status_code=status.HTTP_204_NO_CONTENT)
