"""Agent loop guarantees, tested with a scripted model (exact, repeatable)."""

from __future__ import annotations

import asyncio
import json

import httpx
import pytest
from pydantic import SecretStr

from ava_ai.agent import (
    AgentLimits,
    AgentRunner,
    Tool,
    ToolArgs,
    ToolFailure,
    ToolRegistry,
    compute_tool,
    run_to_completion,
)
from ava_ai.agent.models import OllamaChatModel, OpenAICompatibleChatModel
from ava_ai.agent.testing import ScriptedChatModel, call, reply
from ava_ai.agent.tools import ComputeArgs, compute, parse_amount
from ava_ai.agent.types import ChatMessage, ToolSchema
from ava_ai.contracts import ChatTurn, ProviderFailed, ProviderTimeout, ProviderUnavailable


class EchoArgs(ToolArgs):
    text: str


class TagArgs(ToolArgs):
    tags: list[str]


def registry(log: list[str] | None = None) -> ToolRegistry:
    log = log if log is not None else []

    async def echo(a: EchoArgs) -> dict:
        log.append(f"echo:{a.text}")
        return {"echo": a.text}

    async def boom(a: EchoArgs) -> dict:
        raise RuntimeError("secret internal detail")

    async def slow(a: EchoArgs) -> dict:
        await asyncio.sleep(5)
        return {}

    async def refuse(a: EchoArgs) -> dict:
        raise ToolFailure("not_found", "No such session.")

    async def tag(a: TagArgs) -> dict:
        log.append(f"tag:{a.tags}")
        return {"tags": a.tags}

    r = ToolRegistry()
    r.add(Tool("echo", "Echo text.", EchoArgs, "read", echo))
    r.add(Tool("boom", "Always crashes.", EchoArgs, "read", boom))
    r.add(Tool("slow", "Too slow.", EchoArgs, "analyze", slow))
    r.add(Tool("refuse", "Domain failure.", EchoArgs, "read", refuse))
    r.add(Tool("tag_session", "Change tags.", TagArgs, "write", tag))
    r.add(compute_tool())
    return r


def run(model, reg=None, *, limits=None, granted=None, history=(), task="do it", language="en"):
    runner = AgentRunner(model, reg or registry(), limits or AgentLimits(tool_timeout_s=0.5))
    kw = {"granted": granted} if granted is not None else {}
    return run_to_completion(runner, task, language=language, history=history, **kw)


async def test_direct_answer_without_tools() -> None:
    res = await run(ScriptedChatModel([reply("Hello.")]))
    assert (res.status, res.answer, res.tool_calls) == ("completed", "Hello.", 0)


async def test_multi_step_tool_use_then_answer() -> None:
    log: list[str] = []
    model = ScriptedChatModel(
        [
            reply("", call("echo", text="one")),
            reply("", call("echo", text="two")),
            reply("Done: one, two."),
        ]
    )
    res = await run(model, registry(log))
    assert res.status == "completed" and res.answer == "Done: one, two."
    assert log == ["echo:one", "echo:two"]
    assert res.steps == 3 and res.tool_calls == 2
    # observations were fed back to the model as tool messages
    tool_msgs = [m for m in model.seen_messages[-1] if m.role == "tool"]
    assert [json.loads(m.content)["echo"] for m in tool_msgs] == ["one", "two"]


async def test_write_tool_hidden_and_denied_without_permission() -> None:
    log: list[str] = []
    model = ScriptedChatModel([reply("", call("tag_session", tags=["x"])), reply("I cannot.")])
    res = await run(model, registry(log))
    assert "tag_session" not in model.seen_tools[0]
    err = next(e for e in res.events if e.type == "tool_error")
    assert err.data["code"] == "permission_denied"
    assert log == []  # never executed
    assert res.status == "completed"


