"""Test harness.

* Database: ``AVA_TEST_DATABASE_URL`` (e.g. PostgreSQL ``ava_test``) when set, else a
  temporary SQLite file (aiosqlite). The schema is created once per test session from
  the ORM metadata and dropped at the end; every test starts from empty tables.
* The AI engine is always a :class:`FakeEngine` injected via dependency overrides.
"""

from __future__ import annotations

import asyncio
import os
import secrets
from collections.abc import AsyncIterator, Callable
from pathlib import Path
from typing import Any

os.environ.setdefault("AVA_ENV", "test")
os.environ.setdefault("AVA_ENV_FILE", "")  # a developer's .env must not change test results
os.environ.setdefault("AVA_LOG_LEVEL", "WARNING")
os.environ.setdefault("AVA_DATABASE_URL", "sqlite+aiosqlite://")
os.environ.setdefault("AVA_JWT_SECRET", secrets.token_urlsafe(48))  # per run, never stored

import httpx
import pytest
from sqlalchemy import delete

from ava_api.db import Base
from ava_api.db.session import create_engine
from ava_api.engine import get_engine
from ava_api.main import create_app
from ava_api.settings import Settings
from tests.fakes import FakeEngine

TEST_JWT_SECRET = os.environ["AVA_JWT_SECRET"]


@pytest.fixture(scope="session")
def database_url(tmp_path_factory: pytest.TempPathFactory) -> str:
    url = os.environ.get("AVA_TEST_DATABASE_URL")
    if not url:
        url = f"sqlite+aiosqlite:///{tmp_path_factory.mktemp('db') / 'test.sqlite3'}"

    async def _reset(create: bool) -> None:
        engine = create_engine(url)
        async with engine.begin() as conn:
            await conn.run_sync(Base.metadata.drop_all)
            if create:
                await conn.run_sync(Base.metadata.create_all)
        await engine.dispose()

    asyncio.run(_reset(create=True))
    yield url
    asyncio.run(_reset(create=False))


@pytest.fixture
def is_postgres(database_url: str) -> bool:
    return database_url.startswith("postgresql")


@pytest.fixture
def storage_dir(tmp_path: Path) -> Path:
    return tmp_path / "storage"


@pytest.fixture
def settings_factory(database_url: str, storage_dir: Path) -> Callable[..., Settings]:
    def make(**overrides: Any) -> Settings:
        values: dict[str, Any] = {
            "env": "test",
            "database_url": database_url,
            "storage_dir": storage_dir,
            "jwt_secret": TEST_JWT_SECRET,
            "log_level": "WARNING",
            # Cheap hashing for tests (production uses the RFC 9106 defaults).
            "argon2_time_cost": 1,
            "argon2_memory_kib": 8,
            "argon2_parallelism": 1,
            "rate_limit_auth_per_minute": 10_000,
            "rate_limit_uploads_per_hour": 10_000,
            "rate_limit_ai_per_hour": 10_000,
            "cookie_secure": True,
        }
        values.update(overrides)
        return Settings(**values)

    return make


@pytest.fixture
def fake_engine() -> FakeEngine:
    return FakeEngine()


@pytest.fixture
def app_factory(
    settings_factory: Callable[..., Settings], fake_engine: FakeEngine
) -> AsyncIterator[Callable[..., Any]]:
    apps: list[Any] = []

    def make(**overrides: Any) -> Any:
        app = create_app(settings_factory(**overrides))
        app.dependency_overrides[get_engine] = lambda: fake_engine
        apps.append(app)
        return app

    return make


async def _truncate(app: Any) -> None:
    async with app.state.db_engine.begin() as conn:
        for table in reversed(Base.metadata.sorted_tables):
            await conn.execute(delete(table))


@pytest.fixture
async def app(app_factory: Callable[..., Any]) -> AsyncIterator[Any]:
    application = app_factory()
    await _truncate(application)
    yield application
    await application.state.db_engine.dispose()


def make_client(application: Any, **kwargs: Any) -> httpx.AsyncClient:
    return httpx.AsyncClient(
        transport=httpx.ASGITransport(app=application, raise_app_exceptions=False),
        base_url="https://testserver",
        **kwargs,
    )


@pytest.fixture
async def client(app: Any) -> AsyncIterator[httpx.AsyncClient]:
    async with make_client(app) as c:
        yield c


class UserHandle:
    def __init__(self, client: httpx.AsyncClient, data: dict[str, Any]) -> None:
        self.client = client
        self.data = data
        self.id: str = data["user"]["id"]
        self.access_token: str = data["access_token"]
        self.refresh_token: str | None = data["refresh_token"]

    @property
    def headers(self) -> dict[str, str]:
        return {"Authorization": f"Bearer {self.access_token}"}


async def register(
    client: httpx.AsyncClient, email: str = "a@example.com", **extra: Any
) -> UserHandle:
    body = {"email": email, "password": "correct horse battery", **extra}
    resp = await client.post("/api/v1/auth/register", json=body)
    assert resp.status_code == 201, resp.text
    return UserHandle(client, resp.json())


@pytest.fixture
async def user(client: httpx.AsyncClient) -> UserHandle:
    return await register(client, "alice@example.com", display_name="Alice", locale="en")


@pytest.fixture
async def other_user(client: httpx.AsyncClient) -> UserHandle:
    return await register(client, "bob@example.com", locale="ar")
