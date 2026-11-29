"""Heuristic field extraction for Arabic/English documents.

Deterministic regular expressions plus keyword scoring — no model. It is meant to give
a useful first pass on printed receipts, invoices, letters, menus and ID cards, and it
can miss or mis-label fields; callers must present results as heuristic.

Normalisation: Arabic-Indic (٠-٩) and Persian (۰-۹) digits and the Arabic decimal /
thousands separators (٫ ٬) are mapped to ASCII before matching, so values are always
reported with ASCII digits.

Extracted kinds
---------------
email, url
date      dd/mm/yyyy (regional default when ambiguous), yyyy-mm-dd, yyyy/mm/dd,
          dd-mm-yy, "12 March 2025", "March 12, 2025", "١٢ مارس ٢٠٢٥", Levantine month
          names (آذار …). Valid Gregorian dates are reported as ISO ``yyyy-mm-dd``;
          Hijri dates (followed by هـ) are reported as written (``date_hijri``).
phone     international (+966…, 00971…), Gulf mobiles (05xxxxxxxx), Egyptian mobiles
          (01[0125]xxxxxxxx), landlines starting 0, Saudi 800/9200 numbers.
amount    a number with a currency (SAR, ر.س, AED, د.إ, USD, $, €, EGP, ج.م, …); on lines
          labelled total/subtotal/tax (الإجمالي، المجموع، الضريبة …) also without one.
number    labelled identifiers only: invoice, receipt, order, VAT/TRN and ID numbers.
"""

from __future__ import annotations

import datetime as dt
import re
from collections.abc import Sequence
from dataclasses import dataclass, field

from ava_ai.contracts import DocumentField, DocumentStructure
from ava_ai.text_utils import normalise_digits, normalise_for_match, strip_bidi_controls

_AR = "؀-ۿ"
_NOT_AR_BEFORE = f"(?<![{_AR}])"
_NOT_AR_AFTER = f"(?![{_AR}])"


def _alternation(words: Sequence[str]) -> str:
    return "|".join(re.escape(w) for w in sorted(words, key=len, reverse=True))


# --------------------------------------------------------------------------- #
# Months
# --------------------------------------------------------------------------- #

_MONTHS: dict[str, int] = {}
for _i, _names in enumerate(
    [
        ("january", "jan", "يناير", "كانون الثاني"),
        ("february", "feb", "فبراير", "شباط"),
        ("march", "mar", "مارس", "آذار", "اذار"),
        ("april", "apr", "أبريل", "ابريل", "إبريل", "نيسان"),
        ("may", "مايو", "أيار", "ايار"),
        ("june", "jun", "يونيو", "يونيه", "حزيران"),
        ("july", "jul", "يوليو", "يوليه", "تموز"),
        ("august", "aug", "أغسطس", "اغسطس", "آب"),
        ("september", "sep", "sept", "سبتمبر", "أيلول", "ايلول"),
        ("october", "oct", "أكتوبر", "اكتوبر", "تشرين الأول", "تشرين الاول"),
        ("november", "nov", "نوفمبر", "تشرين الثاني"),
        ("december", "dec", "ديسمبر", "كانون الأول", "كانون الاول"),
    ],
    start=1,
):
    for _n in _names:
        _MONTHS[_n] = _i

_MONTH_RE = _alternation(list(_MONTHS))
_DATE_DMY_TEXT = re.compile(
    rf"(?<![\d\w])(\d{{1,2}})\s*(?:من\s+)?{_NOT_AR_BEFORE}({_MONTH_RE}){_NOT_AR_AFTER}\.?,?\s*(\d{{4}})(?!\d)",
    re.IGNORECASE,
)
_DATE_MDY_TEXT = re.compile(
    rf"(?<![\w])({_MONTH_RE})\.?\s+(\d{{1,2}})(?:st|nd|rd|th)?,?\s+(\d{{4}})(?!\d)",
    re.IGNORECASE,
)
_DATE_NUMERIC = re.compile(r"(?<![\d.])(\d{1,4})([/\-.])(\d{1,2})\2(\d{1,4})(?![\d.]\d)")
_HIJRI_SUFFIX = re.compile(r"^\s*(?:هـ|ه\b|ه$|AH\b)", re.IGNORECASE)

# --------------------------------------------------------------------------- #
# Currencies
# --------------------------------------------------------------------------- #

