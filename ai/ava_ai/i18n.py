"""Localised (ar/en) user-facing strings produced by the engine.

Arabic copy avoids number-agreement constructions ("3 أسطر" vs "11 سطرًا") by using
"label: value" phrasing, which is grammatical for any count.
"""

from __future__ import annotations

from typing import Final

from ava_ai.contracts import Language

_MESSAGES: Final[dict[str, dict[Language, str]]] = {
    # --- warnings ------------------------------------------------------------
    "warn.vision_not_configured": {
        "en": "No vision model is configured: this result contains measurements and "
        "extracted text only, not a description of what the image shows.",
        "ar": "لا يوجد نموذج رؤية مُعدّ: تحتوي هذه النتيجة على قياسات ونص مستخرج فقط، "
        "وليست وصفًا لما تُظهره الصورة.",
    },
    "warn.demo": {
        "en": "Demo data — not derived from your image.",
        "ar": "بيانات تجريبية — غير مستخرجة من صورتك.",
    },
    "warn.low_light": {
        "en": "The image is dark; details and text may be missed.",
        "ar": "الصورة معتمة؛ قد تفوت بعض التفاصيل والنصوص.",
    },
    "warn.blurry": {
        "en": "The image looks blurry; results may be less accurate.",
        "ar": "تبدو الصورة غير واضحة؛ قد تكون النتائج أقل دقة.",
    },
    "warn.low_resolution": {
        "en": "The image resolution is low; small text may not be readable.",
        "ar": "دقة الصورة منخفضة؛ قد يتعذر قراءة النص الصغير.",
    },
    "warn.ocr_low_confidence": {
        "en": "Text recognition confidence is low ({confidence}%); check the text "
        "against the image.",
        "ar": "ثقة التعرف على النص منخفضة ({confidence}٪)؛ يُرجى مطابقة النص مع الصورة.",
    },
    "warn.no_text": {
        "en": "No text was found. Handwriting, decorative fonts or very small text may "
        "not be recognised.",
        "ar": "لم يُعثر على نص. قد لا يتم التعرف على خط اليد أو الخطوط الزخرفية أو النص الصغير جدًا.",
    },
    "warn.handwriting": {
        "en": "Handwritten text is usually not recognised reliably.",
        "ar": "غالبًا لا يتم التعرف على النص المكتوب بخط اليد بشكل موثوق.",
    },
    "warn.ocr_unavailable": {
        "en": "Text recognition is not available, so text in the image was not read.",
        "ar": "التعرف على النص غير متاح، لذلك لم تتم قراءة النص الموجود في الصورة.",
    },
    "warn.ocr_failed": {
        "en": "Text recognition did not complete, so text in the image was not read.",
        "ar": "لم يكتمل التعرف على النص، لذلك لم تتم قراءة النص الموجود في الصورة.",
    },
    "warn.doc_type_uncertain": {
        "en": "The document type could not be determined reliably.",
        "ar": "تعذر تحديد نوع المستند بشكل موثوق.",
    },
    "warn.fields_heuristic": {
        "en": "Fields were found by pattern matching and may be incomplete or wrong.",
        "ar": "تم العثور على الحقول بمطابقة الأنماط وقد تكون ناقصة أو غير دقيقة.",
    },
    # --- quality notes ---------------------------------------------------------
    "warn.visual_scope": {
        "en": "The vision model saw page 1 only; text from all {pages} pages was read.",
        "ar": "رأى نموذج الرؤية الصفحة الأولى فقط؛ وقُرئ نص الصفحات كلها ({pages}).",
    },
    "note.native_merged": {
        "en": "Page {page}: the PDF text layer covered only part of the page, so the page "
        "was read with OCR and the text-layer lines OCR missed were added.",
        "ar": "الصفحة {page}: غطّت طبقة النص في ملف PDF جزءًا من الصفحة فقط، لذا قُرئت الصفحة "
        "بالتعرف الضوئي وأُضيفت أسطر طبقة النص التي لم يلتقطها.",
    },
    "note.native_text": {
        "en": "Page {page}: text taken from the PDF's embedded text layer (not OCR).",
        "ar": "الصفحة {page}: النص مأخوذ من طبقة النص المضمّنة في ملف PDF (وليس من التعرف الضوئي).",
    },
    "note.doc_type": {
        "en": "Document type '{doc_type}' guessed from keywords (confidence {confidence}).",
        "ar": "نوع المستند '{doc_type}' مُقدَّر من الكلمات المفتاحية (الثقة {confidence}).",
    },
    "note.text_source": {
        "en": "Text read with {model}.",
        "ar": "تمت قراءة النص باستخدام {model}.",
    },
    "note.sharpness_unmeasured": {
        "en": "Sharpness could not be measured (the image is almost uniform).",
        "ar": "تعذر قياس الحدة (الصورة شبه موحدة اللون).",
    },
    # --- summaries -------------------------------------------------------------
    "summary.ocr": {
        "en": "{count} line{plural} of text extracted, {lang_phrase}.",
        "ar": "عدد أسطر النص المستخرجة: {count}، {lang_phrase}.",
    },
    "summary.ocr_none": {
        "en": "No text was found in the image.",
        "ar": "لم يُعثر على نص في الصورة.",
    },
    "summary.document": {
        "en": "{doc_phrase}; pages: {pages}; fields found: {fields}.",
        "ar": "{doc_phrase}؛ عدد الصفحات: {pages}؛ عدد الحقول المستخرجة: {fields}.",
    },
    "summary.document_unknown": {
        "en": "Document type not recognised",
        "ar": "نوع المستند غير معروف",
    },
    "summary.document_type": {
        "en": "Likely document type: {doc_type}",
        "ar": "نوع المستند المرجح: {doc_type}",
    },
    "lang.mostly_ar": {"en": "mostly Arabic", "ar": "معظمها بالعربية"},
    "lang.mostly_en": {"en": "mostly English", "ar": "معظمها بالإنجليزية"},
    "lang.mixed": {"en": "mixed Arabic and English", "ar": "بالعربية والإنجليزية معًا"},
    "lang.unknown": {"en": "language not identified", "ar": "لغة غير محددة"},
}

