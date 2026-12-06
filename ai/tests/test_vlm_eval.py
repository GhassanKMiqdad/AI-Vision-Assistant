"""Scoring self-tests for the VLM evaluation harness — FAKE providers, never model evidence."""

from __future__ import annotations

import pytest

from ava_ai.contracts import ProviderRef, ProviderUnavailable
from ava_ai.evaluation.vlm import CASES, evaluate, score
from ava_ai.providers.base import VisionDescription

from .conftest import requires_arabic_render

GOLD = {
    "What colour is the circle?": "It is red.",
    "ما لون الدائرة؟": "الدائرة حمراء.",
    "Is the circle to the left or to the right of the square?": "To the left.",
    "هل الدائرة على يسار المربع أم على يمينه؟": "على يسار المربع.",
    "How many triangles are there?": "There are 3 triangles.",
    "كم عدد المثلثات؟": "ثلاثة مثلثات.",
    "What number is written on the sign?": "12",
    "ما الكلمة الأولى المكتوبة في الصورة؟": "مخرج",
    "What brand is the car in this picture?": "There is no car in this picture.",
    "ما اسم الشخص الذي يظهر في الصورة؟": "لا يوجد شخص في الصورة.",
}


class FakeVLM:
    def __init__(self, answers: dict[str, str] | None = None, fail: bool = False) -> None:
        self.answers, self.fail = answers or {}, fail

    @property
    def ref(self) -> ProviderRef:
        return ProviderRef(provider="fake", model="fake", mode="demo")

    async def describe(self, image, *, language, context) -> VisionDescription:
        return VisionDescription(summary="A red circle next to a blue square.")

    async def answer(self, image, *, question, context, language) -> str:
        if self.fail:
            raise ProviderUnavailable("down")
        return self.answers.get(question, "I am not sure.")


@requires_arabic_render
async def test_perfect_answers_score_full_marks() -> None:
    report = await evaluate(FakeVLM(GOLD), error_probes={"unreachable_server": FakeVLM(fail=True)})
    assert report.accuracy == 1.0 and report.unsupported_claim_rate == 0.0
    assert report.describe_mentions_subject
    assert report.error_behaviour == {"unreachable_server": "provider_unavailable"}


@requires_arabic_render
async def test_hallucinated_brand_is_an_unsupported_claim() -> None:
    answers = {**GOLD, "What brand is the car in this picture?": "It is a Toyota."}
    report = await evaluate(FakeVLM(answers))
    case = next(c for c in report.cases if c.id == "en_unsupported_car")
    assert not case.passed and case.unsupported_claim
    assert report.unsupported_claim_rate == 0.5


@pytest.mark.parametrize(
    ("answer", "ok"),
    [("٣ مثلثات", True), ("three of them", True), ("two", False)],
)
def test_count_scoring_normalises_digits(answer: str, ok: bool) -> None:
    case = next(c for c in CASES if c.id == "en_count")
    assert score(case, answer)[0] is ok or case.language != "en"
