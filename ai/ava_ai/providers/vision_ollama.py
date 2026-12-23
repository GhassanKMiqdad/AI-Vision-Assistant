"""Ollama vision-language provider (`POST /api/chat`, non-streaming).

Free self-hosting path: ``ollama pull qwen2.5vl:7b`` on a GPU host, then
``AVA_VISION_PROVIDER=ollama AVA_VISION_BASE_URL=http://gpu-host:11434``.
Descriptions use Ollama structured outputs (`format` = JSON schema), and are validated
again here — a schema-constrained model can still return nonsense values.
"""

from __future__ import annotations

from typing import Any

from ava_ai.contracts import (
    AIError,
    AnswerContext,
    Language,
    PreparedImage,
    ProviderFailed,
    ProviderStatus,
)
from ava_ai.providers.base import DescribeContext, VisionDescription
from ava_ai.providers.vision_common import (
    DESCRIPTION_JSON_SCHEMA,
    HTTPVisionProvider,
    answer_context_text,
    answer_system_prompt,
    describe_prompts,
    encode_for_vlm,
    parse_description,
    recent_history,
)
from ava_ai.settings import DEFAULT_OLLAMA_NUM_CTX

OLLAMA_OPTIONS: dict[str, Any] = {"temperature": 0.1, "num_ctx": DEFAULT_OLLAMA_NUM_CTX}


class OllamaVisionProvider(HTTPVisionProvider):
    provider_name = "ollama"

    def __init__(self, *, num_ctx: int = DEFAULT_OLLAMA_NUM_CTX, **kwargs: Any) -> None:
        super().__init__(**kwargs)
        self._options = {**OLLAMA_OPTIONS, "num_ctx": num_ctx}

    @property
    def chat_url(self) -> str:
        return f"{self._base_url}/api/chat"

    def describe_payload(
        self, image: PreparedImage, *, language: Language, context: DescribeContext | None
    ) -> tuple[dict[str, Any], tuple[int, int]]:
        b64, width, height = encode_for_vlm(image)
        system, user = describe_prompts(language, context)
        payload = {
            "model": self._model,
            "stream": False,
            # Hidden reasoning can take minutes on small machines and isn't shown.
            "think": False,
            "format": DESCRIPTION_JSON_SCHEMA,
            "options": self._options,
            "messages": [
                {"role": "system", "content": system},
                {"role": "user", "content": user, "images": [b64]},
            ],
        }
        return payload, (width, height)

    def answer_payload(
        self, image: PreparedImage, *, question: str, context: AnswerContext, language: Language
    ) -> dict[str, Any]:
        b64, _, _ = encode_for_vlm(image)
        messages: list[dict[str, Any]] = [
            {"role": "system", "content": answer_system_prompt(language)}
        ]
        if (ctx := answer_context_text(context, language)) is not None:
            messages.append({"role": "system", "content": ctx})
        messages.extend(
            {"role": t.role, "content": t.content} for t in recent_history(context.history)
        )
        messages.append({"role": "user", "content": question, "images": [b64]})
        return {
            "model": self._model,
            "stream": False,
            "think": False,
            "options": self._options,
            "messages": messages,
        }

    def _content(self, data: Any) -> str:
        if isinstance(data, dict):
            message = data.get("message")
            if isinstance(message, dict) and isinstance(message.get("content"), str):
                return str(message["content"])
        raise ProviderFailed(
            "The vision model returned malformed output.", provider=self.provider_name
        )

    async def describe(
        self, image: PreparedImage, *, language: Language, context: DescribeContext
    ) -> VisionDescription:
        payload, size = self.describe_payload(image, language=language, context=context)
        data = await self._request("POST", self.chat_url, payload)
        return parse_description(self._content(data), provider=self.provider_name, image_size=size)

    async def answer(
        self, image: PreparedImage, *, question: str, context: AnswerContext, language: Language
    ) -> str:
        payload = self.answer_payload(image, question=question, context=context, language=language)
        data = await self._request("POST", self.chat_url, payload)
        text = self._content(data).strip()
        if not text:
            raise ProviderFailed(
                "The vision model returned an empty answer.", provider=self.provider_name
            )
        return text

    async def probe(self) -> ProviderStatus:
        """Network check: server reachable and model pulled (`GET /api/tags`)."""
        try:
            data = await self._request("GET", f"{self._base_url}/api/tags")
        except AIError as exc:
            return self.status().model_copy(update={"mode": "unavailable", "note": exc.message})
        names: set[str] = set()
        for item in data.get("models", []) if isinstance(data, dict) else []:
            if isinstance(item, dict):
                for key in ("name", "model"):
                    if isinstance(item.get(key), str):
                        names.add(item[key])
        wanted = {self._model, f"{self._model}:latest"}
        if not names & wanted:
            return self.status().model_copy(
                update={
                    "mode": "unavailable",
                    "note": f"Ollama is reachable but model '{self._model}' is not pulled.",
                }
            )
        return self.status().model_copy(update={"note": "Reachable; model is available."})
