"""Health, capabilities, request ids, error envelope, security headers, OpenAPI export."""

from __future__ import annotations

import json
import uuid
from pathlib import Path

import httpx
import pytest

from ava_ai.contracts import AnalysisEngine
from ava_api import engine as engine_mod
from ava_api.engine import UnavailableEngine, get_engine
from tests.conftest import make_client
from tests.fakes import FakeEngine

REPO_ROOT = Path(__file__).resolve().parents[3]


async def test_health(client: httpx.AsyncClient) -> None:
    resp = await client.get("/api/v1/health")
    assert resp.status_code == 200
    assert resp.json() == {"status": "ok", "version": "0.1.0", "database": "ok"}


async def test_health_reports_unavailable_database(app_factory, tmp_path) -> None:
    # Nothing listens on port 1: a real "database down" condition.
    app = app_factory(database_url="postgresql+asyncpg://nobody:x@127.0.0.1:1/none")
    async with make_client(app) as c:
        resp = await c.get("/api/v1/health")
    assert resp.status_code == 200
    assert resp.json()["database"] == "unavailable"
    await app.state.db_engine.dispose()


async def test_capabilities(client: httpx.AsyncClient) -> None:
    resp = await client.get("/api/v1/capabilities")
    assert resp.status_code == 200
    body = resp.json()
    assert body["vision"]["mode"] == "live"
    assert body["ocr"]["provider"] == "tesseract"
    assert body["detection"]["mode"] == "unavailable"
    assert body["limits"] == {
        "max_upload_bytes": 15 * 1024 * 1024,
        "accepted_mime_types": ["image/jpeg", "image/png", "image/webp", "application/pdf"],
        "max_pdf_pages": 10,
        "max_question_chars": 2000,
    }


async def test_capabilities_with_unavailable_and_broken_engines(app) -> None:
    app.dependency_overrides[get_engine] = lambda: UnavailableEngine()
    async with make_client(app) as c:
        body = (await c.get("/api/v1/capabilities")).json()
    assert {body[k]["mode"] for k in ("vision", "ocr", "detection")} == {"unavailable"}

    class Broken(FakeEngine):
        def capabilities(self):
            raise RuntimeError("down")

    app.dependency_overrides[get_engine] = lambda: Broken()
    async with make_client(app) as c:
        resp = await c.get("/api/v1/capabilities")
    assert resp.status_code == 200
    assert resp.json()["vision"]["mode"] == "unavailable"


async def test_default_engine_falls_back_when_orchestrator_missing(monkeypatch) -> None:
    import builtins

    real_import = builtins.__import__

    def fake_import(name, *args, **kwargs):
        if name.startswith("ava_ai.orchestrator"):
            raise ImportError("not yet implemented")
        return real_import(name, *args, **kwargs)

    engine_mod._default_engine.cache_clear()
    monkeypatch.setattr(builtins, "__import__", fake_import)
    try:
        eng = engine_mod.get_engine()
    finally:
        engine_mod._default_engine.cache_clear()
    assert isinstance(eng, UnavailableEngine)
    assert isinstance(eng, AnalysisEngine)
    with pytest.raises(Exception, match="not configured"):
        await eng.analyse("describe", None, language="en")  # type: ignore[arg-type]


async def test_request_id_generated_and_echoed(client: httpx.AsyncClient) -> None:
    resp = await client.get("/api/v1/health")
    uuid.UUID(resp.headers["x-request-id"])
    incoming = str(uuid.uuid4())
    resp = await client.get("/api/v1/health", headers={"X-Request-ID": incoming})
    assert resp.headers["x-request-id"] == incoming
    resp = await client.get("/api/v1/health", headers={"X-Request-ID": "<script>"})
    assert resp.headers["x-request-id"] != "<script>"
    uuid.UUID(resp.headers["x-request-id"])


