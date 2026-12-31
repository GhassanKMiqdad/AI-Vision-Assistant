"""Web transport: httpOnly cookies + CSRF header; bearer clients are unaffected by CSRF."""

from __future__ import annotations

import httpx

from tests.conftest import make_client, register

WEB = {"X-AVA-Client": "web"}
CSRF = {"X-AVA-CSRF": "1"}
PASSWORD = "correct horse battery"


def _cookie_attrs(resp: httpx.Response) -> dict[str, str]:
    return {h.split("=", 1)[0]: h for h in resp.headers.get_list("set-cookie")}


async def test_web_register_sets_cookies_and_hides_refresh_token(app) -> None:
    async with make_client(app) as web:
        resp = await web.post(
            "/api/v1/auth/register",
            headers=WEB,
            json={"email": "web@example.com", "password": PASSWORD},
        )
        assert resp.status_code == 201
        body = resp.json()
        assert body["refresh_token"] is None
        assert body["access_token"]
        cookies = _cookie_attrs(resp)
        access, refresh = cookies["ava_access"], cookies["ava_refresh"]
        for header in (access, refresh):
            lowered = header.lower()
            assert "httponly" in lowered
            assert "samesite=lax" in lowered
            assert "secure" in lowered
        assert "Path=/;" in access or access.endswith("Path=/")
        assert "Path=/api/v1/auth" in refresh
        assert "Max-Age=900" in access


async def test_cookie_secure_flag_configurable(app_factory) -> None:
    application = app_factory(cookie_secure=False)
    async with make_client(application) as web:
        resp = await web.post(
            "/api/v1/auth/register",
            headers=WEB,
            json={"email": "insecure@example.com", "password": PASSWORD},
        )
        assert "secure" not in _cookie_attrs(resp)["ava_access"].lower()
    await application.state.db_engine.dispose()


async def test_cookie_auth_and_csrf(app) -> None:
    async with make_client(app) as web:
        await web.post(
            "/api/v1/auth/login",
            headers=WEB,
            json={"email": "x@example.com", "password": PASSWORD},
        )  # 401, no cookies yet
        await web.post(
            "/api/v1/auth/register",
            headers=WEB,
            json={"email": "csrf@example.com", "password": PASSWORD},
        )
        # Safe method: cookie alone is enough.
        me = await web.get("/api/v1/me", headers=WEB)
        assert me.status_code == 200
        assert me.json()["email"] == "csrf@example.com"

        # Unsafe method without the CSRF header → 403 forbidden.
        blocked = await web.patch("/api/v1/me", headers=WEB, json={"locale": "en"})
        assert blocked.status_code == 403
        assert blocked.json()["error"]["code"] == "forbidden"
        wrong = await web.patch(
            "/api/v1/me", headers={**WEB, "X-AVA-CSRF": "yes"}, json={"locale": "en"}
        )
        assert wrong.status_code == 403

        allowed = await web.patch("/api/v1/me", headers={**WEB, **CSRF}, json={"locale": "en"})
        assert allowed.status_code == 200
        assert allowed.json()["locale"] == "en"


async def test_cookie_refresh_rotates_and_requires_csrf(app) -> None:
    async with make_client(app) as web:
        await web.post(
            "/api/v1/auth/register",
            headers=WEB,
            json={"email": "rot-web@example.com", "password": PASSWORD},
        )
        old_refresh = web.cookies.get("ava_refresh", path="/api/v1/auth")
        assert old_refresh

        no_csrf = await web.post("/api/v1/auth/refresh", headers=WEB)
        assert no_csrf.status_code == 403

        ok = await web.post("/api/v1/auth/refresh", headers={**WEB, **CSRF})
        assert ok.status_code == 200
        assert ok.json()["refresh_token"] is None
        new_refresh = web.cookies.get("ava_refresh", path="/api/v1/auth")
        assert new_refresh and new_refresh != old_refresh

        # Replaying the old cookie value is detected as reuse.
        async with make_client(app) as attacker:
            stolen = await attacker.post(
                "/api/v1/auth/refresh",
                headers={**WEB, **CSRF, "Cookie": f"ava_refresh={old_refresh}"},
            )
            assert stolen.status_code == 401
            assert stolen.json()["error"]["message"] == "Refresh token has been revoked"
        # ...which also killed the legitimate session's family.
        dead = await web.post("/api/v1/auth/refresh", headers={**WEB, **CSRF})
        assert dead.status_code == 401


async def test_cookie_logout_clears_cookies(app) -> None:
    async with make_client(app) as web:
        await web.post(
            "/api/v1/auth/register",
            headers=WEB,
            json={"email": "bye@example.com", "password": PASSWORD},
        )
        refresh = web.cookies.get("ava_refresh", path="/api/v1/auth")
        assert (await web.post("/api/v1/auth/logout", headers=WEB)).status_code == 403
        resp = await web.post("/api/v1/auth/logout", headers={**WEB, **CSRF})
        assert resp.status_code == 204
        cleared = _cookie_attrs(resp)
        assert 'ava_access=""' in cleared["ava_access"] or "Max-Age=0" in cleared["ava_access"]
        assert "Max-Age=0" in cleared["ava_refresh"]
        assert (await web.get("/api/v1/me", headers=WEB)).status_code == 401
    async with make_client(app) as other:
        resp = await other.post("/api/v1/auth/refresh", json={"refresh_token": refresh})
        assert resp.status_code == 401


async def test_bearer_clients_need_no_csrf_and_bearer_wins_over_cookie(app) -> None:
    async with make_client(app) as c:
        mobile = await register(c, "mobile@example.com")
        resp = await c.patch("/api/v1/me", headers=mobile.headers, json={"locale": "en"})
        assert resp.status_code == 200

        await c.post(
            "/api/v1/auth/register",
            headers=WEB,
            json={"email": "both@example.com", "password": PASSWORD},
        )
        # Cookie belongs to "both", bearer to "mobile": bearer is used, no CSRF needed.
        me = await c.patch("/api/v1/me", headers=mobile.headers, json={"display_name": "M"})
        assert me.status_code == 200
        assert me.json()["email"] == "mobile@example.com"
