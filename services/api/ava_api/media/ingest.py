"""Upload validation and normalisation.

Pipeline (never trusts the client's Content-Type or filename):

1. **Size** — the body is streamed in chunks and rejected past ``max_upload_bytes``
   (413). The ASGI body-limit middleware has already refused oversize requests.
2. **Magic bytes** — only JPEG, PNG, WEBP and PDF signatures are accepted (415).
3. **Decode** — Pillow opens the image restricted to the sniffed format; images with
   more than ``max_image_pixels`` (decompression bombs) or that fail to decode → 422
   ``invalid_image``. PDFs open with pdfium; encrypted, corrupt, empty or longer than
   ``max_pdf_pages`` → 422 ``invalid_image``.
4. **Normalise** — EXIF orientation applied (``ImageOps.exif_transpose``), embedded
   ICC profiles converted to sRGB, then **every** metadata block (EXIF incl. GPS, XMP,
   ICC, comments, text chunks) is dropped by re-encoding from raw pixels.

Stored derivatives (decision, see DATABASE_DESIGN.md "Stored files"):

* ``preview`` — JPEG (q≈88), longest edge ≤ ``preview_max_edge`` (2048). Transparent
  images are flattened onto white (JPEG has no alpha; the preview is what models see
  and boxes are normalised against it).
* ``original`` — the *metadata-stripped, full-resolution re-encode* in the source
  format (JPEG q≈92 / lossless PNG / WEBP q≈90). The uploaded bytes themselves are
  never stored, so the ``original`` variant can never leak GPS/EXIF. For PDFs the
  ``original`` is page 1 rendered at ``pdf_render_dpi``; the PDF file is not kept.
* PDFs additionally store pages 2..N as JPEG previews and the native text layer.
"""

from __future__ import annotations

import hashlib
import io
import math
import threading
import time
import warnings
from dataclasses import dataclass, field
from typing import Literal

import pypdfium2 as pdfium
import pypdfium2.raw as pdfium_c
from fastapi import UploadFile
from PIL import Image, ImageCms, ImageOps, UnidentifiedImageError

from ava_api.errors import FileTooLarge, InvalidImage, UnsupportedMediaType
from ava_api.settings import Settings

CHUNK = 1024 * 1024

_PIL_FORMAT = {"image/jpeg": "JPEG", "image/png": "PNG", "image/webp": "WEBP"}
_EXT = {"image/jpeg": "jpg", "image/png": "png", "image/webp": "webp"}

# pdfium is not thread-safe; all document access is serialised.
_PDFIUM_LOCK = threading.Lock()


def sniff_mime(head: bytes) -> str | None:
    """Identify the file from its first bytes. Returns None if not accepted."""
    if head.startswith(b"\xff\xd8\xff"):
        return "image/jpeg"
    if head.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png"
    if len(head) >= 12 and head[:4] == b"RIFF" and head[8:12] == b"WEBP":
        return "image/webp"
    # PDF header may be preceded by a little garbage (spec allows within 1024 bytes),
    # but we only accept the canonical form.
    if head.startswith(b"%PDF-"):
        return "application/pdf"
    return None


def extension_for(mime: str) -> str:
    return _EXT.get(mime, "jpg")


async def read_upload(upload: UploadFile, max_bytes: int) -> bytes:
    """Read an upload in chunks, aborting as soon as it exceeds ``max_bytes``."""
    buf = bytearray()
    while chunk := await upload.read(CHUNK):
        buf.extend(chunk)
        if len(buf) > max_bytes:
            raise FileTooLarge(details={"max_upload_bytes": max_bytes})
    return bytes(buf)


@dataclass(slots=True)
class IngestedMedia:
    source_kind: Literal["image", "pdf"]
    original_mime: str
    sha256: str
    size_bytes: int
    width: int
    height: int
    preview: bytes
    preview_width: int
    preview_height: int
    original: bytes
    stored_original_mime: str
    preview_mime: str = "image/jpeg"
    page_count: int | None = None
    extra_pages: list[bytes] = field(default_factory=list)
    native_text: list[str] = field(default_factory=list)


def ingest(data: bytes, settings: Settings) -> IngestedMedia:
    """Validate and normalise an upload. CPU-bound: call via a worker thread."""
    if not data:
        raise InvalidImage("The file is empty")
    if len(data) > settings.max_upload_bytes:
        raise FileTooLarge(details={"max_upload_bytes": settings.max_upload_bytes})
    mime = sniff_mime(data[:16])
    if mime is None:
        raise UnsupportedMediaType(
            "Only JPEG, PNG, WEBP and PDF files are accepted",
            details={"accepted_mime_types": settings.accepted_mime_types},
        )
    digest = hashlib.sha256(data).hexdigest()
    if mime == "application/pdf":
        return _ingest_pdf(data, digest, settings)
    return _ingest_image(data, mime, digest, settings)


# --------------------------------------------------------------------------- #
# Images
# --------------------------------------------------------------------------- #


def _too_many_pixels(w: int, h: int, settings: Settings) -> InvalidImage:
    return InvalidImage(
        "The image has too many pixels",
        details={"width": w, "height": h, "max_image_pixels": settings.max_image_pixels},
    )


