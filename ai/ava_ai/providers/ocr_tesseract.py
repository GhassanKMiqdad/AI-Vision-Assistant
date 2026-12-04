"""Tesseract 5 (LSTM) OCR provider: real, local, free.

Pipeline per page
-----------------
1. Preprocess (`preprocess_for_ocr`): luma, 1 % autocontrast, polarity fix (light text on
   a dark background is inverted), upscale small images so the longest edge reaches
   ~1600 px (max x3), optional Otsu binarisation (off by default — Tesseract binarises
   internally and the evaluation showed no gain on clean renders).
2. `pytesseract.image_to_data` (`--oem 1 --psm 3`) in a worker thread, with a hard
   process timeout and a concurrency cap. With ``ara+eng``/``eng+ara`` the English model
   sometimes "wins" short Arabic words as Latin junk; when a page contains Arabic and
   low-confidence Latin-looking words, an ``ara``-only second pass is run and such
   words are replaced (`arbitrate_line`).
3. Words -> lines grouped by Tesseract's (block, paragraph, line) ids, in Tesseract's
   line order. Each word's characters are already logical-order Unicode; the order of
   words inside a line is rebuilt from their boxes (`logical_word_order`) so mixed
   Arabic/English lines are stored in correct logical order, not visual order and not
   Tesseract's single-direction guess. Directional marks (LRM/RLM) are stripped.
4. Each line -> `TextBlock` with mean word confidence (0..1), a normalised box (first page
   only, see below) and a language tag from the Arabic/Latin letter ratio.

Multi-page input (PDF): each page is processed in order. When a page has a native PDF
text layer it is used instead of OCR (exact text, no confidence, no boxes). Boxes are
emitted only for page 1, because `Box` is defined relative to the preview image.
"""

from __future__ import annotations

import asyncio
import io
import logging
import threading
from collections.abc import Sequence
from dataclasses import dataclass
from difflib import SequenceMatcher
from typing import Any

import numpy as np
import pytesseract
from PIL import Image, ImageOps

from ava_ai.contracts import (
    Box,
    Language,
    PreparedImage,
    ProviderFailed,
    ProviderRef,
    ProviderStatus,
    ProviderTimeout,
    ProviderUnavailable,
    TextBlock,
)
from ava_ai.imaging import open_image, to_gray
from ava_ai.providers.base import OCRPage, OCRResult
from ava_ai.providers.native_text import native_text_blocks, page_native_text
from ava_ai.text_utils import (
    clean_ocr_text,
    detect_language,
    is_arabic_char,
    normalise_for_match,
    script_counts,
    strip_bidi_controls,
)

logger = logging.getLogger(__name__)

PROVIDER_NAME = "tesseract"

# Requested UI language -> Tesseract language string. Mixed Arabic/English documents are
# common, so both models are always loaded. The *order* matters (the first model is
# primary); both orders were measured by `ava_ai.evaluation.run` (see AI_ARCHITECTURE.md).
TESSERACT_LANGUAGES: dict[str, tuple[str, ...]] = {
    "ar": ("ara", "eng"),
    "en": ("eng", "ara"),
}
TESSERACT_CONFIG = "--oem 1 --psm 3"

TARGET_LONG_EDGE = 1600
MAX_UPSCALE = 3.0
MAX_LONG_EDGE = 4096
# Lines below this mean word confidence are dropped as noise (e.g. texture read as text).
MIN_LINE_CONFIDENCE = 0.30

_CMD_LOCK = threading.Lock()


@dataclass(frozen=True, slots=True)
class OCRWord:
    text: str
    confidence: float
    left: int
    top: int
    width: int
    height: int


