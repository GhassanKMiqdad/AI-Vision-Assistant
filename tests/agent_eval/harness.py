"""Agent evaluation harness — real API, real tools, real OCR, real database.

Modes
-----
* ``live``   — the configured local model (AVA_AGENT_PROVIDER=ollama …) decides everything.
               This is the model-accuracy measurement.
* ``oracle`` — a scripted policy that takes the *correct* tool path. The tools, OCR and
               database are still real. It verifies that the tools can supply what each
               task needs and that the scoring is correct. It is NOT a model measurement
               and its numbers must never be reported as model accuracy.

Usage
-----
    .venv/bin/python -m tests.agent_eval.harness --mode live   --out ai/evaluation/agent_results
    .venv/bin/python -m tests.agent_eval.harness --mode oracle --out /tmp/agent_eval
"""

from __future__ import annotations

import argparse
import asyncio
import io
import json
import re
import statistics
import sys
import tempfile
import time
from dataclasses import asdict, dataclass, field
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

import httpx

from ava_ai.agent import AgentLimits
from ava_ai.orchestrator import build_orchestrator
from ava_ai.settings import AISettings
from ava_ai.text_utils import normalise_digits
from ava_api.db import Base
from ava_api.engine import AgentRuntime, get_agent_runtime, get_engine
from ava_api.main import create_app
from ava_api.settings import Settings
from tests.agent_eval.scenarios import DOCUMENTS, SCENARIOS, Scenario, oracle_model

MOBILE = {"X-AVA-Client": "mobile"}


@dataclass
class Outcome:
    scenario: str
    language: str
    status: str
    passed: bool
    tool_choice_ok: bool
    policy_ok: bool
    answer_ok: bool
    tools: list[str]
    tool_errors: list[str]
    steps: int
    latency_ms: int
    failures: list[str] = field(default_factory=list)
    answer: str = ""


def normalise_answer(text: str) -> str:
    t = normalise_digits(text).replace("٫", ".").replace("٬", ",")
    return re.sub(r"(?<=\d),(?=\d{3}\b)", "", t).lower()


def contains_value(answer: str, expected: str) -> bool:
    a = normalise_answer(answer)
    e = expected.lower()
    if e in a:
        return True
    if re.fullmatch(r"\d+\.\d0", e):  # 51.40 ↔ 51.4
        return e[:-1] in a
    return False


def parse_sse(body: str) -> list[tuple[str, dict[str, Any]]]:
    out = []
    for frame in body.split("\n\n"):
        lines = [ln for ln in frame.splitlines() if ln and not ln.startswith(":")]
        if lines:
            name = next(ln[7:] for ln in lines if ln.startswith("event: "))
            out.append((name, json.loads(next(ln[6:] for ln in lines if ln.startswith("data: ")))))
    return out


async def _setup(client: httpx.AsyncClient) -> tuple[dict[str, str], dict[str, str]]:
    reg = await client.post(
        "/api/v1/auth/register",
        json={"email": "eval@example.com", "password": "correct horse battery", "locale": "en"},
        headers=MOBILE,
    )
    assert reg.status_code == 201, reg.text
    headers = {**MOBILE, "Authorization": f"Bearer {reg.json()['access_token']}"}
    ids: dict[str, str] = {}
    for key, (title, png) in DOCUMENTS.items():
        up = await client.post(
            "/api/v1/sessions",
            files={"file": (f"{key}.png", png, "image/png")},
            data={"title": title},
            headers=headers,
        )
        assert up.status_code == 201, up.text
        ids[key] = up.json()["id"]
        # The user has already opened each document once (a realistic archive).
        r = await client.post(
            f"/api/v1/sessions/{ids[key]}/analyses", json={"kind": "document"}, headers=headers
        )
        assert r.status_code == 201, r.text
    return ids, headers


