from __future__ import annotations

import io
import shutil

import pytest
from PIL import Image

from ava_ai.contracts import PreparedImage
from ava_ai.evaluation.synth import can_render_arabic, render_lines

HAS_TESSERACT = shutil.which("tesseract") is not None
requires_tesseract = pytest.mark.skipif(not HAS_TESSERACT, reason="tesseract binary not installed")
requires_arabic_render = pytest.mark.skipif(
    not can_render_arabic(), reason="Arabic shaping (libraqm) or Arabic font unavailable"
)


def to_prepared(img: Image.Image, fmt: str = "PNG") -> PreparedImage:
    buf = io.BytesIO()
    img.convert("RGB").save(buf, fmt)
    mime = "image/png" if fmt == "PNG" else "image/jpeg"
    return PreparedImage(data=buf.getvalue(), mime_type=mime, width=img.width, height=img.height)


def text_image(lines: list[str], *, kind: str = "latin", size: int = 40) -> PreparedImage:
    return to_prepared(render_lines(lines, font_kind=kind, font_size=size))  # type: ignore[arg-type]


@pytest.fixture
def solid_image() -> PreparedImage:
    return to_prepared(Image.new("RGB", (640, 480), (20, 40, 160)))
