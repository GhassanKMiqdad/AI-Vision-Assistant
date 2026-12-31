"""R06: readiness, trusted proxy chain, durable deletion (crash + storage-failure recovery)."""

from __future__ import annotations

from datetime import UTC, datetime, timedelta

import pytest
from pydantic import ValidationError
from sqlalchemy import select, update
from starlette.requests import Request

from ava_api.db import models as m
from ava_api.deps import client_ip
from ava_api.engine import get_engine
from ava_api.main import create_app
from ava_api.services import cleanup
from ava_api.settings import Settings
from ava_api.storage import LocalStorage
from tests.conftest import make_client, register
from tests.helpers import upload

# --------------------------------------------------------------------------- readiness


async def test_ready_ok(client) -> None:
    r = await client.get("/api/v1/ready")
    assert r.status_code == 200
    assert r.json() == {"status": "ready", "checks": {"database": "ok", "storage": "ok"}}


async def test_ready_fails_when_database_is_down(app_factory) -> None:
    app = app_factory(database_url="postgresql+asyncpg://nobody:x@127.0.0.1:1/none")
    async with make_client(app) as c:
        r = await c.get("/api/v1/ready")
        live = await c.get("/api/v1/health")
    assert r.status_code == 503 and r.json()["checks"]["database"] == "unavailable"
    assert live.status_code == 200  # liveness stays up; readiness reports the dependency
    await app.state.db_engine.dispose()


async def test_ready_fails_when_storage_is_unusable(app_factory, tmp_path) -> None:
    import shutil

    root = tmp_path / "store"
    app = app_factory(storage_dir=root)
    # The volume disappears after start-up (unmounted / replaced): root is no directory.
    shutil.rmtree(root, ignore_errors=True)
    root.write_text("not a directory")
    async with make_client(app) as c:
        r = await c.get("/api/v1/ready")
    assert r.status_code == 503 and r.json()["checks"]["storage"] == "unavailable"


# --------------------------------------------------------------------------- proxy chain


def _req(peer: str, xff: str | None = None) -> Request:
    headers = [(b"x-forwarded-for", xff.encode())] if xff else []
    return Request({"type": "http", "headers": headers, "client": (peer, 1234)})


def _settings(**kw) -> Settings:
    return Settings(env="test", jwt_secret="x" * 40, **kw)


def test_proxy_headers_ignored_by_default() -> None:
    assert client_ip(_req("203.0.113.9", "1.2.3.4"), _settings()) == "203.0.113.9"


def test_spoofed_leftmost_entry_is_not_trusted() -> None:
    s = _settings(trust_proxy_headers=True, trusted_proxies=["10.0.0.0/8"])
    # client forged "1.1.1.1"; the proxy (10.0.0.5) appended the real client 198.51.100.7
    assert client_ip(_req("10.0.0.5", "1.1.1.1, 198.51.100.7"), s) == "198.51.100.7"


def test_headers_from_untrusted_peer_are_ignored() -> None:
    s = _settings(trust_proxy_headers=True, trusted_proxies=["10.0.0.0/8"])
    assert client_ip(_req("203.0.113.9", "198.51.100.7"), s) == "203.0.113.9"


def test_multiple_trusted_hops_are_skipped() -> None:
    s = _settings(trust_proxy_headers=True, trusted_proxies=["10.0.0.0/8", "172.16.0.0/12"])
    xff = "198.51.100.7, 172.20.0.3"  # client, then an inner trusted proxy
    assert client_ip(_req("10.0.0.5", xff), s) == "198.51.100.7"


def test_malformed_hop_stops_the_walk() -> None:
    s = _settings(trust_proxy_headers=True, trusted_proxies=["10.0.0.0/8"])
    assert client_ip(_req("10.0.0.5", "not-an-ip"), s) == "10.0.0.5"


def test_trusting_headers_requires_an_explicit_proxy_list() -> None:
    with pytest.raises(ValidationError):
        _settings(trust_proxy_headers=True)
    with pytest.raises(ValidationError):
        _settings(trust_proxy_headers=True, trusted_proxies=["not-a-network"])