async def test_error_envelope_for_unknown_route_and_method(client: httpx.AsyncClient) -> None:
    rid = str(uuid.uuid4())
    resp = await client.get("/api/v1/nope", headers={"X-Request-ID": rid})
    assert resp.status_code == 404
    assert resp.json() == {
        "error": {"code": "not_found", "message": "Not found", "details": None, "request_id": rid}
    }
    resp = await client.put("/api/v1/health")
    assert resp.status_code == 405
    assert resp.json()["error"]["code"] == "bad_request"


async def test_unhandled_exception_is_generic_500(app) -> None:
    @app.get("/api/v1/_boom")
    async def boom() -> None:
        raise RuntimeError("database password is hunter2")

    async with make_client(app) as c:
        resp = await c.get("/api/v1/_boom")
    assert resp.status_code == 500
    err = resp.json()["error"]
    assert err["code"] == "internal_error"
    assert err["message"] == "Internal server error"
    assert err["request_id"] == resp.headers["x-request-id"]
    assert "hunter2" not in resp.text


async def test_security_headers(client: httpx.AsyncClient) -> None:
    resp = await client.get("/api/v1/health")
    assert resp.headers["x-content-type-options"] == "nosniff"
    assert resp.headers["x-frame-options"] == "DENY"
    assert resp.headers["referrer-policy"] == "no-referrer"
    assert "default-src 'none'" in resp.headers["content-security-policy"]
    docs = await client.get("/api/v1/docs")
    assert docs.status_code == 200
    assert "content-security-policy" not in docs.headers


async def test_cors_allows_configured_origin(app_factory) -> None:
    app = app_factory(cors_origins="http://localhost:3000, https://app.example")
    async with make_client(app) as c:
        resp = await c.options(
            "/api/v1/me",
            headers={
                "Origin": "http://localhost:3000",
                "Access-Control-Request-Method": "PATCH",
                "Access-Control-Request-Headers": "x-ava-csrf, content-type",
            },
        )
    assert resp.status_code == 200
    assert resp.headers["access-control-allow-origin"] == "http://localhost:3000"
    assert resp.headers["access-control-allow-credentials"] == "true"
    await app.state.db_engine.dispose()


async def test_access_log_has_no_sensitive_data(client: httpx.AsyncClient, caplog) -> None:
    import logging

    caplog.set_level(logging.INFO)
    await client.post(
        "/api/v1/auth/register",
        json={"email": "log@example.com", "password": "very secret password"},
    )
    await client.get("/api/v1/sessions?q=private+search")
    records = [r for r in caplog.records if r.name == "ava_api.access"]
    assert records and records[0].method == "POST" and records[0].status == 201
    assert all(r.path.startswith("/api/v1/") for r in records)
    ours = [r for r in caplog.records if r.name.startswith("ava_api")]
    dump = " ".join(json.dumps(r.__dict__, default=str) for r in ours)
    assert "very secret password" not in dump
    assert "private search" not in dump and "private+search" not in dump


def test_settings_require_secret_in_prod() -> None:
    from pydantic import ValidationError

    from ava_api.settings import Settings

    with pytest.raises(ValidationError, match="AVA_JWT_SECRET"):
        Settings(env="prod", jwt_secret=None)
    with pytest.raises(ValidationError, match="32 characters"):
        Settings(jwt_secret="short")
    s = Settings(env="dev", jwt_secret=None, cors_origins='["http://a"]')
    assert s.cors_origins == ["http://a"]
    assert len(s.jwt_key) > 32 and s.jwt_key == s.jwt_key  # stable within the process


def test_openapi_export_is_up_to_date() -> None:
    import importlib.util

    spec = importlib.util.spec_from_file_location(
        "export_openapi", REPO_ROOT / "services/api/scripts/export_openapi.py"
    )
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    committed = (REPO_ROOT / "packages/shared-contracts/openapi.json").read_text(encoding="utf-8")
    assert module.render() == committed, "run services/api/scripts/export_openapi.py"
    doc = json.loads(committed)
    assert "HTTPValidationError" not in doc["components"]["schemas"]
    assert "/api/v1/sessions/{session_id}/messages" in doc["paths"]
