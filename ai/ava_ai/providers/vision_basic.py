"""Basic mode: no model. Honest, measured reports only.

`describe` never claims to see content. Its summary is assembled exclusively from
deterministic measurements (size, orientation, colour families, brightness, blur) and
from whether OCR found text. `objects` is always empty. `answer` says plainly that no
vision model is configured and, where it can, quotes extracted text or measurements.
"""

from __future__ import annotations

import re

from ava_ai.contracts import (
    AnswerContext,
    ImageMeasurements,
    Language,
    PreparedImage,
    ProviderRef,
    ProviderStatus,
)
from ava_ai.i18n import COLOR_NAMES, language_phrase
from ava_ai.measure import BLURRY_SHARPNESS, LOW_LIGHT_BRIGHTNESS, color_name, measure_image
from ava_ai.providers.base import DescribeContext, VisionDescription
from ava_ai.text_utils import normalise_for_match

PROVIDER_NAME = "basic"
MIN_COLOR_RATIO = 0.12
MAX_QUOTE_CHARS = 800
SHORT_QUOTE_CHARS = 200

_ORIENTATION: dict[str, dict[Language, str]] = {
    "landscape": {"en": "landscape", "ar": "أفقية"},
    "portrait": {"en": "portrait", "ar": "عمودية"},
    "square": {"en": "square", "ar": "مربعة"},
}

# Keyword sets (compared after `normalise_for_match`).
_TEXT_WORDS_EN = (
    "text",
    "read",
    "reads",
    "written",
    "write",
    "writing",
    "say",
    "says",
    "word",
    "words",
    "sign",
    "label",
    "letter",
    "letters",
    "document",
    "ocr",
    "caption",
    "title",
    "phone",
    "number",
    "date",
    "price",
    "total",
    "amount",
    "email",
)
_TEXT_WORDS_AR = (
    "نص",
    "مكتوب",
    "كتابه",
    "اقرا",
    "قراءه",
    "يقول",
    "كلمه",
    "كلمات",
    "لافته",
    "عنوان",
    "رقم",
    "هاتف",
    "تاريخ",
    "سعر",
    "المجموع",
    "الاجمالي",
    "مبلغ",
    "بريد",
)
_MEASURE_WORDS_EN = (
    "colour",
    "color",
    "colours",
    "colors",
    "bright",
    "brightness",
    "dark",
    "light",
    "size",
    "resolution",
    "dimension",
    "dimensions",
    "big",
    "large",
    "blur",
    "blurry",
    "sharp",
    "quality",
    "orientation",
    "width",
    "height",
)
_MEASURE_WORDS_AR = (
    "لون",
    "الوان",
    "الالوان",
    "اضاءه",
    "مظلم",
    "معتم",
    "ساطع",
    "حجم",
    "ابعاد",
    "دقه",
    "ضبابي",
    "واضح",
    "وضوح",
    "جوده",
    "عرض",
    "ارتفاع",
)

_MESSAGES: dict[str, dict[Language, str]] = {
    "describe": {
        "en": "No vision model is configured, so this is a measured image report, not a "
        "description of the content: {dims} {orientation} image{colours}, {light}{blur}.",
        "ar": "لا يوجد نموذج رؤية مُعدّ، لذا هذا تقرير قياسات للصورة وليس وصفًا لمحتواها: "
        "صورة {orientation} بأبعاد {dims}{colours}، {light}{blur}.",
    },
    "colours": {"en": ", mostly {names}", "ar": "، ألوانها الغالبة {names}"},
    "and": {"en": " and ", "ar": " و"},
    "light.low": {"en": "low light", "ar": "والإضاءة منخفضة"},
    "light.dim": {"en": "fairly dark", "ar": "والإضاءة خافتة نسبيًا"},
    "light.mid": {"en": "medium brightness", "ar": "والإضاءة متوسطة"},
    "light.bright": {"en": "bright", "ar": "والإضاءة ساطعة"},
    "blur": {"en": ", and it appears blurry", "ar": "، وتبدو غير واضحة"},
    "text.found": {
        "en": " Text was detected ({count} line{plural}, {lang}).",
        "ar": " تم اكتشاف نص (عدد الأسطر: {count}، {lang}).",
    },
    "text.none": {"en": " No text was detected.", "ar": " لم يُكتشف أي نص."},
    "answer.no_model": {
        "en": "No vision model is configured, so I can't see what the image shows.",
        "ar": "لا يوجد نموذج رؤية مُعدّ، لذلك لا أستطيع رؤية ما تُظهره الصورة.",
    },
    "answer.quote": {
        "en": "The text extracted from the image reads:\n“{text}”",
        "ar": "النص المستخرج من الصورة هو:\n«{text}»",
    },
    "answer.no_text": {
        "en": "No extracted text is available for this image. Running text extraction "
        "(OCR) may help if the image contains printed text.",
        "ar": "لا يتوفر نص مستخرج لهذه الصورة. قد يفيد تشغيل استخراج النص (التعرف الضوئي) "
        "إذا كانت الصورة تحتوي على نص مطبوع.",
    },
    "answer.measurements": {
        "en": "What I can report is measured, not seen: {facts}.",
        "ar": "ما أستطيع تقديمه قياسات وليس رؤية: {facts}.",
    },
    "answer.text_begins": {
        "en": "Extracted text begins: “{text}”",
        "ar": "يبدأ النص المستخرج بـ: «{text}»",
    },
    "facts": {
        "en": "{dims} pixels, {orientation}{colours}, {light}{blur}",
        "ar": "الأبعاد {dims} بكسل، صورة {orientation}{colours}، {light}{blur}",
    },
}


