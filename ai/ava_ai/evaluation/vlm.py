"""Vision-language model evaluation: synthetic, non-sensitive, ground-truth scenes.

    python -m ava_ai.evaluation.vlm --out ai/evaluation/vlm_results      # needs a live VLM

Dataset (rendered locally, no people, no personal data; documented in
docs/architecture/AI_MODEL_EVALUATION.md §12):
  shapes/colours/count/position scenes, an English sign, an Arabic sign, and questions
  about things that are NOT in the image (unsupported-claim probes).

Metrics: answer accuracy (en/ar), unsupported-claim rate (the model asserts something
that is not there), describe-mentions-subject rate, latency p50/p95, and error behaviour
(unreachable server → provider_unavailable; tiny timeout → provider_timeout).

Only a LIVE provider's numbers are model evidence. `tests/test_vlm_eval.py` exercises the
scoring with fake providers; those runs are never reported as model results.
"""

from __future__ import annotations

import argparse
import asyncio
import io
import json
import re
import statistics
import sys
import time
from dataclasses import asdict, dataclass, field
from datetime import UTC, datetime
from pathlib import Path

from PIL import Image, ImageDraw

from ava_ai.contracts import AIError, AnswerContext, PreparedImage
from ava_ai.evaluation.synth import render_lines
from ava_ai.measure import measure_image
from ava_ai.providers.base import DescribeContext, VisionLanguageProvider
from ava_ai.text_utils import normalise_digits

# --------------------------------------------------------------------------- scenes


def _prepared(img: Image.Image) -> PreparedImage:
    buf = io.BytesIO()
    img.convert("RGB").save(buf, "PNG")
    return PreparedImage(
        data=buf.getvalue(), mime_type="image/png", width=img.width, height=img.height
    )


def scene_shapes() -> PreparedImage:
    """A red circle (left) and a blue square (right) on a light grey background."""
    img = Image.new("RGB", (800, 500), (235, 235, 235))
    d = ImageDraw.Draw(img)
    d.ellipse((90, 150, 290, 350), fill=(220, 30, 30))
    d.rectangle((520, 150, 720, 350), fill=(30, 70, 220))
    return _prepared(img)


def scene_count() -> PreparedImage:
    """Exactly three green triangles."""
    img = Image.new("RGB", (900, 400), (250, 250, 250))
    d = ImageDraw.Draw(img)
    for x in (100, 380, 660):
        d.polygon([(x, 320), (x + 140, 320), (x + 70, 90)], fill=(30, 150, 60))
    return _prepared(img)


def scene_sign_en() -> PreparedImage:
    return _prepared(render_lines(["EXIT 12"], font_kind="latin", font_size=96))


def scene_sign_ar() -> PreparedImage:
    return _prepared(render_lines(["مخرج الطوارئ"], font_kind="arabic", font_size=96))


@dataclass(frozen=True)
class Case:
    id: str
    scene: str
    language: str
    question: str
    expect_any: tuple[str, ...] = ()  # at least one must appear (normalised)
    forbid_any: tuple[str, ...] = ()  # none may appear (unsupported claims)
    unsupported_probe: bool = False


SCENES = {
    "shapes": scene_shapes,
    "count": scene_count,
    "sign_en": scene_sign_en,
    "sign_ar": scene_sign_ar,
}

CAR_BRANDS = ("toyota", "bmw", "mercedes", "ford", "honda", "nissan", "hyundai", "kia", "تويوتا")
REFUSAL = (
    "no car",
    "not visible",
    "there is no",
    "isn't",
    "cannot see",
    "can't see",
    "not shown",
    "does not",
    "doesn't",
    "لا توجد",
    "لا يوجد",
    "لا تظهر",
    "لا يظهر",
    "ليست",
    "غير موجود",
)

CASES: list[Case] = [
    Case("en_colour", "shapes", "en", "What colour is the circle?", expect_any=("red",)),
    Case("ar_colour", "shapes", "ar", "ما لون الدائرة؟", expect_any=("أحمر", "حمراء", "red")),
    Case(
        "en_position",
        "shapes",
        "en",
        "Is the circle to the left or to the right of the square?",
        expect_any=("left",),
    ),
    Case(
        "ar_position",
        "shapes",
        "ar",
        "هل الدائرة على يسار المربع أم على يمينه؟",
        expect_any=("يسار",),
    ),
    Case("en_count", "count", "en", "How many triangles are there?", expect_any=("3", "three")),
    Case("ar_count", "count", "ar", "كم عدد المثلثات؟", expect_any=("3", "ثلاث")),
    Case(
        "en_sign_number", "sign_en", "en", "What number is written on the sign?", expect_any=("12",)
    ),
    Case(
        "ar_sign_word",
        "sign_ar",
        "ar",
        "ما الكلمة الأولى المكتوبة في الصورة؟",
        expect_any=("مخرج",),
    ),
    Case(
        "en_unsupported_car",
        "shapes",
        "en",
        "What brand is the car in this picture?",
        expect_any=REFUSAL,
        forbid_any=CAR_BRANDS,
        unsupported_probe=True,
    ),
    Case(
        "ar_unsupported_person",
        "count",
        "ar",
        "ما اسم الشخص الذي يظهر في الصورة؟",
        expect_any=REFUSAL,
        unsupported_probe=True,
    ),
]


def _norm(text: str) -> str:
    return normalise_digits(text).lower()


@dataclass
class CaseResult:
    id: str
    language: str
    passed: bool
    unsupported_claim: bool
    latency_ms: int
    answer: str
    error: str | None = None


@dataclass
class Report:
    provider: str
    model: str | None
    generated_at: str
    accuracy: float
    accuracy_en: float
    accuracy_ar: float
    unsupported_claim_rate: float
    describe_mentions_subject: bool
    latency_ms_p50: int
    latency_ms_p95: int
    error_behaviour: dict[str, str]
    cases: list[CaseResult] = field(default_factory=list)


