"""Script-aware text helpers shared by OCR, document structuring and evaluation.

Everything here is deterministic and dependency-free (stdlib only).
"""

from __future__ import annotations

import re
import unicodedata
from collections.abc import Iterable
from typing import Literal

LineLanguage = Literal["ar", "en", "mixed"]

# Unicode blocks that carry Arabic-script letters.
_ARABIC_RANGES: tuple[tuple[int, int], ...] = (
    (0x0600, 0x06FF),  # Arabic
    (0x0750, 0x077F),  # Arabic Supplement
    (0x08A0, 0x08FF),  # Arabic Extended-A
    (0xFB50, 0xFDFF),  # Arabic Presentation Forms-A
    (0xFE70, 0xFEFF),  # Arabic Presentation Forms-B
)

# Directional formatting characters Tesseract (and some PDFs) insert around runs.
# They are invisible, break string comparison and must never reach users' clipboards.
BIDI_CONTROLS = "‎‏؜‪‫‬‭‮⁦⁧⁨⁩"
_BIDI_TABLE = {ord(c): None for c in BIDI_CONTROLS}

# Arabic-Indic (U+0660..) and Extended/Persian (U+06F0..) digits, Arabic decimal and
# thousands separators -> ASCII. One char maps to one char so offsets are preserved.
_DIGIT_TABLE = str.maketrans(
    "٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹٫٬",
    "01234567890123456789.,",
)

_PRESENTATION_FORMS = re.compile("[ﭐ-﷿ﹰ-﻿]+")
_SPACES = re.compile(r"[ \t  -​  　]+")

# Arabic/language classification thresholds (share of letters that are Arabic).
ARABIC_LINE_RATIO = 0.85
LATIN_LINE_RATIO = 0.15


def is_arabic_char(ch: str) -> bool:
    cp = ord(ch)
    return any(lo <= cp <= hi for lo, hi in _ARABIC_RANGES)


def script_counts(text: str) -> tuple[int, int]:
    """Return (arabic_letters, latin_letters). Digits, punctuation and marks are ignored."""
    arabic = latin = 0
    for ch in text:
        if not unicodedata.category(ch).startswith("L"):
            continue
        if is_arabic_char(ch):
            arabic += 1
        elif ord(ch) < 0x0250 or 0x1E00 <= ord(ch) <= 0x1EFF:
            latin += 1
    return arabic, latin


def detect_language(text: str) -> LineLanguage | None:
    """Classify a line by the ratio of Arabic to Latin letters.

    >= 85 % Arabic letters -> "ar"; <= 15 % -> "en"; otherwise "mixed".
    Returns None when the text has no Arabic or Latin letters (e.g. only digits).
    """
    arabic, latin = script_counts(text)
    total = arabic + latin
    if total == 0:
        return None
    ratio = arabic / total
    if ratio >= ARABIC_LINE_RATIO:
        return "ar"
    if ratio <= LATIN_LINE_RATIO:
        return "en"
    return "mixed"


def dominant_language(texts: Iterable[str]) -> LineLanguage | None:
    """Language of a whole text, weighted by letter counts."""
    arabic = latin = 0
    for text in texts:
        a, la = script_counts(text)
        arabic += a
        latin += la
    total = arabic + latin
    if total == 0:
        return None
    ratio = arabic / total
    if ratio >= ARABIC_LINE_RATIO:
        return "ar"
    if ratio <= LATIN_LINE_RATIO:
        return "en"
    return "mixed"


def first_strong_is_rtl(text: str) -> bool:
    """Unicode bidi rule P2 approximation: is the first strong letter Arabic-script?"""
    for ch in text:
        if unicodedata.category(ch).startswith("L"):
            return is_arabic_char(ch) or unicodedata.bidirectional(ch) in ("R", "AL")
    return False


def strip_bidi_controls(text: str) -> str:
    return text.translate(_BIDI_TABLE)


def normalise_digits(text: str) -> str:
    """Map Arabic-Indic / Persian digits and Arabic separators to ASCII (length-preserving)."""
    return text.translate(_DIGIT_TABLE)


def fold_presentation_forms(text: str) -> str:
    """NFKC-fold only Arabic presentation forms (contextual glyph codepoints) to base letters."""
    return _PRESENTATION_FORMS.sub(lambda m: unicodedata.normalize("NFKC", m.group(0)), text)


def clean_ocr_text(text: str) -> str:
    """Normalise one OCR'd line: drop bidi controls, fold presentation forms, NFC, collapse spaces.

    The result is *logical-order* Unicode, which is what Tesseract's result iterator
    emits; nothing here reorders characters.
    """
    text = strip_bidi_controls(text)
    text = fold_presentation_forms(text)
    text = unicodedata.normalize("NFC", text)
    return _SPACES.sub(" ", text).strip()


_TASHKEEL = re.compile("[ؐ-ًؚ-ٰٟۖ-ۭـ]")
_ALEF = str.maketrans({"أ": "ا", "إ": "ا", "آ": "ا", "ٱ": "ا", "ى": "ي", "ة": "ه"})


def normalise_for_match(text: str) -> str:
    """Loose form for keyword matching: lower-case, no Arabic diacritics/tatweel,
    unified alef/yaa/taa-marbuta, ASCII digits. Not for display."""
    text = normalise_digits(strip_bidi_controls(text)).lower()
    return _TASHKEEL.sub("", text).translate(_ALEF)