# token -> ISO code, or None when the token is ambiguous across countries (kept as written)
_CURRENCIES: dict[str, str | None] = {
    "SAR": "SAR",
    "ر.س": "SAR",
    "ر. س": "SAR",
    "رس": "SAR",
    "ريال سعودي": "SAR",
    "AED": "AED",
    "د.إ": "AED",
    "د. إ": "AED",
    "درهم إماراتي": "AED",
    "درهم اماراتي": "AED",
    "USD": "USD",
    "US$": "USD",
    "$": "USD",
    "دولار": "USD",
    "دولار أمريكي": "USD",
    "EUR": "EUR",
    "€": "EUR",
    "يورو": "EUR",
    "GBP": "GBP",
    "£": "GBP",
    "EGP": "EGP",
    "ج.م": "EGP",
    "ج. م": "EGP",
    "جنيه مصري": "EGP",
    "LE": "EGP",
    "KWD": "KWD",
    "د.ك": "KWD",
    "دينار كويتي": "KWD",
    "QAR": "QAR",
    "ر.ق": "QAR",
    "ريال قطري": "QAR",
    "BHD": "BHD",
    "د.ب": "BHD",
    "دينار بحريني": "BHD",
    "OMR": "OMR",
    "ر.ع": "OMR",
    "ريال عماني": "OMR",
    "JOD": "JOD",
    "دينار أردني": "JOD",
    "ريال": None,
    "درهم": None,
    "جنيه": None,
    "دينار": None,
}
_CURRENCY_LOOKUP = {k.lower(): v for k, v in _CURRENCIES.items()}
_CUR_RE = _alternation(list(_CURRENCIES))
_NUM_RE = r"\d{1,3}(?:,\d{3})+(?:\.\d{1,3})?|\d+(?:\.\d{1,3})?"
_AMOUNT_CUR_AFTER = re.compile(
    rf"(?<![\d.,])({_NUM_RE})(?![%\d])\s?({_CUR_RE})(?![A-Za-z{_AR}])", re.IGNORECASE
)
_AMOUNT_CUR_BEFORE = re.compile(
    rf"(?<![A-Za-z{_AR}])({_CUR_RE})\s?({_NUM_RE})(?![\d%]|\.\d)", re.IGNORECASE
)
_BARE_NUMBER = re.compile(rf"(?<![\d.,\w])({_NUM_RE})(?![\d%]|[.,]\d)")

_TOTAL_WORDS = (
    "total",
    "grand total",
    "amount due",
    "balance due",
    "net amount",
    "الاجمالي",
    "المجموع",
    "الصافي",
    "المبلغ المستحق",
    "اجمالي",
)
_SUBTOTAL_WORDS = ("subtotal", "sub-total", "sub total", "المجموع الفرعي", "قبل الضريبه")
_TAX_WORDS = ("vat", "tax", "ضريبه", "الضريبه")
_AMOUNT_WORDS = ("amount", "price", "المبلغ", "السعر")

# --------------------------------------------------------------------------- #
# Other patterns
# --------------------------------------------------------------------------- #

_EMAIL = re.compile(r"(?<![\w.+-])[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}(?![\w-])")
_URL = re.compile(r"(?<![\w@])(?:https?://|www\.)[^\s<>\"'«»]+", re.IGNORECASE)
_PHONE_INTL = re.compile(r"(?<![\w+])(?:\+|00)\d[\d\s\-()]{6,18}\d(?![\d])")
_PHONE_LOCAL = re.compile(r"(?<![\d\w+])(?:0\d|800|9200)[\d\s\-]{5,12}\d(?![\d])")
_PHONE_WORDS = (
    "tel",
    "phone",
    "mobile",
    "mob",
    "fax",
    "call",
    "هاتف",
    "الهاتف",
    "جوال",
    "الجوال",
    "تلفون",
    "موبايل",
    "فاكس",
    "اتصل",
)

