from __future__ import annotations

import io

from PIL import Image, ImageDraw, ImageFilter

from ava_ai.evaluation.metrics import cer, wer
from ava_ai.measure import assess_quality, measure_image
from ava_ai.text_utils import detect_language, normalise_digits


def _png(img: Image.Image) -> bytes:
    buf = io.BytesIO()
    img.save(buf, "PNG")
    return buf.getvalue()


def test_measurements_of_solid_colour() -> None:
    m = measure_image(_png(Image.new("RGB", (800, 400), (20, 40, 160))))
    assert (m.width, m.height, m.orientation) == (800, 400, "landscape")
    assert m.aspect_ratio == 2.0
    assert m.mean_brightness < 0.3
    assert m.contrast < 0.05
    assert m.dominant_colors and m.dominant_colors[0].ratio > 0.9
    assert m.dominant_colors[0].hex.startswith("#")


def test_orientation_and_square() -> None:
    assert measure_image(_png(Image.new("RGB", (300, 600)))).orientation == "portrait"
    assert measure_image(_png(Image.new("RGB", (500, 500)))).orientation == "square"


def test_sharp_image_scores_higher_than_blurred() -> None:
    img = Image.new("L", (400, 400), 255)
    d = ImageDraw.Draw(img)
    for x in range(0, 400, 8):
        d.line([(x, 0), (x, 400)], fill=0, width=2)
    sharp = measure_image(_png(img.convert("RGB")))
    blurred = measure_image(_png(img.filter(ImageFilter.GaussianBlur(6)).convert("RGB")))
    assert sharp.sharpness is not None and blurred.sharpness is not None
    assert sharp.sharpness > blurred.sharpness


def test_quality_flags_dark_and_small() -> None:
    m = measure_image(_png(Image.new("RGB", (120, 90), (5, 5, 5))))
    q = assess_quality(m)
    assert q.low_light is True
    assert q.low_resolution is True


def test_language_detection_by_script() -> None:
    assert detect_language("مرحبا بكم في التطبيق") == "ar"
    assert detect_language("Welcome to the app") == "en"
    assert detect_language("فاتورة Invoice رقم 12") == "mixed"


def test_arabic_indic_digits_normalised() -> None:
    assert normalise_digits("٢٠٢٦-١١-٢٨") == "2026-11-28"
    assert normalise_digits("۱۲۳") == "123"


def test_cer_wer_metrics() -> None:
    assert cer("abc", "abc") == 0.0
    assert cer("abcd", "abxd") == 0.25
    assert wer("the cat sat", "the dog sat") == 1 / 3
