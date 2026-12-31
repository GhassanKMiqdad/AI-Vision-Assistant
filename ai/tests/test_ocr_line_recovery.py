"""Missed-line recovery (Tesseract 5.5 layout analysis can skip whole printed lines)."""

from __future__ import annotations

from PIL import Image, ImageDraw

from ava_ai.providers.ocr_tesseract import (
    OCRWord,
    insert_by_position,
    text_bands,
    uncovered_bands,
)


def _page(rows: list[tuple[int, int]], size: tuple[int, int] = (600, 400)) -> Image.Image:
    img = Image.new("L", size, 255)
    d = ImageDraw.Draw(img)
    for top, bottom in rows:
        for x in range(40, 560, 18):  # dashes: "text-like" ink, not a solid bar
            d.rectangle([x, top, x + 10, bottom], fill=0)
    return img


def _w(top: int, height: int = 20) -> OCRWord:
    return OCRWord("x", 0.9, 10, top, 30, height)


def test_bands_found_in_reading_order() -> None:
    bands = text_bands(_page([(50, 80), (150, 180), (260, 290)]))
    assert len(bands) == 3
    assert [b[0] for b in bands] == sorted(b[0] for b in bands)
    assert abs(bands[0][0] - 50) <= 2 and abs(bands[0][1] - 81) <= 2


def test_blank_and_uniform_pages_have_no_bands() -> None:
    assert text_bands(Image.new("L", (300, 200), 255)) == []
    assert text_bands(Image.new("L", (300, 200), 0)) == []


def test_picture_sized_band_is_not_a_line() -> None:
    assert text_bands(_page([(20, 300)])) == []  # 70% of the page tall → a picture


def test_uncovered_band_is_reported() -> None:
    bands = [(50, 80), (150, 180)]
    lines = [(1, [_w(152, 26)])]
    assert uncovered_bands(bands, lines) == [(50, 80)]


def test_partial_overlap_below_half_is_not_coverage() -> None:
    assert uncovered_bands([(100, 140)], [(1, [_w(132, 30)])]) == [(100, 140)]


def test_recovered_line_inserted_before_lines_below_it() -> None:
    lines = [(1, [_w(150)]), (1, [_w(260)])]
    out = insert_by_position(lines, (-1, [_w(50)]))
    assert [ws[0].top for _, ws in out] == [50, 150, 260]
    out = insert_by_position(lines, (-1, [_w(400)]))
    assert [ws[0].top for _, ws in out] == [150, 260, 400]
