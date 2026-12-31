"""Password hashing (Argon2id), access JWTs (HS256) and opaque refresh tokens."""

from __future__ import annotations

import hashlib
import secrets
import uuid
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta

import anyio.to_thread
import jwt
from argon2 import PasswordHasher, Type
from argon2.exceptions import InvalidHashError, VerificationError, VerifyMismatchError

from ava_api.settings import Settings


class PasswordService:
    def __init__(self, settings: Settings) -> None:
        self._hasher = PasswordHasher(
            time_cost=settings.argon2_time_cost,
            memory_cost=settings.argon2_memory_kib,
            parallelism=settings.argon2_parallelism,
            type=Type.ID,
        )
        # Verified against when the e-mail is unknown, to keep timing uniform.
        self._dummy_hash = self._hasher.hash(secrets.token_urlsafe(16))

    async def hash(self, password: str) -> str:
        return await anyio.to_thread.run_sync(self._hasher.hash, password)

    async def verify(self, password_hash: str | None, password: str) -> bool:
        target = password_hash or self._dummy_hash

        def _verify() -> bool:
            try:
                return self._hasher.verify(target, password)
            except (VerifyMismatchError, VerificationError, InvalidHashError):
                return False

        ok = await anyio.to_thread.run_sync(_verify)
        return ok and password_hash is not None

    def needs_rehash(self, password_hash: str) -> bool:
        return self._hasher.check_needs_rehash(password_hash)


@dataclass(frozen=True, slots=True)
class AccessClaims:
    user_id: uuid.UUID
    jti: str
    expires_at: datetime


class TokenError(Exception):
    pass


class TokenService:
    algorithm = "HS256"

    def __init__(self, settings: Settings) -> None:
        self._key = settings.jwt_key
        self._issuer = settings.jwt_issuer
        self.access_ttl = timedelta(seconds=settings.access_token_ttl_seconds)
        self.refresh_ttl = timedelta(days=settings.refresh_token_ttl_days)

    def issue_access(self, user_id: uuid.UUID, *, now: datetime | None = None) -> str:
        now = now or datetime.now(UTC)
        payload = {
            "sub": str(user_id),
            "iat": int(now.timestamp()),
            "exp": int((now + self.access_ttl).timestamp()),
            "typ": "access",
            "jti": uuid.uuid4().hex,
            "iss": self._issuer,
        }
        return jwt.encode(payload, self._key, algorithm=self.algorithm)

    def decode_access(self, token: str) -> AccessClaims:
        try:
            payload = jwt.decode(
                token,
                self._key,
                algorithms=[self.algorithm],
                issuer=self._issuer,
                options={"require": ["sub", "exp", "iat", "typ", "jti"]},
                leeway=5,
            )
        except jwt.PyJWTError as exc:
            raise TokenError("invalid token") from exc
        if payload.get("typ") != "access":
            raise TokenError("wrong token type")
        try:
            user_id = uuid.UUID(str(payload["sub"]))
        except ValueError as exc:
            raise TokenError("invalid subject") from exc
        return AccessClaims(
            user_id=user_id,
            jti=str(payload["jti"]),
            expires_at=datetime.fromtimestamp(payload["exp"], UTC),
        )

    @staticmethod
    def new_refresh_token() -> tuple[str, str]:
        """Returns ``(token, sha256_hex)`` — 256 bits of entropy, URL-safe."""
        token = secrets.token_urlsafe(32)
        return token, hash_refresh_token(token)


def hash_refresh_token(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()
