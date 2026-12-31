"""Ollama and OpenAI-compatible providers against a mocked HTTP transport."""

from __future__ import annotations

import json

import httpx
import pytest
from pydantic import SecretStr

from ava_ai.contracts import AnswerContext, ProviderFailed, ProviderTimeout, ProviderUnavailable
from ava_ai.measure import measure_image
from ava_ai.providers.base import DescribeContext
from ava_ai.providers.vision_ollama import OllamaVisionProvider
from ava_ai.providers.vision_openai_compatible import OpenAICompatibleVisionProvider

DESCRIPTION = {
    "summary": "A red bicycle leaning against a wall.",
    "objects": [
        {"label": "bicycle", "confidence": 0.91, "box": [0.1, 0.2, 0.5, 0.6]},
        {"label": "wall", "box": [2.0, -1, 9, 9]},  # invalid box must be discarded
    ],
    "tags": ["outdoor", "bicycle"],
}


def _ctx(image) -> DescribeContext:
    return DescribeContext(measurements=measure_image(image.data))


def _ollama(handler) -> OllamaVisionProvider:
    return OllamaVisionProvider(
        base_url="http://vlm.test", model="qwen2.5vl:7b", transport=httpx.MockTransport(handler)
    )


def _openai(handler, key: str | None = "sk-test") -> OpenAICompatibleVisionProvider:
    return OpenAICompatibleVisionProvider(
        base_url="http://vlm.test/v1",
        model="Qwen/Qwen2.5-VL-7B-Instruct",
        api_key=SecretStr(key) if key else None,
        transport=httpx.MockTransport(handler),
    )


async def test_ollama_describe_parses_and_sanitises(solid_image) -> None:
    seen: dict = {}

    def handler(request: httpx.Request) -> httpx.Response:
        seen["url"] = str(request.url)
        seen["body"] = json.loads(request.content)
        return httpx.Response(200, json={"message": {"content": json.dumps(DESCRIPTION)}})

    provider = _ollama(handler)
    out = await provider.describe(solid_image, language="en", context=_ctx(solid_image))
    assert seen["url"].endswith("/api/chat")
    body = seen["body"]
    assert body["model"] == "qwen2.5vl:7b"
    assert any(m.get("images") for m in body["messages"]), "image must be sent"
    assert out.summary.startswith("A red bicycle")
    labels = {o.label: o for o in out.objects}
    assert labels["bicycle"].box is not None
    assert labels["wall"].box is None
    assert all(o.source == "vlm" for o in out.objects)
    assert provider.ref.mode == "live"


async def test_invalid_json_raises_provider_failed(solid_image) -> None:
    provider = _ollama(lambda r: httpx.Response(200, json={"message": {"content": "not json"}}))
    with pytest.raises(ProviderFailed):
        await provider.describe(solid_image, language="ar", context=_ctx(solid_image))


async def test_connection_error_maps_to_unavailable(solid_image) -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        raise httpx.ConnectError("refused", request=request)

    with pytest.raises(ProviderUnavailable):
        await _ollama(handler).describe(solid_image, language="en", context=_ctx(solid_image))


async def test_timeout_maps_to_provider_timeout(solid_image) -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        raise httpx.ReadTimeout("slow", request=request)

    with pytest.raises(ProviderTimeout):
        await _ollama(handler).describe(solid_image, language="en", context=_ctx(solid_image))


async def test_server_error_maps_to_failed(solid_image) -> None:
    with pytest.raises((ProviderFailed, ProviderUnavailable)):
        await _ollama(lambda r: httpx.Response(500, text="boom")).describe(
            solid_image, language="en", context=_ctx(solid_image)
        )


async def test_openai_compatible_sends_data_uri_and_bearer(solid_image) -> None:
    seen: dict = {}

    def handler(request: httpx.Request) -> httpx.Response:
        seen["auth"] = request.headers.get("authorization")
        seen["url"] = str(request.url)
        seen["body"] = json.loads(request.content)
        return httpx.Response(
            200, json={"choices": [{"message": {"content": json.dumps(DESCRIPTION)}}]}
        )

    out = await _openai(handler).describe(solid_image, language="en", context=_ctx(solid_image))
    assert seen["url"].endswith("/chat/completions")
    assert seen["auth"] == "Bearer sk-test"
    dumped = json.dumps(seen["body"])
    assert "data:image/" in dumped and "base64," in dumped
    assert out.tags == ["outdoor", "bicycle"]


async def test_openai_answer_includes_grounding_and_history(solid_image) -> None:
    seen: dict = {}

    def handler(request: httpx.Request) -> httpx.Response:
        seen["body"] = json.loads(request.content)
        return httpx.Response(200, json={"choices": [{"message": {"content": "It is red."}}]})

    from ava_ai.contracts import ChatTurn

    ctx = AnswerContext(
        summary="A red bicycle.",
        full_text="SALE 50%",
        history=(ChatTurn("user", "What is it?"), ChatTurn("assistant", "A bicycle.")),
    )
    text = await _openai(handler, key=None).answer(
        solid_image, question="What colour?", context=ctx, language="en"
    )
    assert text == "It is red."
    dumped = json.dumps(seen["body"], ensure_ascii=False)
    assert "SALE 50%" in dumped and "What is it?" in dumped and "What colour?" in dumped


async def test_empty_answer_is_a_failure(solid_image) -> None:
    provider = _openai(
        lambda r: httpx.Response(200, json={"choices": [{"message": {"content": " "}}]})
    )
    with pytest.raises(ProviderFailed):
        await provider.answer(solid_image, question="?", context=AnswerContext(), language="en")


def test_repr_never_leaks_api_key() -> None:
    provider = _openai(lambda r: httpx.Response(200), key="sk-super-secret")
    assert "sk-super-secret" not in repr(provider)
    assert "sk-super-secret" not in provider.status().model_dump_json()