_LABELLED_NUMBERS: tuple[tuple[str, re.Pattern[str]], ...] = (
    (
        "vat_number",
        re.compile(
            r"(?:vat|tax|trn)\s*(?:reg(?:istration)?\.?\s*)?(?:no|number|#|id)?\.?\s*[:#]?\s*(\d{9,15})"
            r"|(?:الرقم الضريبي|رقم التسجيل الضريبي|الرقم الضريبى|رقم ضريبي)\s*[:#]?\s*(\d{9,15})",
            re.IGNORECASE,
        ),
    ),
    (
        "invoice_number",
        re.compile(
            r"(?:invoice|inv)\.?\s*(?:no|number|#)\.?\s*[:#]?\s*([A-Za-z0-9][A-Za-z0-9\-/]{1,24})"
            r"|رقم الفاتور[ةه]\s*[:#]?\s*([A-Za-z0-9][A-Za-z0-9\-/]{1,24})",
            re.IGNORECASE,
        ),
    ),
    (
        "receipt_number",
        re.compile(
            r"receipt\s*(?:no|number|#)\.?\s*[:#]?\s*([A-Za-z0-9][A-Za-z0-9\-/]{1,24})"
            r"|رقم (?:الإيصال|الايصال|السند)\s*[:#]?\s*([A-Za-z0-9][A-Za-z0-9\-/]{1,24})",
            re.IGNORECASE,
        ),
    ),
    (
        "order_number",
        re.compile(
            r"order\s*(?:no|number|#)\.?\s*[:#]?\s*([A-Za-z0-9][A-Za-z0-9\-/]{1,24})"
            r"|رقم الطلب\s*[:#]?\s*([A-Za-z0-9][A-Za-z0-9\-/]{1,24})",
            re.IGNORECASE,
        ),
    ),
    (
        "id_number",
        re.compile(
            r"(?:national\s+id|id|identity)\s*(?:card\s*)?(?:no|number|#)\.?\s*[:#]?\s*(\d{6,18})"
            r"|(?:رقم الهوية|رقم البطاقة|الرقم القومي|رقم السجل المدني|السجل المدني)\s*[:#]?\s*(\d{6,18})",
            re.IGNORECASE,
        ),
    ),
)

# --------------------------------------------------------------------------- #
# Document types
# --------------------------------------------------------------------------- #

# (keyword, weight); matched against `normalise_for_match` text
_DOC_KEYWORDS: dict[str, tuple[tuple[str, float], ...]] = {
    "invoice": (
        ("invoice", 2),
        ("tax invoice", 1),
        ("bill to", 1),
        ("فاتوره", 2),
        ("فاتوره ضريبيه", 1),
        ("رقم الفاتوره", 1),
        ("الرقم الضريبي", 1),
        ("due date", 1),
    ),
    "receipt": (
        ("receipt", 2),
        ("cashier", 1),
        ("change", 0.5),
        ("thank you for", 1),
        ("ايصال", 2),
        ("سند قبض", 2),
        ("الكاشير", 1),
        ("نقدا", 0.5),
        ("شكرا لزيارتكم", 1),
        ("شكرا لتسوقكم", 1),
    ),
    "id_card": (
        ("identity card", 2),
        ("id card", 2),
        ("national id", 2),
        ("date of birth", 1),
        ("nationality", 1),
        ("expiry", 0.5),
        ("بطاقه هويه", 2),
        ("الهويه الوطنيه", 2),
        ("بطاقه الرقم القومي", 2),
        ("تاريخ الميلاد", 1),
        ("الجنسيه", 1),
        ("تاريخ الانتهاء", 0.5),
        ("محل الميلاد", 1),
    ),
    "letter": (
        ("dear", 1.5),
        ("sincerely", 1.5),
        ("regards", 1),
        ("yours faithfully", 1.5),
        ("subject:", 1),
        ("السيد", 1),
        ("المحترم", 1.5),
        ("تحيه طيبه", 1.5),
        ("وبعد", 1),
        ("الموضوع", 1),
        ("مع خالص التحيه", 1.5),
        ("وتفضلوا بقبول", 1.5),
    ),
    "menu": (
        ("menu", 2),
        ("appetizers", 1),
        ("starters", 1),
        ("main course", 1),
        ("desserts", 1),
        ("beverages", 1),
        ("قائمه الطعام", 2),
        ("المقبلات", 1),
        ("مقبلات", 1),
        ("الاطباق الرئيسيه", 1),
        ("حلويات", 1),
        ("مشروبات", 1),
        ("المشروبات", 1),
    ),
}


@dataclass(frozen=True, slots=True)
class StructureResult:
    structure: DocumentStructure
    doc_type_confidence: float
    keywords_matched: tuple[str, ...] = field(default_factory=tuple)


@dataclass(slots=True)
class _Found:
    start: int
    end: int
    key: str
    value: str
    kind: str
    confidence: float


