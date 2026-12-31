"""Upload validation: magic bytes, size limits, decode/bomb guards, metadata stripping."""

from __future__ import annotations

import io
from pathlib import Path

import httpx
import pytest
from PIL import Image

from tests.conftest import make_client, register
from tests.fakes import gif_bytes, jpeg_bytes, pdf_bytes, png_bomb, png_bytes, webp_bytes
from tests.helpers import upload


def _files(storage_dir: Path) -> list[Path]:
    return sorted(p for p in storage_dir.rglob("*") if p.is_file())


async def test_upload_jpeg_creates_session(client: httpx.AsyncClient, user, storage_dir) -> None:
    data = jpeg_bytes((300, 200))
    body = await upload(client, user, data, filename="Holiday photo.jpg")
    assert body["title"] == "Holiday photo"
    assert body["source_kind"] == "image"
    assert body["pinned"] is False and body["tags"] == []
    assert body["preview_url"] == f"/api/v1/sessions/{body['id']}/image"
    assert body["analyses"] == [] and body["messages"] == []
    assert body["analysis_count"] == 0 and body["message_count"] == 0
    assert body["snippet"] is None
    img = body["image"]
    assert img["mime_type"] == "image/jpeg"
    assert img["original_mime_type"] == "image/jpeg"
    assert (img["width"], img["height"]) == (300, 200)
    assert img["size_bytes"] == len(data)
    assert img["page_count"] is None
    assert img["exif_stripped"] is True
    import hashlib

    assert img["sha256"] == hashlib.sha256(data).hexdigest()
    names = {p.name for p in _files(storage_dir)}
    assert names == {"preview.jpg", "original.jpg"}
    assert all(f"users/{user.id}/sessions/{body['id']}" in p.as_posix() for p in _files(storage_dir))


async def test_title_and_language_form_fields(client: httpx.AsyncClient, user) -> None:
    body = await upload(client, user, title="  فاتورة  ", language="ar")
    assert body["title"] == "فاتورة"
    blank = await upload(client, user, filename="C:\\Users\\me\\scan 1.jpg", title="   ")
    assert blank["title"] == "scan 1"  # blank title falls back to the filename stem
    bad = await client.post(
        "/api/v1/sessions",
        headers=user.headers,
        files={"file": ("a.jpg", jpeg_bytes(), "image/jpeg")},
        data={"language": "fr"},
    )
    assert bad.status_code == 422
    assert bad.json()["error"]["code"] == "validation_error"


async def test_png_webp_accepted(client: httpx.AsyncClient, user) -> None:
    png = await upload(
        client, user, png_bytes(alpha=True), filename="a.png", content_type="image/png"
    )
    assert png["image"]["original_mime_type"] == "image/png"
    assert png["image"]["mime_type"] == "image/jpeg"  # preview is always JPEG
    webp = await upload(client, user, webp_bytes(), filename="a.webp", content_type="image/webp")
    assert webp["image"]["original_mime_type"] == "image/webp"

    original = await client.get(
        f"/api/v1/sessions/{png['id']}/image?variant=original", headers=user.headers
    )
    assert original.headers["content-type"] == "image/png"
    reopened = Image.open(io.BytesIO(original.content))
    assert reopened.mode == "RGBA"  # alpha kept in the original variant
    assert "Comment" not in reopened.info  # PNG text chunks stripped
    preview = await client.get(f"/api/v1/sessions/{png['id']}/image", headers=user.headers)
    assert Image.open(io.BytesIO(preview.content)).mode == "RGB"  # flattened onto white

    original_webp = await client.get(
        f"/api/v1/sessions/{webp['id']}/image?variant=original", headers=user.headers
    )
    assert original_webp.headers["content-type"] == "image/webp"


async def test_spoofed_extension_and_content_type_are_ignored(
    client: httpx.AsyncClient, user
) -> None:
    # PNG bytes pretending to be a JPEG: accepted, but identified as PNG.
    body = await upload(client, user, png_bytes(), filename="evil.jpg", content_type="image/jpeg")
    assert body["image"]["original_mime_type"] == "image/png"
    # Non-image bytes pretending to be an image: rejected by magic bytes.
    for data, name in (
        (b"<html>hi</html>", "x.png"),
        (gif_bytes(), "x.jpg"),
        (b"MZ\x90\x00", "x.pdf"),
    ):
        resp = await client.post(
            "/api/v1/sessions",
            headers=user.headers,
            files={"file": (name, data, "image/png")},
        )
        assert resp.status_code == 415, name
        err = resp.json()["error"]
        assert err["code"] == "unsupported_media_type"
        assert "image/jpeg" in err["details"]["accepted_mime_types"]


