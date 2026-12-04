"""Registration, login, refresh-token rotation with reuse detection, logout, account deletion."""

from __future__ import annotations

import logging
import uuid
from dataclasses import dataclass
from datetime import UTC, datetime

from sqlalchemy import select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from ava_api.db import models as m
from ava_api.errors import Conflict, Unauthorized
from ava_api.schemas.auth import LoginRequest, RegisterRequest, UpdateUserRequest
from ava_api.security import PasswordService, TokenService, hash_refresh_token
from ava_api.services import cleanup
from ava_api.storage import Storage, user_prefix

log = logging.getLogger("ava_api.auth")


@dataclass(frozen=True, slots=True)
class IssuedTokens:
    user: m.User
    access_token: str
    refresh_token: str
    expires_in: int


class AuthService:
    def __init__(self, db: AsyncSession, passwords: PasswordService, tokens: TokenService) -> None:
        self.db = db
        self.passwords = passwords
        self.tokens = tokens

    async def register(self, body: RegisterRequest) -> IssuedTokens:
        existing = await self.db.scalar(select(m.User.id).where(m.User.email == body.email))
        if existing is not None:
            raise Conflict("This e-mail is already registered")
        user = m.User(
            email=body.email,
            password_hash=await self.passwords.hash(body.password),
            display_name=body.display_name,
            locale=body.locale,
        )
        self.db.add(user)
        try:
            await self.db.flush()
        except IntegrityError as exc:  # concurrent registration of the same e-mail
            await self.db.rollback()
            raise Conflict("This e-mail is already registered") from exc
        issued = await self._issue(user, family_id=uuid.uuid4())
        await self.db.commit()
        log.info("user_registered", extra={"user_id": str(user.id)})
        return issued

    async def login(self, body: LoginRequest) -> IssuedTokens:
        user = await self.db.scalar(select(m.User).where(m.User.email == body.email))
        ok = await self.passwords.verify(user.password_hash if user else None, body.password)
        if not ok or user is None:
            log.info("login_failed")
            raise Unauthorized("Invalid e-mail or password")
        if self.passwords.needs_rehash(user.password_hash):
            user.password_hash = await self.passwords.hash(body.password)
        issued = await self._issue(user, family_id=uuid.uuid4())
        await self.db.commit()
        log.info("login_succeeded", extra={"user_id": str(user.id)})
        return issued

    async def refresh(self, raw_token: str) -> IssuedTokens:
        now = datetime.now(UTC)
        token = await self.db.scalar(
            select(m.RefreshToken)
            .where(m.RefreshToken.token_hash == hash_refresh_token(raw_token))
            .with_for_update()
        )
        if token is None:
            raise Unauthorized("Invalid refresh token")
        if token.revoked_at is not None:
            # A rotated (or revoked) token was presented again: assume theft and
            # revoke every token descending from the same login.
            await self._revoke_family(token.family_id, now, reason="reuse_detected")
            await self.db.commit()
            log.warning(
                "refresh_token_reuse_detected",
                extra={"user_id": str(token.user_id), "family_id": str(token.family_id)},
            )
            raise Unauthorized("Refresh token has been revoked")
        if token.expires_at <= now:
            raise Unauthorized("Refresh token has expired")
        user = await self.db.get(m.User, token.user_id)
        if user is None:  # pragma: no cover - FK cascade makes this unreachable
            raise Unauthorized("Invalid refresh token")
        token.revoked_at = now
        token.revoked_reason = "rotated"
        issued = await self._issue(user, family_id=token.family_id)
        await self.db.commit()
        return issued

    async def logout(self, raw_token: str | None) -> None:
        if not raw_token:
            return
        token = await self.db.scalar(
            select(m.RefreshToken).where(m.RefreshToken.token_hash == hash_refresh_token(raw_token))
        )
        if token is None:
            return
        # Logging out ends the whole login (family), not only the current token.
        await self._revoke_family(token.family_id, datetime.now(UTC), reason="logout")
        await self.db.commit()

    async def _revoke_family(self, family_id: uuid.UUID, now: datetime, *, reason: str) -> None:
        await self.db.execute(
            update(m.RefreshToken)
            .where(m.RefreshToken.family_id == family_id, m.RefreshToken.revoked_at.is_(None))
            .values(revoked_at=now, revoked_reason=reason)
        )

    async def _issue(self, user: m.User, *, family_id: uuid.UUID) -> IssuedTokens:
        raw, digest = self.tokens.new_refresh_token()
        now = datetime.now(UTC)
        self.db.add(
            m.RefreshToken(
                user_id=user.id,
                family_id=family_id,
                token_hash=digest,
                created_at=now,
                expires_at=now + self.tokens.refresh_ttl,
            )
        )
        await self.db.flush()
        return IssuedTokens(
            user=user,
            access_token=self.tokens.issue_access(user.id, now=now),
            refresh_token=raw,
            expires_in=int(self.tokens.access_ttl.total_seconds()),
        )


async def update_user(db: AsyncSession, user: m.User, body: UpdateUserRequest) -> m.User:
    fields = body.model_fields_set
    if "display_name" in fields:
        user.display_name = body.display_name
    if "locale" in fields and body.locale is not None:
        user.locale = body.locale
    await db.commit()
    await db.refresh(user)
    return user


async def delete_account(db: AsyncSession, storage: Storage, user: m.User) -> None:
    """Delete the user row (DB cascades to every owned row), then all stored files.

    A cleanup job is committed with the deletion, so a crash or a storage failure after
    the commit is retried by the sweeper (``services/cleanup.py``) instead of orphaning
    files; the user never sees rows whose images are gone.
    """
    user_id = user.id
    # Row deletion and the cleanup job commit together (durable deletion, R06).
    job = cleanup.enqueue(db, user_prefix(user_id), "account_deleted")
    await db.delete(user)
    await db.commit()
    await cleanup.attempt(db, storage, job)
    log.info("account_deleted", extra={"user_id": str(user_id)})
