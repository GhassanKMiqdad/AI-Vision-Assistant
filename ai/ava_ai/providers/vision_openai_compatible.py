"""OpenAI-compatible chat-completions provider (`POST {base}/chat/completions`).

Works with self-hosted servers that speak this wire format — vLLM, LM Studio,
llama.cpp server, SGLang, LocalAI — and, only if an operator opts in, a hosted API.
Images are sent inline as `image_url` data URIs. The API key (optional) comes from
settings only and is never logged or included in error messages.

`AVA_VISION_BASE_URL` may be given with or without the trailing `/v1`.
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
    HTTPVisionProvider,
    answer_context_text,
    answer_system_prompt,
    describe_prompts,
    encode_for_vlm,
    parse_description,
    recent_history,
)

MAX_TOKENS = 1024
TEMPERATURE = 0.1


class OpenAICompatibleVisionProvider(HTTPVisionProvider):
    provider_name = "openai_compatible"

    @property
    def api_root(self) -> str:
        return self._base_url if self._base_url.endswith("/v1") else f"{self._base_url}/v1"

    @property
    def chat_url(self) -> str:
        return f"{self.api_root}/chat/completions"

    @staticmethod
    def _image_part(b64: str) -> dict[str, Any]:
        return {"type": "image_url", "image_url": {"url": f"data:image/jpeg;base64,{b64}"}}

    def describe_payload(
        self, image: PreparedImage, *, language: Language, context: DescribeContext | None
    ) -> tuple[dict[str, Any], tuple[int, int]]:
        b64, width, height = encode_for_vlm(image)
        system, user = describe_prompts(language, context)
        payload = {
            "model": self._model,
            "temperature": TEMPERATURE,
            "max_tokens": MAX_TOKENS,
            "messages": [
                {"role": "system", "content": system},
                {
                    "role": "user",
                    "content": [{"type": "text", "text": user}, self._image_part(b64)],
                },
            ],
        }
        return payload, (width, height)

    def answer_payload(
        self, image: PreparedImage, *, question: str, context: AnswerContext, language: Language
    ) -> dict[str, Any]:
        b64, _, _ = encode_for_vlm(image)
        system = answer_system_prompt(language)
        if (ctx := answer_context_text(context, language)) is not None:
            # One system message: some servers (llama.cpp chat templates) reject several.
            system = f"{system}\n\n{ctx}"
        messages: list[dict[str, Any]] = [{"role": "system", "content": system}]
        messages.extend(
            {"role": t.role, "content": t.content} for t in recent_history(context.history)
        )
        messages.append(
            {"role": "user", "content": [{"type": "text", "text": question}, self._image_part(b64)]}
        )
        return {
            "model": self._model,
            "temperature": TEMPERATURE,
            "max_tokens": MAX_TOKENS,
            "messages": messages,
        }

    def _content(self, data: Any) -> str:
        try:
            content = data["choices"][0]["message"]["content"]
        except (KeyError, IndexError, TypeError):
            raise ProviderFailed(
                "The vision model returned malformed output.", provider=self.provider_name
            ) from None
        if isinstance(content, str):
            return content
        if isinstance(content, list):  # content parts
            return "".join(
                str(p.get("text", ""))
                for p in content
                if isinstance(p, dict) and p.get("type") == "text"
            )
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
        """Network check: `GET {base}/v1/models` lists the configured model."""
        try:
            data = await self._request("GET", f"{self.api_root}/models")
        except AIError as exc:
            return self.status().model_copy(update={"mode": "unavailable", "note": exc.message})
        ids = {
            item.get("id")
            for item in (data.get("data", []) if isinstance(data, dict) else [])
            if isinstance(item, dict)
        }
        if self._model not in ids:
            return self.status().model_copy(
                update={
                    "mode": "unavailable",
                    "note": f"Server reachable; model '{self._model}' not listed.",
                }
            )
        return self.status().model_copy(update={"note": "Reachable; model is available."})