def _open_image(data: bytes, mime: str, settings: Settings) -> Image.Image:
    with warnings.catch_warnings():
        # Our own (lower) pixel limit below is authoritative; Pillow's hard error
        # at 2x its MAX_IMAGE_PIXELS still applies.
        warnings.simplefilter("ignore", Image.DecompressionBombWarning)
        try:
            img = Image.open(io.BytesIO(data), formats=[_PIL_FORMAT[mime]])
        except Image.DecompressionBombError as exc:
            raise InvalidImage("The image has too many pixels") from exc
        except (UnidentifiedImageError, OSError, ValueError, SyntaxError, EOFError) as exc:
            raise InvalidImage("The image could not be decoded") from exc
        w, h = img.size
        if w <= 0 or h <= 0:
            raise InvalidImage("The image could not be decoded")
        if w * h > settings.max_image_pixels:
            raise _too_many_pixels(w, h, settings)
        try:
            img.seek(0)  # first frame of animated PNG/WEBP
            img.load()
        except Image.DecompressionBombError as exc:
            raise InvalidImage("The image has too many pixels") from exc
        except (OSError, ValueError, SyntaxError, EOFError, MemoryError) as exc:
            raise InvalidImage("The image could not be decoded") from exc
    return img


def _to_srgb(img: Image.Image) -> Image.Image:
    icc = img.info.get("icc_profile")
    if not icc or img.mode not in ("RGB", "RGBA", "CMYK", "L"):
        return img
    try:
        src = ImageCms.ImageCmsProfile(io.BytesIO(icc))
        dst = ImageCms.createProfile("sRGB")
        out_mode = "RGBA" if img.mode == "RGBA" else "RGB"
        converted = ImageCms.profileToProfile(img, src, dst, outputMode=out_mode)
        return converted if converted is not None else img
    except (ImageCms.PyCMSError, OSError, ValueError):
        return img  # unusable profile: keep pixels as-is, profile is dropped anyway


def _has_alpha(img: Image.Image) -> bool:
    return img.mode in ("RGBA", "LA", "PA", "RGBa", "La") or (
        img.mode == "P" and "transparency" in img.info
    )


def _strip(img: Image.Image) -> Image.Image:
    """Drop every metadata block Pillow could re-emit on save."""
    img.info = {}
    return img


def _flatten_rgb(img: Image.Image) -> Image.Image:
    if _has_alpha(img):
        rgba = img.convert("RGBA")
        bg = Image.new("RGB", rgba.size, (255, 255, 255))
        bg.paste(rgba, mask=rgba.getchannel("A"))
        return bg
    return img if img.mode == "RGB" else img.convert("RGB")


def _encode_jpeg(img: Image.Image, quality: int) -> bytes:
    out = io.BytesIO()
    _strip(img).save(out, format="JPEG", quality=quality, optimize=True, progressive=True)
    return out.getvalue()


def _make_preview(img: Image.Image, settings: Settings) -> tuple[bytes, int, int]:
    rgb = _flatten_rgb(img)
    if max(rgb.size) > settings.preview_max_edge:
        rgb = rgb.copy()
        rgb.thumbnail(
            (settings.preview_max_edge, settings.preview_max_edge),
            Image.Resampling.LANCZOS,
            reducing_gap=3.0,
        )
    return _encode_jpeg(rgb, settings.preview_jpeg_quality), rgb.width, rgb.height


def _encode_original(img: Image.Image, mime: str, settings: Settings) -> bytes:
    out = io.BytesIO()
    if mime == "image/jpeg":
        return _encode_jpeg(_flatten_rgb(img), settings.original_jpeg_quality)
    if mime == "image/png":
        if img.mode not in ("1", "L", "LA", "P", "RGB", "RGBA", "I", "I;16"):
            img = img.convert("RGBA" if _has_alpha(img) else "RGB")
        transparency = img.info.get("transparency") if img.mode == "P" else None
        img = _strip(img)
        kwargs = {"transparency": transparency} if transparency is not None else {}
        img.save(out, format="PNG", compress_level=6, **kwargs)
        return out.getvalue()
    # WEBP
    img = img.convert("RGBA" if _has_alpha(img) else "RGB")
    _strip(img).save(out, format="WEBP", quality=90, method=4)
    return out.getvalue()


def _ingest_image(data: bytes, mime: str, digest: str, settings: Settings) -> IngestedMedia:
    img = _open_image(data, mime, settings)
    try:
        oriented = ImageOps.exif_transpose(img) or img
    except (OSError, ValueError, SyntaxError) as exc:
        raise InvalidImage("The image could not be decoded") from exc
    oriented = _to_srgb(oriented)
    if oriented.mode == "CMYK":
        oriented = oriented.convert("RGB")
    width, height = oriented.size
    preview, pw, ph = _make_preview(oriented.copy(), settings)
    original = _encode_original(oriented.copy(), mime, settings)
    return IngestedMedia(
        source_kind="image",
        original_mime=mime,
        sha256=digest,
        size_bytes=len(data),
        width=width,
        height=height,
        preview=preview,
        preview_width=pw,
        preview_height=ph,
        original=original,
        stored_original_mime=mime,
    )


