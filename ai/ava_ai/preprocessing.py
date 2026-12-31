"""Turn uploaded bytes into a `PreparedImage` (validated, EXIF-stripped, upright, bounded).

This is the single ingest function referenced by `ava_ai.contracts.PreparedImage`:
the API may call it directly, so the engine and the product agree on what a model sees.

* Images (JPEG/PNG/WEBP): decompression-bomb check, EXIF orientation applied, metadata
  dropped by re-encoding, longest edge bounded (default 2048 px).
* PDFs: each page rasterised with pdfium (bounded size), and the native text layer, if
  any, extracted per page into `native_text`.
"""

from __future__ import annotations

from PIL import Image, ImageOps

from ava_ai.contracts import InvalidInput, PreparedImage
from ava_ai.imaging import MAX_IMAGE_PIXELS, downscale, encode_jpeg, encode_png, open_image

PREVIEW_MAX_EDGE = 2048
MAX_PDF_PAGES = 10
PDF_RENDER_DPI = 200

ACCEPTED_MIME_TYPES = ("image/jpeg", "image/png", "image/webp", "application/pdf")


def sniff_mime(data: bytes) -> str | None:
    """Identify an accepted type from magic bytes (never trusts filenames or headers)."""
    if data.startswith(b"\xff\xd8\xff"):
        return "image/jpeg"
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png"
    if len(data) >= 12 and data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "image/webp"
    if data[:1024].lstrip().startswith(b"%PDF-"):
        return "application/pdf"
    return None


def prepare_image(
    data: bytes,
    *,
    max_pixels: int = MAX_IMAGE_PIXELS,
    max_pdf_pages: int = MAX_PDF_PAGES,
    preview_max_edge: int = PREVIEW_MAX_EDGE,
) -> PreparedImage:
    """Validate and normalise an upload. Raises `InvalidInput` (API: 422) on bad input."""
    mime = sniff_mime(data)
    if mime is None:
        raise InvalidInput("Unsupported or unrecognised file type.")
    if mime == "application/pdf":
        return _prepare_pdf(
            data, max_pixels=max_pixels, max_pages=max_pdf_pages, max_edge=preview_max_edge
        )
    img = open_image(data, max_pixels=max_pixels)
    upright = ImageOps.exif_transpose(img) or img
    preview = downscale(upright, preview_max_edge)
    if mime == "image/jpeg":
        encoded, out_mime = encode_jpeg(preview, quality=90), "image/jpeg"
    else:
        if preview.mode not in ("RGB", "RGBA", "L", "LA"):
            preview = preview.convert("RGBA" if "transparency" in preview.info else "RGB")
        encoded, out_mime = encode_png(preview), "image/png"
    return PreparedImage(
        data=encoded, mime_type=out_mime, width=preview.width, height=preview.height
    )


def _prepare_pdf(data: bytes, *, max_pixels: int, max_pages: int, max_edge: int) -> PreparedImage:
    import pypdfium2 as pdfium  # local import: only PDF uploads pay for it

    try:
        pdf = pdfium.PdfDocument(data)
    except pdfium.PdfiumError:
        raise InvalidInput("The PDF could not be opened.") from None
    try:
        n_pages = len(pdf)
        if n_pages == 0:
            raise InvalidInput("The PDF has no pages.")
        if n_pages > max_pages:
            raise InvalidInput(f"The PDF has more than {max_pages} pages.")
        rasters: list[bytes] = []
        texts: list[str] = []
        first: Image.Image | None = None
        for index in range(n_pages):
            page = pdf[index]
            try:
                w_pt, h_pt = page.get_size()
                if w_pt <= 0 or h_pt <= 0:
                    raise InvalidInput("The PDF has an invalid page size.")
                scale = min(PDF_RENDER_DPI / 72.0, max_edge / max(w_pt, h_pt))
                if (w_pt * scale) * (h_pt * scale) > max_pixels:
                    raise InvalidInput("A PDF page has too many pixels.")
                bitmap = page.render(scale=scale)
                pil = bitmap.to_pil().convert("RGB")
                textpage = page.get_textpage()
                try:
                    text = textpage.get_text_range() or ""
                finally:
                    textpage.close()
            finally:
                page.close()
            if first is None:
                first = pil
            rasters.append(encode_png(pil))
            texts.append(text.replace("\r\n", "\n").replace("\r", "\n").strip())
    except pdfium.PdfiumError:
        raise InvalidInput("The PDF could not be rendered.") from None
    finally:
        pdf.close()
    assert first is not None
    native = tuple(texts) if any(texts) else ()
    return PreparedImage(
        data=rasters[0],
        mime_type="image/png",
        width=first.width,
        height=first.height,
        extra_pages=tuple(rasters[1:]),
        native_text=native,
    )