def _m(key: str, language: Language, **kw: object) -> str:
    return _MESSAGES[key][language].format(**kw)


def _colour_phrase(m: ImageMeasurements, language: Language) -> str:
    names: list[str] = []
    for colour in m.dominant_colors:
        if colour.ratio < MIN_COLOR_RATIO:
            continue
        name = COLOR_NAMES[color_name(colour.hex)][language]
        if name not in names:
            names.append(name)
        if len(names) == 2:
            break
    if not names:
        return ""
    return _m("colours", language, names=_m("and", language).join(names))


def _light_phrase(m: ImageMeasurements, language: Language) -> str:
    b = m.mean_brightness
    if b < LOW_LIGHT_BRIGHTNESS:
        key = "light.low"
    elif b < 0.45:
        key = "light.dim"
    elif b > 0.75:
        key = "light.bright"
    else:
        key = "light.mid"
    return _m(key, language)


def _blur_phrase(m: ImageMeasurements, language: Language) -> str:
    if m.sharpness is not None and m.sharpness < BLURRY_SHARPNESS:
        return _m("blur", language)
    return ""


def _dims(m: ImageMeasurements) -> str:
    return f"{m.width}×{m.height}"


def measured_facts(m: ImageMeasurements, language: Language) -> str:
    return _m(
        "facts",
        language,
        dims=_dims(m),
        orientation=_ORIENTATION[m.orientation][language],
        colours=_colour_phrase(m, language),
        light=_light_phrase(m, language),
        blur=_blur_phrase(m, language),
    )


def _matches(question: str, en_words: tuple[str, ...], ar_words: tuple[str, ...]) -> bool:
    q = normalise_for_match(question)
    if any(re.search(rf"\b{re.escape(w)}\b", q) for w in en_words):
        return True
    return any(w in q for w in ar_words)


def _excerpt(text: str, limit: int) -> str:
    text = text.strip()
    return text if len(text) <= limit else text[:limit].rstrip() + "…"


class BasicVisionProvider:
    """`VisionLanguageProvider` that uses no model (mode ``basic``)."""

    ref = ProviderRef(provider=PROVIDER_NAME, model=None, mode="basic")

    def status(self) -> ProviderStatus:
        return ProviderStatus(
            provider=PROVIDER_NAME,
            model=None,
            mode="basic",
            languages=["ar", "en"],
            note="No vision model configured. Results are measurements and extracted text only.",
        )

    async def describe(
        self, image: PreparedImage, *, language: Language, context: DescribeContext
    ) -> VisionDescription:
        m = context.measurements
        summary = _m(
            "describe",
            language,
            dims=_dims(m),
            orientation=_ORIENTATION[m.orientation][language],
            colours=_colour_phrase(m, language),
            light=_light_phrase(m, language),
            blur=_blur_phrase(m, language),
        )
        if context.ocr_ran:
            if context.ocr_line_count > 0:
                summary += _m(
                    "text.found",
                    language,
                    count=context.ocr_line_count,
                    plural="" if context.ocr_line_count == 1 else "s",
                    lang=language_phrase(context.ocr_language, language),
                )
            else:
                summary += _m("text.none", language)
        return VisionDescription(summary=summary, objects=[], tags=[])

    async def answer(
        self, image: PreparedImage, *, question: str, context: AnswerContext, language: Language
    ) -> str:
        parts = [_m("answer.no_model", language)]
        asks_text = _matches(question, _TEXT_WORDS_EN, _TEXT_WORDS_AR)
        asks_measure = _matches(question, _MEASURE_WORDS_EN, _MEASURE_WORDS_AR)
        text = (context.full_text or "").strip()
        if asks_text:
            if text:
                parts.append(_m("answer.quote", language, text=_excerpt(text, MAX_QUOTE_CHARS)))
            else:
                parts.append(_m("answer.no_text", language))
        measurements = context.measurements or measure_image(image.data)
        if asks_measure or not asks_text:
            parts.append(
                _m("answer.measurements", language, facts=measured_facts(measurements, language))
            )
        if not asks_text and text:
            parts.append(_m("answer.text_begins", language, text=_excerpt(text, SHORT_QUOTE_CHARS)))
        return "\n\n".join(parts)
