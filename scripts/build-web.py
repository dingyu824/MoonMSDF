#!/usr/bin/env python3
"""Builds the standalone MoonMSDF Browser Studio bundle under `web/`.

Compiles the MoonBit `dingyu824/moonmsdf/exchange` JS release ESM module and
stages `web/exchange.js`, `web/dejavu_sans_subset.ttf`, `web/LICENSE_DEJAVU.txt`,
and `web/presets.json` (from `testdata/svg/*.svg`).
"""

from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
WEB_DIR = REPO_ROOT / "web"
EXCHANGE_JS = REPO_ROOT / "_build" / "js" / "release" / "build" / "exchange" / "exchange.js"
TTF_SRC = REPO_ROOT / "testdata" / "fonts" / "dejavu_sans_subset.ttf"
TTF_LIC = REPO_ROOT / "testdata" / "fonts" / "LICENSE_DEJAVU.txt"
SVG_DIR = REPO_ROOT / "testdata" / "svg"


def main() -> int:
    parser = argparse.ArgumentParser(description="Build web/ MoonMSDF Browser Studio assets")
    parser.add_argument("--skip-build", action="store_true", help="Skip `moon build --target js --release`")
    args = parser.parse_args()

    if not args.skip_build or not EXCHANGE_JS.exists():
        subprocess.run(
            ["moon", "build", "--target", "js", "--release", "--deny-warn"],
            cwd=REPO_ROOT,
            check=True,
        )

    WEB_DIR.mkdir(parents=True, exist_ok=True)
    shutil.copy2(EXCHANGE_JS, WEB_DIR / "exchange.js")
    shutil.copy2(TTF_SRC, WEB_DIR / "dejavu_sans_subset.ttf")
    shutil.copy2(TTF_LIC, WEB_DIR / "LICENSE_DEJAVU.txt")

    svgs = {}
    for p in sorted(SVG_DIR.glob("*.svg")):
        svgs[p.name] = p.read_text(encoding="utf-8")
    (WEB_DIR / "presets.json").write_text(
        json.dumps({"svgs": svgs}, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
        newline="\n",
    )
    print(
        f"Staged web/ bundle: exchange.js ({(WEB_DIR / 'exchange.js').stat().st_size} B), "
        f"dejavu_sans_subset.ttf ({(WEB_DIR / 'dejavu_sans_subset.ttf').stat().st_size} B), "
        f"{len(svgs)} SVG presets."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
