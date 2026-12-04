"""Agent API: SSE stream, real tools against the product, permissions, logs, recovery."""

from __future__ import annotations

import json
from typing import Any

import httpx
import pytest

from ava_ai.agent import AgentLimits
from ava_ai.agent.testing import ScriptedChatModel, call, reply
from ava_ai.contracts import ProviderUnavailable
from ava_api.engine import AgentRuntime, get_agent_runtime
from tests.conftest import UserHandle, register
from tests.fakes import sample_result
from tests.helpers import upload


def parse_sse(body: str) -> list[tuple[str, dict[str, Any]]]:
    events = []
    for frame in body.split("\n\n"):
        lines = [ln for ln in frame.splitlines() if ln and not ln.startswith(":")]
        if not lines:
            continue
        name = next(ln[7:] for ln in lines if ln.startswith("event: "))
        data = json.loads(next(ln[6:] for ln in lines if ln.startswith("data: ")))
        events.append((name, data))
    return events


@pytest.fixture
def scripted(app):
    """Install a scripted model for one test: `scripted([...steps])`."""

    def install(steps, **limits) -> ScriptedChatModel:
        model = ScriptedChatModel(steps)
        runtime = AgentRuntime(model, AgentLimits(tool_timeout_s=5, **limits))
        app.dependency_overrides[get_agent_runtime] = lambda: runtime
        return model

    return install


async def run_agent(client: httpx.AsyncClient, user: UserHandle, sid: str, **body) -> list:
    body = {"task": "What is the total?", "language": "en", **body}
    async with client.stream(
        "POST", f"/api/v1/sessions/{sid}/agent/runs", json=body, headers=user.headers
    ) as resp:
        assert resp.status_code == 200, await resp.aread()
        assert resp.headers["content-type"].startswith("text/event-stream")
        text = (await resp.aread()).decode()
    return parse_sse(text)


async def test_agent_unavailable_without_model(client, user) -> None:
    sid = (await upload(client, user))["id"]
    resp = await client.post(
        f"/api/v1/sessions/{sid}/agent/runs", json={"task": "hi"}, headers=user.headers
    )
    assert resp.status_code == 503
    assert resp.json()["error"]["code"] == "provider_unavailable"
    caps = (await client.get("/api/v1/capabilities")).json()
    assert caps["agent"]["mode"] == "unavailable"


async def test_capabilities_report_configured_agent(client, scripted) -> None:
    scripted([])
    caps = (await client.get("/api/v1/capabilities")).json()
    assert caps["agent"]["provider"] == "scripted" and caps["agent"]["mode"] == "demo"


async def test_multi_step_run_with_real_tools_and_exact_math(
    client, user, scripted, fake_engine
) -> None:
    sid = (await upload(client, user, title="Receipt A"))["id"]
    model = scripted(
        [
            reply("", call("read_text")),
            reply("", call("extract_fields")),
            reply("", call("compute", operation="sum", values=["10.00", "2.50"])),
            reply("The total is 10.00; with the 2.50 tip it is 12.50."),
        ]
    )
    events = await run_agent(client, user, sid)
    names = [e[0] for e in events]
    assert names[0] == "run_started" and names[-1] == "final"
    results = {e[1]["name"]: e[1] for e in events if e[0] == "tool_result"}
    assert set(results) == {"read_text", "extract_fields", "compute"}
    assert "INVOICE 42" in results["read_text"]["preview"]
    assert '"12.50"' in results["compute"]["preview"]  # computed by Decimal, not the model
    # tools ran the real pipeline (engine called for ocr and document, results stored)
    kinds = [c["kind"].value for c in fake_engine.analyse_calls]
    assert kinds == ["ocr", "document"]
    final = events[-1][1]
    assert final["run"]["status"] == "completed" and final["run"]["tool_call_count"] == 3
    assert final["assistant_message"]["provider"]["provider"] == "agent"
    # The model saw session facts in its system prompt
    assert "Receipt A" in model.seen_messages[0][0].content

    detail = await client.get(
        f"/api/v1/sessions/{sid}/agent/runs/{final['run']['id']}", headers=user.headers
    )
    steps = detail.json()["steps"]
    assert [s["type"] for s in steps].count("tool_result") == 3
    assert all("result" not in s["data"] for s in steps)  # log stores bounded observations
    session = (await client.get(f"/api/v1/sessions/{sid}", headers=user.headers)).json()
    assert [m["role"] for m in session["messages"]] == ["user", "assistant"]
    assert len(session["analyses"]) == 2  # OCR + document stored by the tools