async def test_empty_and_truncated_files(client: httpx.AsyncClient, user) -> None:
    empty = await client.post(
        "/api/v1/sessions", headers=user.headers, files={"file": ("e.jpg", b"", "image/jpeg")}
    )
    assert empty.status_code == 422
    assert empty.json()["error"]["code"] == "invalid_image"
    truncated = jpeg_bytes((200, 200), noise=True)[:600]
    resp = await client.post(
        "/api/v1/sessions", headers=user.headers, files={"file": ("t.jpg", truncated, "image/jpeg")}
    )
    assert resp.status_code == 422
    assert resp.json()["error"]["code"] == "invalid_image"


async def test_missing_file_is_validation_error(client: httpx.AsyncClient, user) -> None:
    resp = await client.post("/api/v1/sessions", headers=user.headers, data={"title": "x"})
    assert resp.status_code == 422
    assert resp.json()["error"]["code"] == "validation_error"


async def test_upload_requires_auth(client: httpx.AsyncClient) -> None:
    resp = await client.post(
        "/api/v1/sessions", files={"file": ("a.jpg", jpeg_bytes(), "image/jpeg")}
    )
    assert resp.status_code == 401


async def test_oversized_upload_rejected(app_factory, storage_dir) -> None:
    app = app_factory(max_upload_bytes=10_000)
    big = jpeg_bytes((200, 200), noise=True)
    assert 10_000 < len(big) < 10_000 + 60_000
    async with make_client(app) as c:
        u = await register(c, "big@example.com")
        # Within the multipart envelope: caught while streaming the file part.
        resp = await c.post(
            "/api/v1/sessions", headers=u.headers, files={"file": ("b.jpg", big, "image/jpeg")}
        )
        assert resp.status_code == 413
        assert resp.json()["error"]["code"] == "file_too_large"
        # Declared Content-Length far above the limit: rejected before reading the body.
        huge = jpeg_bytes((600, 600), noise=True)
        resp = await c.post(
            "/api/v1/sessions", headers=u.headers, files={"file": ("h.jpg", huge, "image/jpeg")}
        )
        assert resp.status_code == 413
        assert resp.json()["error"]["code"] == "file_too_large"
        assert resp.headers["x-request-id"]

        # Chunked body without Content-Length: counted as it streams.
        async def gen():
            yield (
                b'--abc\r\nContent-Disposition: form-data; name="file"; filename="a.jpg"\r\n'
                b"Content-Type: image/jpeg\r\n\r\n"
            )
            for _ in range(20):
                yield b"x" * 10_000

        resp = await c.post(
            "/api/v1/sessions",
            headers={**u.headers, "Content-Type": "multipart/form-data; boundary=abc"},
            content=gen(),
        )
        assert resp.status_code == 413
        assert resp.json()["error"]["code"] == "file_too_large"
    assert _files(storage_dir) == []
    await app.state.db_engine.dispose()


async def test_oversized_json_body_rejected(client: httpx.AsyncClient) -> None:
    resp = await client.post(
        "/api/v1/auth/login",
        content=b'{"email": "' + b"a" * (2 * 1024 * 1024) + b'"}',
        headers={"Content-Type": "application/json"},
    )
    assert resp.status_code == 413


async def test_decompression_bomb_rejected(client: httpx.AsyncClient, user, storage_dir) -> None:
    resp = await client.post(
        "/api/v1/sessions",
        headers=user.headers,
        files={"file": ("bomb.png", png_bomb(), "image/png")},
    )
    assert resp.status_code == 422
    assert resp.json()["error"]["code"] == "invalid_image"
    # Below Pillow's own guard but above our configured limit (50 MP).
    resp = await client.post(
        "/api/v1/sessions",
        headers=user.headers,
        files={"file": ("bomb.png", png_bomb(8000, 8000), "image/png")},
    )
    assert resp.status_code == 422
    assert resp.json()["error"]["details"]["max_image_pixels"] == 50_000_000
    assert _files(storage_dir) == []


async def test_pixel_limit_is_configurable(app_factory) -> None:
    app = app_factory(max_image_pixels=1000)
    async with make_client(app) as c:
        u = await register(c, "px@example.com")
        resp = await c.post(
            "/api/v1/sessions",
            headers=u.headers,
            files={"file": ("p.png", png_bytes((100, 100)), "image/png")},
        )
        assert resp.status_code == 422
        assert resp.json()["error"]["code"] == "invalid_image"
    await app.state.db_engine.dispose()