def preprocess_for_ocr(img: Image.Image, *, binarize: bool = False) -> Image.Image:
    """Return a grayscale image better suited to Tesseract (see module docstring)."""
    gray = ImageOps.autocontrast(to_gray(img), cutoff=1)
    arr = np.asarray(gray, dtype=np.uint8)
    median = float(np.median(arr))
    brighter = int(np.count_nonzero(arr > median + 64))
    darker = int(np.count_nonzero(arr < median - 64))
    if brighter > 1.5 * max(darker, 1):  # light text on a dark background
        gray = ImageOps.invert(gray)
    longest = max(gray.size)
    scale = 1.0
    if longest < TARGET_LONG_EDGE:
        scale = min(MAX_UPSCALE, TARGET_LONG_EDGE / longest)
    elif longest > MAX_LONG_EDGE:
        scale = MAX_LONG_EDGE / longest
    if abs(scale - 1.0) > 0.05:
        size = (max(1, round(gray.width * scale)), max(1, round(gray.height * scale)))
        resample = Image.Resampling.LANCZOS if scale < 1 else Image.Resampling.BICUBIC
        gray = gray.resize(size, resample)
    if binarize:
        gray = _otsu(gray)
    return gray


def _otsu(gray: Image.Image) -> Image.Image:
    arr = np.asarray(gray, dtype=np.uint8)
    hist = np.bincount(arr.ravel(), minlength=256).astype(np.float64)
    total = arr.size
    omega = np.cumsum(hist) / total
    mu = np.cumsum(hist * np.arange(256)) / total
    mu_t = mu[-1]
    with np.errstate(divide="ignore", invalid="ignore"):
        sigma_b = (mu_t * omega - mu) ** 2 / (omega * (1.0 - omega))
    threshold = int(np.nanargmax(sigma_b))
    return Image.fromarray(np.where(arr > threshold, 255, 0).astype(np.uint8), mode="L")


# --- missed-line recovery ----------------------------------------------------------
# Tesseract 5.5's page layout analysis can skip a whole printed line (observed on Arabic
# lines that 5.3.4 reads correctly; the same line is read perfectly in single-line mode).
# Recovery: find text bands from a horizontal ink projection, and re-read any band that no
# detected line covers with `--psm 7`. Engine-version independent; bounded in cost.
RECOVERY_CONFIG = "--oem 1 --psm 7"
RECOVERY_MIN_CONFIDENCE = 0.55  # stricter than MIN_LINE_CONFIDENCE: recovered lines are guesses
RECOVERY_MAX_BANDS = 8
# Tesseract 5.5 single-line reads are sensitive to glyph scale (measured: a band read at
# 32 px or 64 px tall succeeds where 48 px or the 3x-upscaled 125 px return nothing).
# Try a short ladder of line heights; keep the first confident reading.
RECOVERY_LINE_HEIGHTS: tuple[int, ...] = (32, 64, 40, 56)
_RECOVERY_BORDER = 12
_INK_ROW_FRACTION = 0.004  # a row is "ink" when > 0.4% of its pixels are dark
_BAND_MIN_HEIGHT_FRAC = 0.012
_BAND_MAX_HEIGHT_FRAC = 0.25  # taller bands are pictures, not lines of text


# --- PDF text-layer coverage policy --------------------------------------------------
# A PDF page's embedded text layer is exact, but it may cover only part of the page: a
# scanned page with a selectable page number, or a typed header over a scanned body. The
# text layer is trusted alone only when it plausibly accounts for the visible text lines;
# otherwise the page is OCR'd and text-layer lines that OCR missed are appended.
NATIVE_MIN_CHARS = 20
NATIVE_MIN_LINE_COVERAGE = 0.75  # stricter costs only an extra OCR pass, never text
_NATIVE_MATCH_RATIO = 0.8


def native_lines(native: str) -> list[str]:
    return [ln for ln in (clean_ocr_text(raw) for raw in native.splitlines()) if ln]


def native_text_sufficient(native: str, page: Image.Image) -> bool:
    """True when the text layer alone plausibly covers the page's visible text."""
    lines = native_lines(native)
    if sum(len(ln) for ln in lines) < NATIVE_MIN_CHARS:
        return False
    bands = text_bands(preprocess_for_ocr(page))
    if not bands:
        return True
    return len(lines) >= NATIVE_MIN_LINE_COVERAGE * len(bands)