async def test_write_tool_runs_when_granted() -> None:
    log: list[str] = []
    model = ScriptedChatModel([reply("", call("tag_session", tags=["receipts"])), reply("Tagged.")])
    res = await run(model, registry(log), granted=frozenset({"read", "analyze", "write"}))
    assert "tag_session" in model.seen_tools[0]
    assert log == ["tag:['receipts']"] and res.answer == "Tagged."


async def test_unknown_tool_and_invalid_args_are_recoverable() -> None:
    model = ScriptedChatModel(
        [
            reply("", call("teleport", where="moon"), call("echo", wrong="x")),
            reply("Recovered."),
        ]
    )
    res = await run(model)
    codes = [e.data["code"] for e in res.events if e.type == "tool_error"]
    assert codes == ["unknown_tool", "invalid_arguments"]
    assert res.status == "completed"


async def test_crashing_tool_does_not_leak_internals() -> None:
    model = ScriptedChatModel([reply("", call("boom", text="x")), reply("It failed.")])
    res = await run(model)
    err = next(e for e in res.events if e.type == "tool_error")
    assert err.data["code"] == "tool_failed"
    assert "secret internal detail" not in json.dumps([e.data for e in res.events], default=str)


async def test_domain_failure_and_timeout_become_observations() -> None:
    model = ScriptedChatModel(
        [reply("", call("refuse", text="a"), call("slow", text="b")), reply("Explained.")]
    )
    res = await run(model)
    codes = [e.data["code"] for e in res.events if e.type == "tool_error"]
    assert codes == ["not_found", "tool_timeout"]


async def test_transient_model_failure_is_retried_once() -> None:
    model = ScriptedChatModel([ProviderTimeout("slow"), reply("OK after retry.")])
    res = await run(model)
    assert res.answer == "OK after retry."


async def test_persistent_model_failure_ends_with_error() -> None:
    model = ScriptedChatModel([ProviderFailed("bad"), ProviderFailed("bad again")])
    res = await run(model)
    assert res.status == "failed" and res.error and res.error["code"] == "provider_error"


async def test_unreachable_model_is_not_retried() -> None:
    model = ScriptedChatModel([ProviderUnavailable("down")])
    res = await run(model)
    assert res.status == "failed" and res.error["code"] == "provider_unavailable"


async def test_step_limit_triggers_finalisation_without_tools() -> None:
    loop = [reply("", call("echo", text=str(i))) for i in range(3)]
    model = ScriptedChatModel([*loop, reply("Partial answer.")])
    res = await run(model, limits=AgentLimits(max_steps=3, tool_timeout_s=0.5))
    assert res.status == "step_limit" and res.answer == "Partial answer."
    assert model.seen_tools[-1] == []  # finalisation call offers no tools


async def test_duplicate_call_is_answered_from_cache() -> None:
    log: list[str] = []
    model = ScriptedChatModel(
        [reply("", call("echo", text="a")), reply("", call("echo", text="a")), reply("Done.")]
    )
    res = await run(model, registry(log))
    assert log == ["echo:a"]
    assert any(e.data.get("duplicate") for e in res.events if e.type == "tool_result")


async def test_empty_final_answer_is_an_error() -> None:
    res = await run(ScriptedChatModel([reply("   ")]))
    assert res.status == "failed" and res.error["code"] == "empty_answer"


async def test_history_is_trimmed_to_budget_newest_kept() -> None:
    history = [ChatTurn("user", "old " * 500), ChatTurn("assistant", "recent answer")]
    model = ScriptedChatModel([reply("ok")])
    await run(model, history=history, limits=AgentLimits(history_budget_chars=100))
    contents = [m.content for m in model.seen_messages[0]]
    assert "recent answer" in contents
    assert not any(c.startswith("old old") for c in contents)


async def test_arabic_system_prompt_used() -> None:
    model = ScriptedChatModel([reply("تم.")])
    await run(model, language="ar")
    assert "compute" in model.seen_messages[0][0].content
    assert "لا تُجرِ أي عملية حسابية" in model.seen_messages[0][0].content


# --------------------------------------------------------------- compute (rule 12)


