"""Synthetic, ground-truthed benchmark images (English, Arabic, mixed; receipts).

Text is rendered with Pillow + libraqm (HarfBuzz shaping + FriBiDi), so Arabic is
correctly shaped and laid out right-to-left from *logical-order* ground-truth strings.
The images are clean renders with controlled degradations (size, contrast, blur); they
measure the OCR pipeline's floor, not real-photo accuracy.
"""

from __future__ import annotations

import io
import random
from dataclasses import dataclass, field
from functools import cache
from pathlib import Path
from typing import Literal

from PIL import Image, ImageDraw, ImageFilter, ImageFont, features

from ava_ai.text_utils import first_strong_is_rtl

SampleLanguage = Literal["en", "ar", "mixed"]
FontKind = Literal["latin", "arabic", "both"]

_FONT_CANDIDATES: dict[FontKind, tuple[str, ...]] = {
    "latin": (
        "/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "C:/Windows/Fonts/arial.ttf",
    ),
    "arabic": (
        "/usr/share/fonts/truetype/noto/NotoNaskhArabic-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansArabic-Regular.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "C:/Windows/Fonts/arial.ttf",
    ),
    # One face covering Arabic *and* Latin (Pillow has no per-glyph font fallback).
    "both": ("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", "C:/Windows/Fonts/arial.ttf"),
}

ENGLISH_LINES: tuple[str, ...] = (
    "The quick brown fox jumps over the lazy dog",
    "Please keep this receipt for your records",
    "Opening hours are from nine to five on weekdays",
    "The meeting has been moved to Tuesday afternoon",
    "Turn left at the second traffic light",
    "Fresh orange juice and a slice of bread",
    "Emergency exit is located at the end of the hall",
    "Your order will be delivered within three days",
    "Do not leave bags unattended in this area",
    "Total amount due before the end of the month",
    "Medicine should be stored in a cool dry place",
    "Platform four for the evening train to the city",
)

ARABIC_LINES: tuple[str, ...] = (
    "مرحبا بكم في مساعد الرؤية الذكي",
    "يرجى الاحتفاظ بهذا الإيصال للمراجعة",
    "ساعات العمل من التاسعة صباحا حتى الخامسة مساء",
    "تم تأجيل الاجتماع إلى يوم الثلاثاء",
    "انعطف يسارا عند الإشارة الثانية",
    "عصير برتقال طازج مع قطعة خبز",
    "مخرج الطوارئ في نهاية الممر",
    "سيتم توصيل طلبك خلال ثلاثة أيام",
    "يمنع ترك الحقائب دون مراقبة",
    "يجب حفظ الدواء في مكان بارد وجاف",
    "القطار المسائي يغادر من الرصيف الرابع",
    "شكرا لزيارتكم ونتمنى لكم يوما سعيدا",
)

# Mixed-direction lines. Numbers are kept next to Arabic words only: a number adjacent to
# a Latin run has two valid logical orders that render identically, which would make
# character error rate ambiguous.
MIXED_LINES: tuple[str, ...] = (
    "اسم المنتج Wireless Mouse بسعر مناسب",
    "يرجى زيارة موقعنا Online Store اليوم",
    "Welcome to مساعد الرؤية today",
    "الدفع عبر Apple Pay متاح",
    "The meeting is in قاعة الاجتماعات now",
    "رقم الطلب 4521 حالة الطلب Shipped",
    "Coffee قهوة عربية with dates",
    "خدمة العملاء Customer Service متاحة",
    "Emergency Exit مخرج الطوارئ",
    "تطبيق AI Vision Assistant للهواتف",
    "Fresh juice عصير طازج daily",
    "المدينة Riyadh والدولة Saudi Arabia",
)

CORPUS: dict[SampleLanguage, tuple[str, ...]] = {
    "en": ENGLISH_LINES,
    "ar": ARABIC_LINES,
    "mixed": MIXED_LINES,
}

FONT_FOR_LANGUAGE: dict[SampleLanguage, FontKind] = {"en": "latin", "ar": "arabic", "mixed": "both"}

# name -> (foreground grey, background grey)
CONTRASTS: dict[str, tuple[int, int]] = {
    "high": (0, 255),
    "low": (100, 165),
    "dim": (15, 55),  # simulates an under-exposed photo
}
FONT_SIZES: tuple[int, ...] = (18, 28, 40)
BLURS: tuple[float, ...] = (0.0, 1.0, 2.0)


@cache
def font_path(kind: FontKind) -> str | None:
    for candidate in _FONT_CANDIDATES[kind]:
        if Path(candidate).is_file():
            return candidate
    return None


def can_render_arabic() -> bool:
    """True when Arabic can be rendered *correctly* (libraqm shaping + an Arabic font)."""
    return bool(features.check("raqm")) and font_path("arabic") is not None


