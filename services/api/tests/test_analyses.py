"""Analyses through a FakeEngine: success, failure persistence and error-code mapping."""

from __future__ import annotations

import httpx
import pytest

from ava_ai.contracts import (
    InvalidInput,
    ProviderFailed,
    ProviderRef,
    ProviderTimeout,
    ProviderUnavailable,
)
from tests.conftest import make_client, register
from tests.fakes import pdf_bytes, sample_result
from tests.helpers import upload


async def test_analysis_success(client: httpx.AsyncClient, user, fake_engine) -> None:
    session = await upload(client, user, language="en")
    resp = await client.post(
        f"/api/v1/sessions/{session['id']}/analyses",
        headers=user.headers,
        json={"kind": "describe"},
    )
    assert resp.status_code == 201
    a = resp.json()
    assert a["status"] == "completed"
    assert a["kind"] == "describe"
    assert a["language"] == "en"  # defaults to the session language
    assert a["provider"] == {"provider": "fakevlm", "model": "fake-1", "mode": "live"}
    assert a["error"] is None
    assert a["duration_ms"] == 12
    assert a["completed_at"] and a["created_at"]
    assert a["result"]["summary"] == "A red square on a table"
    assert a["result"]["measurements"]["width"] == 64
    assert a["result"]["document"]["fields"][0]["kind"] == "amount"

    call = fake_engine.analyse_calls[0]
    assert call["kind"] == "describe" and call["language"] == "en"
    assert call["image"].mime_type == "image/jpeg"
    assert call["image"].data[:3] == b"\xff\xd8\xff"
    assert (call["image"].width, call["image"].height) == (64, 48)

    detail = (await client.get(f"/api/v1/sessions/{session['id']}", headers=user.headers)).json()
    assert detail["analyses"] == [a]
    assert detail["snippet"] == "A red square on a table"
    assert detail["updated_at"] >= session["updated_at"]


async def test_language_override_and_basic_mode(
    client: httpx.AsyncClient, user, fake_engine
) -> None:
    sid = (await upload(client, user))["id"]
    fake_engine.provider = ProviderRef(provider="basic", model=None, mode="basic")
    fake_engine.result = sample_result(summary=None, full_text=None)
    resp = await client.post(
        f"/api/v1/sessions/{sid}/analyses",
        headers=user.headers,
        json={"kind": "ocr", "language": "ar"},
    )
    a = resp.json()
    assert a["language"] == "ar"
    assert a["provider"]["mode"] == "basic"
    assert a["result"]["summary"] is None
    assert (await client.get(f"/api/v1/sessions/{sid}", headers=user.headers)).json()[
        "snippet"
    ] is None


@pytest.mark.parametrize(
    ("error", "code"),
    [
        (ProviderFailed("Model returned garbage", provider="ollama"), "provider_error"),
        (ProviderTimeout("Model timed out", provider="ollama"), "provider_timeout"),
        (InvalidInput("Image too small to read"), "invalid_image"),
        (RuntimeError("boom with secret details"), "provider_error"),
    ],
)
async def test_failed_analysis_is_persisted(
    client: httpx.AsyncClient, user, fake_engine, error: Exception, code: str
) -> None:
    sid = (await upload(client, user))["id"]
    fake_engine.analyse_error = error
    resp = await client.post(
        f"/api/v1/sessions/{sid}/analyses", headers=user.headers, json={"kind": "document"}
    )
    assert resp.status_code == 201
    a = resp.json()
    assert a["status"] == "failed"
    assert a["result"] is None
    assert a["error"]["code"] == code
    assert a["error"]["request_id"] == resp.headers["x-request-id"]
    assert "secret" not in a["error"]["message"]
    assert a["provider"]["mode"] in ("live", "basic", "demo")
    if isinstance(error, ProviderFailed):
        assert a["provider"]["provider"] == "ollama"
    detail = (await client.get(f"/api/v1/sessions/{sid}", headers=user.headers)).json()
    assert detail["analyses"][0]["status"] == "failed"
    assert detail["snippet"] is None


async def test_engine_timeout_enforced_by_api(app_factory, fake_engine) -> None:
    app = app_factory(engine_timeout_seconds=0.05)
    fake_engine.delay = 1.0
    async with make_client(app) as c:
        u = await register(c, "slow@example.com")
        sid = (await upload(c, u))["id"]
        resp = await c.post(
            f"/api/v1/sessions/{sid}/analyses", headers=u.headers, json={"kind": "ocr"}
        )
        assert resp.status_code == 201
        assert resp.json()["error"]["code"] == "provider_timeout"
    await app.state.db_engine.dispose()


async def test_unavailable_capability_returns_503_and_stores_nothing(
    client: httpx.AsyncClient, user, fake_engine
) -> None:
    sid = (await upload(client, user))["id"]
    fake_engine.analyse_error = ProviderUnavailable("No vision model configured", provider="none")
    resp = await client.post(
        f"/api/v1/sessions/{sid}/analyses", headers=user.headers, json={"kind": "describe"}
    )
    assert resp.status_code == 503
    err = resp.json()["error"]
    assert err["code"] == "provider_unavailable"
    assert err["message"] == "No vision model configured"
    detail = (await client.get(f"/api/v1/sessions/{sid}", headers=user.headers)).json()
    assert detail["analyses"] == []


async def test_analysis_validation(client: httpx.AsyncClient, user) -> None:
    sid = (await upload(client, user))["id"]
    for body in ({}, {"kind": "segment"}, {"kind": "ocr", "language": "fr"}):
        resp = await client.post(
            f"/api/v1/sessions/{sid}/analyses", headers=user.headers, json=body
        )
        assert resp.status_code == 422


async def test_pdf_pages_and_native_text_reach_engine(
    client: httpx.AsyncClient, user, fake_engine
) -> None:
    sid = (
        await upload(
            client,
            user,
            pdf_bytes(["Alpha page", "Beta page"]),
            filename="d.pdf",
            content_type="application/pdf",
        )
    )["id"]
    resp = await client.post(
        f"/api/v1/sessions/{sid}/analyses", headers=user.headers, json={"kind": "document"}
    )
    assert resp.status_code == 201
    image = fake_engine.analyse_calls[0]["image"]
    assert len(image.extra_pages) == 1
    assert image.extra_pages[0][:3] == b"\xff\xd8\xff"
    assert image.native_text == ("Alpha page", "Beta page")