async def test_existing_analysis_is_reused_not_rerun(client, user, scripted, fake_engine) -> None:
    sid = (await upload(client, user))["id"]
    r = await client.post(
        f"/api/v1/sessions/{sid}/analyses", json={"kind": "ocr"}, headers=user.headers
    )
    assert r.status_code == 201
    scripted([reply("", call("read_text")), reply("Done.")])
    events = await run_agent(client, user, sid)
    result = next(e[1] for e in events if e[0] == "tool_result")
    assert '"newly_run": false' in result["preview"]
    assert len(fake_engine.analyse_calls) == 1


async def test_write_tools_need_explicit_permission(client, user, scripted) -> None:
    sid = (await upload(client, user))["id"]
    model = scripted([reply("", call("set_tags", tags=["x"])), reply("I need permission.")])
    events = await run_agent(client, user, sid)
    assert "set_tags" not in model.seen_tools[0]
    err = next(e[1] for e in events if e[0] == "tool_error")
    assert err["code"] == "permission_denied"
    tags = (await client.get(f"/api/v1/sessions/{sid}", headers=user.headers)).json()["tags"]
    assert tags == []

    scripted([reply("", call("set_tags", tags=["receipts", "2026"])), reply("Tagged.")])
    events = await run_agent(client, user, sid, allow_write=True)
    assert events[-1][1]["run"]["permissions"] == ["analyze", "read", "write"]
    tags = (await client.get(f"/api/v1/sessions/{sid}", headers=user.headers)).json()["tags"]
    assert tags == ["2026", "receipts"]


async def test_archive_search_and_cross_session_comparison(
    client, user, scripted, fake_engine
) -> None:
    a = (await upload(client, user, title="Receipt January"))["id"]
    b = (await upload(client, user, title="Receipt February"))["id"]
    await client.post(
        f"/api/v1/sessions/{b}/analyses", json={"kind": "document"}, headers=user.headers
    )
    scripted(
        [
            reply("", call("search_archive", query="February")),
            reply("", call("compare_documents", session_id=b)),
            reply("Both totals are 10.00."),
        ]
    )
    events = await run_agent(client, user, a)
    results = [e[1] for e in events if e[0] == "tool_result"]
    assert "Receipt February" in results[0]["preview"]
    assert '"difference_other_minus_here": "0.00"' in results[1]["preview"]


async def test_other_users_sessions_are_invisible_to_tools(client, user, scripted) -> None:
    mine = (await upload(client, user))["id"]
    bob = await register(client, "bob2@example.com")
    theirs = (await upload(client, bob, title="Bob private"))["id"]
    scripted(
        [
            reply("", call("get_session_text", session_id=theirs)),
            reply("", call("search_archive", query="Bob")),
            reply("Nothing found."),
        ]
    )
    events = await run_agent(client, user, mine)
    err = next(e[1] for e in events if e[0] == "tool_error")
    assert err["code"] == "not_found"
    search = next(e[1] for e in events if e[0] == "tool_result")
    assert "Bob private" not in search["preview"]


async def test_describe_reports_unavailable_vision_honestly(
    client, user, scripted, fake_engine
) -> None:
    fake_engine.vision_mode = "basic"
    sid = (await upload(client, user))["id"]
    scripted([reply("", call("describe_image")), reply("No vision model is configured.")])
    events = await run_agent(client, user, sid)
    result = next(e[1] for e in events if e[0] == "tool_result")
    assert '"available": false' in result["preview"]
    assert fake_engine.analyse_calls == []


async def test_engine_failure_inside_tool_is_recoverable(
    client, user, scripted, fake_engine
) -> None:
    fake_engine.analyse_error = ProviderUnavailable("OCR down", provider="tesseract")
    sid = (await upload(client, user))["id"]
    scripted([reply("", call("read_text")), reply("OCR is unavailable right now.")])
    events = await run_agent(client, user, sid)
    err = next(e[1] for e in events if e[0] == "tool_error")
    assert err["code"] == "provider_unavailable"
    assert events[-1][0] == "final"


