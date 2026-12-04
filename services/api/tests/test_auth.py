from __future__ import annotations

import uuid
from datetime import UTC, datetime, timedelta

import httpx
from sqlalchemy import select

from ava_api.db import models as m
from tests.conftest import register

PASSWORD = "correct horse battery"


async def test_register_returns_user_and_tokens(client: httpx.AsyncClient) -> None:
    resp = await client.post(
        "/api/v1/auth/register",
        json={"email": "  Layla@Example.COM ", "password": PASSWORD, "display_name": " Layla "},
    )
    assert resp.status_code == 201
    body = resp.json()
    assert body["user"]["email"] == "layla@example.com"
    assert body["user"]["display_name"] == "Layla"
    assert body["user"]["locale"] == "ar"
    assert body["user"]["created_at"].endswith("Z")
    uuid.UUID(body["user"]["id"])
    assert body["token_type"] == "bearer"
    assert body["expires_in"] == 900
    assert body["access_token"] and body["refresh_token"]
    assert "set-cookie" not in resp.headers  # mobile transport: no cookies


async def test_password_is_hashed_with_argon2id(client: httpx.AsyncClient, app) -> None:
    await register(client, "hash@example.com")
    async with app.state.sessionmaker() as db:
        stored = await db.scalar(select(m.User.password_hash))
    assert stored.startswith("$argon2id$")
    assert PASSWORD not in stored


async def test_duplicate_email_conflict_case_insensitive(client: httpx.AsyncClient) -> None:
    await register(client, "dup@example.com")
    resp = await client.post(
        "/api/v1/auth/register", json={"email": "DUP@example.com", "password": PASSWORD}
    )
    assert resp.status_code == 409
    assert resp.json()["error"]["code"] == "conflict"


async def test_register_validation_errors(client: httpx.AsyncClient) -> None:
    resp = await client.post(
        "/api/v1/auth/register",
        json={"email": "not-an-email", "password": "short", "locale": "fr"},
    )
    assert resp.status_code == 422
    err = resp.json()["error"]
    assert err["code"] == "validation_error"
    locs = {tuple(d["loc"]) for d in err["details"]}
    assert ("body", "email") in locs
    assert ("body", "password") in locs
    assert ("body", "locale") in locs
    assert all(set(d) == {"loc", "msg"} for d in err["details"])
    assert "short" not in resp.text  # input is never echoed back


async def test_password_length_bounds(client: httpx.AsyncClient) -> None:
    too_long = "x" * 129
    resp = await client.post(
        "/api/v1/auth/register", json={"email": "l@example.com", "password": too_long}
    )
    assert resp.status_code == 422
    ok = await client.post(
        "/api/v1/auth/register", json={"email": "l@example.com", "password": "x" * 10}
    )
    assert ok.status_code == 201


async def test_malformed_json_is_validation_error(client: httpx.AsyncClient) -> None:
    resp = await client.post(
        "/api/v1/auth/login", content=b"{not json", headers={"Content-Type": "application/json"}
    )
    assert resp.status_code == 422
    assert resp.json()["error"]["code"] == "validation_error"


async def test_login_success_and_failures(client: httpx.AsyncClient) -> None:
    await register(client, "login@example.com")
    ok = await client.post(
        "/api/v1/auth/login", json={"email": "LOGIN@example.com", "password": PASSWORD}
    )
    assert ok.status_code == 200
    assert ok.json()["user"]["email"] == "login@example.com"

    wrong = await client.post(
        "/api/v1/auth/login", json={"email": "login@example.com", "password": "wrong password!"}
    )
    unknown = await client.post(
        "/api/v1/auth/login", json={"email": "nobody@example.com", "password": PASSWORD}
    )
    for resp in (wrong, unknown):
        assert resp.status_code == 401
        assert resp.json()["error"]["code"] == "unauthorized"
        assert resp.headers["www-authenticate"] == "Bearer"
    assert wrong.json()["error"]["message"] == unknown.json()["error"]["message"]


async def test_refresh_rotation_and_reuse_detection(client: httpx.AsyncClient) -> None:
    u = await register(client, "rot@example.com")
    first = u.refresh_token

    r1 = await client.post("/api/v1/auth/refresh", json={"refresh_token": first})
    assert r1.status_code == 200
    second = r1.json()["refresh_token"]
    assert second and second != first

    r2 = await client.post("/api/v1/auth/refresh", json={"refresh_token": second})
    assert r2.status_code == 200
    third = r2.json()["refresh_token"]

    # Reusing an already rotated token revokes the whole family...
    reuse = await client.post("/api/v1/auth/refresh", json={"refresh_token": first})
    assert reuse.status_code == 401
    # ...including the newest, previously valid token.
    after = await client.post("/api/v1/auth/refresh", json={"refresh_token": third})
    assert after.status_code == 401

    # A separate login (new family) is unaffected.
    login = await client.post(
        "/api/v1/auth/login", json={"email": "rot@example.com", "password": PASSWORD}
    )
    fresh = await client.post(
        "/api/v1/auth/refresh", json={"refresh_token": login.json()["refresh_token"]}
    )
    assert fresh.status_code == 200