def render_lines(
    lines: list[str] | tuple[str, ...],
    *,
    font_kind: FontKind,
    font_size: int = 32,
    fg: int | tuple[int, int, int] = 0,
    bg: int | tuple[int, int, int] = 255,
    blur: float = 0.0,
    width: int | None = None,
    padding: int | None = None,
    line_gap: float = 0.6,
) -> Image.Image:
    """Render logical-order lines as a real renderer would: each line's paragraph
    direction comes from its first strong character (Unicode rule P2), RTL lines are
    right-aligned and LTR lines left-aligned."""
    path = font_path(font_kind)
    if path is None:
        raise RuntimeError(f"no font available for {font_kind!r}")
    layout = ImageFont.Layout.RAQM if features.check("raqm") else ImageFont.Layout.BASIC
    font = ImageFont.truetype(path, font_size, layout_engine=layout)
    pad = padding if padding is not None else max(16, font_size)
    probe = ImageDraw.Draw(Image.new("L", (1, 1)))
    boxes = [probe.textbbox((0, 0), line, font=font) for line in lines]
    text_w = max((b[2] - b[0] for b in boxes), default=0)
    line_h = int(font_size * (1 + line_gap))
    img_w = width or text_w + 2 * pad
    img_h = line_h * len(lines) + 2 * pad
    mode = "RGB" if isinstance(fg, tuple) or isinstance(bg, tuple) else "L"
    img = Image.new(mode, (img_w, img_h), bg)
    draw = ImageDraw.Draw(img)
    for i, line in enumerate(lines):
        y = pad + i * line_h
        if first_strong_is_rtl(line):
            draw.text((img_w - pad, y), line, font=font, fill=fg, anchor="ra")
        else:
            draw.text((pad, y), line, font=font, fill=fg, anchor="la")
    if blur > 0:
        img = img.filter(ImageFilter.GaussianBlur(blur))
    return img


def to_png(img: Image.Image) -> bytes:
    buf = io.BytesIO()
    img.save(buf, format="PNG")
    return buf.getvalue()


@dataclass(frozen=True)
class TextSample:
    sample_id: str
    language: SampleLanguage
    font_size: int
    contrast: str
    blur: float
    lines: tuple[str, ...]
    png: bytes

    @property
    def text(self) -> str:
        return "\n".join(self.lines)


@dataclass(frozen=True)
class ReceiptSample:
    sample_id: str
    lines: tuple[str, ...]
    png: bytes
    expected_doc_type: str
    expected_fields: dict[str, str] = field(default_factory=dict)


def build_text_benchmark(seed: int = 7, lines_per_sample: int = 4) -> list[TextSample]:
    rng = random.Random(seed)
    samples: list[TextSample] = []
    languages: list[SampleLanguage] = ["en", "ar", "mixed"]
    for language in languages:
        for size in FONT_SIZES:
            for contrast, (fg, bg) in CONTRASTS.items():
                for blur in BLURS:
                    lines = tuple(rng.sample(CORPUS[language], lines_per_sample))
                    img = render_lines(
                        lines,
                        font_kind=FONT_FOR_LANGUAGE[language],
                        font_size=size,
                        fg=fg,
                        bg=bg,
                        blur=blur * size / 28,  # blur relative to glyph size
                    )
                    samples.append(
                        TextSample(
                            sample_id=f"{language}-s{size}-{contrast}-b{blur:g}",
                            language=language,
                            font_size=size,
                            contrast=contrast,
                            blur=blur,
                            lines=lines,
                            png=to_png(img),
                        )
                    )
    return samples


RECEIPT_AR_EN: tuple[str, ...] = (
    "فاتورة ضريبية مبسطة",
    "Simplified Tax Invoice",
    "متجر النخيل للتموين",
    "الرقم الضريبي 300123456700003",
    "التاريخ 2025/03/12",
    "هاتف 0501234567",
    "قهوة عربية 25.00",
    "تمر سكري 75.00",
    "ضريبة القيمة المضافة 15.00",
    "الإجمالي 115.00 ر.س",
    "info@nakheel-store.sa",
    "شكرا لزيارتكم",
)

RECEIPT_EN: tuple[str, ...] = (
    "CITY PHARMACY",
    "Receipt No. 88213",
    "Date: 05/11/2025",
    "Tel: +971 4 123 4567",
    "Vitamin C tablets 32.50",
    "Hand sanitizer 12.00",
    "VAT 5% 2.23",
    "Total AED 46.73",
    "www.citypharmacy.ae",
    "Thank you for your visit",
)


def build_receipts() -> list[ReceiptSample]:
    ar = render_lines(RECEIPT_AR_EN, font_kind="both", font_size=30, width=760)
    en = render_lines(RECEIPT_EN, font_kind="latin", font_size=30, width=720)
    return [
        ReceiptSample(
            sample_id="receipt-ar-en",
            lines=RECEIPT_AR_EN,
            png=to_png(ar),
            expected_doc_type="invoice",
            expected_fields={
                "date": "2025-03-12",
                "total": "115.00 SAR",
                "vat_number": "300123456700003",
                "phone": "0501234567",
                "email": "info@nakheel-store.sa",
            },
        ),
        ReceiptSample(
            sample_id="receipt-en",
            lines=RECEIPT_EN,
            png=to_png(en),
            expected_doc_type="receipt",
            expected_fields={
                "date": "2025-11-05",
                "total": "46.73 AED",
                "receipt_number": "88213",
                "phone": "+97141234567",
                "url": "www.citypharmacy.ae",
            },
        ),
    ]
