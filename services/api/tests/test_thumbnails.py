"""`?variant=thumb`: small JPEG for lists, created lazily and cached in storage."""

from __future__ import annotations

import io

from PIL import Image

from tests.fakes import jpeg_bytes
from tests.helpers import upload


async def test_thumb_is_small_jpeg_and_cached(client, user, storage_dir) -> None:
    sid = (await upload(client, user, jpeg_bytes(size=(1600, 1200))))["id"]
    r = await client.get(f"/api/v1/sessions/{sid}/image?variant=thumb", headers=user.headers)
    assert r.status_code == 200 and r.headers["content-type"] == "image/jpeg"
    img = Image.open(io.BytesIO(r.content))
    assert max(img.size) <= 320 and img.size[0] / img.size[1] == 4 / 3
    assert list(storage_dir.rglob("thumb.jpg")), "thumbnail should be cached in storage"
    again = await client.get(f"/api/v1/sessions/{sid}/image?variant=thumb", headers=user.headers)
    assert again.content == r.content


async def test_thumb_is_owner_only_and_deleted_with_session(
    client, user, other_user, storage_dir
) -> None:
    sid = (await upload(client, user))["id"]
    r = await client.get(f"/api/v1/sessions/{sid}/image?variant=thumb", headers=other_user.headers)
    assert r.status_code == 404
    await client.get(f"/api/v1/sessions/{sid}/image?variant=thumb", headers=user.headers)
    assert (await client.delete(f"/api/v1/sessions/{sid}", headers=user.headers)).status_code == 204
    assert not list(storage_dir.rglob("thumb.jpg"))
