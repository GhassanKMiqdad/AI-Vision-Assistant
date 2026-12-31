"""Run the offline OCR / document / quality benchmark and write results.json + results.md.

Usage::

    python -m ava_ai.evaluation.run --out ai/evaluation/results
    python -m ava_ai.evaluation.run --out /tmp/eval --strategies ara+eng+arb --quick

What is measured (all on synthetic, ground-truthed renders from `synth.py`):

* OCR character / word error rate (micro-averaged: total edits / total reference units)
  per language (en, ar, mixed), per condition (font size, contrast, blur) and per
  Tesseract strategy (language order, Arabic arbitration pass, binarisation);
* wall-clock latency per image (p50 / p95) through the real `TesseractOCR` provider;
* document field extraction on two synthetic receipts through the real orchestrator;
* agreement of the quality flags (low_light, blurry) with the rendered conditions.
"""

from __future__ import annotations

import argparse
import asyncio
import datetime as dt
import io
import json
import os
import platform
import sys
import time
from collections import defaultdict
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from PIL import Image

from ava_ai.contracts import AnalysisKind, PreparedImage
from ava_ai.evaluation.metrics import levenshtein, normalise_for_scoring, percentile
from ava_ai.evaluation.synth import (
    BLURS,
    CONTRASTS,
    FONT_SIZES,
    TextSample,
    build_receipts,
    build_text_benchmark,
    can_render_arabic,
)
from ava_ai.measure import assess_quality, measure_pil
from ava_ai.orchestrator import Orchestrator
from ava_ai.providers.ocr_tesseract import TesseractOCR
from ava_ai.providers.vision_basic import BasicVisionProvider


@dataclass(frozen=True)
class Strategy:
    name: str
    order: tuple[str, ...]
    arbitrate: bool
    binarize: bool = False
    description: str = ""


STRATEGIES: dict[str, Strategy] = {
    s.name: s
    for s in (
        Strategy("ara+eng", ("ara", "eng"), False, description="Arabic primary, single pass"),
        Strategy("eng+ara", ("eng", "ara"), False, description="English primary, single pass"),
        Strategy(
            "ara+eng+arb",
            ("ara", "eng"),
            True,
            description="Arabic primary + Arabic-only arbitration pass (default for ar)",
        ),
        Strategy(
            "eng+ara+arb",
            ("eng", "ara"),
            True,
            description="English primary + Arabic-only arbitration pass (default for en)",
        ),
        Strategy(
            "ara+eng+arb+bin",
            ("ara", "eng"),
            True,
            True,
            description="As ara+eng+arb with Otsu binarisation",
        ),
    )
}


def _prepared(png: bytes) -> PreparedImage:
    img = Image.open(io.BytesIO(png))
    return PreparedImage(data=png, mime_type="image/png", width=img.width, height=img.height)


async def _run_strategy(strategy: Strategy, samples: list[TextSample]) -> list[dict[str, Any]]:
    ocr = TesseractOCR(
        max_concurrency=1,
        arbitrate=strategy.arbitrate,
        binarize=strategy.binarize,
        language_map={"ar": strategy.order, "en": strategy.order},
    )
    rows: list[dict[str, Any]] = []
    for sample in samples:
        image = _prepared(sample.png)
        started = time.perf_counter()
        result = await ocr.extract(image, language="ar")
        latency_ms = (time.perf_counter() - started) * 1000
        ref = normalise_for_scoring(sample.text)
        hyp = normalise_for_scoring(result.full_text or "")
        rows.append(
            {
                "strategy": strategy.name,
                "sample": sample.sample_id,
                "language": sample.language,
                "font_size": sample.font_size,
                "contrast": sample.contrast,
                "blur": sample.blur,
                "char_edits": levenshtein(ref, hyp),
                "chars": len(ref),
                "word_edits": levenshtein(ref.split(), hyp.split()),
                "words": len(ref.split()),
                "latency_ms": round(latency_ms, 1),
                "ocr_confidence": result.mean_confidence,
            }
        )
    return rows


def _aggregate(rows: list[dict[str, Any]]) -> dict[str, Any]:
    chars = sum(r["chars"] for r in rows)
    words = sum(r["words"] for r in rows)
    lat = [r["latency_ms"] for r in rows]
    return {
        "n": len(rows),
        "cer": round(sum(r["char_edits"] for r in rows) / chars, 4) if chars else None,
        "wer": round(sum(r["word_edits"] for r in rows) / words, 4) if words else None,
        "latency_p50_ms": round(percentile(lat, 50), 1) if lat else None,
        "latency_p95_ms": round(percentile(lat, 95), 1) if lat else None,
    }