async def test_refresh_reuse_marks_family_revoked(client: httpx.AsyncClient, app) -> None:
    u = await register(client, "fam@example.com")
    await client.post("/api/v1/auth/refresh", json={"refresh_token": u.refresh_token})
    await client.post("/api/v1/auth/refresh", json={"refresh_token": u.refresh_token})
    async with app.state.sessionmaker() as db:
        rows = list(await db.scalars(select(m.RefreshToken)))
    assert len(rows) == 2
    assert len({r.family_id for r in rows}) == 1
    assert all(r.revoked_at is not None for r in rows)
    assert {r.revoked_reason for r in rows} == {"rotated", "reuse_detected"}
    assert all(len(r.token_hash) == 64 for r in rows)
    assert u.refresh_token not in {r.token_hash for r in rows}


async def test_refresh_errors(client: httpx.AsyncClient, app) -> None:
    missing = await client.post("/api/v1/auth/refresh")
    assert missing.status_code == 401
    bogus = await client.post("/api/v1/auth/refresh", json={"refresh_token": "x" * 43})
    assert bogus.status_code == 401
    short = await client.post("/api/v1/auth/refresh", json={"refresh_token": "abc"})
    assert short.status_code == 422

    u = await register(client, "exp@example.com")
    async with app.state.sessionmaker() as db:
        token = await db.scalar(select(m.RefreshToken))
        token.expires_at = datetime.now(UTC) - timedelta(seconds=1)
        await db.commit()
    expired = await client.post("/api/v1/auth/refresh", json={"refresh_token": u.refresh_token})
    assert expired.status_code == 401


async def test_logout_revokes_refresh_token(client: httpx.AsyncClient) -> None:
    u = await register(client, "out@example.com")
    resp = await client.post("/api/v1/auth/logout", json={"refresh_token": u.refresh_token})
    assert resp.status_code == 204
    again = await client.post("/api/v1/auth/refresh", json={"refresh_token": u.refresh_token})
    assert again.status_code == 401
    # Idempotent: unknown / missing tokens still 204.
    assert (await client.post("/api/v1/auth/logout")).status_code == 204
    assert (
        await client.post("/api/v1/auth/logout", json={"refresh_token": "y" * 43})
    ).status_code == 204


async def test_me_requires_valid_bearer(client: httpx.AsyncClient, app) -> None:
    u = await register(client, "me@example.com", display_name="Me", locale="en")
    ok = await client.get("/api/v1/me", headers=u.headers)
    assert ok.status_code == 200
    assert ok.json() == {
        "id": u.id,
        "email": "me@example.com",
        "display_name": "Me",
        "locale": "en",
        "created_at": ok.json()["created_at"],
        "email_verified_at": None,  # added in v1.2 (account recovery); unverified at signup
    }
    assert (await client.get("/api/v1/me")).status_code == 401
    for header in ("Bearer nonsense", "Basic abc", "Bearer"):
        resp = await client.get("/api/v1/me", headers={"Authorization": header})
        assert resp.status_code == 401, header
        assert resp.json()["error"]["code"] == "unauthorized"

    tokens = app.state.tokens
    expired = tokens.issue_access(uuid.UUID(u.id), now=datetime.now(UTC) - timedelta(hours=1))
    resp = await client.get("/api/v1/me", headers={"Authorization": f"Bearer {expired}"})
    assert resp.status_code == 401

    ghost = tokens.issue_access(uuid.uuid4())
    resp = await client.get("/api/v1/me", headers={"Authorization": f"Bearer {ghost}"})
    assert resp.status_code == 401


async def test_access_token_claims(client: httpx.AsyncClient, app) -> None:
    import jwt

    u = await register(client, "claims@example.com")
    claims = jwt.decode(
        u.access_token, app.state.settings.jwt_key, algorithms=["HS256"], issuer="ava-api"
    )
    assert claims["sub"] == u.id
    assert claims["typ"] == "access"
    assert claims["exp"] - claims["iat"] == 900
    assert claims["jti"]


async def test_patch_me(client: httpx.AsyncClient) -> None:
    u = await register(client, "patch@example.com", display_name="Old")
    resp = await client.patch("/api/v1/me", headers=u.headers, json={"locale": "en"})
    assert resp.status_code == 200
    assert resp.json()["locale"] == "en"
    assert resp.json()["display_name"] == "Old"
    resp = await client.patch("/api/v1/me", headers=u.headers, json={"display_name": None})
    assert resp.json()["display_name"] is None
    resp = await client.patch("/api/v1/me", headers=u.headers, json={"locale": "de"})
    assert resp.status_code == 422
    resp = await client.patch("/api/v1/me", headers=u.headers, json={"display_name": "x" * 101})
    assert resp.status_code == 422
