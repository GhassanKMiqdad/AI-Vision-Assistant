"""Cross-stack integration: real FastAPI app + real AI orchestrator + real Tesseract.

No fakes. This proves the product's core vertical slice works end to end in the
free default configuration (no vision model → honest basic mode, live OCR):

  register → upload image (Arabic + English text, with GPS EXIF) → OCR analysis
  → describe analysis → visual conversation → history search → export → delete
"""

from __future__ import annotations

import io
import shutil
from pathlib import Path

import httpx
import pytest
from PIL import Image

from ava_ai.evaluation.synth import can_render_arabic, render_lines
from ava_api.db import Base
from ava_api.main import create_app
from ava_api.settings import Settings

pytestmark = pytest.mark.skipif(
    shutil.which("tesseract") is None or not can_render_arabic(),
    reason="needs tesseract (ara+eng) and Arabic text rendering",
)

MOBILE = {"X-AVA-Client": "mobile"}


def _document_jpeg_with_gps() -> bytes:
    arabic = render_lines(["فاتورة رقم ٤٥", "المجموع ١٢٥ ريال"], font_kind="arabic", font_size=40)
    english = render_lines(
        ["Invoice 2026-11-28", "Total: 125.50 SAR"], font_kind="latin", font_size=40
    )
    page = Image.new(
        "RGB", (max(arabic.width, english.width), arabic.height + english.height), "white"
    )
    page.paste(arabic.convert("RGB"), (0, 0))
    page.paste(english.convert("RGB"), (0, arabic.height))
    exif = Image.Exif()
    exif[0x8825] = {1: "N", 2: (24.0, 42.0, 0.0), 3: "E", 4: (46.0, 43.0, 0.0)}  # GPS IFD
    buf = io.BytesIO()
    page.save(buf, "JPEG", quality=92, exif=exif)
    return buf.getvalue()


@pytest.fixture
async def client(tmp_path: Path):
    settings = Settings(
        env="test",
        database_url=f"sqlite+aiosqlite:///{tmp_path}/e2e.sqlite3",
        storage_dir=tmp_path / "storage",
        jwt_secret="integration-test-secret-0123456789abcdef",
        log_level="WARNING",
        argon2_time_cost=1,
        argon2_memory_kib=8,
        argon2_parallelism=1,
    )
    app = create_app(settings)  # NOTE: no dependency override → real orchestrator
    async with app.state.db_engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
    transport = httpx.ASGITransport(app=app)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as c:
        yield c
    await app.state.db_engine.dispose()


async def test_core_vertical_slice(client: httpx.AsyncClient) -> None:
    caps = (await client.get("/api/v1/capabilities")).json()
    assert caps["ocr"]["provider"] == "tesseract" and caps["ocr"]["mode"] == "live"
    assert caps["vision"]["mode"] == "basic"  # free default: no VLM configured

    reg = await client.post(
        "/api/v1/auth/register",
        json={"email": "e2e@example.com", "password": "correct-horse-battery", "locale": "ar"},
        headers=MOBILE,
    )
    assert reg.status_code == 201, reg.text
    auth = {**MOBILE, "Authorization": f"Bearer {reg.json()['access_token']}"}

    up = await client.post(
        "/api/v1/sessions",
        files={"file": ("scan.jpg", _document_jpeg_with_gps(), "image/jpeg")},
        data={"title": "فاتورة"},
        headers=auth,
    )
    assert up.status_code == 201, up.text
    session = up.json()
    sid = session["id"]
    assert session["image"]["exif_stripped"] is True

    # Stored preview must not carry GPS metadata.
    img = await client.get(f"/api/v1/sessions/{sid}/image", headers=auth)
    assert img.status_code == 200
    assert 0x8825 not in Image.open(io.BytesIO(img.content)).getexif()

    # Real OCR through the real engine.
    ocr = await client.post(
        f"/api/v1/sessions/{sid}/analyses", json={"kind": "ocr", "language": "ar"}, headers=auth
    )
    assert ocr.status_code == 201, ocr.text
    ocr = ocr.json()
    assert ocr["status"] == "completed"
    assert ocr["provider"]["provider"] == "tesseract" and ocr["provider"]["mode"] == "live"
    text = ocr["result"]["full_text"]
    assert "فاتورة" in text and "Invoice" in text and "125.50" in text
    assert {b["language"] for b in ocr["result"]["text_blocks"]} & {"ar", "mixed"}

    # Document structuring finds the date and amount.
    doc = (
        await client.post(
            f"/api/v1/sessions/{sid}/analyses",
            json={"kind": "document", "language": "en"},
            headers=auth,
        )
    ).json()
    kinds = {f["kind"] for f in doc["result"]["document"]["fields"]}
    assert {"date", "amount"} <= kinds

    # Describe without a VLM: honest, no invented objects.
    desc = (
        await client.post(
            f"/api/v1/sessions/{sid}/analyses",
            json={"kind": "describe", "language": "en"},
            headers=auth,
        )
    ).json()
    assert desc["provider"]["mode"] == "basic"
    assert desc["result"]["objects"] == []
    assert "no vision model" in desc["result"]["summary"].lower()

    # Conversation: the answer is grounded in extracted text and admits it can't see.
    msg = await client.post(
        f"/api/v1/sessions/{sid}/messages",
        json={"content": "ما النص المكتوب؟", "language": "ar"},
        headers=auth,
    )
    assert msg.status_code == 201, msg.text
    answer = msg.json()["assistant_message"]
    assert answer["status"] == "completed" and answer["provider"]["mode"] == "basic"
    assert "125.50" in answer["content"] or "Invoice" in answer["content"]

    # History search finds the session by extracted text.
    found = (await client.get("/api/v1/sessions", params={"q": "Invoice"}, headers=auth)).json()
    assert [s["id"] for s in found["items"]] == [sid]

    # Export contains the extracted text.
    exp = await client.get(f"/api/v1/sessions/{sid}/export", params={"format": "txt"}, headers=auth)
    assert exp.status_code == 200 and "Invoice" in exp.text

    # Delete removes it.
    assert (await client.delete(f"/api/v1/sessions/{sid}", headers=auth)).status_code == 204
    assert (await client.get(f"/api/v1/sessions/{sid}", headers=auth)).status_code == 404