def missing_native_lines(native: str, ocr_texts: Sequence[str]) -> list[str]:
    """Text-layer lines that OCR did not already read (avoids duplicate text)."""
    ocr_norm = [normalise_for_match(t) for t in ocr_texts]
    joined = " ".join(ocr_norm)
    missing: list[str] = []
    for line in native_lines(native):
        norm = normalise_for_match(line)
        if not norm or norm in joined:
            continue
        if any(SequenceMatcher(None, norm, o).ratio() >= _NATIVE_MATCH_RATIO for o in ocr_norm):
            continue
        missing.append(line)
    return missing


def text_bands(gray: Image.Image) -> list[tuple[int, int]]:
    """Return (top, bottom) pixel rows of horizontal ink bands, top to bottom.

    `gray` is the output of `preprocess_for_ocr` (dark text on a light background).
    """
    raw = np.asarray(gray, dtype=np.uint8)
    if raw.size == 0 or int(raw.min()) == int(raw.max()):
        return []  # blank / uniform page: no bands (and Otsu is undefined)
    arr = np.asarray(_otsu(gray), dtype=np.uint8)
    height = arr.shape[0]
    rows = (arr < 128).mean(axis=1) > _INK_ROW_FRACTION
    max_gap = max(2, round(height * 0.004))
    min_h = max(6, round(height * _BAND_MIN_HEIGHT_FRAC))
    max_h = max(min_h + 1, round(height * _BAND_MAX_HEIGHT_FRAC))
    bands: list[tuple[int, int]] = []
    start: int | None = None
    gap = 0
    for y, ink in enumerate(rows):
        if ink:
            if start is None:
                start = y
            gap = 0
        elif start is not None:
            gap += 1
            if gap > max_gap:
                bands.append((start, y - gap + 1))
                start, gap = None, 0
    if start is not None:
        bands.append((start, height - gap))
    return [(t, b) for t, b in bands if min_h <= b - t <= max_h]


def uncovered_bands(
    bands: Sequence[tuple[int, int]], lines: Sequence[tuple[int, Sequence[OCRWord]]]
) -> list[tuple[int, int]]:
    """Bands that no detected word overlaps by at least half of the band's height."""
    spans = [(w.top, w.top + w.height) for _, ws in lines for w in ws]
    missing: list[tuple[int, int]] = []
    for top, bottom in bands:
        need = (bottom - top) / 2
        if not any(min(bottom, b) - max(top, t) >= need for t, b in spans):
            missing.append((top, bottom))
    return missing


def insert_by_position(
    lines: list[tuple[int, list[OCRWord]]], new: tuple[int, list[OCRWord]]
) -> list[tuple[int, list[OCRWord]]]:
    """Insert a recovered line before the first line that starts below it (keeps
    Tesseract's own order for everything it found)."""
    top = min(w.top for w in new[1])
    for i, (_, ws) in enumerate(lines):
        if ws and min(w.top for w in ws) > top:
            return [*lines[:i], new, *lines[i:]]
    return [*lines, new]


def group_lines(data: dict[str, list[Any]]) -> list[tuple[int, list[OCRWord]]]:
    """Group `image_to_data` word rows into lines: [(tesseract_block_id, words)], in
    Tesseract's line order. Words keep Tesseract's order; see `logical_word_order`."""
    lines: dict[tuple[int, int, int, int], list[tuple[int, OCRWord]]] = {}
    n = len(data.get("text", []))
    page_nums = data.get("page_num", [1] * n)
    for i in range(n):
        if int(data["level"][i]) != 5:
            continue
        text = str(data["text"][i]).strip()
        conf = float(data["conf"][i])
        if not text or conf < 0:
            continue
        key = (
            int(page_nums[i]),
            int(data["block_num"][i]),
            int(data["par_num"][i]),
            int(data["line_num"][i]),
        )
        word = OCRWord(
            text=text,
            confidence=max(0.0, min(1.0, conf / 100.0)),
            left=int(data["left"][i]),
            top=int(data["top"][i]),
            width=int(data["width"][i]),
            height=int(data["height"][i]),
        )
        lines.setdefault(key, []).append((int(data["word_num"][i]), word))
    return [
        (key[1], [w for _, w in sorted(words, key=lambda t: t[0])]) for key, words in lines.items()
    ]