def _group(rows: list[dict[str, Any]], *keys: str) -> dict[str, dict[str, Any]]:
    buckets: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for r in rows:
        buckets["|".join(str(r[k]) for k in keys)].append(r)
    return {k: _aggregate(v) for k, v in sorted(buckets.items())}


async def _receipts() -> list[dict[str, Any]]:
    orchestrator = Orchestrator(vision=BasicVisionProvider(), ocr=TesseractOCR(max_concurrency=1))
    out: list[dict[str, Any]] = []
    for receipt in build_receipts():
        for language in ("ar", "en"):
            outcome = await orchestrator.analyse(
                AnalysisKind.DOCUMENT, _prepared(receipt.png), language=language
            )
            doc = outcome.result.document
            fields = {f.key: f.value for f in (doc.fields if doc else [])}
            matched = {k: fields.get(k) == v for k, v in receipt.expected_fields.items()}
            out.append(
                {
                    "sample": receipt.sample_id,
                    "language": language,
                    "doc_type": doc.doc_type if doc else None,
                    "doc_type_correct": bool(doc and doc.doc_type == receipt.expected_doc_type),
                    "fields_expected": len(matched),
                    "fields_correct": sum(matched.values()),
                    "missed_or_wrong": sorted(k for k, ok in matched.items() if not ok),
                    "fields_extracted": len(fields),
                    "duration_ms": outcome.duration_ms,
                }
            )
    return out


def _quality_flags(samples: list[TextSample]) -> dict[str, Any]:
    low_light: dict[str, list[int]] = defaultdict(lambda: [0, 0])  # contrast -> [flagged, n]
    blurry: dict[str, list[int]] = defaultdict(lambda: [0, 0])  # blur -> [flagged, n]
    for s in samples:
        q = assess_quality(measure_pil(Image.open(io.BytesIO(s.png))))
        low_light[s.contrast][0] += int(q.low_light)
        low_light[s.contrast][1] += 1
        blurry[f"{s.blur:g}"][0] += int(q.blurry)
        blurry[f"{s.blur:g}"][1] += 1
    return {
        "low_light_flag_rate_by_contrast": {k: round(a / n, 3) for k, (a, n) in low_light.items()},
        "blurry_flag_rate_by_blur": {k: round(a / n, 3) for k, (a, n) in blurry.items()},
    }


def _environment(ocr: TesseractOCR) -> dict[str, Any]:
    return {
        "date": dt.datetime.now(dt.UTC).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "tesseract": ocr.status().model,
        "python": sys.version.split()[0],
        "platform": platform.platform(),
        "cpu_count": os.cpu_count(),
    }


def _fmt(v: Any, pct: bool = True) -> str:
    if v is None:
        return "—"
    return f"{v * 100:.1f}%" if pct else f"{v:.0f}"


def _markdown(report: dict[str, Any]) -> str:
    env = report["environment"]
    lines = [
        "# OCR / document evaluation — synthetic benchmark",
        "",
        f"Generated by `python -m ava_ai.evaluation.run` on {env['date']} "
        f"({env['tesseract']}, Python {env['python']}, {env['cpu_count']} CPUs).",
        "",
        "Clean Pillow+libraqm renders with controlled degradations — a floor for the "
        "pipeline, **not** real-photo accuracy. CER/WER are micro-averaged "
        "(total edits / total reference characters or words). Latency is per image "
        "through the real `TesseractOCR` provider, sequential.",
        "",
        f"Samples: {report['n_samples']} text images "
        f"(3 languages × {len(FONT_SIZES)} font sizes × {len(CONTRASTS)} contrasts × "
        f"{len(BLURS)} blur levels, 4 lines each).",
        "",
        "## CER / WER by strategy and language",
        "",
        "| Strategy | Language | CER | WER | p50 ms | p95 ms |",
        "|---|---|---|---|---|---|",
    ]
    for name, by_lang in report["by_strategy_language"].items():
        for lang, agg in by_lang.items():
            lines.append(
                f"| `{name}` | {lang} | {_fmt(agg['cer'])} | {_fmt(agg['wer'])} | "
                f"{_fmt(agg['latency_p50_ms'], False)} | {_fmt(agg['latency_p95_ms'], False)} |"
            )
    lines += ["", "Strategies:", ""]
    lines += [f"- `{s['name']}` — {s['description']}" for s in report["strategies"]]
    default = report["default_strategy"]
    for title, key in (
        ("font size (px)", "by_size"),
        ("contrast", "by_contrast"),
        ("blur (Gaussian radius at 28 px text)", "by_blur"),
    ):
        lines += [
            "",
            f"## `{default}` by language × {title}",
            "",
            "| Language | Condition | CER | WER |",
            "|---|---|---|---|",
        ]
        for k, agg in report["conditions"][key].items():
            lang, cond = k.split("|")
            lines.append(f"| {lang} | {cond} | {_fmt(agg['cer'])} | {_fmt(agg['wer'])} |")
    lines += [
        "",
        "## Document pipeline (synthetic receipts, real orchestrator)",
        "",
        "| Sample | UI language | doc_type | Fields correct | Missed / wrong |",
        "|---|---|---|---|---|",
    ]
    for r in report["receipts"]:
        lines.append(
            f"| {r['sample']} | {r['language']} | {r['doc_type']} "
            f"({'ok' if r['doc_type_correct'] else 'wrong'}) | "
            f"{r['fields_correct']}/{r['fields_expected']} | "
            f"{', '.join(r['missed_or_wrong']) or '—'} |"
        )
    q = report["quality_flags"]
    lines += [
        "",
        "## Quality flags vs rendered condition",
        "",
        "Share of samples flagged `low_light`, by contrast condition "
        "(`dim` renders are under-exposed): "
        + ", ".join(f"{k}: {v:.0%}" for k, v in q["low_light_flag_rate_by_contrast"].items()),
        "",
        "Share flagged `blurry`, by blur level: "
        + ", ".join(f"{k}: {v:.0%}" for k, v in q["blurry_flag_rate_by_blur"].items()),
        "",
    ]
    return "\n".join(lines)