def _has_word(text_norm: str, words: Sequence[str]) -> bool:
    for w in words:
        if re.search(r"[a-z]", w):
            if re.search(rf"(?<![a-z]){re.escape(w)}(?![a-z])", text_norm):
                return True
        elif w in text_norm:
            return True
    return False


def _overlaps(spans: list[_Found], start: int, end: int) -> bool:
    return any(start < f.end and f.start < end for f in spans)


def _parse_numeric_date(a: str, b: str, c: str) -> tuple[dt.date, bool] | None:
    """Return (date, ambiguous) for numeric parts, or None if not a valid date."""
    try:
        if len(a) == 4:  # yyyy-mm-dd
            return dt.date(int(a), int(b), int(c)), False
        if len(c) not in (2, 4) or len(a) > 2:
            return None
        year = int(c) + (2000 if len(c) == 2 else 0)
        d, m = int(a), int(b)
        if m > 12 and d <= 12:  # clearly mm/dd/yyyy
            return dt.date(year, d, m), False
        return dt.date(year, m, d), d <= 12 and m <= 12 and d != m
    except ValueError:
        return None


def _plausible_year(year: int) -> bool:
    return 1900 <= year <= 2100


def _line_fields(line: str) -> list[_Found]:
    norm = normalise_digits(strip_bidi_controls(line))
    match_norm = normalise_for_match(line)
    found: list[_Found] = []

    def add(start: int, end: int, key: str, value: str, kind: str, conf: float) -> None:
        if not _overlaps(found, start, end):
            found.append(_Found(start, end, key, value, kind, conf))

    for m in _EMAIL.finditer(norm):
        add(m.start(), m.end(), "email", m.group(0), "email", 0.95)
    for m in _URL.finditer(norm):
        url = m.group(0).rstrip(".,;:!?)]")
        add(m.start(), m.start() + len(url), "url", url, "url", 0.9)
    for key, pattern in _LABELLED_NUMBERS:
        for m in pattern.finditer(norm):
            group = next((i for i in range(1, (pattern.groups or 0) + 1) if m.group(i)), None)
            if group is None:
                continue
            add(m.start(group), m.end(group), key, m.group(group), "number", 0.85)
    for m in _DATE_DMY_TEXT.finditer(norm):
        month = _MONTHS.get(m.group(2).lower()) or _MONTHS.get(m.group(2))
        if month is None:
            continue
        try:
            date = dt.date(int(m.group(3)), month, int(m.group(1)))
        except ValueError:
            continue
        if _plausible_year(date.year):
            add(m.start(), m.end(), "date", date.isoformat(), "date", 0.9)
    for m in _DATE_MDY_TEXT.finditer(norm):
        month = _MONTHS.get(m.group(1).lower())
        if month is None:
            continue
        try:
            date = dt.date(int(m.group(3)), month, int(m.group(2)))
        except ValueError:
            continue
        if _plausible_year(date.year):
            add(m.start(), m.end(), "date", date.isoformat(), "date", 0.9)
    for m in _DATE_NUMERIC.finditer(norm):
        a, sep, b, c = m.group(1), m.group(2), m.group(3), m.group(4)
        if _HIJRI_SUFFIX.match(norm[m.end() :]):
            year = int(a) if len(a) == 4 else int(c)
            if 1300 <= year <= 1500:
                add(m.start(), m.end(), "date_hijri", f"{a}{sep}{b}{sep}{c} هـ", "date", 0.8)
            continue
        if sep == "." and len(a) <= 2 and len(c) == 2:
            continue  # "12.50.30" style numbers are too ambiguous
        parsed = _parse_numeric_date(a, b, c)
        if parsed is None or not _plausible_year(parsed[0].year):
            continue
        date, ambiguous = parsed
        add(m.start(), m.end(), "date", date.isoformat(), "date", 0.7 if ambiguous else 0.85)

    phone_conf = 0.9 if _has_word(match_norm, _PHONE_WORDS) else 0.7
    for pattern, intl in ((_PHONE_INTL, True), (_PHONE_LOCAL, False)):
        for m in pattern.finditer(norm):
            raw = m.group(0)
            digits = re.sub(r"\D", "", raw)
            if intl:
                if raw.startswith("00"):
                    digits = digits[2:]
                if not 8 <= len(digits) <= 15:
                    continue
                value = "+" + digits
            else:
                if not 9 <= len(digits) <= 11:
                    continue
                value = digits
            add(m.start(), m.end(), "phone", value, "phone", phone_conf)

    label = (
        "subtotal"
        if _has_word(match_norm, _SUBTOTAL_WORDS)
        else "total"
        if _has_word(match_norm, _TOTAL_WORDS)
        else "tax"
        if _has_word(match_norm, _TAX_WORDS)
        else None
    )
    key = label or "amount"
    for pattern, num_group, cur_group in ((_AMOUNT_CUR_AFTER, 1, 2), (_AMOUNT_CUR_BEFORE, 2, 1)):
        for m in pattern.finditer(norm):
            number = m.group(num_group).replace(",", "")
            token = m.group(cur_group)
            code = _CURRENCY_LOOKUP.get(token.lower(), _CURRENCY_LOOKUP.get(token))
            currency = code or token
            add(m.start(), m.end(), key, f"{number} {currency}", "amount", 0.85 if code else 0.75)
    if label is not None or _has_word(match_norm, _AMOUNT_WORDS):
        if not any(f.kind == "amount" for f in found):
            bare = [
                m for m in _BARE_NUMBER.finditer(norm) if not _overlaps(found, m.start(), m.end())
            ]
            if bare:
                m = bare[-1]
                add(m.start(), m.end(), key, m.group(1).replace(",", ""), "amount", 0.5)
    return sorted(found, key=lambda f: f.start)


