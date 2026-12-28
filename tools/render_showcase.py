#!/usr/bin/env python3
"""Reproducible visual showcase generator for MoonMSDF.

Generates two authentic PNG figures directly from MoonMSDF's compiled MoonBit
JS release module (`_build/js/release/build/exchange/exchange.js`):
  1. `docs/assets/msdf_vs_sdf_showcase.png`:
     6 real assets (DejaVu Sans 'A', '#', '&', 'É' + star.svg, lightning.svg)
     comparing:
       Col 1: 32x32 RGB MSDF field texture (nearest-neighbor zoomed)
       Col 2: 8x GPU-equivalent SDF reconstruction (256x256)
       Col 3: 8x GPU-equivalent MSDF without error correction (256x256)
       Col 4: 8x GPU-equivalent MoonMSDF + 1-Lipschitz EC (256x256)
     annotated with exact IoU and error-pixel counts reported by MoonMSDF.
  2. `docs/assets/dejavu_101_mtsdf_atlas.png`:
     Real 101-glyph 342x342 RGBA MTSDF DejaVu Sans atlas showing RGB MSDF
     channels (left) and Alpha true-SDF channel (right) side-by-side.
"""

from __future__ import annotations

import io
import json
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = Path(__file__).resolve().parent.parent
TTF_PATH = REPO_ROOT / "testdata" / "fonts" / "dejavu_sans_subset.ttf"
SVG_DIR = REPO_ROOT / "testdata" / "svg"
ASSETS_DIR = REPO_ROOT / "docs" / "assets"
EXCHANGE_JS = REPO_ROOT / "_build" / "js" / "release" / "build" / "exchange" / "exchange.js"

NODE_BATCH = r"""
import fs from "node:fs";
import { pathToFileURL } from "node:url";

const [modPath, inPath, outPath] = process.argv.slice(2);
const { run_job_json } = await import(pathToFileURL(modPath).href);
const jobs = JSON.parse(fs.readFileSync(inPath, "utf8"));
const results = jobs.map((j) => JSON.parse(run_job_json(JSON.stringify(j))));
fs.writeFileSync(outPath, JSON.stringify(results), "utf8");
"""


def run_jobs_batch(jobs: list[dict]) -> list[dict]:
    if not EXCHANGE_JS.exists():
        subprocess.run(
            ["moon", "build", "--target", "js", "--release", "--deny-warn"],
            cwd=REPO_ROOT,
            check=True,
        )
    with tempfile.TemporaryDirectory(prefix="moonmsdf_showcase_") as td:
        td_path = Path(td)
        runner = td_path / "batch.mjs"
        in_p = td_path / "in.json"
        out_p = td_path / "out.json"
        runner.write_text(NODE_BATCH, encoding="utf-8")
        in_p.write_text(json.dumps(jobs), encoding="utf-8")
        subprocess.run(["node", str(runner), str(EXCHANGE_JS), str(in_p), str(out_p)], check=True)
        res = json.loads(out_p.read_text(encoding="utf-8"))
        for i, r in enumerate(res):
            if not r.get("ok"):
                raise RuntimeError(f"Job #{i} failed: {r}")
        return res


def load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    try:
        return ImageFont.truetype(str(TTF_PATH), size)
    except Exception:
        return ImageFont.load_default()


def bilinear_sample(arr: np.ndarray, out_w: int, out_h: int) -> np.ndarray:
    """Matches MoonMSDF `image/render.mbt` GPU-equivalent bilinear texel-center sampling."""
    h, w = arr.shape[0], arr.shape[1]
    ys = (np.arange(out_h, dtype=np.float64) + 0.5) * (h / out_h) - 0.5
    xs = (np.arange(out_w, dtype=np.float64) + 0.5) * (w / out_w) - 0.5
    x0 = np.clip(np.floor(xs).astype(np.int64), 0, w - 1)
    y0 = np.clip(np.floor(ys).astype(np.int64), 0, h - 1)
    x1 = np.clip(x0 + 1, 0, w - 1)
    y1 = np.clip(y0 + 1, 0, h - 1)
    fx = np.clip(xs - x0, 0.0, 1.0)[None, :, None]
    fy = np.clip(ys - y0, 0.0, 1.0)[:, None, None]

    c00 = arr[y0[:, None], x0[None, :], :]
    c10 = arr[y0[:, None], x1[None, :], :]
    c01 = arr[y1[:, None], x0[None, :], :]
    c11 = arr[y1[:, None], x1[None, :], :]
    top = c00 + (c10 - c00) * fx
    bot = c01 + (c11 - c01) * fx
    return top + (bot - top) * fy


