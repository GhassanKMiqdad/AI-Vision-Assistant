"""R08: configured ≠ verified. Real requests and bounded cached probes set `verified`."""

from __future__ import annotations

import asyncio
import json

import httpx
import pytest

from ava_ai.agent.models import OllamaChatModel
from ava_ai.contracts import ProviderUnavailable
from ava_ai.measure import measure_image
from ava_ai.orchestrator import Orchestrator
from ava_ai.providers.base import DescribeContext, NullOCR
from ava_ai.providers.health import ProviderHealth
from ava_ai.providers.vision_ollama import OllamaVisionProvider

GOOD = {"message": {"content": json.dumps({"summary": "A cup.", "objects": [], "tags": []})}}


def _vlm(handler) -> OllamaVisionProvider:
    return OllamaVisionProvider(
        base_url="http://vlm", model="m", transport=httpx.MockTransport(handler)
    )


async def test_unverified_until_a_real_request(solid_image) -> None:
    vlm = _vlm(lambda r: httpx.Response(200, json=GOOD))
    st = vlm.status()
    assert st.mode == "live" and st.verified is None and st.checked_at is None
    await vlm.describe(
        solid_image,
        language="en",
        context=DescribeContext(measurements=measure_image(solid_image.data)),
    )
    st = vlm.status()
    assert st.verified is True and st.checked_at is not None


async def test_connection_failure_marks_unverified_with_reason(solid_image) -> None:
    def down(request: httpx.Request) -> httpx.Response:
        raise httpx.ConnectError("refused", request=request)

    vlm = _vlm(down)
    with pytest.raises(ProviderUnavailable):
        await vlm.describe(
            solid_image,
            language="en",
            context=DescribeContext(measurements=measure_image(solid_image.data)),
        )
    st = vlm.status()
    assert st.verified is False and "last check failed" in (st.note or "")


async def test_malformed_answer_still_counts_as_reachable(solid_image) -> None:
    vlm = _vlm(lambda r: httpx.Response(200, json={"message": {"content": "not json"}}))
    with pytest.raises(Exception):
        await vlm.describe(
            solid_image,
            language="en",
            context=DescribeContext(measurements=measure_image(solid_image.data)),
        )
    assert vlm.status().verified is True


async def test_probe_is_cached_and_bounded() -> None:
    calls = 0

    async def slow_probe() -> None:
        nonlocal calls
        calls += 1
        await asyncio.sleep(10)

    health = ProviderHealth()
    loop = asyncio.get_running_loop()
    started = loop.time()
    await health.refresh(slow_probe, timeout_s=0.2)
    assert loop.time() - started < 2  # bounded by the timeout
    assert health.verified is False and "in time" in (health.error or "")
    await health.refresh(slow_probe, timeout_s=0.2)  # cached: no second probe
    assert calls == 1


async def test_orchestrator_refresh_probes_vision_and_reports_it() -> None:
    def tags(request: httpx.Request) -> httpx.Response:
        return httpx.Response(200, json={"models": [{"name": "m"}]})

    orch = Orchestrator(vision=_vlm(tags), ocr=NullOCR())
    assert orch.capabilities().vision.verified is None
    await orch.refresh_health()
    assert orch.capabilities().vision.verified is True


async def test_agent_model_probe() -> None:
    model = OllamaChatModel(
        base_url="http://agent",
        model="qwen3:8b",
        transport=httpx.MockTransport(lambda r: httpx.Response(500)),
    )
    await model.health.refresh(model.probe)
    st = model.status()
    assert st.verified is False and "HTTP 500" in (st.note or "")
