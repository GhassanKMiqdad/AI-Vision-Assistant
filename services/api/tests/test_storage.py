from __future__ import annotations

import os

import pytest

from ava_api.storage import LocalStorage, ObjectNotFound, StorageError


async def test_put_get_delete(tmp_path) -> None:
    s = LocalStorage(tmp_path)
    await s.put("users/u1/sessions/s1/preview.jpg", b"abc", content_type="image/jpeg")
    assert await s.get("users/u1/sessions/s1/preview.jpg") == b"abc"
    assert await s.exists("users/u1/sessions/s1/preview.jpg")
    if os.name == "posix":  # Windows has no owner/group/other bits; the folder's ACL applies
        mode = (tmp_path / "users/u1/sessions/s1/preview.jpg").stat().st_mode
        assert mode & 0o777 == 0o600
    await s.put("users/u1/sessions/s1/pages/0002.jpg", b"p", content_type="image/jpeg")
    await s.put("users/u1/sessions/s2/preview.jpg", b"x", content_type="image/jpeg")
    assert await s.delete_prefix("users/u1/sessions/s1") == 2
    assert not await s.exists("users/u1/sessions/s1/preview.jpg")
    assert await s.exists("users/u1/sessions/s2/preview.jpg")
    await s.delete("users/u1/sessions/s2/preview.jpg")
    await s.delete("users/u1/sessions/s2/preview.jpg")  # idempotent
    assert await s.delete_prefix("users/nobody") == 0
    with pytest.raises(ObjectNotFound):
        await s.get("users/u1/sessions/s2/preview.jpg")


@pytest.mark.parametrize(
    "key",
    [
        "../etc/passwd",
        "/abs/path",
        "users/../../x",
        "users//x",
        "users/./x",
        "a\\b",
        "users/x\x00",
        "",
        ".hidden/x",
        "users/ x",
    ],
)
async def test_path_traversal_rejected(tmp_path, key: str) -> None:
    s = LocalStorage(tmp_path / "root")
    with pytest.raises(StorageError):
        await s.put(key, b"x", content_type="text/plain")
    with pytest.raises(StorageError):
        await s.get(key)
    with pytest.raises(StorageError):
        await s.delete_prefix(key)