async def run(out_dir: Path, strategy_names: list[str], quick: bool) -> dict[str, Any]:
    if not can_render_arabic():
        raise SystemExit("Arabic rendering unavailable (need libraqm + an Arabic font).")
    probe = TesseractOCR()
    if probe.status().mode != "live":
        raise SystemExit(f"Tesseract unavailable: {probe.status().note}")
    samples = build_text_benchmark()
    if quick:
        samples = samples[::6]
    rows: list[dict[str, Any]] = []
    for name in strategy_names:
        started = time.perf_counter()
        rows.extend(await _run_strategy(STRATEGIES[name], samples))
        print(f"{name}: {time.perf_counter() - started:.1f}s", file=sys.stderr)
    default = "ara+eng+arb" if "ara+eng+arb" in strategy_names else strategy_names[0]
    default_rows = [r for r in rows if r["strategy"] == default]
    by_strategy_language: dict[str, dict[str, Any]] = {}
    for name in strategy_names:
        srows = [r for r in rows if r["strategy"] == name]
        by_strategy_language[name] = {
            **{
                lang: _aggregate([r for r in srows if r["language"] == lang])
                for lang in ("en", "ar", "mixed")
            },
            "all": _aggregate(srows),
        }
    report: dict[str, Any] = {
        "environment": _environment(probe),
        "n_samples": len(samples),
        "strategies": [
            {"name": n, "description": STRATEGIES[n].description} for n in strategy_names
        ],
        "default_strategy": default,
        "by_strategy_language": by_strategy_language,
        "conditions": {
            "by_size": _group(default_rows, "language", "font_size"),
            "by_contrast": _group(default_rows, "language", "contrast"),
            "by_blur": _group(default_rows, "language", "blur"),
        },
        "receipts": await _receipts(),
        "quality_flags": _quality_flags(samples),
        "samples": rows,
    }
    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / "results.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=1) + "\n", encoding="utf-8"
    )
    (out_dir / "results.md").write_text(_markdown(report), encoding="utf-8")
    return report


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0] if __doc__ else None)
    parser.add_argument("--out", type=Path, default=Path("ai/evaluation/results"))
    parser.add_argument(
        "--strategies",
        nargs="+",
        default=list(STRATEGIES),
        choices=list(STRATEGIES),
        help="Tesseract strategies to compare (default: all)",
    )
    parser.add_argument("--quick", action="store_true", help="every 6th sample only")
    args = parser.parse_args(argv)
    report = asyncio.run(run(args.out, args.strategies, args.quick))
    for name, by_lang in report["by_strategy_language"].items():
        summary = ", ".join(
            f"{lang} CER {agg['cer']:.3f} WER {agg['wer']:.3f}"
            for lang, agg in by_lang.items()
            if agg["cer"] is not None
        )
        print(f"{name}: {summary}")
    print(f"wrote {args.out / 'results.json'} and {args.out / 'results.md'}")


if __name__ == "__main__":
    main()
