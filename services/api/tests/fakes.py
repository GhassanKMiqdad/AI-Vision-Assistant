"""Test doubles and media factories."""

from __future__ import annotations

import asyncio
import io
import struct
import zlib
from dataclasses import dataclass, field
from typing import Any

from PIL import ExifTags, Image

from ava_ai.contracts import (
    AnalysisKind,
    AnalysisOutcome,
    AnalysisResult,
    AnswerContext,
    AnswerOutcome,
    CapabilitiesReport,
    DocumentField,
    DocumentStructure,
    ImageMeasurements,
    PreparedImage,
    ProviderRef,
    ProviderStatus,
    TextBlock,
)


def measurements(w: int = 64, h: int = 48) -> ImageMeasurements:
    return ImageMeasurements(
        width=w,
        height=h,
        aspect_ratio=round(w / h, 3),
        mean_brightness=0.5,
        contrast=0.3,
        sharpness=0.4,
        dominant_colors=[{"hex": "#FF0000", "ratio": 0.7}],
        orientation="landscape" if w > h else "portrait" if h > w else "square",
    )


def sample_result(
    summary: str | None = "A red square on a table",
    full_text: str | None = "INVOICE 42\nTotal: 10.00",
) -> AnalysisResult:
    return AnalysisResult(
        summary=summary,
        objects=[{"label": "square", "confidence": 0.9, "box": None, "source": "vlm"}],
        text_blocks=[TextBlock(text="INVOICE 42", confidence=0.95, line_index=0, language="en")],
        full_text=full_text,
        document=DocumentStructure(
            doc_type="receipt",
            fields=[DocumentField(key="total", value="10.00", kind="amount", confidence=0.8)],
            pages=1,
        ),
        tags=["red", "invoice"],
        measurements=measurements(),
        warnings=[],
    )


LIVE = ProviderRef(provider="fakevlm", model="fake-1", mode="live")


@dataclass
class FakeEngine:
    """Configurable :class:`AnalysisEngine`. Set ``analyse_error``/``answer_error`` to raise."""

    result: AnalysisResult = field(default_factory=sample_result)
    provider: ProviderRef = field(default_factory=lambda: LIVE.model_copy())
    answer_text: str = "It is a red square."
    analyse_error: BaseException | None = None
    answer_error: BaseException | None = None
    delay: float = 0.0
    vision_mode: str = "live"
    analyse_calls: list[dict[str, Any]] = field(default_factory=list)
    answer_calls: list[dict[str, Any]] = field(default_factory=list)

    def capabilities(self) -> CapabilitiesReport:
        return CapabilitiesReport(
            vision=ProviderStatus(
                provider="fakevlm", model="fake-1", mode=self.vision_mode, languages=["ar", "en"]
            ),
            ocr=ProviderStatus(
                provider="tesseract", model="tesseract 5", mode="live", languages=["ar", "en"]
            ),
            detection=ProviderStatus(
                provider="none", mode="unavailable", note="Object detection is not configured"
            ),
        )

    async def analyse(
        self, kind: AnalysisKind, image: PreparedImage, *, language: str
    ) -> AnalysisOutcome:
        self.analyse_calls.append({"kind": kind, "image": image, "language": language})
        if self.delay:
            await asyncio.sleep(self.delay)
        if self.analyse_error is not None:
            raise self.analyse_error
        return AnalysisOutcome(result=self.result, provider=self.provider, duration_ms=12)

    async def answer(
        self, image: PreparedImage, *, question: str, context: AnswerContext, language: str
    ) -> AnswerOutcome:
        self.answer_calls.append(
            {"image": image, "question": question, "context": context, "language": language}
        )
        if self.delay:
            await asyncio.sleep(self.delay)
        if self.answer_error is not None:
            raise self.answer_error
        return AnswerOutcome(content=self.answer_text, provider=self.provider, duration_ms=7)


# --------------------------------------------------------------------------- #
# Media factories
# --------------------------------------------------------------------------- #


