from __future__ import annotations

from pathlib import Path

import httpx
from sqlalchemy import func, select

from ava_api.db import models as m
from tests.conftest import register
from tests.helpers import upload


async def test_delete_me_cascades_everything(
    client: httpx.AsyncClient, app, storage_dir: Path
) -> None:
    alice = await register(client, "gone@example.com")
    bob = await register(client, "stays@example.com")
    for _ in range(2):
        sid = (await upload(client, alice))["id"]
        await client.post(
            f"/api/v1/sessions/{sid}/analyses", headers=alice.headers, json={"kind": "ocr"}
        )
        await client.post(
            f"/api/v1/sessions/{sid}/messages", headers=alice.headers, json={"content": "q"}
        )
    bob_sid = (await upload(client, bob))["id"]

    resp = await client.delete("/api/v1/me", headers=alice.headers)
    assert resp.status_code == 204
    assert not (storage_dir / "users" / alice.id).exists()
    assert (storage_dir / "users" / bob.id / "sessions" / bob_sid / "preview.jpg").is_file()

    async with app.state.sessionmaker() as db:
        assert await db.scalar(select(func.count()).select_from(m.User)) == 1
        assert await db.scalar(select(func.count()).select_from(m.Session)) == 1
        assert await db.scalar(select(func.count()).select_from(m.Analysis)) == 0
        assert await db.scalar(select(func.count()).select_from(m.Message)) == 0
        tokens = await db.scalar(select(func.count()).select_from(m.RefreshToken))
        assert tokens == 1  # only bob's

    assert (await client.get("/api/v1/me", headers=alice.headers)).status_code == 401
    refresh = await client.post("/api/v1/auth/refresh", json={"refresh_token": alice.refresh_token})
    assert refresh.status_code == 401
    login = await client.post(
        "/api/v1/auth/login",
        json={"email": "gone@example.com", "password": "correct horse battery"},
    )
    assert login.status_code == 401
    # The e-mail can be registered again.
    await register(client, "gone@example.com")