def _word_direction(text: str) -> str:
    arabic, latin = script_counts(text)
    if arabic == 0 and latin == 0:
        return "neutral"
    return "rtl" if arabic >= latin else "ltr"


def logical_word_order(
    words: Sequence[OCRWord], *, prefer_rtl: bool | None = None
) -> list[OCRWord]:
    """Rebuild logical (storage) order of one line's words from their *positions*.

    Tesseract emits each word's characters in logical order, but for a mixed line it
    picks one paragraph direction for the whole line, so e.g. "Welcome to مساعد today"
    can come back as "today مساعد Welcome to" (valid only when displayed RTL). We instead:

    1. choose the base direction: RTL is self-consistent when the right-most word with
       letters is Arabic, LTR when the left-most is Latin (a UI rendering the text with
       ``dir="auto"`` then reproduces the image); if both or neither hold, the
       caller's layout hint `prefer_rtl` decides (line alignment / page script), and
       failing that the script with more letters in the line;
    2. sort words visually by their *left* edge (Tesseract occasionally reports an
       inflated width for blurred words, the left edge stays reliable), ascending for
       LTR, descending for RTL;
    3. reverse each maximal run of opposite-direction words (neutral tokens such as
       numbers are included only when sandwiched inside such a run), which is the
       inverse of the Unicode bidi reordering for space-separated words.
    """
    if len(words) < 2:
        return list(words)
    by_x = sorted(words, key=lambda w: (w.left, w.left + w.width))
    dirs = {id(w): _word_direction(w.text) for w in words}
    strong = [w for w in by_x if dirs[id(w)] != "neutral"]
    if not strong:
        return by_x
    rtl_ok = dirs[id(strong[-1])] == "rtl"
    ltr_ok = dirs[id(strong[0])] == "ltr"
    if rtl_ok != ltr_ok:
        rtl = rtl_ok
    elif prefer_rtl is not None:
        rtl = prefer_rtl
    else:
        arabic = latin = 0
        for w in words:
            a, la = script_counts(w.text)
            arabic += a
            latin += la
        rtl = arabic >= latin
    visual = list(reversed(by_x)) if rtl else by_x
    opposite = "ltr" if rtl else "rtl"
    out: list[OCRWord] = []
    i = 0
    while i < len(visual):
        if dirs[id(visual[i])] != opposite:
            out.append(visual[i])
            i += 1
            continue
        j = i
        last_opposite = i
        while j < len(visual) and dirs[id(visual[j])] in (opposite, "neutral"):
            if dirs[id(visual[j])] == opposite:
                last_opposite = j
            j += 1
        out.extend(reversed(visual[i : last_opposite + 1]))
        i = last_opposite + 1
    return out


# --------------------------------------------------------------------------- #
# Script arbitration (Arabic words hijacked by the English model)
# --------------------------------------------------------------------------- #

# A Latin-looking word below this confidence on a page containing Arabic triggers the
# Arabic-only second pass.
ARBITRATION_TRIGGER_CONFIDENCE = 0.90
ARBITRATION_MIN_ARABIC_CONFIDENCE = 0.80
ARBITRATION_WEAK_LATIN_CONFIDENCE = 0.50
_CLEAN_ARABIC_EXTRA = set(".ـ")  # dots in abbreviations like ر.س, tatweel


def _area(w: OCRWord) -> int:
    return max(1, w.width) * max(1, w.height)


def _intersection(a: OCRWord, b: OCRWord) -> int:
    x0, x1 = max(a.left, b.left), min(a.left + a.width, b.left + b.width)
    y0, y1 = max(a.top, b.top), min(a.top + a.height, b.top + b.height)
    return max(0, x1 - x0) * max(0, y1 - y0)


def _is_arbitration_candidate(word: OCRWord) -> bool:
    """Latin-dominant or symbol-only tokens (not plain numbers, not Arabic words)."""
    text = strip_bidi_controls(word.text)
    arabic, latin = script_counts(text)
    if arabic and arabic >= latin:
        return False
    if latin == 0 and any(ch.isdigit() for ch in text):
        return False
    return True


