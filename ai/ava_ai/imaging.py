"""Small Pillow helpers: safe decoding, alpha flattening, resizing and encoding."""

from __future__ import annotations

import io
import warnings

from PIL import Image, ImageOps, UnidentifiedImageError

from ava_ai.contracts import InvalidInput

# Decompression-bomb guard (API spec §5: 50 megapixels).
MAX_IMAGE_PIXELS = 50_000_000


def open_image(data: bytes, *, max_pixels: int = MAX_IMAGE_PIXELS) -> Image.Image:
    """Decode bytes into a fully loaded Pillow image, or raise `InvalidInput`.

    The pixel count is checked from the header *before* decoding the raster.
    """
    if not data:
        raise InvalidInput("The image is empty.")
    try:
        with warnings.catch_warnings():
            warnings.simplefilter("error", Image.DecompressionBombWarning)
            img = Image.open(io.BytesIO(data))
            if img.width * img.height > max_pixels:
                raise InvalidInput("The image has too many pixels.")
            img.load()
    except InvalidInput:
        raise
    except (UnidentifiedImageError, Image.DecompressionBombError, Image.DecompressionBombWarning):
        raise InvalidInput("The image could not be decoded.") from None
    except (OSError, ValueError, SyntaxError):
        raise InvalidInput("The image could not be decoded.") from None
    if img.width < 1 or img.height < 1:
        raise InvalidInput("The image has no pixels.")
    return img


def to_rgb(img: Image.Image, background: tuple[int, int, int] = (255, 255, 255)) -> Image.Image:
    """Convert to RGB, compositing any transparency over `background` (default white)."""
    if img.mode == "RGB":
        return img
    if img.mode in ("RGBA", "LA", "PA") or (img.mode == "P" and "transparency" in img.info):
        rgba = img.convert("RGBA")
        base = Image.new("RGBA", rgba.size, (*background, 255))
        base.alpha_composite(rgba)
        return base.convert("RGB")
    if img.mode == "I;16" or img.mode.startswith("I"):
        return ImageOps.autocontrast(
            img.convert("I").point(lambda v: v / 256).convert("L")
        ).convert("RGB")
    return img.convert("RGB")


def to_gray(img: Image.Image) -> Image.Image:
    """ITU-R 601-2 luma ("L"), with transparency flattened over white first."""
    if img.mode == "L":
        return img
    return to_rgb(img).convert("L")


def downscale(img: Image.Image, max_edge: int) -> Image.Image:
    """Return `img` resized so its longest edge is <= `max_edge` (never upscales)."""
    longest = max(img.size)
    if longest <= max_edge:
        return img
    scale = max_edge / longest
    size = (max(1, round(img.width * scale)), max(1, round(img.height * scale)))
    return img.resize(size, Image.Resampling.LANCZOS)


def encode_jpeg(img: Image.Image, *, quality: int = 88) -> bytes:
    buf = io.BytesIO()
    to_rgb(img).save(buf, format="JPEG", quality=quality, optimize=True)
    return buf.getvalue()


def encode_png(img: Image.Image) -> bytes:
    buf = io.BytesIO()
    img.save(buf, format="PNG", optimize=True)
    return buf.getvalue()