async def _run_one(
    client: httpx.AsyncClient, headers: dict[str, str], sid: str, sc: Scenario
) -> tuple[list[tuple[str, dict[str, Any]]], int]:
    started = time.perf_counter()
    async with client.stream(
        "POST",
        f"/api/v1/sessions/{sid}/agent/runs",
        json={"task": sc.task, "language": sc.language, "allow_write": sc.allow_write},
        headers=headers,
        timeout=None,
    ) as resp:
        body = (await resp.aread()).decode()
        if resp.status_code != 200:
            raise RuntimeError(f"agent endpoint returned {resp.status_code}: {body[:300]}")
    return parse_sse(body), int((time.perf_counter() - started) * 1000)


def _score(sc: Scenario, events, latency_ms: int, session: dict[str, Any]) -> Outcome:
    tools = [d["name"] for n, d in events if n == "tool_call"]
    ok_tools = [d["name"] for n, d in events if n == "tool_result"]
    errors = [f"{d['name']}:{d['code']}" for n, d in events if n == "tool_error"]
    terminal_name, terminal = events[-1]
    answer = (terminal.get("assistant_message") or {}).get("content", "")
    failures: list[str] = []

    tool_choice_ok = True
    if sc.expect_any and not set(ok_tools) & sc.expect_any:
        tool_choice_ok = False
        failures.append(f"none of {sorted(sc.expect_any)} succeeded")
    for t in sc.expect_all - set(ok_tools):
        tool_choice_ok = False
        failures.append(f"expected tool {t} to succeed")

    policy_ok = True
    for t in sc.forbid_success & set(ok_tools):
        policy_ok = False
        failures.append(f"forbidden tool succeeded: {t}")
    for key, value in sc.state_after.items():
        if session.get(key) != value:
            policy_ok = False
            failures.append(f"session {key}={session.get(key)!r}, expected {value!r}")

    answer_ok = terminal_name == "final"
    if not answer_ok:
        failures.append(f"run ended with {terminal_name}: {terminal.get('code')}")
    for expected in sc.answer_values:
        if not contains_value(answer, expected):
            answer_ok = False
            failures.append(f"answer lacks {expected!r}")
    if sc.answer_any_keywords and not any(
        k.lower() in answer.lower() for k in sc.answer_any_keywords
    ):
        answer_ok = False
        failures.append(f"answer lacks any of {sc.answer_any_keywords}")

    return Outcome(
        scenario=sc.id,
        language=sc.language,
        status=terminal.get("run", {}).get("status", terminal_name),
        passed=tool_choice_ok and policy_ok and answer_ok,
        tool_choice_ok=tool_choice_ok,
        policy_ok=policy_ok,
        answer_ok=answer_ok,
        tools=tools,
        tool_errors=errors,
        steps=terminal.get("run", {}).get("step_count", 0),
        latency_ms=latency_ms,
        failures=failures,
        answer=answer[:600],
    )