def _is_clean_arabic(text: str) -> bool:
    text = strip_bidi_controls(text)
    arabic, _ = script_counts(text)
    return arabic >= 2 and all(is_arabic_char(ch) or ch in _CLEAN_ARABIC_EXTRA for ch in text)


def needs_arbitration(lines: Sequence[tuple[int, Sequence[OCRWord]]]) -> bool:
    words = [w for _, ws in lines for w in ws]
    has_arabic = any(script_counts(w.text)[0] > 0 for w in words)
    return has_arabic and any(
        _is_arbitration_candidate(w) and w.confidence < ARBITRATION_TRIGGER_CONFIDENCE
        for w in words
    )


def arbitrate_line(words: Sequence[OCRWord], arabic_pass: Sequence[OCRWord]) -> list[OCRWord]:
    """Replace Latin-looking words that are really Arabic, using an Arabic-only pass.

    With ``ara+eng`` Tesseract scores each word under both models; short Arabic words
    are sometimes "won" by the English model as junk such as "a Wl" or "yyy". A group
    of such words is replaced by the overlapping words of the ``ara``-only pass when
    those are clean Arabic (Arabic letters only), lie mostly inside the group, and are
    either confident (>= 0.80 and more confident than the group) or the group itself is
    very weak (< 0.50). Genuine English words survive because the Arabic-only model
    reads them as low-confidence junk mixed with digits and symbols.
    """
    candidates = [i for i, w in enumerate(words) if _is_arbitration_candidate(w)]
    if not candidates or not arabic_pass:
        return list(words)
    links: dict[int, set[int]] = {}
    for i in candidates:
        w = words[i]
        links[i] = {
            j
            for j, b in enumerate(arabic_pass)
            if _intersection(w, b) >= 0.3 * min(_area(w), _area(b))
        }
    # Union candidates that share Arabic-pass words.
    groups: list[tuple[set[int], set[int]]] = []
    for i in candidates:
        if not links[i]:
            continue
        merged_g, merged_h = {i}, set(links[i])
        rest: list[tuple[set[int], set[int]]] = []
        for g, h in groups:
            if h & merged_h:
                merged_g |= g
                merged_h |= h
            else:
                rest.append((g, h))
        groups = [*rest, (merged_g, merged_h)]
    replaced: set[int] = set()
    additions: list[OCRWord] = []
    for g, h in groups:
        group_words = [words[i] for i in g]
        new_words = [arabic_pass[j] for j in sorted(h)]
        if not all(_is_clean_arabic(b.text) for b in new_words):
            continue
        if not all(
            sum(_intersection(w, b) for w in group_words) >= 0.5 * _area(b) for b in new_words
        ):
            continue
        c_old = sum(w.confidence for w in group_words) / len(group_words)
        c_new = sum(b.confidence for b in new_words) / len(new_words)
        confident = c_new >= ARBITRATION_MIN_ARABIC_CONFIDENCE and c_new > c_old
        if confident or c_old < ARBITRATION_WEAK_LATIN_CONFIDENCE:
            replaced |= g
            additions.extend(new_words)
    if not replaced:
        return list(words)
    return [w for i, w in enumerate(words) if i not in replaced] + additions


def layout_direction_hints(lines: Sequence[Sequence[OCRWord]]) -> list[bool | None]:
    """Per-line RTL preference from layout: right-aligned lines (within the page's text
    extent) prefer RTL, left-aligned ones LTR; full-width lines fall back to the page's
    dominant script."""
    spans = [(min(w.left for w in ws), max(w.left + w.width for w in ws)) for ws in lines if ws]
    if not spans:
        return []
    page_left = min(a for a, _ in spans)
    page_right = max(b for _, b in spans)
    extent = max(1, page_right - page_left)
    arabic = latin = 0
    for ws in lines:
        for w in ws:
            a, la = script_counts(w.text)
            arabic, latin = arabic + a, latin + la
    page_rtl = arabic >= latin if arabic + latin else None
    hints: list[bool | None] = []
    for ws in lines:
        if not ws:
            hints.append(page_rtl)
            continue
        left_gap = min(w.left for w in ws) - page_left
        right_gap = page_right - max(w.left + w.width for w in ws)
        if abs(left_gap - right_gap) < 0.05 * extent:
            hints.append(page_rtl)
        else:
            hints.append(right_gap < left_gap)
    return hints


