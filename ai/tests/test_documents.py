from __future__ import annotations

from ava_ai.documents.structure import classify_document, extract_fields, extract_structure


def _kinds(lines: list[str]) -> dict[str, list[str]]:
    out: dict[str, list[str]] = {}
    for f in extract_fields(lines):
        out.setdefault(f.kind, []).append(f.value)
    return out


def test_english_invoice_fields() -> None:
    kinds = _kinds(
        [
            "INVOICE",
            "Date: 2026-11-28",
            "Total: 125.50 SAR",
            "Contact: billing@example.com",
            "Phone: +966 50 123 4567",
            "https://example.com/pay",
        ]
    )
    assert "2026-11-28" in kinds["date"]
    assert any("125.50" in v for v in kinds["amount"])
    assert kinds["email"] == ["billing@example.com"]
    assert kinds["phone"]
    assert kinds["url"]


def test_arabic_receipt_with_arabic_indic_digits() -> None:
    kinds = _kinds(["إيصال", "التاريخ: ٢٨/١١/٢٠٢٦", "المجموع: ٤٥٫٧٥ ر.س"])
    assert kinds["date"], kinds
    assert any("45" in v for v in kinds["amount"]), kinds


def test_arabic_month_name_date() -> None:
    kinds = _kinds(["صدر في 5 مارس 2026"])
    assert kinds.get("date"), kinds


def test_document_type_classification() -> None:
    assert classify_document("فاتورة ضريبية\nالمجموع 100")[0] == "invoice"
    assert classify_document("RECEIPT\nThank you for shopping")[0] == "receipt"
    assert classify_document("lorem ipsum dolor")[0] == "unknown"


def test_structure_respects_page_count_and_confidence() -> None:
    res = extract_structure(["Invoice", "Total: 10.00 USD"], pages=3, confidences=[0.9, 0.5])
    assert res.structure.pages == 3
    amounts = [f for f in res.structure.fields if f.kind == "amount"]
    assert amounts and amounts[0].confidence is not None and amounts[0].confidence <= 0.5


def test_no_false_fields_in_plain_prose() -> None:
    fields = extract_fields(["The quick brown fox jumps over the lazy dog"])
    assert [f for f in fields if f.kind != "text"] == []
