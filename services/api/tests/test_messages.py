"""Conversation: persistence order, grounding context, failures never lose the question."""

from __future__ import annotations

import httpx

from ava_ai.contracts import ProviderFailed, ProviderUnavailable
from tests.conftest import make_client, register
from tests.fakes import sample_result
from tests.helpers import upload


async def test_message_success_with_context(client: httpx.AsyncClient, user, fake_engine) -> None:
    sid = (await upload(client, user, language="en"))["id"]
    fake_engine.result = sample_result(summary="A receipt", full_text="TOTAL 10.00")
    await client.post(
        f"/api/v1/sessions/{sid}/analyses", headers=user.headers, json={"kind": "ocr"}
    )

    resp = await client.post(
        f"/api/v1/sessions/{sid}/messages",
        headers=user.headers,
        json={"content": "  What is the total?  "},
    )
    assert resp.status_code == 201
    ex = resp.json()
    um, am = ex["user_message"], ex["assistant_message"]
    assert um["role"] == "user" and um["content"] == "What is the total?"
    assert um["provider"] is None and um["status"] == "completed"
    assert am["role"] == "assistant" and am["content"] == "It is a red square."
    assert am["provider"] == {"provider": "fakevlm", "model": "fake-1", "mode": "live"}
    assert am["status"] == "completed" and am["error"] is None
    assert am["created_at"] > um["created_at"]

    call = fake_engine.answer_calls[0]
    assert call["question"] == "What is the total?"
    assert call["language"] == "en"
    ctx = call["context"]
    assert ctx.summary == "A receipt"
    assert ctx.full_text == "TOTAL 10.00"
    assert ctx.measurements is not None and ctx.measurements.width == 64
    assert ctx.history == ()

    await client.post(
        f"/api/v1/sessions/{sid}/messages", headers=user.headers, json={"content": "And the date?"}
    )
    history = fake_engine.answer_calls[1]["context"].history
    assert [(t.role, t.content) for t in history] == [
        ("user", "What is the total?"),
        ("assistant", "It is a red square."),
    ]
    detail = (await client.get(f"/api/v1/sessions/{sid}", headers=user.headers)).json()
    assert [m["role"] for m in detail["messages"]] == ["user", "assistant", "user", "assistant"]


async def test_history_is_limited_to_12_turns(client: httpx.AsyncClient, user, fake_engine) -> None:
    sid = (await upload(client, user))["id"]
    for i in range(8):
        await client.post(
            f"/api/v1/sessions/{sid}/messages", headers=user.headers, json={"content": f"q{i}"}
        )
    history = fake_engine.answer_calls[-1]["context"].history
    assert len(history) == 12
    assert history[-1].content == "It is a red square."
    assert history[0].content == "q1"
    assert fake_engine.answer_calls[0]["context"].summary is None  # no analysis yet


async def test_failed_answer_persists_both_messages(
    client: httpx.AsyncClient, user, fake_engine
) -> None:
    sid = (await upload(client, user))["id"]
    fake_engine.answer_error = ProviderFailed("The model failed", provider="ollama")
    resp = await client.post(
        f"/api/v1/sessions/{sid}/messages", headers=user.headers, json={"content": "Hello?"}
    )
    assert resp.status_code == 201
    am = resp.json()["assistant_message"]
    assert am["status"] == "failed"
    assert am["error"]["code"] == "provider_error"
    assert am["error"]["request_id"] == resp.headers["x-request-id"]
    assert am["provider"]["provider"] == "ollama"

    fake_engine.answer_error = ProviderUnavailable("No vision model configured")
    resp = await client.post(
        f"/api/v1/sessions/{sid}/messages", headers=user.headers, json={"content": "Still there?"}
    )
    assert resp.status_code == 201
    am2 = resp.json()["assistant_message"]
    assert am2["error"]["code"] == "provider_unavailable"
    assert am2["provider"] is None

    fake_engine.answer_error = None
    await client.post(
        f"/api/v1/sessions/{sid}/messages", headers=user.headers, json={"content": "ok"}
    )
    # Failed assistant replies are not fed back to the model as history.
    history = fake_engine.answer_calls[-1]["context"].history
    assert [t.content for t in history] == ["Hello?", "Still there?"]

    detail = (await client.get(f"/api/v1/sessions/{sid}", headers=user.headers)).json()
    assert [(m["role"], m["status"]) for m in detail["messages"]] == [
        ("user", "completed"),
        ("assistant", "failed"),
        ("user", "completed"),
        ("assistant", "failed"),
        ("user", "completed"),
        ("assistant", "completed"),
    ]


async def test_engine_crash_still_persists_question(
    client: httpx.AsyncClient, user, fake_engine
) -> None:
    sid = (await upload(client, user))["id"]
    fake_engine.answer_error = RuntimeError("kaboom")
    resp = await client.post(
        f"/api/v1/sessions/{sid}/messages", headers=user.headers, json={"content": "q"}
    )
    assert resp.status_code == 201
    assert resp.json()["assistant_message"]["error"]["code"] == "provider_error"
    assert "kaboom" not in resp.text


async def test_message_validation(client: httpx.AsyncClient, user) -> None:
    sid = (await upload(client, user))["id"]
    for body in (
        {},
        {"content": ""},
        {"content": "   "},
        {"content": "x" * 2001},
        {"content": "a", "language": "xx"},
    ):
        resp = await client.post(
            f"/api/v1/sessions/{sid}/messages", headers=user.headers, json=body
        )
        assert resp.status_code == 422, body
        assert resp.json()["error"]["code"] == "validation_error"
    ok = await client.post(
        f"/api/v1/sessions/{sid}/messages", headers=user.headers, json={"content": "x" * 2000}
    )
    assert ok.status_code == 201


async def test_configured_question_limit(app_factory) -> None:
    app = app_factory(max_question_chars=10)
    async with make_client(app) as c:
        u = await register(c, "limit@example.com")
        sid = (await upload(c, u))["id"]
        resp = await c.post(
            f"/api/v1/sessions/{sid}/messages", headers=u.headers, json={"content": "x" * 11}
        )
        assert resp.status_code == 422
        assert resp.json()["error"]["details"][0]["loc"] == ["body", "content"]
        detail = (await c.get(f"/api/v1/sessions/{sid}", headers=u.headers)).json()
        assert detail["messages"] == []
    await app.state.db_engine.dispose()
