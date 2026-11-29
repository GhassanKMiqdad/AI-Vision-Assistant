from __future__ import annotations

from typing import Any

import httpx

from tests.conftest import UserHandle
from tests.fakes import jpeg_bytes


async def upload(
    client: httpx.AsyncClient,
    user: UserHandle,
    data: bytes | None = None,
    *,
    filename: str = "photo.jpg",
    content_type: str = "image/jpeg",
    expect: int = 201,
    **form: Any,
) -> dict[str, Any]:
    data = data if data is not None else jpeg_bytes()
    resp = await client.post(
        "/api/v1/sessions",
        headers=user.headers,
        files={"file": (filename, data, content_type)},
        data={k: v for k, v in form.items() if v is not None},
    )
    assert resp.status_code == expect, resp.text
    return resp.json()
