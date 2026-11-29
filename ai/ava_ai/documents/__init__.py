"""Deterministic document structuring (field extraction and type heuristics)."""

from ava_ai.documents.structure import (
    StructureResult,
    classify_document,
    extract_fields,
    extract_structure,
)

__all__ = ["StructureResult", "classify_document", "extract_fields", "extract_structure"]
