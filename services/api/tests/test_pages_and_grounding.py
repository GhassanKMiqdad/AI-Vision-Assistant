"""Page-aware document access and recorded answer grounding."""

from __future__ import annotations

import io

from PIL import Image

from tests.fakes import pdf_bytes
from tests.helpers import upload


async def _pdf(client, user) -> str:
    data = pdf_bytes(["Page one", "Page two", "Page three"])
    return (await upload(client, user, data, filename="d.pdf", content_type="application/pdf"))[
        "id"
    ]


async def test_each_pdf_page_image_is_served(client, user) -> None:
    sid = await _pdf(client, user)
    sizes = []
    for page in (1, 2, 3):
        r = await client.get(f"/api/v1/sessions/{sid}/pages/{page}/image", headers=user.headers)
        assert r.status_code == 200 and r.headers["content-type"] == "image/jpeg"
        sizes.append(Image.open(io.BytesIO(r.content)).size)
    thumb = await client.get(
        f"/api/v1/sessions/{sid}/pages/2/image?variant=thumb", headers=user.headers
    )
    assert thumb.status_code == 200
    assert max(Image.open(io.BytesIO(thumb.content)).size) <= 320
    assert (
        await client.get(f"/api/v1/sessions/{sid}/pages/4/image", headers=user.headers)
    ).status_code == 404


async def test_images_have_exactly_one_page(client, user, other_user) -> None:
    sid = (await upload(client, user))["id"]
    assert (
        await client.get(f"/api/v1/sessions/{sid}/pages/1/image", headers=user.headers)
    ).status_code == 200
    assert (
        await client.get(f"/api/v1/sessions/{sid}/pages/2/image", headers=user.headers)
    ).status_code == 404
    assert (
        await client.get(f"/api/v1/sessions/{sid}/pages/1/image", headers=other_user.headers)
    ).status_code == 404


async def test_answer_records_the_analysis_that_grounded_it(client, user) -> None:
    sid = (await upload(client, user))["id"]
    r = await client.post(
        f"/api/v1/sessions/{sid}/messages", json={"content": "Hi?"}, headers=user.headers
    )
    assert r.json()["assistant_message"]["grounding_analysis_id"] is None  # nothing to ground on
    analysis = (
        await client.post(
            f"/api/v1/sessions/{sid}/analyses", json={"kind": "ocr"}, headers=user.headers
        )
    ).json()
    r = await client.post(
        f"/api/v1/sessions/{sid}/messages", json={"content": "Text?"}, headers=user.headers
    )
    exchange = r.json()
    assert exchange["assistant_message"]["grounding_analysis_id"] == analysis["id"]
    assert exchange["user_message"]["grounding_analysis_id"] is None
