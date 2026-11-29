"""Write the OpenAPI document to packages/shared-contracts/openapi.json (sorted, stable).

Usage (repo root):  uv run python services/api/scripts/export_openapi.py [--check] [--out PATH]
``--check`` exits 1 if the committed file is out of date (for CI).
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[3]
DEFAULT_OUT = REPO_ROOT / "packages" / "shared-contracts" / "openapi.json"


def render() -> str:
    # Deterministic, side-effect-free app: in-memory DB, no real secret needed.
    os.environ.setdefault("AVA_ENV", "test")
    os.environ.setdefault("AVA_DATABASE_URL", "sqlite+aiosqlite://")
    os.environ.setdefault("AVA_LOG_LEVEL", "ERROR")
    from ava_api.main import create_app
    from ava_api.settings import Settings

    app = create_app(Settings(docs_enabled=False))
    doc = app.openapi()
    return json.dumps(doc, indent=2, sort_keys=True, ensure_ascii=False) + "\n"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args(argv)
    content = render()
    if args.check:
        current = args.out.read_text(encoding="utf-8") if args.out.exists() else ""
        if current != content:
            print(f"{args.out} is out of date; run scripts/export_openapi.py", file=sys.stderr)
            return 1
        print(f"{args.out} is up to date")
        return 0
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(content, encoding="utf-8")
    print(f"wrote {args.out} ({len(content)} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
