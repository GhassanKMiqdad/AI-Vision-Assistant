"""Unit tests for media ingest beyond the HTTP tests."""

from __future__ import annotations

import io

import pytest
from PIL import Image, ImageCms

from ava_api.errors import FileTooLarge, InvalidImage, UnsupportedMediaType
from ava_api.media.ingest import ingest, sniff_mime
from ava_api.settings import Settings
from tests.fakes import jpeg_bytes, pdf_bytes, png_bytes, webp_bytes


@pytest.fixture
def settings() -> Settings:
    return Settings(database_url="sqlite+aiosqlite://")


def test_sniff() -> None:
    assert sniff_mime(jpeg_bytes()[:16]) == "image/jpeg"
    assert sniff_mime(png_bytes()[:16]) == "image/png"
    assert sniff_mime(webp_bytes()[:16]) == "image/webp"
    assert sniff_mime(pdf_bytes()[:16]) == "application/pdf"
    assert sniff_mime(b"RIFF\x00\x00\x00\x00WAVE") is None
    assert sniff_mime(b"GIF89a") is None
    assert sniff_mime(b"") is None


def test_ingest_errors(settings: Settings) -> None:
    with pytest.raises(InvalidImage):
        ingest(b"", settings)
    with pytest.raises(UnsupportedMediaType):
        ingest(b"hello world", settings)
    small = Settings(database_url="sqlite+aiosqlite://", max_upload_bytes=1024)
    with pytest.raises(FileTooLarge):
        ingest(jpeg_bytes((300, 300), noise=True), small)
    with pytest.raises(InvalidImage):
        ingest(b"\x89PNG\r\n\x1a\n" + b"\x00" * 100, settings)


def test_cmyk_and_palette_and_icc(settings: Settings) -> None:
    buf = io.BytesIO()
    Image.new("CMYK", (30, 20), (0, 100, 100, 0)).save(buf, "JPEG")
    out = ingest(buf.getvalue(), settings)
    assert Image.open(io.BytesIO(out.preview)).mode == "RGB"

    pal = Image.new("P", (16, 16))
    pal.info["transparency"] = 0
    buf = io.BytesIO()
    pal.save(buf, "PNG", transparency=0)
    out = ingest(buf.getvalue(), settings)
    assert Image.open(io.BytesIO(out.original)).format == "PNG"

    profile = ImageCms.ImageCmsProfile(ImageCms.createProfile("sRGB")).tobytes()
    buf = io.BytesIO()
    Image.new("RGB", (10, 10), (1, 2, 3)).save(buf, "JPEG", icc_profile=profile)
    out = ingest(buf.getvalue(), settings)
    for blob in (out.preview, out.original):
        assert "icc_profile" not in Image.open(io.BytesIO(blob)).info


def test_animated_webp_uses_first_frame(settings: Settings) -> None:
    frames = [Image.new("RGB", (20, 20), c) for c in ((255, 0, 0), (0, 0, 255))]
    buf = io.BytesIO()
    frames[0].save(buf, "WEBP", save_all=True, append_images=frames[1:], lossless=True)
    out = ingest(buf.getvalue(), settings)
    r, _g, b = Image.open(io.BytesIO(out.preview)).getpixel((10, 10))
    assert r > 200 and b < 60


def test_pdf_empty_page_text(settings: Settings) -> None:
    out = ingest(pdf_bytes([""]), settings)
    assert out.native_text == [""]
    assert out.page_count == 1 and out.extra_pages == []