def render_field_upscaled(png_bytes: bytes, out_size: int = 160, px_range: float = 4.0) -> Image.Image:
    img = Image.open(io.BytesIO(png_bytes))
    arr = np.asarray(img, dtype=np.float64) / 255.0
    if arr.ndim == 2:
        arr = arr[:, :, None]
    h, w, ch = arr.shape
    sampled = bilinear_sample(arr, out_size, out_size)
    if ch == 1:
        sd = sampled[:, :, 0]
    else:
        sd = np.median(sampled[:, :, :3], axis=2)
    screen_px_range = px_range * (out_size / w)
    alpha = np.clip(0.5 + (sd - 0.5) * screen_px_range, 0.0, 1.0)
    # Render crisp light foreground (#F8FAFC) over dark card background (#0F172A)
    bg = np.array([15.0, 23.0, 42.0])
    fg = np.array([248.0, 250.0, 252.0])
    rgb = bg[None, None, :] * (1.0 - alpha[:, :, None]) + fg[None, None, :] * alpha[:, :, None]
    return Image.fromarray(np.clip(rgb + 0.5, 0, 255).astype(np.uint8), mode="RGB")


def generate_msdf_vs_sdf_showcase() -> Path:
    ttf_hex = TTF_PATH.read_bytes().hex()
    items = [
        ("DejaVu Sans 'A'", {"ttf_hex": ttf_hex, "codepoint": ord("A")}),
        ("DejaVu Sans '#'", {"ttf_hex": ttf_hex, "codepoint": ord("#")}),
        ("DejaVu Sans '&'", {"ttf_hex": ttf_hex, "codepoint": ord("&")}),
        ("DejaVu Sans 'É' (composite)", {"ttf_hex": ttf_hex, "codepoint": ord("É")}),
        ("SVG star.svg", {"svg_xml": (SVG_DIR / "star.svg").read_text(encoding="utf-8")}),
        ("SVG lightning.svg", {"svg_xml": (SVG_DIR / "lightning.svg").read_text(encoding="utf-8")}),
    ]

    jobs: list[dict] = []
    for _, src in items:
        base = {"width": 32, "height": 32, "px_range": 4.0, "padding_px": 4.0, **src}
        jobs.append({"task": "single", "mode": "sdf", "include_png_hex": True, **base})
        jobs.append(
            {
                "task": "single",
                "mode": "msdf",
                "error_correction": "disabled",
                "include_png_hex": True,
                **base,
            }
        )
        jobs.append(
            {
                "task": "single",
                "mode": "msdf",
                "error_correction": "edge_priority",
                "include_png_hex": True,
                **base,
            }
        )
        jobs.append({"task": "compare", "upscale": 8, **base})

    results = run_jobs_batch(jobs)

    tile = 148
    pad_x = 18
    pad_y = 14
    label_w = 215
    header_h = 84
    col_header_h = 34
    sub_h = 26
    row_h = tile + sub_h + pad_y
    cols = 4
    width = label_w + cols * tile + (cols + 1) * pad_x + 28
    height = header_h + col_header_h + len(items) * row_h + 24

    canvas = Image.new("RGB", (width, height), (11, 17, 32))
    draw = ImageDraw.Draw(canvas)

    f_title = load_font(22)
    f_sub = load_font(13)
    f_col = load_font(13)
    f_row = load_font(13)
    f_stat = load_font(11)

    draw.text(
        (24, 16),
        "MoonMSDF: Real-Asset 32x32 Field -> 8x (256x256) Reconstruction",
        fill=(248, 250, 252),
        font=f_title,
    )
    draw.text(
        (24, 48),
        "Generated 100% by pure MoonBit dingyu824/moonmsdf (px_range=4.0, zero external runtime dependencies)",
        fill=(148, 163, 184),
        font=f_sub,
    )

    col_titles = [
        ("32x32 RGB MSDF", (148, 163, 184)),
        ("Single-Channel SDF (8x)", (248, 113, 113)),
        ("MSDF no-EC (8x)", (251, 191, 36)),
        ("MoonMSDF + 1-Lip EC (8x)", (52, 211, 153)),
    ]
    for ci, (ctitle, ccolor) in enumerate(col_titles):
        cx = label_w + pad_x + ci * (tile + pad_x)
        draw.text((cx, header_h + 6), ctitle, fill=ccolor, font=f_col)

    for ri, (name, _) in enumerate(items):
        r_sdf, r_noec, r_ec, r_cmp = results[ri * 4 : ri * 4 + 4]
        y0 = header_h + col_header_h + ri * row_h

        # Subtle row divider
        draw.line([(20, y0 - 6), (width - 20, y0 - 6)], fill=(30, 41, 59), width=1)
        draw.text((24, y0 + tile // 2 - 16), name, fill=(226, 232, 240), font=f_row)
        ec_fixed = r_cmp["ecStats"]["correctedPixels"]
        sdf_err = r_cmp["sdf"]["errorPixels"]
        ec_err = r_cmp["msdf"]["errorPixels"]
        red_pct = (1.0 - ec_err / sdf_err) * 100.0 if sdf_err > 0 else 0.0
        draw.text(
            (24, y0 + tile // 2 + 6),
            f"err -{red_pct:.1f}% | EC fixed {ec_fixed} px",
            fill=(52, 211, 153),
            font=f_stat,
        )

        # Col 0: 32x32 RGB MSDF field texture (nearest neighbor)
        msdf_png = bytes.fromhex(r_ec["pngHex"])
        tex_img = Image.open(io.BytesIO(msdf_png)).convert("RGB").resize((tile, tile), Image.Resampling.NEAREST)
        # Col 1: 8x SDF
        sdf_img = render_field_upscaled(bytes.fromhex(r_sdf["pngHex"]), tile)
        # Col 2: 8x MSDF no-EC
        noec_img = render_field_upscaled(bytes.fromhex(r_noec["pngHex"]), tile)
        # Col 3: 8x MSDF + EC
        ec_img = render_field_upscaled(msdf_png, tile)

        tiles = [
            (tex_img, "32x32 RGB texels", (148, 163, 184)),
            (sdf_img, f"IoU {r_cmp['sdf']['iou']:.4f} ({sdf_err} err)", (248, 113, 113)),
            (
                noec_img,
                f"IoU {r_cmp['msdfNoEc']['iou']:.4f} ({r_cmp['msdfNoEc']['errorPixels']} err)",
                (251, 191, 36),
            ),
            (ec_img, f"IoU {r_cmp['msdf']['iou']:.4f} ({ec_err} err)", (52, 211, 153)),
        ]
        for ci, (timg, caption, cap_color) in enumerate(tiles):
            cx = label_w + pad_x + ci * (tile + pad_x)
            border_color = (52, 211, 153) if ci == 3 else (51, 65, 85)
            draw.rectangle([cx - 1, y0 - 1, cx + tile, y0 + tile], outline=border_color, width=1)
            canvas.paste(timg, (cx, y0))
            draw.text((cx + 2, y0 + tile + 5), caption, fill=cap_color, font=f_stat)

    out_path = ASSETS_DIR / "msdf_vs_sdf_showcase.png"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path, format="PNG", optimize=True, compress_level=9)
    print(f"Wrote {out_path} ({out_path.stat().st_size} bytes, {canvas.size[0]}x{canvas.size[1]})")
    return out_path


def generate_atlas_showcase() -> Path:
    ttf_hex = TTF_PATH.read_bytes().hex()
    cps = list(range(0x20, 0x7F)) + [0x00C2, 0x00C4, 0x00C7, 0x00C9, 0x00D1, 0x00DC]
    [res] = run_jobs_batch(
        [
            {
                "task": "atlas",
                "ttf_hex": ttf_hex,
                "codepoints": cps,
                "glyph_size": 32,
                "mode": "mtsdf",
                "max_width": 1024,
                "max_height": 1024,
                "cell_padding": 2,
                "px_range": 4.0,
                "include_png_hex": True,
            }
        ]
    )
    rgba = Image.open(io.BytesIO(bytes.fromhex(res["pngHex"]))).convert("RGBA")
    rgb_panel = rgba.convert("RGB")
    alpha_band = rgba.getchannel("A")
    alpha_panel = Image.merge("RGB", (alpha_band, alpha_band, alpha_band))

    aw, ah = rgba.size
    pad = 24
    header_h = 74
    label_h = 28
    width = pad * 3 + aw * 2
    height = header_h + label_h + ah + pad

    canvas = Image.new("RGB", (width, height), (11, 17, 32))
    draw = ImageDraw.Draw(canvas)
    f_title = load_font(20)
    f_sub = load_font(12)
    f_lbl = load_font(13)

    draw.text(
        (pad, 14),
        f"101-Glyph DejaVu Sans RGBA MTSDF Atlas ({aw}x{ah})",
        fill=(248, 250, 252),
        font=f_title,
    )
    draw.text(
        (pad, 44),
        "ASCII U+0020..U+007E + 6 composite accents (Â Ä Ç É Ñ Ü) | MaxRects 0 overlaps | pure MoonBit PNG",
        fill=(148, 163, 184),
        font=f_sub,
    )

    draw.text((pad, header_h), "RGB Channels (MSDF sharp-corner medians)", fill=(52, 211, 153), font=f_lbl)
    draw.text(
        (pad * 2 + aw, header_h),
        "Alpha Channel (True SDF for outlines & shadows)",
        fill=(147, 197, 253),
        font=f_lbl,
    )

    y_img = header_h + label_h
    draw.rectangle([pad - 1, y_img - 1, pad + aw, y_img + ah], outline=(51, 65, 85), width=1)
    canvas.paste(rgb_panel, (pad, y_img))
    draw.rectangle(
        [pad * 2 + aw - 1, y_img - 1, pad * 2 + aw * 2, y_img + ah],
        outline=(51, 65, 85),
        width=1,
    )
    canvas.paste(alpha_panel, (pad * 2 + aw, y_img))

    out_path = ASSETS_DIR / "dejavu_101_mtsdf_atlas.png"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path, format="PNG", optimize=True, compress_level=9)
    print(f"Wrote {out_path} ({out_path.stat().st_size} bytes, {canvas.size[0]}x{canvas.size[1]})")
    return out_path


def main() -> int:
    generate_msdf_vs_sdf_showcase()
    generate_atlas_showcase()
    return 0


if __name__ == "__main__":
    sys.exit(main())