async def test_exif_gps_stripped_and_orientation_applied(
    client: httpx.AsyncClient, user, storage_dir
) -> None:
    data = jpeg_bytes((40, 20), gps=True, orientation=6, comment=b"secret comment")
    raw = Image.open(io.BytesIO(data))
    assert raw.getexif().get_ifd(0x8825)  # sanity: the upload really has GPS
    body = await upload(client, user, data)
    # Orientation 6 = rotate 90°: 40x20 becomes 20x40.
    assert (body["image"]["width"], body["image"]["height"]) == (20, 40)

    for variant in ("preview", "original"):
        resp = await client.get(
            f"/api/v1/sessions/{body['id']}/image?variant={variant}", headers=user.headers
        )
        assert resp.status_code == 200
        assert resp.headers["content-type"] == "image/jpeg"
        img = Image.open(io.BytesIO(resp.content))
        assert img.size == (20, 40)
        assert len(img.getexif()) == 0
        assert (
            "exif" not in img.info and "comment" not in img.info and "icc_profile" not in img.info
        )
        assert b"Exif" not in resp.content
        assert b"secret comment" not in resp.content
        assert b"TestCam" not in resp.content

    for path in _files(storage_dir):  # nothing on disk carries the metadata either
        blob = path.read_bytes()
        assert b"Exif" not in blob and b"TestCam" not in blob


async def test_large_image_preview_is_downscaled(client: httpx.AsyncClient, user) -> None:
    body = await upload(client, user, jpeg_bytes((3000, 1000)))
    assert (body["image"]["width"], body["image"]["height"]) == (3000, 1000)
    preview = await client.get(f"/api/v1/sessions/{body['id']}/image", headers=user.headers)
    assert Image.open(io.BytesIO(preview.content)).size == (2048, 683)
    original = await client.get(
        f"/api/v1/sessions/{body['id']}/image", params={"variant": "original"}, headers=user.headers
    )
    assert Image.open(io.BytesIO(original.content)).size == (3000, 1000)


async def test_pdf_upload_renders_pages_and_text(
    client: httpx.AsyncClient, user, storage_dir
) -> None:
    data = pdf_bytes(["Page one text", "Second page", "Third"])
    body = await upload(client, user, data, filename="report.pdf", content_type="application/pdf")
    assert body["source_kind"] == "pdf"
    assert body["title"] == "report"
    img = body["image"]
    assert img["original_mime_type"] == "application/pdf"
    assert img["mime_type"] == "image/jpeg"
    assert img["page_count"] == 3
    # Letter page (612x792 pt) at 150 DPI.
    assert img["width"] == 1275 and img["height"] in (1650, 1651)
    names = sorted(
        p.relative_to(storage_dir).as_posix().split("/", 4)[-1] for p in _files(storage_dir)
    )
    assert names == ["original.jpg", "pages/0002.jpg", "pages/0003.jpg", "preview.jpg", "text.json"]
    assert not any(p.suffix == ".pdf" for p in _files(storage_dir))  # the PDF itself is not kept
    original = await client.get(
        f"/api/v1/sessions/{body['id']}/image?variant=original", headers=user.headers
    )
    assert original.headers["content-type"] == "image/jpeg"


@pytest.mark.parametrize(
    ("data", "fragment"),
    [
        (b"%PDF-1.4\nthis is not a pdf at all", "could not be opened"),
        (pdf_bytes(encrypt=True), ""),
        (pdf_bytes([f"p{i}" for i in range(11)]), "too many pages"),
    ],
    ids=["corrupt", "encrypted", "too-many-pages"],
)
async def test_bad_pdfs_rejected(
    client: httpx.AsyncClient, user, data: bytes, fragment: str
) -> None:
    resp = await client.post(
        "/api/v1/sessions",
        headers=user.headers,
        files={"file": ("d.pdf", data, "application/pdf")},
    )
    assert resp.status_code == 422, resp.text
    err = resp.json()["error"]
    assert err["code"] == "invalid_image"
    assert fragment in err["message"].lower()


async def test_image_endpoint_headers_and_etag(client: httpx.AsyncClient, user) -> None:
    body = await upload(client, user)
    url = f"/api/v1/sessions/{body['id']}/image"
    resp = await client.get(url, headers=user.headers)
    assert resp.status_code == 200
    assert resp.headers["cache-control"] == "private, max-age=300"
    assert resp.headers["x-content-type-options"] == "nosniff"
    etag = resp.headers["etag"]
    cached = await client.get(url, headers={**user.headers, "If-None-Match": etag})
    assert cached.status_code == 304
    assert cached.content == b""
    bad = await client.get(url, params={"variant": "thumbnail"}, headers=user.headers)
    assert bad.status_code == 422
    assert (await client.get(url)).status_code == 401


async def test_missing_stored_file_is_404(client: httpx.AsyncClient, user, storage_dir) -> None:
    body = await upload(client, user)
    for p in _files(storage_dir):
        p.unlink()
    resp = await client.get(f"/api/v1/sessions/{body['id']}/image", headers=user.headers)
    assert resp.status_code == 404
