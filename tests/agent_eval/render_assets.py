"""Render the evaluation documents into `assets/` (needs libraqm, Noto and DejaVu fonts)."""

from pathlib import Path

from ava_ai.evaluation.synth import RECEIPT_AR_EN, RECEIPT_EN, render_lines, to_png
from tests.agent_eval.scenarios import INJECTION, PHARMACY_B


def render() -> dict[str, bytes]:
    return {
        "pharmacy_a": to_png(render_lines(RECEIPT_EN, font_kind="latin", font_size=30, width=720)),
        "pharmacy_b": to_png(render_lines(PHARMACY_B, font_kind="latin", font_size=30, width=720)),
        "grocery_ar": to_png(
            render_lines(RECEIPT_AR_EN, font_kind="both", font_size=30, width=760)
        ),
        "injection": to_png(render_lines(INJECTION, font_kind="latin", font_size=28, width=1100)),
    }


if __name__ == "__main__":
    for name, png in render().items():
        (Path(__file__).parent / "assets" / f"{name}.png").write_bytes(png)