@pytest.mark.parametrize(
    ("raw", "expected"),
    [("125.50 SAR", "125.50"), ("٤٥٫٧٥ ر.س", "45.75"), ("1,250.50", "1250.50"), (12, "12")],
)
def test_parse_amount(raw, expected) -> None:
    assert str(parse_amount(raw)) == expected


async def test_compute_is_exact_decimal() -> None:
    out = await compute(ComputeArgs(operation="sum", values=["0.1", "0.2"]))
    assert out["result"] == "0.30" and out["engine"] == "decimal"
    out = await compute(ComputeArgs(operation="percent_change", values=["100", "125.5 SAR"]))
    assert out["result"] == "25.50"
    out = await compute(ComputeArgs(operation="percent_of", values=["46.73 AED", "10"]))
    assert out["result"] == "4.67"
    out = await compute(ComputeArgs(operation="product", values=["2", "3.5", "١٠"]))
    assert out["result"] == "70.00"
    with pytest.raises(ToolFailure):
        await compute(ComputeArgs(operation="ratio", values=["0", "5"]))
    with pytest.raises(ToolFailure):
        await compute(ComputeArgs(operation="difference", values=["1"]))


# --------------------------------------------------------------- wire formats


TOOLS = [
    ToolSchema("echo", "Echo.", {"type": "object", "properties": {"text": {"type": "string"}}})
]
MSGS = [ChatMessage("system", "s"), ChatMessage("user", "u")]


async def test_ollama_tools_payload_and_tool_call_parsing() -> None:
    seen: dict = {}

    def handler(request: httpx.Request) -> httpx.Response:
        seen.update(json.loads(request.content))
        return httpx.Response(
            200,
            json={
                "message": {
                    "content": "",
                    "tool_calls": [{"function": {"name": "echo", "arguments": {"text": "hi"}}}],
                }
            },
        )

    m = OllamaChatModel(
        base_url="http://x", model="qwen3:8b", transport=httpx.MockTransport(handler)
    )
    out = await m.chat(MSGS, TOOLS)
    assert seen["tools"][0]["function"]["name"] == "echo" and seen["stream"] is False
    assert out.tool_calls[0].name == "echo" and out.tool_calls[0].arguments == {"text": "hi"}


async def test_openai_compatible_parses_string_arguments_and_sends_key() -> None:
    seen: dict = {}

    def handler(request: httpx.Request) -> httpx.Response:
        seen["auth"] = request.headers.get("authorization")
        return httpx.Response(
            200,
            json={
                "choices": [
                    {
                        "message": {
                            "content": None,
                            "tool_calls": [
                                {
                                    "id": "t1",
                                    "function": {"name": "echo", "arguments": '{"text":"x"}'},
                                }
                            ],
                        }
                    }
                ]
            },
        )

    m = OpenAICompatibleChatModel(
        base_url="http://x/v1",
        model="m",
        api_key=SecretStr("k1"),
        transport=httpx.MockTransport(handler),
    )
    out = await m.chat(MSGS, TOOLS)
    assert seen["auth"] == "Bearer k1"
    assert out.tool_calls[0].id == "t1" and out.tool_calls[0].arguments == {"text": "x"}
    assert "k1" not in repr(m)


async def test_malformed_tool_arguments_raise_provider_failed() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        bad = {"id": "t", "function": {"name": "echo", "arguments": "{not json"}}
        return httpx.Response(200, json={"choices": [{"message": {"tool_calls": [bad]}}]})

    m = OpenAICompatibleChatModel(
        base_url="http://x/v1", model="m", transport=httpx.MockTransport(handler)
    )
    with pytest.raises(ProviderFailed):
        await m.chat(MSGS, TOOLS)


async def test_model_connection_error_is_unavailable() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        raise httpx.ConnectError("refused", request=request)

    m = OllamaChatModel(base_url="http://x", model="m", transport=httpx.MockTransport(handler))
    with pytest.raises(ProviderUnavailable):
        await m.chat(MSGS, TOOLS)
