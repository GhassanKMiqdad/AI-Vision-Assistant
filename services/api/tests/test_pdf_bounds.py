"""R08: PDF processing is incremental and bounded (pixels, output bytes, time)."""

from __future__ import annotations

import hashlib
import io
import uuid

from PIL import Image

from ava_api.media.ingest import _ingest_pdf
from ava_api.settings import Settings
from tests.conftest import make_client, register
from tests.helpers import upload


def _poster_pdf(pages: int = 4) -> bytes:
    """Large pages (17x24 in at 72 dpi) whose full-resolution renders exceed the budget."""
    ims = [Image.new("RGB", (1240, 1754), "white") for _ in range(pages)]
    buf = io.BytesIO()
    ims[0].save(buf, "PDF", save_all=True, append_images=ims[1:], resolution=72)
    return buf.getvalue()


def _settings(**kw) -> Settings:
    return Settings(env="test", jwt_secret="x" * 40, **kw)


def test_pixel_budget_is_shared_across_pages_instead_of_failing() -> None:
    data = _poster_pdf(4)
    media = _ingest_pdf(
        data, hashlib.sha256(data).hexdigest(), _settings(max_pdf_total_pixels=8_000_000)
    )
    assert media.page_count == 4 and len(media.extra_pages) == 3
    assert media.width * media.height <= 8_000_000 // 4  # page 1 rendered within its share


async def _upload_expecting(app_factory, payload: bytes, **overrides) -> dict:
    app = app_factory(**overrides)
    async with make_client(app) as c:
        user = await register(c, f"pdf-{uuid.uuid4().hex[:8]}@example.com")
        return await upload(
            c, user, payload, filename="big.pdf", content_type="application/pdf", expect=422
        )


async def test_output_byte_budget_is_enforced(app_factory) -> None:
    body = await _upload_expecting(app_factory, _poster_pdf(3), max_pdf_output_bytes=10_000)
    err = body["error"]
    assert err["code"] == "invalid_image" and err["details"]["limit"] == "output_bytes"


async def test_processing_time_budget_is_enforced(app_factory) -> None:
    body = await _upload_expecting(app_factory, _poster_pdf(3), max_pdf_processing_seconds=1e-6)
    details = body["error"]["details"]
    assert details["limit"] == "processing_seconds" and details["pages_done"] == 1
