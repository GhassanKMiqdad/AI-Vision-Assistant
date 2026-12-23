from __future__ import annotations

import io
import os
import shutil

os.environ.setdefault("AVA_ENV_FILE", "")  # a developer's .env must not change test results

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


def save_ocr_artifact(name: str, image: PreparedImage, text: str | None) -> None:
    """When AVA_TEST_ARTIFACTS is set (CI), keep the exact input image and OCR output so a
    failure can be diagnosed from the uploaded artifact instead of guessed."""
    import os
    from pathlib import Path

    root = os.environ.get("AVA_TEST_ARTIFACTS")
    if not root:
        return
    out = Path(root) / "ocr"
    out.mkdir(parents=True, exist_ok=True)
    (out / f"{name}.png").write_bytes(image.data)
    (out / f"{name}.txt").write_text(text or "", encoding="utf-8")
