"""Demo mode: fixed illustrative output, never derived from the input.

Only constructible when `AVA_DEMO_MODE=true`. Every summary and answer starts with an
explicit "Demo data — not derived from your image" label, results are stamped
``mode="demo"``, and the orchestrator never mixes demo output with real OCR.
"""

from __future__ import annotations

from ava_ai.contracts import (
    AnswerContext,
    Box,
    DetectedObject,
    Language,
    PreparedImage,
    ProviderRef,
    ProviderStatus,
    ProviderUnavailable,
)
from ava_ai.i18n import t
from ava_ai.providers.base import DescribeContext, VisionDescription

PROVIDER_NAME = "demo"

_SUMMARY: dict[Language, str] = {
    "en": "Example description: a desk with a laptop, a coffee mug and a notebook beside a window.",
    "ar": "وصف توضيحي: مكتب عليه حاسوب محمول وكوب قهوة ودفتر بجوار نافذة.",
}
_OBJECTS: dict[Language, list[tuple[str, float, tuple[float, float, float, float]]]] = {
    "en": [
        ("laptop", 0.9, (0.30, 0.35, 0.40, 0.35)),
        ("coffee mug", 0.8, (0.75, 0.50, 0.12, 0.18)),
        ("notebook", 0.7, (0.08, 0.60, 0.20, 0.20)),
    ],
    "ar": [
        ("حاسوب محمول", 0.9, (0.30, 0.35, 0.40, 0.35)),
        ("كوب قهوة", 0.8, (0.75, 0.50, 0.12, 0.18)),
        ("دفتر", 0.7, (0.08, 0.60, 0.20, 0.20)),
    ],
}
_ANSWER: dict[Language, str] = {
    "en": "In demo mode I return a fixed example answer instead of looking at your image.",
    "ar": "في الوضع التجريبي أقدّم إجابة مثال ثابتة بدلًا من النظر إلى صورتك.",
}


class DemoVisionProvider:
    ref = ProviderRef(provider=PROVIDER_NAME, model=None, mode="demo")

    def __init__(self, *, enabled: bool) -> None:
        if not enabled:
            raise ProviderUnavailable(
                "Demo mode is disabled; set AVA_DEMO_MODE=true to enable it.", provider=PROVIDER_NAME
            )

    def status(self) -> ProviderStatus:
        return ProviderStatus(
            provider=PROVIDER_NAME,
            model=None,
            mode="demo",
            languages=["ar", "en"],
            note="Demo mode: fixed illustrative output, never derived from your image.",
        )

    async def describe(
        self, image: PreparedImage, *, language: Language, context: DescribeContext
    ) -> VisionDescription:
        objects = [
            DetectedObject(
                label=label, confidence=conf, box=Box(x=x, y=y, w=w, h=h), source="vlm"
            )
            for label, conf, (x, y, w, h) in _OBJECTS[language]
        ]
        return VisionDescription(
            summary=f"{t('warn.demo', language)} {_SUMMARY[language]}",
            objects=objects,
            tags=["demo"],
        )

    async def answer(
        self, image: PreparedImage, *, question: str, context: AnswerContext, language: Language
    ) -> str:
        return f"{t('warn.demo', language)} {_ANSWER[language]}"