# --------------------------------------------------------------------------- durable deletion


class FlakyStorage(LocalStorage):
    """LocalStorage whose deletes fail while `broken` is True."""

    broken = True

    async def delete_prefix(self, prefix: str) -> int:
        if self.broken:
            raise OSError("storage offline")
        return await super().delete_prefix(prefix)


def _files(root) -> list:
    return [p for p in root.rglob("*") if p.is_file()]


async def _due_now(app) -> None:
    async with app.state.sessionmaker() as db:
        await db.execute(
            update(m.StorageCleanup).values(
                next_attempt_at=datetime.now(UTC) - timedelta(seconds=1)
            )
        )
        await db.commit()


async def _jobs(app) -> list[m.StorageCleanup]:
    async with app.state.sessionmaker() as db:
        return list((await db.execute(select(m.StorageCleanup))).scalars())


async def test_failed_file_deletion_is_retried_until_done(
    settings_factory, storage_dir, fake_engine, app
) -> None:
    storage = FlakyStorage(storage_dir)
    flaky = create_app(settings_factory(), storage=storage)
    flaky.dependency_overrides[get_engine] = lambda: fake_engine
    async with make_client(flaky) as c:
        user = await register(c, "flaky@example.com")
        sid = (await upload(c, user))["id"]
        assert (await c.delete(f"/api/v1/sessions/{sid}", headers=user.headers)).status_code == 204
        # The session is gone for the user immediately…
        assert (await c.get(f"/api/v1/sessions/{sid}", headers=user.headers)).status_code == 404
    # …but its files could not be removed: a durable job remains, with backoff.
    assert _files(storage_dir)
    [job] = await _jobs(flaky)
    assert job.reason == "session_deleted" and job.attempts == 1 and job.last_error == "OSError"

    storage.broken = False
    assert await cleanup.run_pending(flaky.state.sessionmaker, storage) == (0, 0)  # backoff
    await _due_now(flaky)
    assert await cleanup.run_pending(flaky.state.sessionmaker, storage) == (1, 0)
    assert _files(storage_dir) == [] and await _jobs(flaky) == []
    await flaky.state.db_engine.dispose()


async def test_pending_cleanup_survives_restart_and_runs_at_startup(
    settings_factory, storage_dir, fake_engine, app
) -> None:
    storage = FlakyStorage(storage_dir)
    first = create_app(settings_factory(), storage=storage)
    first.dependency_overrides[get_engine] = lambda: fake_engine
    async with make_client(first) as c:
        user = await register(c, "restart@example.com")
        await upload(c, user)
        assert (await c.delete("/api/v1/me", headers=user.headers)).status_code == 204
    assert _files(storage_dir) and len(await _jobs(first)) == 1
    await _due_now(first)
    await first.state.db_engine.dispose()  # "process stops"

    # A new process starts: its lifespan sweeper must finish the job without any request.
    healthy = LocalStorage(storage_dir)
    second = create_app(settings_factory(cleanup_interval_seconds=3600), storage=healthy)
    async with second.router.lifespan_context(second):
        for _ in range(50):
            if not await _jobs(second):
                break
            import asyncio

            await asyncio.sleep(0.05)
        assert await _jobs(second) == []
    assert _files(storage_dir) == []


def test_prod_refuses_live_vision_without_explicit_sync_ack(monkeypatch) -> None:
    monkeypatch.setenv("AVA_VISION_PROVIDER", "ollama")
    with pytest.raises(ValidationError):
        Settings(env="prod", jwt_secret="x" * 40)
    ok = Settings(env="prod", jwt_secret="x" * 40, allow_sync_vision_in_prod=True)
    assert ok.allow_sync_vision_in_prod
    monkeypatch.setenv("AVA_VISION_PROVIDER", "none")
    assert Settings(env="prod", jwt_secret="x" * 40).env == "prod"