DOC_TYPE_NAMES: Final[dict[str, dict[Language, str]]] = {
    "invoice": {"en": "invoice", "ar": "فاتورة"},
    "receipt": {"en": "receipt", "ar": "إيصال"},
    "id_card": {"en": "ID card", "ar": "بطاقة هوية"},
    "letter": {"en": "letter", "ar": "خطاب"},
    "menu": {"en": "menu", "ar": "قائمة طعام"},
}

COLOR_NAMES: Final[dict[str, dict[Language, str]]] = {
    "black": {"en": "black", "ar": "أسود"},
    "white": {"en": "white", "ar": "أبيض"},
    "grey": {"en": "grey", "ar": "رمادي"},
    "red": {"en": "red", "ar": "أحمر"},
    "orange": {"en": "orange", "ar": "برتقالي"},
    "yellow": {"en": "yellow", "ar": "أصفر"},
    "green": {"en": "green", "ar": "أخضر"},
    "teal": {"en": "teal", "ar": "أزرق مخضر"},
    "blue": {"en": "blue", "ar": "أزرق"},
    "purple": {"en": "purple", "ar": "بنفسجي"},
    "pink": {"en": "pink", "ar": "وردي"},
    "brown": {"en": "brown", "ar": "بني"},
}


def t(key: str, language: Language, /, **kwargs: object) -> str:
    """Look up a localised message and format it. Unknown languages fall back to English."""
    entry = _MESSAGES[key]
    template = entry.get(language, entry["en"])
    return template.format(**kwargs) if kwargs else template


def language_phrase(lang: str | None, language: Language) -> str:
    key = {"ar": "lang.mostly_ar", "en": "lang.mostly_en", "mixed": "lang.mixed"}.get(
        lang or "", "lang.unknown"
    )
    return t(key, language)