def words_to_block(
    words: Sequence[OCRWord],
    *,
    line_index: int,
    size: tuple[int, int] | None,
    prefer_rtl: bool | None = None,
) -> TextBlock | None:
    text = clean_ocr_text(
        " ".join(w.text for w in logical_word_order(words, prefer_rtl=prefer_rtl))
    )
    if not text or not any(ch.isalnum() for ch in text):
        return None
    confidence = sum(w.confidence for w in words) / len(words)
    if confidence < MIN_LINE_CONFIDENCE:
        return None
    box: Box | None = None
    if size is not None:
        width, height = size
        x0 = min(w.left for w in words)
        y0 = min(w.top for w in words)
        x1 = max(w.left + w.width for w in words)
        y1 = max(w.top + w.height for w in words)
        x0, x1 = max(0, x0), min(width, x1)
        y0, y1 = max(0, y0), min(height, y1)
        if x1 > x0 and y1 > y0:
            box = Box(
                x=round(x0 / width, 5),
                y=round(y0 / height, 5),
                w=round((x1 - x0) / width, 5),
                h=round((y1 - y0) / height, 5),
            )
    return TextBlock(
        text=text,
        confidence=round(confidence, 4),
        box=box,
        language=detect_language(text),
        line_index=line_index,
    )


class TesseractOCR:
    """`OCRProvider` backed by the local Tesseract binary."""

    def __init__(
        self,
        *,
        cmd: str | None = None,
        timeout_s: float = 30.0,
        max_concurrency: int = 2,
        binarize: bool = False,
        arbitrate: bool = True,
        language_map: dict[str, tuple[str, ...]] | None = None,
    ) -> None:
        self._arbitrate = arbitrate
        self._cmd = cmd
        self._timeout_s = timeout_s
        self._binarize = binarize
        self._language_map = language_map or TESSERACT_LANGUAGES
        self._semaphore = asyncio.Semaphore(max_concurrency)
        if cmd:
            with _CMD_LOCK:
                pytesseract.pytesseract.tesseract_cmd = cmd
        self._version: str | None = None
        self._installed: set[str] = set()
        self._probe_error: str | None = None
        self._probe()

    # -- status ---------------------------------------------------------------

    def _probe(self) -> None:
        try:
            self._version = str(pytesseract.get_tesseract_version()).split()[0]
            self._installed = set(pytesseract.get_languages(config=""))
        except pytesseract.TesseractNotFoundError:
            self._probe_error = "Tesseract is not installed or not on PATH."
        except (pytesseract.TesseractError, OSError, RuntimeError) as exc:
            self._probe_error = f"Tesseract could not be started ({type(exc).__name__})."

    @property
    def available_languages(self) -> list[Language]:
        langs: list[Language] = []
        if "ara" in self._installed:
            langs.append("ar")
        if "eng" in self._installed:
            langs.append("en")
        return langs

    def _model_label(self) -> str | None:
        if self._version is None:
            return None
        codes = [c for c in ("ara", "eng") if c in self._installed]
        return f"tesseract {self._version} {'+'.join(codes)}".strip()

    @property
    def ref(self) -> ProviderRef:
        return ProviderRef(provider=PROVIDER_NAME, model=self._model_label(), mode="live")

    def status(self) -> ProviderStatus:
        langs = self.available_languages
        if self._probe_error is not None or not langs:
            return ProviderStatus(
                provider=PROVIDER_NAME,
                model=self._model_label(),
                mode="unavailable",
                languages=[],
                note=self._probe_error or "Tesseract has neither 'ara' nor 'eng' traineddata.",
            )
        missing = [
            name
            for code, name in (("ara", "Arabic"), ("eng", "English"))
            if code not in self._installed
        ]
        note = "Printed text only; handwriting and decorative fonts are not reliably recognised."
        if missing:
            note = f"{' and '.join(missing)} traineddata not installed. " + note
        return ProviderStatus(
            provider=PROVIDER_NAME,
            model=self._model_label(),
            mode="live",
            languages=langs,
            note=note,
        )

    def tesseract_languages(self, language: Language) -> str:
        wanted = self._language_map.get(language, ("eng", "ara"))
        codes = [c for c in wanted if c in self._installed]
        if not codes:
            raise ProviderUnavailable("No OCR language data is installed.", provider=PROVIDER_NAME)
        return "+".join(codes)

    # -- extraction -----------------------------------------------------------

    async def extract(self, image: PreparedImage, *, language: Language) -> OCRResult:
        if self.status().mode != "live":
            raise ProviderUnavailable("Text recognition is not available.", provider=PROVIDER_NAME)
        langs = self.tesseract_languages(language)
        pages = (image.data, *image.extra_pages)
        blocks: list[TextBlock] = []
        page_reports: list[OCRPage] = []
        chunks: list[str] = []
        ocr_confidences: list[float] = []
        for index, page_bytes in enumerate(pages):
            native = page_native_text(image, index)
            if native is not None and native_text_sufficient(native, open_image(page_bytes)):
                page_blocks = [
                    b.model_copy(update={"page": index + 1})
                    for b in native_text_blocks(native, first_index=len(blocks))
                ]
                blocks.extend(page_blocks)
                page_reports.append(OCRPage(index, "native_text", len(page_blocks), None))
                if page_blocks:
                    chunks.append("\n".join(b.text for b in page_blocks))
                continue
            page_blocks, separators = await self._ocr_page(
                page_bytes, langs=langs, first_index=len(blocks), with_boxes=True
            )
            source = "ocr"
            if native is not None:  # sparse/hybrid text layer: OCR is primary, add what it missed
                extra = missing_native_lines(native, [b.text for b in page_blocks])
                if extra:
                    source = "ocr+native_text"
                    added = native_text_blocks(
                        "\n".join(extra), first_index=len(blocks) + len(page_blocks)
                    )
                    separators = [*separators, *([True] + [False] * (len(added) - 1))]
                    page_blocks = [*page_blocks, *added]
            page_blocks = [b.model_copy(update={"page": index + 1}) for b in page_blocks]
            blocks.extend(page_blocks)
            confs = [b.confidence for b in page_blocks if b.confidence is not None]
            ocr_confidences.extend(confs)
            page_reports.append(
                OCRPage(index, source, len(page_blocks), sum(confs) / len(confs) if confs else None)
            )
            if page_blocks:
                chunks.append(_join_with_separators(page_blocks, separators))
        full_text = "\n\n".join(c for c in chunks if c) or None
        mean_conf = (
            round(sum(ocr_confidences) / len(ocr_confidences), 4) if ocr_confidences else None
        )
        return OCRResult(
            text_blocks=blocks,
            full_text=full_text,
            mean_confidence=mean_conf,
            pages=page_reports,
            languages_used=langs,
        )

    async def _ocr_page(
        self, page_bytes: bytes, *, langs: str, first_index: int, with_boxes: bool
    ) -> tuple[list[TextBlock], list[bool]]:
        img = open_image(page_bytes)
        prepared = preprocess_for_ocr(img, binarize=self._binarize)
        lines = group_lines(await self._run(prepared, langs))
        lines = await self._recover_missed_lines(prepared, lines, langs)
        if (
            self._arbitrate
            and "ara" in self._installed
            and langs != "ara"
            and needs_arbitration(lines)
        ):
            arabic_words = [
                w for _, ws in group_lines(await self._run(prepared, "ara")) for w in ws
            ]
            lines = [(block_id, arbitrate_line(ws, arabic_words)) for block_id, ws in lines]
        size = prepared.size if with_boxes else None
        blocks: list[TextBlock] = []
        # separators[i] is True when block i starts a new Tesseract block (paragraph gap)
        separators: list[bool] = []
        previous_block: int | None = None
        hints = layout_direction_hints([ws for _, ws in lines])
        for (block_id, words), hint in zip(lines, hints, strict=True):
            block = words_to_block(
                words, line_index=first_index + len(blocks), size=size, prefer_rtl=hint
            )
            if block is None:
                continue
            separators.append(previous_block is not None and block_id != previous_block)
            previous_block = block_id
            blocks.append(block)
        return blocks, separators

    async def _recover_missed_lines(
        self, prepared: Image.Image, lines: list[tuple[int, list[OCRWord]]], langs: str
    ) -> list[tuple[int, list[OCRWord]]]:
        missing = uncovered_bands(text_bands(prepared), lines)[:RECOVERY_MAX_BANDS]
        if not missing:
            return lines
        pad = max(4, round(prepared.height * 0.006))
        next_block = -1  # negative ids: never equal to a Tesseract block id
        for top, bottom in missing:
            y0, y1 = max(0, top - pad), min(prepared.height, bottom + pad)
            crop = prepared.crop((0, y0, prepared.width, y1))
            words = await self._read_band(crop, y0, langs)
            if not words:
                continue
            lines = insert_by_position(lines, (next_block, words))
            next_block -= 1
        logger.info("ocr_line_recovery", extra={"bands": len(missing)})
        return lines

    async def _read_band(self, crop: Image.Image, y0: int, langs: str) -> list[OCRWord]:
        """Read one text band at a few line heights; words in prepared-image coordinates."""
        b = _RECOVERY_BORDER
        for target in RECOVERY_LINE_HEIGHTS:
            scale = target / max(1, crop.height)
            size = (max(1, round(crop.width * scale)), target)
            img = ImageOps.expand(crop.resize(size, Image.Resampling.LANCZOS), border=b, fill=255)
            found = group_lines(await self._run(img, langs, config=RECOVERY_CONFIG))
            words = [
                OCRWord(
                    w.text,
                    w.confidence,
                    max(0, round((w.left - b) / scale)),
                    max(0, round((w.top - b) / scale)) + y0,
                    max(1, round(w.width / scale)),
                    max(1, round(w.height / scale)),
                )
                for _, ws in found
                for w in ws
            ]
            if words and sum(w.confidence for w in words) / len(words) >= RECOVERY_MIN_CONFIDENCE:
                return words
        return []

    async def _run(
        self, img: Image.Image, langs: str, *, config: str = TESSERACT_CONFIG
    ) -> dict[str, list[Any]]:
        async with self._semaphore:
            try:
                return await asyncio.wait_for(
                    asyncio.to_thread(self._image_to_data, img, langs, config),
                    timeout=self._timeout_s + 2.0,
                )
            except TimeoutError:
                raise ProviderTimeout(
                    "Text recognition took too long.", provider=PROVIDER_NAME
                ) from None

    def _image_to_data(
        self, img: Image.Image, langs: str, config: str = TESSERACT_CONFIG
    ) -> dict[str, list[Any]]:
        buf = io.BytesIO()
        img.save(buf, format="PNG")
        buf.seek(0)
        try:
            result: dict[str, list[Any]] = pytesseract.image_to_data(
                Image.open(buf),
                lang=langs,
                config=config,
                output_type=pytesseract.Output.DICT,
                timeout=self._timeout_s,
            )
        except pytesseract.TesseractNotFoundError:
            raise ProviderUnavailable(
                "Tesseract is not installed.", provider=PROVIDER_NAME
            ) from None
        except RuntimeError as exc:
            if "timeout" in str(exc).lower():
                raise ProviderTimeout(
                    "Text recognition took too long.", provider=PROVIDER_NAME
                ) from None
            raise ProviderFailed("Text recognition failed.", provider=PROVIDER_NAME) from None
        except pytesseract.TesseractError:
            logger.warning("tesseract_error", extra={"langs": langs})
            raise ProviderFailed("Text recognition failed.", provider=PROVIDER_NAME) from None
        return result


def _join_with_separators(blocks: Sequence[TextBlock], separators: Sequence[bool]) -> str:
    parts: list[str] = []
    for block, new_paragraph in zip(blocks, separators, strict=True):
        if parts and new_paragraph:
            parts.append("")
        parts.append(block.text)
    return "\n".join(parts)
