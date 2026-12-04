"""Filesystem storage. Writes are atomic (temp file + rename); paths are confined to root."""

from __future__ import annotations

import os
import shutil
import tempfile
from pathlib import Path

import anyio.to_thread

from ava_api.storage.base import ObjectNotFound, StorageError, validate_key


class LocalStorage:
    def __init__(self, root: Path | str) -> None:
        self.root = Path(root).resolve()
        # A fresh deployment must be "ready" before its first upload.
        self.root.mkdir(parents=True, exist_ok=True)

    async def check(self) -> bool:
        """Readiness: the storage root exists and is writable."""
        return self.root.is_dir() and os.access(self.root, os.W_OK | os.X_OK)

    def _path(self, key: str, *, prefix: bool = False) -> Path:
        key = validate_key(key, prefix=prefix)
        path = (self.root / key).resolve()
        if path != self.root and self.root not in path.parents:
            raise StorageError("invalid storage key")
        return path

    async def put(self, key: str, data: bytes, *, content_type: str) -> None:
        path = self._path(key)
        await anyio.to_thread.run_sync(_atomic_write, path, data)

    async def get(self, key: str) -> bytes:
        path = self._path(key)
        try:
            return await anyio.to_thread.run_sync(path.read_bytes)
        except FileNotFoundError as exc:
            raise ObjectNotFound(key) from exc

    async def exists(self, key: str) -> bool:
        return self._path(key).is_file()

    async def delete(self, key: str) -> None:
        path = self._path(key)
        try:
            await anyio.to_thread.run_sync(path.unlink)
        except FileNotFoundError:
            pass

    async def delete_prefix(self, prefix: str) -> int:
        path = self._path(prefix, prefix=True)
        if not path.exists():
            return 0
        if path.is_file():
            await anyio.to_thread.run_sync(path.unlink)
            return 1
        count = sum(1 for p in path.rglob("*") if p.is_file())
        await anyio.to_thread.run_sync(shutil.rmtree, path)
        return count


def _atomic_write(path: Path, data: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=".tmp-")
    try:
        with os.fdopen(fd, "wb") as fh:
            fh.write(data)
            fh.flush()
            os.fsync(fh.fileno())
        os.chmod(tmp, 0o600)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except FileNotFoundError:
            pass
        raise
