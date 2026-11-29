"""Deterministic image measurements and quality heuristics (numpy + Pillow, no models).

Every number here is computed from pixels; nothing is inferred. These values are always
present in an `AnalysisResult` and are what *basic* mode is built from.

Definitions
-----------
mean_brightness
    Mean ITU-R 601-2 luma of the image, scaled to 0..1.
contrast
    Normalised RMS contrast: standard deviation of luma (0..1 scale) divided by 0.5,
    the maximum possible standard deviation, clamped to 0..1.
sharpness
    Variance of the 4-neighbour Laplacian of the luma (0..255 scale), computed on a copy
    downscaled to a 1024 px longest edge (so the value is comparable across resolutions)
    and contrast-stretched with a 0.5 % autocontrast (so a dim or low-contrast but sharp
    image is not mistaken for a blurry one), mapped to 0..1 with
    ``s = v / (v + SHARPNESS_HALF_POINT)`` (``v = 300`` -> 0.5).
    ``None`` when the image is nearly uniform (contrast < 0.03): blur cannot be judged.
dominant_colors
    Up to five median-cut colours of a 128 px thumbnail, with pixel-share ratios.

Quality flags (the blur threshold was checked against the synthetic set in
`ava_ai.evaluation.synth`: unblurred text renders measure v >= 3000, a noisy synthetic
"photo" v ~ 260, the same photo after a 1 px Gaussian blur v ~ 50)
    low_light       mean_brightness < 0.25
    blurry          sharpness < 0.25  (Laplacian variance < 100 at 1024 px)
    low_resolution  shorter edge < 480 px
"""

from __future__ import annotations

import colorsys

import numpy as np
from PIL import Image, ImageOps

from ava_ai.contracts import DominantColor, ImageMeasurements, QualityReport
from ava_ai.imaging import downscale, open_image, to_gray, to_rgb

SHARPNESS_ANALYSIS_EDGE = 1024
SHARPNESS_HALF_POINT = 300.0
MIN_CONTRAST_FOR_SHARPNESS = 0.03

LOW_LIGHT_BRIGHTNESS = 0.25
BLURRY_SHARPNESS = 0.25
LOW_RESOLUTION_MIN_EDGE = 480
SQUARE_TOLERANCE = 0.02
MAX_COLORS = 5
_THUMBNAIL_EDGE = 128


def measure_image(data: bytes) -> ImageMeasurements:
    """Decode `data` and measure it. Raises `InvalidInput` for undecodable bytes."""
    return measure_pil(open_image(data))


def measure_pil(img: Image.Image) -> ImageMeasurements:
    width, height = img.size
    gray = np.asarray(to_gray(img), dtype=np.float32)
    luma = gray / 255.0
    brightness = float(luma.mean())
    contrast = min(1.0, float(luma.std()) / 0.5)

    sharpness: float | None = None
    if contrast >= MIN_CONTRAST_FOR_SHARPNESS:
        sharpness = round(normalise_sharpness(laplacian_variance(img)), 4)

    longest = max(width, height)
    if abs(width - height) <= SQUARE_TOLERANCE * longest:
        orientation = "square"
    elif width > height:
        orientation = "landscape"
    else:
        orientation = "portrait"

    return ImageMeasurements(
        width=width,
        height=height,
        aspect_ratio=round(width / height, 4),
        mean_brightness=round(brightness, 4),
        contrast=round(contrast, 4),
        sharpness=sharpness,
        dominant_colors=dominant_colors(img),
        orientation=orientation,
    )


def laplacian_variance(img: Image.Image) -> float:
    """Variance of the 4-neighbour Laplacian of stretched luma (0..255) at <=1024 px."""
    stretched = ImageOps.autocontrast(to_gray(downscale(img, SHARPNESS_ANALYSIS_EDGE)), cutoff=0.5)
    gray = np.asarray(stretched, dtype=np.float32)
    if gray.shape[0] < 3 or gray.shape[1] < 3:
        return 0.0
    lap = (
        gray[:-2, 1:-1] + gray[2:, 1:-1] + gray[1:-1, :-2] + gray[1:-1, 2:] - 4.0 * gray[1:-1, 1:-1]
    )
    return float(lap.var())


def normalise_sharpness(variance: float) -> float:
    """Map Laplacian variance (0..inf) to 0..1 with a saturating curve v / (v + 300)."""
    if variance <= 0:
        return 0.0
    return variance / (variance + SHARPNESS_HALF_POINT)


def dominant_colors(img: Image.Image, max_colors: int = MAX_COLORS) -> list[DominantColor]:
    thumb = to_rgb(img).copy()
    thumb.thumbnail((_THUMBNAIL_EDGE, _THUMBNAIL_EDGE), Image.Resampling.BILINEAR)
    quantised = thumb.quantize(colors=max_colors, method=Image.Quantize.MEDIANCUT)
    palette = quantised.getpalette() or []
    counts = quantised.getcolors(maxcolors=256) or []
    total = sum(c for c, _ in counts) or 1
    merged: dict[str, int] = {}
    for count, index in counts:
        r, g, b = palette[index * 3 : index * 3 + 3]
        key = f"#{r:02X}{g:02X}{b:02X}"
        merged[key] = merged.get(key, 0) + count
    ordered = sorted(merged.items(), key=lambda kv: (-kv[1], kv[0]))[:max_colors]
    return [DominantColor(hex=h, ratio=round(c / total, 4)) for h, c in ordered]


def assess_quality(
    m: ImageMeasurements, *, ocr_mean_confidence: float | None = None
) -> QualityReport:
    """Quality flags from measurements (thresholds documented in the module docstring)."""
    return QualityReport(
        ocr_mean_confidence=ocr_mean_confidence,
        low_light=m.mean_brightness < LOW_LIGHT_BRIGHTNESS,
        blurry=m.sharpness is not None and m.sharpness < BLURRY_SHARPNESS,
        low_resolution=min(m.width, m.height) < LOW_RESOLUTION_MIN_EDGE,
    )


def color_name(hex_color: str) -> str:
    """Coarse colour-family key (see `ava_ai.i18n.COLOR_NAMES`) for a `#RRGGBB` string."""
    r, g, b = (int(hex_color[i : i + 2], 16) / 255.0 for i in (1, 3, 5))
    h, lightness, s = colorsys.rgb_to_hls(r, g, b)
    if lightness < 0.12:
        return "black"
    if lightness > 0.92 and s < 0.5:
        return "white"
    if s < 0.15 or (lightness > 0.8 and s < 0.25):
        if lightness > 0.85:
            return "white"
        return "grey" if lightness > 0.2 else "black"
    deg = h * 360
    if deg < 15 or deg >= 345:
        name = "red"
    elif deg < 45:
        name = "orange"
    elif deg < 70:
        name = "yellow"
    elif deg < 165:
        name = "green"
    elif deg < 195:
        name = "teal"
    elif deg < 255:
        name = "blue"
    elif deg < 290:
        name = "purple"
    else:
        name = "pink"
    if name in ("orange", "red", "yellow") and lightness < 0.4:
        return "brown"
    if name == "red" and lightness > 0.7:
        return "pink"
    return name