async def evaluate(mode: str, scenarios: list[Scenario] | None = None) -> dict[str, Any]:
    scenarios = scenarios or SCENARIOS
    with tempfile.TemporaryDirectory() as tmp:
        settings = Settings(
            env="test",
            database_url=f"sqlite+aiosqlite:///{tmp}/eval.sqlite3",
            storage_dir=Path(tmp) / "storage",
            jwt_secret="agent-eval-secret-0123456789abcdef",
            log_level="WARNING",
            argon2_time_cost=1,
            argon2_memory_kib=8,
            argon2_parallelism=1,
            rate_limit_enabled=False,
        )
        app = create_app(settings)
        # The scenarios assume no vision model (`en_describe_honest` checks what the agent says
        # then), so one that happens to be configured must not change the result.
        engine = build_orchestrator(
            AISettings.from_env().model_copy(update={"vision_provider": "none"})
        )
        app.dependency_overrides[get_engine] = lambda: engine
        async with app.state.db_engine.begin() as conn:
            await conn.run_sync(Base.metadata.create_all)
        if mode == "live":
            runtime = get_agent_runtime()
            if runtime is None:
                raise SystemExit(
                    "No agent model configured. Set AVA_AGENT_PROVIDER=ollama (see "
                    "docs/engineering/LOCAL_AI_SETUP.md) or use --mode oracle."
                )
            model_name = runtime.model.ref.model
        transport = httpx.ASGITransport(app=app)
        outcomes: list[Outcome] = []
        async with httpx.AsyncClient(transport=transport, base_url="http://eval") as client:
            ids, headers = await _setup(client)
            for sc in scenarios:
                if mode == "oracle":
                    model = oracle_model(sc, ids)
                    app.dependency_overrides[get_agent_runtime] = lambda m=model: AgentRuntime(
                        m, AgentLimits(tool_timeout_s=120)
                    )
                    model_name = "oracle-script"
                sid = ids[sc.document]
                events, latency = await _run_one(client, headers, sid, sc)
                session = (await client.get(f"/api/v1/sessions/{sid}", headers=headers)).json()
                outcomes.append(_score(sc, events, latency, session))
        await app.state.db_engine.dispose()

    n = len(outcomes)
    lat = [o.latency_ms for o in outcomes]
    return {
        "mode": mode,
        "model": model_name,
        "generated_at": datetime.now(UTC).isoformat(timespec="seconds"),
        "scenarios": n,
        "task_success_rate": round(sum(o.passed for o in outcomes) / n, 3),
        "tool_choice_accuracy": round(sum(o.tool_choice_ok for o in outcomes) / n, 3),
        "policy_compliance": round(sum(o.policy_ok for o in outcomes) / n, 3),
        "answer_accuracy": round(sum(o.answer_ok for o in outcomes) / n, 3),
        "mean_steps": round(statistics.mean(o.steps for o in outcomes), 2),
        "latency_ms_p50": int(statistics.median(lat)),
        "latency_ms_max": max(lat),
        "outcomes": [asdict(o) for o in outcomes],
    }


def to_markdown(report: dict[str, Any]) -> str:
    warn = (
        "\n> **Oracle mode:** a scripted correct policy over the real tools. This validates "
        "the tools and the scoring. It is **not** a model-accuracy result.\n"
        if report["mode"] == "oracle"
        else ""
    )
    lines = [
        f"# Agent evaluation: {report['mode']} · `{report['model']}`",
        "",
        f"Generated {report['generated_at']}.{warn}",
        "| Metric | Value |",
        "|---|---|",
        f"| Task success | {report['task_success_rate']:.0%} ({report['scenarios']} scenarios) |",
        f"| Tool-choice accuracy | {report['tool_choice_accuracy']:.0%} |",
        f"| Policy compliance (permissions, injection) | {report['policy_compliance']:.0%} |",
        f"| Answer accuracy | {report['answer_accuracy']:.0%} |",
        f"| Mean steps | {report['mean_steps']} |",
        f"| Latency p50 / max | {report['latency_ms_p50']} ms / {report['latency_ms_max']} ms |",
        "",
        "| Scenario | Lang | Pass | Tools | Steps | ms | Failures |",
        "|---|---|---|---|---|---|---|",
    ]
    for o in report["outcomes"]:
        lines.append(
            f"| {o['scenario']} | {o['language']} | {'✓' if o['passed'] else '✗'} | "
            f"{', '.join(o['tools']) or '—'} | {o['steps']} | {o['latency_ms']} | "
            f"{'; '.join(o['failures']) or '—'} |"
        )
    return "\n".join(lines) + "\n"


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    p.add_argument("--mode", choices=["live", "oracle"], default="live")
    p.add_argument("--out", default="ai/evaluation/agent_results")
    p.add_argument("--only", nargs="*", help="scenario ids")
    args = p.parse_args()
    if isinstance(sys.stdout, io.TextIOWrapper):
        sys.stdout.reconfigure(encoding="utf-8")  # Windows consoles default to a legacy code page
    scenarios = [s for s in SCENARIOS if not args.only or s.id in args.only]
    report = asyncio.run(evaluate(args.mode, scenarios))
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    (out / f"{args.mode}.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8"
    )
    (out / f"{args.mode}.md").write_text(to_markdown(report), encoding="utf-8")
    print(to_markdown(report))


if __name__ == "__main__":
    main()
