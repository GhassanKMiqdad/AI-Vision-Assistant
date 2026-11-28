"""Blob storage abstraction.

Keys are POSIX-style relative paths, always rooted per user so that account
deletion is one ``delete_prefix``::

    users/{user_id}/sessions/{session_id}/preview.jpg
    users/{user_id}/sessions/{session_id}/original.{jpg|png|webp}
    users/{user_id}/sessions/{session_id}/pages/0002.jpg   (PDF pages 2..N)
    users/{user_id}/sessions/{session_id}/text.json        (PDF native text layer)

Implementations: :class:`ava_api.storage.local.LocalStorage` (filesystem).
Future: an S3-compatible adapter (MinIO in dev, any S3 API in prod) implementing the
same protocol with ``put_object``/``get_object``/``delete_objects`` and private ACLs —
the API never exposes storage URLs, it streams bytes through authenticated endpoints.
"""

from __future__ import annotations

import re
from typing import Protocol, runtime_checkable


class StorageError(Exception):
    pass


class ObjectNotFound(StorageError):
    pass


_SEGMENT = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]*$")


def validate_key(key: str, *, prefix: bool = False) -> str:
    """Reject anything that is not a plain relative path of safe segments."""
    if not key or key.startswith("/") or "\\" in key or "\x00" in key:
        raise StorageError("invalid storage key")
    parts = key.rstrip("/").split("/") if prefix else key.split("/")
    for part in parts:
        if part in ("", ".", "..") or not _SEGMENT.match(part):
            raise StorageError("invalid storage key")
    return "/".join(parts)


@runtime_checkable
class Storage(Protocol):
    async def put(self, key: str, data: bytes, *, content_type: str) -> None: ...

    async def get(self, key: str) -> bytes: ...

    async def delete(self, key: str) -> None: ...

    async def delete_prefix(self, prefix: str) -> int: ...

    async def exists(self, key: str) -> bool: ...


def session_prefix(user_id: object, session_id: object) -> str:
    return f"users/{user_id}/sessions/{session_id}"


def user_prefix(user_id: object) -> str:
    return f"users/{user_id}"