def extract_fields(
    lines: Sequence[str], confidences: Sequence[float | None] | None = None
) -> list[DocumentField]:
    """Extract fields line by line. Field confidence = pattern confidence x line OCR
    confidence (when given). Repeated keys get suffixes: date, date_2, ..."""
    per_line: list[tuple[_Found, float | None]] = []
    for i, line in enumerate(lines):
        line_conf = confidences[i] if confidences is not None and i < len(confidences) else None
        per_line.extend((f, line_conf) for f in _line_fields(line))

    # A single explicit currency on the document is applied to bare amounts (lower conf).
    codes = {
        f.value.rsplit(" ", 1)[1] for f, _ in per_line if f.kind == "amount" and " " in f.value
    }
    doc_currency = next(iter(codes)) if len(codes) == 1 else None

    fields: list[DocumentField] = []
    counts: dict[str, int] = {}
    seen: set[tuple[str, str]] = set()
    for f, line_conf in per_line:
        value = f.value
        conf = f.confidence
        if f.kind == "amount" and " " not in value and doc_currency is not None:
            value = f"{value} {doc_currency}"
            conf = 0.6
        if (f.key, value) in seen:
            continue
        seen.add((f.key, value))
        counts[f.key] = counts.get(f.key, 0) + 1
        key = f.key if counts[f.key] == 1 else f"{f.key}_{counts[f.key]}"
        if line_conf is not None:
            conf *= line_conf
        fields.append(
            DocumentField(key=key, value=value, kind=f.kind, confidence=round(conf, 2))  # type: ignore[arg-type]
        )
    return fields


def classify_document(text: str) -> tuple[str, float, tuple[str, ...]]:
    """Keyword-scored document type: (doc_type, confidence 0..1, matched keywords).

    Returns ("unknown", 0.0, ()) when no type scores at least 1.5.
    """
    norm = normalise_for_match(text)
    scores: dict[str, float] = {}
    matched: dict[str, list[str]] = {}
    for doc_type, keywords in _DOC_KEYWORDS.items():
        for word, weight in keywords:
            if _has_word(norm, [word]):
                scores[doc_type] = scores.get(doc_type, 0.0) + weight
                matched.setdefault(doc_type, []).append(word)
    if not scores:
        return "unknown", 0.0, ()
    ranked = sorted(scores.items(), key=lambda kv: -kv[1])
    best, score = ranked[0]
    if score < 1.5:
        return "unknown", 0.0, ()
    confidence = min(0.95, 0.35 + 0.12 * score)
    if len(ranked) > 1 and ranked[1][1] >= score - 0.5:
        confidence *= 0.7
    return best, round(confidence, 2), tuple(matched[best])


def extract_structure(
    lines: Sequence[str],
    *,
    pages: int = 1,
    confidences: Sequence[float | None] | None = None,
) -> StructureResult:
    fields = extract_fields(lines, confidences)
    doc_type, confidence, keywords = classify_document("\n".join(lines))
    return StructureResult(
        structure=DocumentStructure(doc_type=doc_type, fields=fields, pages=max(1, pages)),
        doc_type_confidence=confidence,
        keywords_matched=keywords,
    )
