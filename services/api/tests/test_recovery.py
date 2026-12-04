"""Account recovery: password reset + e-mail verification over the local outbox."""

from __future__ import annotations

import email
import re
from datetime import UTC, datetime, timedelta

import pytest
from sqlalchemy import update

from ava_api.db import models as m
from tests.conftest import make_client, register


@pytest.fixture
async def mail_app(app_factory, tmp_path):
    outbox = tmp_path / "mail"
    application = app_factory(mail_outbox_dir=outbox, public_web_url="https://ava.example")
    application.state.outbox = outbox
    yield application


def _messages(outbox) -> list[email.message.Message]:
    files = sorted(outbox.glob("*.eml")) if outbox.exists() else []
    return [email.message_from_bytes(f.read_bytes()) for f in files]


def _token(msg) -> str:
    body = msg.get_payload(decode=True).decode()
    match = re.search(r"https://ava\.example/(ar|en)/[a-z-]+\?token=([A-Za-z0-9_-]+)", body)
    assert match, body
    return match.group(2)


async def test_password_reset_full_flow(mail_app) -> None:
    async with make_client(mail_app) as c:
        user = await register(c, "reset@example.com", locale="ar")
        r = await c.post("/api/v1/auth/password-reset/request", json={"email": "RESET@example.com"})
        assert r.status_code == 202 and r.json() == {"status": "accepted", "delivery": "outbox"}
        [msg] = _messages(mail_app.state.outbox)
        assert msg["To"] == "reset@example.com"
        assert "/ar/reset-password?token=" in msg.get_payload(decode=True).decode()
        token = _token(msg)

        ok = await c.post(
            "/api/v1/auth/password-reset/confirm",
            json={"token": token, "password": "a brand new secret"},
        )
        assert ok.status_code == 204
        # single use
        again = await c.post(
            "/api/v1/auth/password-reset/confirm",
            json={"token": token, "password": "another secret 123"},
        )
        assert again.status_code == 400 and again.json()["error"]["details"] == {"param": "token"}
        # old password fails, new works; old refresh token revoked (signed out everywhere)
        old = await c.post(
            "/api/v1/auth/login",
            json={"email": "reset@example.com", "password": "correct horse battery"},
        )
        assert old.status_code == 401
        new = await c.post(
            "/api/v1/auth/login",
            json={"email": "reset@example.com", "password": "a brand new secret"},
        )
        assert new.status_code == 200
        assert new.json()["user"]["email_verified_at"] is not None
        refreshed = await c.post("/api/v1/auth/refresh", json={"refresh_token": user.refresh_token})
        assert refreshed.status_code == 401


async def test_unknown_email_gets_identical_response_and_no_mail(mail_app) -> None:
    async with make_client(mail_app) as c:
        r = await c.post(
            "/api/v1/auth/password-reset/request", json={"email": "nobody@example.com"}
        )
        assert r.status_code == 202 and r.json() == {"status": "accepted", "delivery": "outbox"}
    assert _messages(mail_app.state.outbox) == []


async def test_expired_and_superseded_tokens_are_rejected(mail_app) -> None:
    async with make_client(mail_app) as c:
        await register(c, "exp@example.com")
        await c.post("/api/v1/auth/password-reset/request", json={"email": "exp@example.com"})
        first = _token(_messages(mail_app.state.outbox)[0])
        await c.post("/api/v1/auth/password-reset/request", json={"email": "exp@example.com"})
        second = _token(_messages(mail_app.state.outbox)[1])
        r = await c.post(
            "/api/v1/auth/password-reset/confirm",
            json={"token": first, "password": "superseded pass"},
        )
        assert r.status_code == 400  # a newer link invalidates older ones
        async with mail_app.state.sessionmaker() as db:
            await db.execute(
                update(m.AuthToken).values(expires_at=datetime.now(UTC) - timedelta(seconds=1))
            )
            await db.commit()
        r = await c.post(
            "/api/v1/auth/password-reset/confirm",
            json={"token": second, "password": "too late pass"},
        )
        assert r.status_code == 400


async def test_email_verification(mail_app) -> None:
    async with make_client(mail_app) as c:
        user = await register(c, "verify@example.com", locale="en")
        assert (await c.get("/api/v1/me", headers=user.headers)).json()["email_verified_at"] is None
        r = await c.post("/api/v1/auth/email/verify/request", headers=user.headers)
        assert r.status_code == 202
        [msg] = _messages(mail_app.state.outbox)
        assert "/en/verify-email?token=" in msg.get_payload(decode=True).decode()
        token = _token(msg)
        assert (
            await c.post("/api/v1/auth/email/verify/confirm", json={"token": token})
        ).status_code == 204
        assert (await c.get("/api/v1/me", headers=user.headers)).json()[
            "email_verified_at"
        ] is not None
        # a verify token cannot reset a password
        r = await c.post(
            "/api/v1/auth/password-reset/confirm",
            json={"token": token, "password": "cross purpose pw"},
        )
        assert r.status_code == 400


async def test_disabled_delivery_never_pretends_to_send(app_factory, tmp_path) -> None:
    application = app_factory(mail_delivery="disabled", mail_outbox_dir=tmp_path / "mail")
    async with make_client(application) as c:
        await register(c, "off@example.com")
        r = await c.post("/api/v1/auth/password-reset/request", json={"email": "off@example.com"})
        assert r.status_code == 503 and r.json()["error"]["code"] == "provider_unavailable"
        caps = (await c.get("/api/v1/capabilities")).json()
        assert caps["account"] == {"email_delivery": "disabled"}
    assert not (tmp_path / "mail").exists()


def test_smtp_requires_host_and_sender() -> None:
    from pydantic import ValidationError

    from ava_api.settings import Settings

    with pytest.raises(ValidationError):
        Settings(env="test", jwt_secret="x" * 40, mail_delivery="smtp")
