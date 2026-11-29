from __future__ import annotations

from ava_api.ratelimit import RateLimiter, Rule
from tests.conftest import make_client, register
from tests.helpers import upload


def test_sliding_window() -> None:
    now = [1000.0]
    limiter = RateLimiter(clock=lambda: now[0])
    rule = Rule("t", 3, 60)
    assert [limiter.hit(rule, "k") for _ in range(3)] == [None, None, None]
    assert limiter.hit(rule, "k") == 60
    assert limiter.hit(rule, "other") is None  # keys are independent
    now[0] += 30
    assert limiter.hit(rule, "k") == 30
    now[0] += 30.001
    assert limiter.hit(rule, "k") is None  # oldest events slid out
    limiter.enabled = False
    assert all(limiter.hit(rule, "k") is None for _ in range(10))


async def test_auth_rate_limit_per_ip(app_factory) -> None:
    app = app_factory(rate_limit_auth_per_minute=3)
    async with make_client(app) as c:
        body = {"email": "rl@example.com", "password": "wrong password!"}
        codes = [(await c.post("/api/v1/auth/login", json=body)).status_code for _ in range(3)]
        assert codes == [401, 401, 401]
        resp = await c.post("/api/v1/auth/login", json=body)
        assert resp.status_code == 429
        assert resp.json()["error"]["code"] == "rate_limited"
        assert 1 <= int(resp.headers["retry-after"]) <= 60
        assert resp.json()["error"]["details"]["retry_after_seconds"] == int(
            resp.headers["retry-after"]
        )
        # Non-auth endpoints are not affected.
        assert (await c.get("/api/v1/health")).status_code == 200
    await app.state.db_engine.dispose()


async def test_upload_and_ai_limits_per_user(app_factory) -> None:
    app = app_factory(rate_limit_uploads_per_hour=2, rate_limit_ai_per_hour=2)
    async with make_client(app) as c:
        a = await register(c, "ua@example.com")
        b = await register(c, "ub@example.com")
        sid = (await upload(c, a))["id"]
        await upload(c, a)
        limited = await upload(c, a, expect=429)
        assert limited["error"]["code"] == "rate_limited"
        await upload(c, b)  # other users have their own budget

        r1 = await c.post(
            f"/api/v1/sessions/{sid}/analyses", headers=a.headers, json={"kind": "ocr"}
        )
        r2 = await c.post(
            f"/api/v1/sessions/{sid}/messages", headers=a.headers, json={"content": "q"}
        )
        r3 = await c.post(
            f"/api/v1/sessions/{sid}/messages", headers=a.headers, json={"content": "q"}
        )
        assert (r1.status_code, r2.status_code, r3.status_code) == (201, 201, 429)
        assert "retry-after" in r3.headers
    await app.state.db_engine.dispose()
