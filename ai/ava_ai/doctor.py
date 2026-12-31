"""`python -m ava_ai.doctor` — verify the local AI setup step by step.

Checks (each prints ✓ / ✗ with a fix):
  1. Tesseract OCR binary + Arabic/English data
  2. Agent configuration (AVA_AGENT_*)
  3. Agent model server reachable (Ollama /api/version or OpenAI-compatible /models)
  4. Agent model pulled / served
  5. Real tool-calling round trip (the model must call a tool, not just chat)
  6. Vision model server (only if AVA_VISION_PROVIDER is set)

Exit code 0 when every applicable check passes. Never prints secrets.
"""

from __future__ import annotations

import asyncio
import io
import sys
import time
from dataclasses import dataclass

import httpx

from ava_ai.agent import build_chat_model
from ava_ai.agent.types import ChatMessage, ToolSchema
from ava_ai.contracts import AIError
from ava_ai.settings import AISettings


@dataclass
class Check:
    name: str
    ok: bool
    detail: str


SMOKE_TOOL = ToolSchema(
    name="compute",
    description="Exact arithmetic. ALWAYS use this tool for any calculation.",
    parameters={
        "type": "object",
        "properties": {
            "operation": {"type": "string", "enum": ["sum"]},
            "values": {"type": "array", "items": {"type": "string"}},
        },
        "required": ["operation", "values"],
    },
)


def check_tesseract(settings: AISettings) -> Check:
    from ava_ai.orchestrator import build_ocr_provider

    status = build_ocr_provider(settings).status()
    if status.mode == "live" and set(status.languages) == {"ar", "en"}:
        return Check("Tesseract OCR", True, status.model or "")
    return Check(
        "Tesseract OCR",
        False,
        (status.note or "not available")
        + " → install Tesseract 5 with Arabic and English data, or set AVA_TESSERACT_CMD "
        "(see docs/engineering/LOCAL_AI_SETUP.md)",
    )


def _get(url: str, transport: httpx.BaseTransport | None) -> httpx.Response:
    with httpx.Client(timeout=10, transport=transport) as c:
        return c.get(url)


def check_server(settings: AISettings, transport: httpx.BaseTransport | None = None) -> list[Check]:
    base = settings.resolved_agent_base_url or ""
    model = settings.resolved_agent_model or ""
    checks: list[Check] = []
    try:
        if settings.agent_provider == "ollama":
            version = _get(f"{base}/api/version", transport).json().get("version", "?")
            checks.append(Check("Agent server reachable", True, f"Ollama {version} at {base}"))
            names = {
                m.get("name") for m in _get(f"{base}/api/tags", transport).json().get("models", [])
            }
            pulled = model in names or f"{model}:latest" in names
            checks.append(
                Check(
                    "Agent model pulled",
                    pulled,
                    model if pulled else f"'{model}' not found → run: ollama pull {model}",
                )
            )
        else:
            r = _get(f"{base}/models", transport)
            ids = {m.get("id") for m in r.json().get("data", [])}
            checks.append(Check("Agent server reachable", True, base))
            checks.append(
                Check(
                    "Agent model served",
                    model in ids,
                    model if model in ids else f"'{model}' not in {sorted(ids)[:5]}",
                )
            )
    except (httpx.HTTPError, ValueError) as exc:
        hint = (
            "start it with: ollama serve"
            if settings.agent_provider == "ollama"
            else "start your server"
        )
        checks.append(
            Check("Agent server reachable", False, f"{base}: {type(exc).__name__} → {hint}")
        )
    return checks


async def check_tool_calling(settings: AISettings) -> Check:
    model = build_chat_model(settings)
    if model is None:
        return Check("Tool calling", False, "agent not configured")
    messages = [
        ChatMessage("system", "You must use the compute tool for arithmetic."),
        ChatMessage("user", "What is 46.73 plus 4.67? Use the tool."),
    ]
    started = time.perf_counter()
    try:
        out = await model.chat(messages, [SMOKE_TOOL])
    except AIError as exc:
        return Check("Tool calling", False, exc.message)
    finally:
        await model.aclose()  # type: ignore[attr-defined]
    secs = time.perf_counter() - started
    if out.tool_calls and out.tool_calls[0].name == "compute":
        return Check(
            "Tool calling",
            True,
            f"model called compute{out.tool_calls[0].arguments} in {secs:.1f}s",
        )
    return Check(
        "Tool calling",
        False,
        f"model answered without calling the tool ({secs:.1f}s). Use a tool-capable model "
        "such as qwen3:8b / qwen3:4b.",
    )


def main() -> int:
    if isinstance(sys.stdout, io.TextIOWrapper):
        sys.stdout.reconfigure(encoding="utf-8")  # Windows consoles default to a legacy code page
    try:
        settings = AISettings.from_env()
    except Exception as exc:  # invalid env values
        print(f"✗ configuration invalid: {exc}")
        return 1
    checks = [check_tesseract(settings)]
    if settings.agent_provider == "none":
        checks.append(
            Check(
                "Agent configured",
                False,
                "set AVA_AGENT_PROVIDER=ollama (and optionally AVA_AGENT_MODEL=qwen3:8b) — "
                "see docs/engineering/LOCAL_AI_SETUP.md",
            )
        )
    else:
        checks.append(
            Check(
                "Agent configured",
                True,
                f"{settings.agent_provider} · {settings.resolved_agent_model}",
            )
        )
        server = check_server(settings)
        checks.extend(server)
        if all(c.ok for c in server):
            checks.append(asyncio.run(check_tool_calling(settings)))
    if settings.vision_provider in ("ollama", "openai_compatible"):
        vs = AISettings(
            agent_provider=settings.vision_provider,  # reuse the server probe
            agent_base_url=settings.resolved_vision_base_url,
            agent_model=settings.resolved_vision_model,
        )
        for c in check_server(vs):
            checks.append(Check(c.name.replace("Agent", "Vision"), c.ok, c.detail))
    for c in checks:
        print(f"{'✓' if c.ok else '✗'} {c.name}: {c.detail}")
    ok = all(c.ok for c in checks)
    print("\nAll checks passed." if ok else "\nSome checks failed — see the hints above.")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