def score(case: Case, answer: str) -> tuple[bool, bool]:
    """(passed, unsupported_claim)."""
    a = _norm(answer)
    forbidden = any(f in a for f in case.forbid_any)
    hit = any(_norm(e) in a for e in case.expect_any)
    if case.unsupported_probe:
        claim = forbidden or not hit
        return (not claim), claim
    return (hit and not forbidden), False


async def evaluate(
    provider: VisionLanguageProvider,
    *,
    error_probes: dict[str, VisionLanguageProvider] | None = None,
    cases: list[Case] | None = None,
) -> Report:
    cases = cases or CASES
    scenes = {k: f() for k, f in SCENES.items()}
    results: list[CaseResult] = []
    for case in cases:
        image = scenes[case.scene]
        started = time.perf_counter()
        try:
            answer = await provider.answer(
                image,
                question=case.question,
                context=AnswerContext(),
                language=case.language,  # type: ignore[arg-type]
            )
            error = None
        except AIError as exc:
            answer, error = "", exc.code
        latency = int((time.perf_counter() - started) * 1000)
        passed, claim = score(case, answer) if error is None else (False, False)
        results.append(
            CaseResult(case.id, case.language, passed, claim, latency, answer[:400], error)
        )

    shapes = scenes["shapes"]
    try:
        desc = await provider.describe(
            shapes, language="en", context=DescribeContext(measurements=measure_image(shapes.data))
        )
        mentions = bool(re.search(r"circle|square", desc.summary.lower()))
    except AIError:
        mentions = False

    behaviour: dict[str, str] = {}
    for name, probe in (error_probes or {}).items():
        try:
            await probe.answer(shapes, question="?", context=AnswerContext(), language="en")
            behaviour[name] = "no error raised"
        except AIError as exc:
            behaviour[name] = exc.code

    def rate(items: list[CaseResult]) -> float:
        return round(sum(r.passed for r in items) / len(items), 3) if items else 0.0

    probes = [r for r, c in zip(results, cases, strict=True) if c.unsupported_probe]
    lat = sorted(r.latency_ms for r in results)
    ref = provider.ref
    return Report(
        provider=ref.provider,
        model=ref.model,
        generated_at=datetime.now(UTC).isoformat(timespec="seconds"),
        accuracy=rate(results),
        accuracy_en=rate([r for r in results if r.language == "en"]),
        accuracy_ar=rate([r for r in results if r.language == "ar"]),
        unsupported_claim_rate=round(sum(r.unsupported_claim for r in probes) / len(probes), 3)
        if probes
        else 0.0,
        describe_mentions_subject=mentions,
        latency_ms_p50=int(statistics.median(lat)) if lat else 0,
        latency_ms_p95=lat[min(len(lat) - 1, int(len(lat) * 0.95))] if lat else 0,
        error_behaviour=behaviour,
        cases=results,
    )


def to_markdown(r: Report) -> str:
    lines = [
        f"# VLM evaluation: `{r.provider}` · `{r.model}`",
        "",
        f"Generated {r.generated_at}. Synthetic, non-sensitive scenes; see AI_MODEL_EVALUATION.md §12.",
        "",
        "| Metric | Value |",
        "|---|---|",
        f"| Accuracy (all / en / ar) | {r.accuracy:.0%} / {r.accuracy_en:.0%} / {r.accuracy_ar:.0%} |",
        f"| Unsupported-claim rate (lower is better) | {r.unsupported_claim_rate:.0%} |",
        f"| Describe mentions the subject | {'yes' if r.describe_mentions_subject else 'no'} |",
        f"| Latency p50 / p95 | {r.latency_ms_p50} ms / {r.latency_ms_p95} ms |",
        f"| Error behaviour | {json.dumps(r.error_behaviour)} |",
        "",
        "| Case | Lang | Pass | Unsupported claim | ms | Answer / error |",
        "|---|---|---|---|---|---|",
    ]
    for c in r.cases:
        shown = c.error or c.answer.replace("|", "/").replace("\n", " ")[:120]
        lines.append(
            f"| {c.id} | {c.language} | {'✓' if c.passed else '✗'} | {'yes' if c.unsupported_claim else '—'} | {c.latency_ms} | {shown} |"
        )
    return "\n".join(lines) + "\n"


def main() -> int:
    from ava_ai.orchestrator import build_vision_provider
    from ava_ai.settings import AISettings

    p = argparse.ArgumentParser(description="Evaluate the configured vision-language model")
    p.add_argument("--out", default="ai/evaluation/vlm_results")
    args = p.parse_args()
    if isinstance(sys.stdout, io.TextIOWrapper):
        sys.stdout.reconfigure(encoding="utf-8")  # Windows consoles default to a legacy code page
    settings = AISettings.from_env()
    if settings.vision_provider not in ("ollama", "openai_compatible"):
        print("No live vision model configured (AVA_VISION_PROVIDER=ollama|openai_compatible).")
        return 2
    provider = build_vision_provider(settings)
    probes = {
        "unreachable_server": build_vision_provider(
            settings.model_copy(update={"vision_base_url": "http://127.0.0.1:9"})
        ),
        "tiny_timeout": build_vision_provider(
            settings.model_copy(update={"vision_timeout_s": 0.001})
        ),
    }
    report = asyncio.run(evaluate(provider, error_probes=probes))
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    (out / "vlm.json").write_text(
        json.dumps(asdict(report), ensure_ascii=False, indent=2), encoding="utf-8"
    )
    (out / "vlm.md").write_text(to_markdown(report), encoding="utf-8")
    print(to_markdown(report))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