def jpeg_bytes(
    size: tuple[int, int] = (64, 48),
    color: tuple[int, int, int] = (200, 30, 30),
    *,
    gps: bool = False,
    orientation: int | None = None,
    comment: bytes | None = None,
    noise: bool = False,
) -> bytes:
    img = Image.new("RGB", size, color)
    if noise:
        img = Image.frombytes("RGB", size, _noise(size[0] * size[1] * 3))
    exif = Image.Exif()
    exif[ExifTags.Base.Make] = "TestCam"
    if orientation is not None:
        exif[ExifTags.Base.Orientation] = orientation
    if gps:
        gps_ifd = exif.get_ifd(ExifTags.IFD.GPSInfo)
        gps_ifd[ExifTags.GPS.GPSLatitudeRef] = "N"
        gps_ifd[ExifTags.GPS.GPSLatitude] = (24.0, 42.0, 30.0)
        gps_ifd[ExifTags.GPS.GPSLongitudeRef] = "E"
        gps_ifd[ExifTags.GPS.GPSLongitude] = (46.0, 40.0, 10.0)
    out = io.BytesIO()
    kwargs: dict[str, Any] = {"exif": exif.tobytes(), "quality": 95}
    if comment:
        kwargs["comment"] = comment
    img.save(out, "JPEG", **kwargs)
    return out.getvalue()


def _noise(n: int) -> bytes:
    import random

    rnd = random.Random(1234)
    return bytes(rnd.getrandbits(8) for _ in range(n))


def png_bytes(size: tuple[int, int] = (40, 30), *, alpha: bool = False) -> bytes:
    img = Image.new(
        "RGBA" if alpha else "RGB", size, (10, 120, 200, 128) if alpha else (10, 120, 200)
    )
    out = io.BytesIO()
    from PIL import PngImagePlugin

    info = PngImagePlugin.PngInfo()
    info.add_text("Comment", "private note")
    img.save(out, "PNG", pnginfo=info)
    return out.getvalue()


def webp_bytes(size: tuple[int, int] = (50, 50)) -> bytes:
    out = io.BytesIO()
    Image.new("RGB", size, (0, 200, 0)).save(out, "WEBP", quality=80)
    return out.getvalue()


def gif_bytes() -> bytes:
    out = io.BytesIO()
    Image.new("P", (10, 10)).save(out, "GIF")
    return out.getvalue()


def png_bomb(width: int = 30_000, height: int = 30_000) -> bytes:
    """A tiny PNG whose header claims a huge canvas (decompression-bomb shape)."""
    raw = png_bytes((1, 1))
    assert raw[12:16] == b"IHDR"
    ihdr = bytearray(raw[16:29])
    ihdr[0:8] = struct.pack(">II", width, height)
    crc = struct.pack(">I", zlib.crc32(b"IHDR" + bytes(ihdr)) & 0xFFFFFFFF)
    return raw[:16] + bytes(ihdr) + crc + raw[33:]


def pdf_bytes(pages: list[str] | None = None, *, encrypt: bool = False) -> bytes:
    """Minimal valid PDF with one Helvetica text line per page (native text layer)."""
    pages = pages or ["Hello AVA"]
    n = len(pages)
    kids = " ".join(f"{4 + 2 * i} 0 R" for i in range(n))
    objs: list[bytes] = [
        b"<< /Type /Catalog /Pages 2 0 R >>",
        f"<< /Type /Pages /Kids [{kids}] /Count {n} >>".encode(),
        b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
    ]
    for i, text in enumerate(pages):
        stream = f"BT /F1 24 Tf 72 700 Td ({text}) Tj ET".encode()
        objs.append(
            (
                f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents {5 + 2 * i} 0 R "
                "/Resources << /Font << /F1 3 0 R >> >> >>"
            ).encode()
        )
        objs.append(b"<< /Length %d >>\nstream\n" % len(stream) + stream + b"\nendstream")
    if encrypt:
        objs.append(
            b"<< /Filter /Standard /V 1 /R 2 /O <"
            + b"11" * 32
            + b"> /U <"
            + b"22" * 32
            + b"> /P -4 >>"
        )
    out = bytearray(b"%PDF-1.4\n")
    offsets = []
    for number, body in enumerate(objs, start=1):
        offsets.append(len(out))
        out += f"{number} 0 obj\n".encode() + body + b"\nendobj\n"
    xref = len(out)
    out += f"xref\n0 {len(objs) + 1}\n0000000000 65535 f \n".encode()
    for off in offsets:
        out += f"{off:010d} 00000 n \n".encode()
    trailer = f"<< /Size {len(objs) + 1} /Root 1 0 R"
    if encrypt:
        trailer += f" /Encrypt {len(objs)} 0 R /ID [<{'ab' * 16}> <{'ab' * 16}>]"
    out += f"trailer\n{trailer} >>\nstartxref\n{xref}\n%%EOF\n".encode()
    return bytes(out)
