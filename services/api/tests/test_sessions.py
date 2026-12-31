"""History: list/search/pagination/pin/tags/delete, ownership isolation."""

from __future__ import annotations

from pathlib import Path

import httpx

from tests.fakes import sample_result
from tests.helpers import upload


def _files(storage_dir: Path) -> list[Path]:
    return [p for p in storage_dir.rglob("*") if p.is_file()]


async def test_get_session_detail(client: httpx.AsyncClient, user) -> None:
    created = await upload(client, user)
    resp = await client.get(f"/api/v1/sessions/{created['id']}", headers=user.headers)
    assert resp.status_code == 200
    assert resp.json() == created


async def test_ownership_isolation(client: httpx.AsyncClient, user, other_user) -> None:
    sid = (await upload(client, user))["id"]
    h = other_user.headers
    base = f"/api/v1/sessions/{sid}"
    checks = [
        await client.get(base, headers=h),
        await client.patch(base, headers=h, json={"title": "mine now"}),
        await client.get(f"{base}/image", headers=h),
        await client.get(f"{base}/export", headers=h),
        await client.post(f"{base}/analyses", headers=h, json={"kind": "describe"}),
        await client.post(f"{base}/messages", headers=h, json={"content": "hi"}),
        await client.delete(base, headers=h),
    ]
    for resp in checks:
        assert resp.status_code == 404, resp.request.url
        assert resp.json()["error"]["code"] == "not_found"
    listing = await client.get("/api/v1/sessions", headers=h)
    assert listing.json()["items"] == []
    # Owner still has it, untouched.
    owner = await client.get(base, headers=user.headers)
    assert owner.status_code == 200
    assert owner.json()["title"] == "photo"
    assert owner.json()["messages"] == []


async def test_unknown_and_invalid_ids(client: httpx.AsyncClient, user) -> None:
    resp = await client.get(
        "/api/v1/sessions/00000000-0000-4000-8000-000000000000", headers=user.headers
    )
    assert resp.status_code == 404
    resp = await client.get("/api/v1/sessions/not-a-uuid", headers=user.headers)
    assert resp.status_code == 422


async def test_patch_title_pin_tags(client: httpx.AsyncClient, user) -> None:
    sid = (await upload(client, user))["id"]
    resp = await client.patch(
        f"/api/v1/sessions/{sid}",
        headers=user.headers,
        json={
            "title": "  Electricity   bill ",
            "pinned": True,
            "tags": ["bills", " home ", "bills"],
        },
    )
    assert resp.status_code == 200
    body = resp.json()
    assert body["title"] == "Electricity bill"
    assert body["pinned"] is True
    assert body["tags"] == ["bills", "home"]
    assert "image" not in body  # SessionSummary
    for bad in (
        {"title": ""},
        {"title": "   "},
        {"title": "x" * 201},
        {"tags": [f"t{i}" for i in range(11)]},
        {"tags": ["x" * 33]},
        {"tags": [" "]},
        {"pinned": "maybe"},
    ):
        r = await client.patch(f"/api/v1/sessions/{sid}", headers=user.headers, json=bad)
        assert r.status_code == 422, bad
        assert r.json()["error"]["code"] == "validation_error"


async def test_list_order_filters_and_pagination(client: httpx.AsyncClient, user) -> None:
    ids = [(await upload(client, user, title=f"s{i}"))["id"] for i in range(5)]
    resp = await client.get("/api/v1/sessions", headers=user.headers)
    assert [i["id"] for i in resp.json()["items"]] == list(reversed(ids))
    assert resp.json()["next_cursor"] is None

    # Paginate two at a time, collecting everything exactly once.
    seen: list[str] = []
    cursor = None
    pages = 0
    while True:
        params = {"limit": 2, **({"cursor": cursor} if cursor else {})}
        page = (await client.get("/api/v1/sessions", headers=user.headers, params=params)).json()
        seen += [i["id"] for i in page["items"]]
        pages += 1
        cursor = page["next_cursor"]
        if not cursor:
            break
    assert pages == 3
    assert seen == list(reversed(ids))

    # Touching a session moves it to the top.
    await client.patch(f"/api/v1/sessions/{ids[0]}", headers=user.headers, json={"pinned": True})
    await client.patch(
        f"/api/v1/sessions/{ids[1]}", headers=user.headers, json={"tags": ["work", "urgent"]}
    )
    top = (await client.get("/api/v1/sessions", headers=user.headers)).json()["items"]
    assert [top[0]["id"], top[1]["id"]] == [ids[1], ids[0]]

    pinned = (await client.get("/api/v1/sessions?pinned=true", headers=user.headers)).json()
    assert [i["id"] for i in pinned["items"]] == [ids[0]]
    unpinned = (await client.get("/api/v1/sessions?pinned=false", headers=user.headers)).json()
    assert len(unpinned["items"]) == 4

    tagged = (await client.get("/api/v1/sessions?tag=urgent", headers=user.headers)).json()
    assert [i["id"] for i in tagged["items"]] == [ids[1]]
    assert (await client.get("/api/v1/sessions?tag=urg", headers=user.headers)).json()[
        "items"
    ] == []