async def test_model_failure_is_logged_and_stored(client, user, scripted) -> None:
    sid = (await upload(client, user))["id"]
    scripted([ProviderUnavailable("model down")])
    events = await run_agent(client, user, sid, language="ar")
    name, data = events[-1]
    assert name == "error" and data["code"] == "provider_unavailable"
    assert data["run"]["status"] == "failed"
    assert data["assistant_message"]["status"] == "failed"
    assert data["assistant_message"]["content"] == "تعذّر على الوكيل إكمال هذا الطلب."
    runs = (await client.get(f"/api/v1/sessions/{sid}/agent/runs", headers=user.headers)).json()
    assert runs[0]["status"] == "failed" and runs[0]["error"]["code"] == "provider_unavailable"


async def test_conversation_memory_reaches_the_model(client, user, scripted) -> None:
    sid = (await upload(client, user))["id"]
    scripted([reply("The receipt is from Café Lumen.")])
    await run_agent(client, user, sid, task="Where is this receipt from?")
    model = scripted([reply("You asked where it was from.")])
    await run_agent(client, user, sid, task="What did I ask before?")
    contents = [m.content for m in model.seen_messages[0]]
    assert "Where is this receipt from?" in contents
    assert "The receipt is from Café Lumen." in contents


async def test_step_limit_is_reported(client, user, scripted) -> None:
    sid = (await upload(client, user))["id"]
    loop = [reply("", call("compute", operation="sum", values=[str(i), "1"])) for i in range(2)]
    scripted([*loop, reply("Partial.")], max_steps=2)
    events = await run_agent(client, user, sid)
    assert events[-1][1]["run"]["status"] == "step_limit"


async def test_other_user_cannot_run_agent_or_read_logs(client, user, scripted) -> None:
    sid = (await upload(client, user))["id"]
    scripted([reply("Hi.")])
    events = await run_agent(client, user, sid)
    run_id = events[-1][1]["run"]["id"]
    bob = await register(client, "bob3@example.com")
    r = await client.post(
        f"/api/v1/sessions/{sid}/agent/runs", json={"task": "x"}, headers=bob.headers
    )
    assert r.status_code == 404
    r = await client.get(f"/api/v1/sessions/{sid}/agent/runs/{run_id}", headers=bob.headers)
    assert r.status_code == 404


async def test_empty_task_is_rejected(client, user, scripted) -> None:
    sid = (await upload(client, user))["id"]
    scripted([])
    r = await client.post(
        f"/api/v1/sessions/{sid}/agent/runs", json={"task": ""}, headers=user.headers
    )
    assert r.status_code == 422


async def test_deleting_session_removes_agent_logs(client, user, scripted, app) -> None:
    sid = (await upload(client, user))["id"]
    scripted([reply("", call("compute", operation="sum", values=["1", "2"])), reply("3.")])
    await run_agent(client, user, sid)
    assert (await client.delete(f"/api/v1/sessions/{sid}", headers=user.headers)).status_code == 204
    from sqlalchemy import func, select

    from ava_api.db import models as m

    async with app.state.sessionmaker() as db:
        runs = (await db.execute(select(func.count()).select_from(m.AgentRun))).scalar_one()
        steps = (await db.execute(select(func.count()).select_from(m.AgentStep))).scalar_one()
    assert (runs, steps) == (0, 0)


def test_fake_result_has_amount_field() -> None:
    # guard for the scenarios above
    assert sample_result().document.fields[0].kind == "amount"


async def test_empty_model_answer_is_stored_and_streamed_as_error(client, user, scripted) -> None:
    sid = (await upload(client, user))["id"]
    scripted([reply("   ")])
    events = await run_agent(client, user, sid)
    name, data = events[-1]
    assert name == "error" and data["code"] == "empty_answer"
    msg = data["assistant_message"]
    assert msg["status"] == "failed"
    assert msg["error"]["code"] == "provider_error"
    assert msg["error"]["details"] == {"agent_code": "empty_answer"}
    session = (await client.get(f"/api/v1/sessions/{sid}", headers=user.headers)).json()
    assert session["messages"][-1]["status"] == "failed"
