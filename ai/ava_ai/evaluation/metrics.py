"""Text-recognition metrics (pure Python): CER, WER and latency percentiles."""

from __future__ import annotations

import math
import re
from collections.abc import Sequence

from ava_ai.text_utils import clean_ocr_text


def levenshtein(a: Sequence[object], b: Sequence[object]) -> int:
    if len(a) < len(b):
        a, b = b, a
    previous = list(range(len(b) + 1))
    for i, x in enumerate(a, start=1):
        current = [i]
        for j, y in enumerate(b, start=1):
            current.append(min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + (x != y)))
        previous = current
    return previous[-1]


def normalise_for_scoring(text: str) -> str:
    """Per-line `clean_ocr_text`, blank lines dropped, all whitespace collapsed."""
    lines = [clean_ocr_text(line) for line in text.splitlines()]
    return re.sub(r"\s+", " ", " ".join(line for line in lines if line)).strip()


def cer(reference: str, hypothesis: str) -> float:
    """Character error rate = edit distance / reference length (can exceed 1)."""
    ref, hyp = normalise_for_scoring(reference), normalise_for_scoring(hypothesis)
    if not ref:
        return 0.0 if not hyp else 1.0
    return levenshtein(ref, hyp) / len(ref)


def wer(reference: str, hypothesis: str) -> float:
    ref = normalise_for_scoring(reference).split()
    hyp = normalise_for_scoring(hypothesis).split()
    if not ref:
        return 0.0 if not hyp else 1.0
    return levenshtein(ref, hyp) / len(ref)


def percentile(values: Sequence[float], q: float) -> float:
    """Nearest-rank percentile (q in 0..100)."""
    if not values:
        return math.nan
    ordered = sorted(values)
    rank = max(1, math.ceil(q / 100 * len(ordered)))
    return ordered[rank - 1]