async def test_pagination_bounds_and_bad_cursor(client: httpx.AsyncClient, user) -> None:
    for limit in (0, 51):
        r = await client.get(f"/api/v1/sessions?limit={limit}", headers=user.headers)
        assert r.status_code == 422
    for cursor in ("garbage!!", "W10", "WyJub3QtYS1kYXRlIiwgIngiXQ"):
        r = await client.get("/api/v1/sessions", params={"cursor": cursor}, headers=user.headers)
        assert r.status_code == 400, cursor
        assert r.json()["error"]["code"] == "bad_request"


async def test_search_title_snippet_and_analysis_text(
    client: httpx.AsyncClient, user, fake_engine
) -> None:
    a = (await upload(client, user, title="Electricity bill"))["id"]
    b = (await upload(client, user, title="Cat picture"))["id"]
    c = (await upload(client, user, title="فاتورة الماء"))["id"]
    fake_engine.result = sample_result(
        summary="A receipt from ACME_Corp 100%", full_text="Total 99"
    )
    await client.post(f"/api/v1/sessions/{b}/analyses", headers=user.headers, json={"kind": "ocr"})

    async def search(q: str) -> list[str]:
        r = await client.get("/api/v1/sessions", params={"q": q}, headers=user.headers)
        assert r.status_code == 200
        return [i["id"] for i in r.json()["items"]]

    assert await search("electricity") == [a]
    assert await search("ELECTRICITY BILL") == [a]
    assert await search("acme_corp") == [b]  # snippet / summary
    assert await search("total 99") == [b]  # full_text
    assert await search("الماء") == [c]
    assert await search("100%") == [b]  # LIKE wildcards are escaped
    assert await search("_") == [b]
    assert await search("%") == [b]
    assert await search("nothing-matches") == []
    assert set(await search("  ")) == {a, b, c}  # blank query = no filter


async def test_list_counts_and_snippet(client: httpx.AsyncClient, user) -> None:
    sid = (await upload(client, user))["id"]
    await client.post(
        f"/api/v1/sessions/{sid}/analyses", headers=user.headers, json={"kind": "describe"}
    )
    await client.post(
        f"/api/v1/sessions/{sid}/messages", headers=user.headers, json={"content": "hi"}
    )
    item = (await client.get("/api/v1/sessions", headers=user.headers)).json()["items"][0]
    assert item["analysis_count"] == 1
    assert item["message_count"] == 2
    assert item["snippet"] == "A red square on a table"
    patched = await client.patch(
        f"/api/v1/sessions/{sid}", headers=user.headers, json={"pinned": True}
    )
    assert patched.json()["analysis_count"] == 1 and patched.json()["message_count"] == 2


async def test_delete_session_removes_rows_and_files(
    client: httpx.AsyncClient, user, storage_dir, app
) -> None:
    keep = (await upload(client, user))["id"]
    sid = (await upload(client, user))["id"]
    await client.post(
        f"/api/v1/sessions/{sid}/analyses", headers=user.headers, json={"kind": "describe"}
    )
    await client.post(
        f"/api/v1/sessions/{sid}/messages", headers=user.headers, json={"content": "q"}
    )
    assert any(sid in str(p) for p in _files(storage_dir))

    resp = await client.delete(f"/api/v1/sessions/{sid}", headers=user.headers)
    assert resp.status_code == 204
    assert (await client.get(f"/api/v1/sessions/{sid}", headers=user.headers)).status_code == 404
    assert not any(sid in str(p) for p in _files(storage_dir))
    assert any(keep in str(p) for p in _files(storage_dir))

    from sqlalchemy import func, select

    from ava_api.db import models as m

    async with app.state.sessionmaker() as db:
        assert await db.scalar(select(func.count()).select_from(m.Analysis)) == 0
        assert await db.scalar(select(func.count()).select_from(m.Message)) == 0
        assert await db.scalar(select(func.count()).select_from(m.Session)) == 1
