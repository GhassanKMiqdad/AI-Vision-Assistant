"""R05: malformed client input must produce a structured 400, never a 500."""

from __future__ import annotations

import base64
import json

import pytest


def _cursor(payload: object) -> str:
    return base64.urlsafe_b64encode(json.dumps(payload).encode()).decode().rstrip("=")


@pytest.mark.parametrize(
    "cursor",
    [
        _cursor(["2026-01-01T00:00:00+00:00", 5]),  # id is a number
        _cursor(["2026-01-01T00:00:00+00:00", None]),
        _cursor([123, "6f1c3a1e-0000-4000-8000-000000000000"]),  # time is a number
        _cursor({"t": "x", "i": "y"}),  # object
        _cursor(["2026-01-01T00:00:00+00:00", "x", "extra"]),
        _cursor("just a string"),
        _cursor(["2026-01-01T00:00:00", "6f1c3a1e-0000-4000-8000-000000000000"]),  # naive time
        "%%%not-base64%%%",
    ],
)
async def test_malformed_cursor_is_structured_400(client, user, cursor) -> None:
    r = await client.get("/api/v1/sessions", params={"cursor": cursor}, headers=user.headers)
    assert r.status_code == 400, r.text
    body = r.json()["error"]
    assert body["code"] == "bad_request" and body["details"] == {"param": "cursor"}


async def test_empty_cursor_means_first_page(client, user) -> None:
    r = await client.get("/api/v1/sessions", params={"cursor": ""}, headers=user.headers)
    assert r.status_code == 200 and r.json() == {"items": [], "next_cursor": None}


async def test_missing_pdf_page_is_an_explicit_error_not_truncation(
    client, user, storage_dir, fake_engine
) -> None:
    from tests.fakes import pdf_bytes
    from tests.helpers import upload

    sid = (
        await upload(
            client,
            user,
            pdf_bytes(["Page one", "Page two", "Page three"]),
            filename="doc.pdf",
            content_type="application/pdf",
        )
    )["id"]
    page2 = next(storage_dir.rglob("pages/0002.jpg"))
    page2.unlink()  # simulate a lost derivative
    r = await client.post(
        f"/api/v1/sessions/{sid}/analyses", json={"kind": "ocr"}, headers=user.headers
    )
    assert r.status_code == 500
    err = r.json()["error"]
    assert err["code"] == "incomplete_media"
    assert err["details"] == {"missing_pages": [2], "page_count": 3}
    assert fake_engine.analyse_calls == []  # the engine never saw a truncated document
