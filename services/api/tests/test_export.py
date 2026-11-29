from __future__ import annotations

import json

import httpx

from ava_ai.contracts import ProviderFailed, ProviderRef
from tests.fakes import sample_result
from tests.helpers import upload


async def _session_with_analysis(client, user, **form) -> tuple[str, dict]:
    sid = (await upload(client, user, title="Receipt", **form))["id"]
    a = (
        await client.post(
            f"/api/v1/sessions/{sid}/analyses", headers=user.headers, json={"kind": "document"}
        )
    ).json()
    return sid, a


async def test_export_txt_en(client: httpx.AsyncClient, user) -> None:
    sid, _ = await _session_with_analysis(client, user, language="en")
    resp = await client.get(f"/api/v1/sessions/{sid}/export?format=txt", headers=user.headers)
    assert resp.status_code == 200
    assert resp.headers["content-type"] == "text/plain; charset=utf-8"
    cd = resp.headers["content-disposition"]
    assert cd.startswith("attachment;") and cd.endswith('.txt"')
    text = resp.text
    for expected in (
        "Receipt",
        "Summary",
        "A red square on a table",
        "Extracted text",
        "INVOICE 42",
        "Fields",
        "total: 10.00",
        "Objects",
        "square (90%)",
        "fakevlm · fake-1 (live)",
    ):
        assert expected in text, expected


async def test_export_md_ar_and_basic_stamp(client: httpx.AsyncClient, user, fake_engine) -> None:
    fake_engine.provider = ProviderRef(provider="basic", model=None, mode="basic")
    sid, _ = await _session_with_analysis(client, user, language="ar")
    resp = await client.get(
        f"/api/v1/sessions/{sid}/export", params={"format": "md"}, headers=user.headers
    )
    assert resp.headers["content-type"] == "text/markdown; charset=utf-8"
    md = resp.text
    assert md.startswith("# Receipt")
    assert "## الملخص" in md and "## النص المستخرج" in md and "## الحقول" in md
    assert "```text\nINVOICE 42" in md
    assert "لا يوجد نموذج رؤية" in md  # BASIC stamp, honesty contract


async def test_export_json_and_specific_analysis(
    client: httpx.AsyncClient, user, fake_engine
) -> None:
    sid, first = await _session_with_analysis(client, user)
    fake_engine.result = sample_result(summary="Second reading")
    second = (
        await client.post(
            f"/api/v1/sessions/{sid}/analyses", headers=user.headers, json={"kind": "describe"}
        )
    ).json()
    resp = await client.get(f"/api/v1/sessions/{sid}/export?format=json", headers=user.headers)
    assert resp.headers["content-type"] == "application/json"
    doc = json.loads(resp.content)
    assert doc["session"]["id"] == sid
    assert [a["id"] for a in doc["analyses"]] == [first["id"], second["id"]]
    assert doc["analyses"][0] == first

    one = await client.get(
        f"/api/v1/sessions/{sid}/export",
        params={"format": "json", "analysis_id": first["id"]},
        headers=user.headers,
    )
    assert [a["id"] for a in one.json()["analyses"]] == [first["id"]]

    latest = await client.get(f"/api/v1/sessions/{sid}/export?format=txt", headers=user.headers)
    assert "Second reading" in latest.text
    chosen = await client.get(
        f"/api/v1/sessions/{sid}/export",
        params={"format": "txt", "analysis_id": first["id"]},
        headers=user.headers,
    )
    assert "A red square on a table" in chosen.text and "Second reading" not in chosen.text


async def test_export_edge_cases(client: httpx.AsyncClient, user, fake_engine) -> None:
    sid = (await upload(client, user, language="en"))["id"]
    empty = await client.get(f"/api/v1/sessions/{sid}/export", headers=user.headers)
    assert empty.status_code == 200
    assert "No completed analysis yet." in empty.text

    fake_engine.analyse_error = ProviderFailed("Model failed")
    failed = (
        await client.post(
            f"/api/v1/sessions/{sid}/analyses", headers=user.headers, json={"kind": "ocr"}
        )
    ).json()
    resp = await client.get(
        f"/api/v1/sessions/{sid}/export", params={"analysis_id": failed["id"]}, headers=user.headers
    )
    assert "Analysis failed: Model failed" in resp.text

    missing = await client.get(
        f"/api/v1/sessions/{sid}/export",
        params={"analysis_id": "00000000-0000-4000-8000-000000000000"},
        headers=user.headers,
    )
    assert missing.status_code == 404
    bad = await client.get(f"/api/v1/sessions/{sid}/export?format=pdf", headers=user.headers)
    assert bad.status_code == 422