# --------------------------------------------------------------------------- #
# PDFs
# --------------------------------------------------------------------------- #


def _ingest_pdf(data: bytes, digest: str, settings: Settings) -> IngestedMedia:
    with _PDFIUM_LOCK:
        try:
            pdf = pdfium.PdfDocument(data)
        except (pdfium.PdfiumError, ValueError, OSError) as exc:
            raise InvalidImage(
                "The PDF could not be opened (corrupt or password-protected)"
            ) from exc
        try:
            if pdfium_c.FPDF_GetSecurityHandlerRevision(pdf.raw) != -1:
                raise InvalidImage("Encrypted PDFs are not supported")
            page_count = len(pdf)
            if page_count < 1:
                raise InvalidImage("The PDF has no pages")
            if page_count > settings.max_pdf_pages:
                raise InvalidImage(
                    "The PDF has too many pages",
                    details={"page_count": page_count, "max_pdf_pages": settings.max_pdf_pages},
                )
            # Incremental (R08): each page is rendered, encoded and released before the
            # next, so at most one page raster is in memory; cumulative bounds apply.
            started = time.monotonic()
            total_pixels = output_bytes = 0
            # Share the cumulative pixel budget across pages: oversized pages render at a
            # lower resolution instead of exhausting memory (the explicit check still applies).
            # 2 % headroom: pdfium rounds rendered dimensions up.
            page_budget = int(settings.max_pdf_total_pixels * 0.98) // page_count
            first: Image.Image | None = None
            extra: list[bytes] = []
            texts: list[str] = []
            for index in range(page_count):
                page = pdf[index]
                try:
                    raster = _flatten_rgb(_render_page(page, settings, page_budget))
                    texts.append(_page_text(page))
                finally:
                    page.close()
                total_pixels += raster.width * raster.height
                if index == 0:
                    first = raster  # needed for both `original` and the preview
                else:
                    encoded = _make_preview(raster, settings)[0]
                    raster.close()
                    extra.append(encoded)
                    output_bytes += len(encoded)
                _check_pdf_budget(
                    settings, index + 1, page_count, total_pixels, output_bytes, started
                )
        except pdfium.PdfiumError as exc:
            raise InvalidImage("The PDF could not be rendered") from exc
        finally:
            pdf.close()

    assert first is not None
    preview, pw, ph = _make_preview(first.copy(), settings)
    original = _encode_jpeg(first, settings.original_jpeg_quality)
    width, height = first.width, first.height
    first.close()
    _check_pdf_budget(
        settings,
        page_count,
        page_count,
        total_pixels,
        output_bytes + len(preview) + len(original),
        started,
    )
    return IngestedMedia(
        source_kind="pdf",
        original_mime="application/pdf",
        sha256=digest,
        size_bytes=len(data),
        width=width,
        height=height,
        preview=preview,
        preview_width=pw,
        preview_height=ph,
        original=original,
        stored_original_mime="image/jpeg",
        page_count=page_count,
        extra_pages=extra,
        native_text=texts,
    )


def _check_pdf_budget(
    settings: Settings, done: int, pages: int, pixels: int, out_bytes: int, started: float
) -> None:
    elapsed = time.monotonic() - started
    over = None
    if pixels > settings.max_pdf_total_pixels:
        over = ("total_pixels", pixels, settings.max_pdf_total_pixels)
    elif out_bytes > settings.max_pdf_output_bytes:
        over = ("output_bytes", out_bytes, settings.max_pdf_output_bytes)
    elif elapsed > settings.max_pdf_processing_seconds:
        over = ("processing_seconds", round(elapsed, 1), settings.max_pdf_processing_seconds)
    if over:
        raise InvalidImage(
            "The PDF is too large to process",
            details={
                "limit": over[0],
                "value": over[1],
                "max": over[2],
                "pages_done": done,
                "page_count": pages,
            },
        )


def _render_page(
    page: pdfium.PdfPage, settings: Settings, budget: int | None = None
) -> Image.Image:
    w_pt, h_pt = page.get_size()
    if w_pt <= 0 or h_pt <= 0:
        raise InvalidImage("The PDF has an invalid page size")
    scale = settings.pdf_render_dpi / 72.0
    # Keep each rendered page under the pixel budget and the preview edge x2.
    max_px = min(settings.max_image_pixels, 4 * settings.preview_max_edge**2)
    if budget is not None:
        max_px = min(max_px, budget)
    if (w_pt * scale) * (h_pt * scale) > max_px:
        scale = math.sqrt(max_px / (w_pt * h_pt))
    bitmap = page.render(scale=scale, fill_color=(255, 255, 255, 255))
    try:
        return bitmap.to_pil().convert("RGB")
    finally:
        bitmap.close()


def _page_text(page: pdfium.PdfPage) -> str:
    textpage = page.get_textpage()
    try:
        text = textpage.get_text_bounded() or ""
    finally:
        textpage.close()
    return text.replace("\r\n", "\n").replace("\r", "\n").strip()
