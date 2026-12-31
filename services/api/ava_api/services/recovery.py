"""Password reset and e-mail verification (single-use, hashed, expiring tokens)."""

from __future__ import annotations

import hashlib
import logging
import secrets
from datetime import UTC, datetime, timedelta

from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from ava_api.db import models as m
from ava_api.errors import BadRequest
from ava_api.mail import Mailer
from ava_api.security import PasswordService
from ava_api.settings import Settings

log = logging.getLogger("ava_api.recovery")

_TEXT = {
    "reset_password": {
        "en": (
            "Reset your AI Vision Assistant password",
            "Someone asked to reset the password for this account.\n\n"
            "Open this link within {ttl} minutes to choose a new password:\n{link}\n\n"
            "If it wasn't you, ignore this message; your password stays the same.",
        ),
        "ar": (
            "إعادة تعيين كلمة مرور مساعد الرؤية",
            "طُلبت إعادة تعيين كلمة المرور لهذا الحساب.\n\n"
            "افتح هذا الرابط خلال {ttl} دقيقة لاختيار كلمة مرور جديدة:\n{link}\n\n"
            "إذا لم تكن أنت صاحب الطلب فتجاهل هذه الرسالة؛ ستبقى كلمة المرور كما هي.",
        ),
    },
    "verify_email": {
        "en": (
            "Confirm your e-mail for AI Vision Assistant",
            "Open this link within {ttl} hours to confirm this address:\n{link}\n",
        ),
        "ar": (
            "تأكيد بريدك في مساعد الرؤية",
            "افتح هذا الرابط خلال {ttl} ساعة لتأكيد هذا العنوان:\n{link}\n",
        ),
    },
}


def _hash(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()


async def _issue(db: AsyncSession, user: m.User, purpose: str, ttl: timedelta) -> str:
    # Older unused tokens of the same purpose stop working.
    await db.execute(
        update(m.AuthToken)
        .where(
            m.AuthToken.user_id == user.id,
            m.AuthToken.purpose == purpose,
            m.AuthToken.used_at.is_(None),
        )
        .values(used_at=datetime.now(UTC))
    )
    raw = secrets.token_urlsafe(32)
    db.add(
        m.AuthToken(
            user_id=user.id,
            purpose=purpose,
            token_hash=_hash(raw),
            expires_at=datetime.now(UTC) + ttl,
        )
    )
    await db.commit()
    return raw


async def _send(mailer: Mailer, settings: Settings, user: m.User, purpose: str, raw: str) -> None:
    locale = user.locale if user.locale in ("ar", "en") else "ar"
    path = "reset-password" if purpose == "reset_password" else "verify-email"
    link = f"{settings.public_web_url.rstrip('/')}/{locale}/{path}?token={raw}"
    ttl = (
        settings.reset_token_ttl_minutes
        if purpose == "reset_password"
        else settings.verify_token_ttl_hours
    )
    subject, body = _TEXT[purpose][locale]
    await mailer.send(user.email, subject, body.format(link=link, ttl=ttl))


async def request_password_reset(
    db: AsyncSession, mailer: Mailer, settings: Settings, email: str
) -> None:
    """Same observable result whether or not the address has an account (no enumeration)."""
    user = await db.scalar(select(m.User).where(m.User.email == email.strip().lower()))
    if user is None:
        log.info("password_reset_unknown_email")
        return
    raw = await _issue(
        db, user, "reset_password", timedelta(minutes=settings.reset_token_ttl_minutes)
    )
    await _send(mailer, settings, user, "reset_password", raw)
    log.info("password_reset_sent", extra={"user_id": str(user.id), "delivery": mailer.mode})


async def _consume(db: AsyncSession, raw: str, purpose: str) -> m.User:
    token = await db.scalar(select(m.AuthToken).where(m.AuthToken.token_hash == _hash(raw)))
    now = datetime.now(UTC)
    if (
        token is None
        or token.purpose != purpose
        or token.used_at is not None
        or token.expires_at <= now
    ):
        raise BadRequest("This link is invalid or has expired.", details={"param": "token"})
    token.used_at = now
    user = await db.get(m.User, token.user_id)
    assert user is not None  # FK cascade: a token never outlives its user
    return user


async def confirm_password_reset(
    db: AsyncSession, passwords: PasswordService, raw: str, new_password: str
) -> None:
    user = await _consume(db, raw, "reset_password")
    user.password_hash = await passwords.hash(new_password)
    now = datetime.now(UTC)
    # Log out everywhere: every refresh token of the account is revoked.
    await db.execute(
        update(m.RefreshToken)
        .where(m.RefreshToken.user_id == user.id, m.RefreshToken.revoked_at.is_(None))
        .values(revoked_at=now, revoked_reason="password_reset")
    )
    if user.email_verified_at is None:
        user.email_verified_at = now  # the reset link proved control of the address
    await db.commit()
    log.info("password_reset_completed", extra={"user_id": str(user.id)})


async def request_email_verification(
    db: AsyncSession, mailer: Mailer, settings: Settings, user: m.User
) -> None:
    raw = await _issue(db, user, "verify_email", timedelta(hours=settings.verify_token_ttl_hours))
    await _send(mailer, settings, user, "verify_email", raw)


async def confirm_email_verification(db: AsyncSession, raw: str) -> None:
    user = await _consume(db, raw, "verify_email")
    user.email_verified_at = datetime.now(UTC)
    await db.commit()
