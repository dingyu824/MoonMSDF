#!/usr/bin/env python3
"""Independent M1 verification harness for MoonMSDF.

Checks:
1. Toolchain formatting, .mbti interface cleanliness, and multi-target tests (js, wasm-gc, native).
2. Byte-for-byte identical demo & PNG output across all three MoonBit targets.
3. Third-party PNG decoding via Pillow (PIL.Image) and independent CRC-32/zlib integrity check.
4. Independent analytical Python Euclidean signed distance cross-check against MTSDF Alpha channel.
5. Negative failure-injection check verifying corrupted PNG bytes are rejected.
6. Writes machine-readable verification evidence to docs/evidence/m1_vertical_slice.json.
"""

from __future__ import annotations

import hashlib
import io
import json
import math
import os
import struct
import subprocess
import sys
import zlib
from pathlib import Path
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent


def find_vcvars() -> Path | None:
    if os.name != "nt":
        return None
    if os.environ.get("VCINSTALLDIR"):
        return None
    vswhere = Path(os.environ.get("ProgramFiles(x86)", r"C:\Program Files (x86)")) / (
        r"Microsoft Visual Studio\Installer\vswhere.exe"
    )
    if vswhere.exists():
        res = subprocess.run(
            [str(vswhere), "-latest", "-products", "*", "-property", "installationPath"],
            capture_output=True,
            text=True,
        )
        if res.returncode == 0 and res.stdout.strip():
            cand = Path(res.stdout.strip()) / r"VC\Auxiliary\Build\vcvars64.bat"
            if cand.exists():
                return cand
    return None

# Sharp 5-point star in Y-up coordinates (mirror_y = 100.0 from viewBox="0 0 100 100")
STAR_SVG_POINTS = [
    (50.0, 5.0),
    (61.0, 38.0),
    (96.0, 38.0),
    (68.0, 59.0),
    (79.0, 93.0),
    (50.0, 72.0),
    (21.0, 93.0),
    (32.0, 59.0),
    (4.0, 38.0),
    (39.0, 38.0),
]
STAR_YUP_POINTS = [(x, 100.0 - y) for (x, y) in STAR_SVG_POINTS]


def run_cmd(cmd: list[str] | str, shell: bool = False) -> str:
    proc = subprocess.run(
        cmd,
        cwd=REPO_ROOT,
        shell=shell,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if proc.returncode != 0:
        raise RuntimeError(
            f"Command failed ({proc.returncode}): {cmd}\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
        )
    return proc.stdout


def run_native(command: str) -> str:
    vcvars = find_vcvars()
    if vcvars is not None:
        return run_cmd(f'call "{vcvars}" >nul && {command}', shell=True)
    return run_cmd(command, shell=True)


def point_to_segment_dist(px: float, py: float, ax: float, ay: float, bx: float, by: float) -> float:
    dx, dy = bx - ax, by - ay
    l2 = dx * dx + dy * dy
    if l2 == 0.0:
        return math.hypot(px - ax, py - ay)
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / l2))
    qx, qy = ax + t * dx, ay + t * dy
    return math.hypot(px - qx, py - qy)


def point_in_polygon(px: float, py: float, poly: list[tuple[float, float]]) -> bool:
    inside = False
    n = len(poly)
    for i in range(n):
        x1, y1 = poly[i]
        x2, y2 = poly[(i + 1) % n]
        if (y1 > py) != (y2 > py):
            x_int = x1 + (py - y1) * (x2 - x1) / (y2 - y1)
            if px < x_int:
                inside = not inside
    return inside


def independent_star_sdf(px: float, py: float) -> float:
    min_d = min(
        point_to_segment_dist(
            px,
            py,
            STAR_YUP_POINTS[i][0],
            STAR_YUP_POINTS[i][1],
            STAR_YUP_POINTS[(i + 1) % len(STAR_YUP_POINTS)][0],
            STAR_YUP_POINTS[(i + 1) % len(STAR_YUP_POINTS)][1],
        )
        for i in range(len(STAR_YUP_POINTS))
    )
    return min_d if point_in_polygon(px, py, STAR_YUP_POINTS) else -min_d


def verify_png_chunks(raw: bytes) -> dict:
    if raw[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("Invalid PNG magic signature")
    pos = 8
    chunks = []
    idat = bytearray()
    while pos < len(raw):
        length = struct.unpack(">I", raw[pos : pos + 4])[0]
        ctype = raw[pos + 4 : pos + 8]
        payload = raw[pos + 8 : pos + 8 + length]
        crc_stored = struct.unpack(">I", raw[pos + 8 + length : pos + 12 + length])[0]
        crc_calc = zlib.crc32(ctype + payload) & 0xFFFFFFFF
        if crc_stored != crc_calc:
            raise ValueError(f"CRC mismatch in chunk {ctype!r}: {crc_stored:#x} != {crc_calc:#x}")
        chunks.append(ctype.decode("ascii"))
        if ctype == b"IDAT":
            idat.extend(payload)
        pos += 12 + length
    if chunks[0] != "IHDR" or chunks[-1] != "IEND":
        raise ValueError(f"Unexpected PNG chunk sequence: {chunks}")
    decompressed = zlib.decompress(bytes(idat))
    return {"chunks": chunks, "raw_scanline_bytes": len(decompressed)}


def parse_demo_output(text: str) -> dict:
    metrics = {}
    proj = {}
    msdf_hex = ""
    mtsdf_hex = ""
    for line in text.splitlines():
        line = line.strip()
        if line.startswith("METRIC "):
            parts = line.split()
            name = parts[1]
            kv = dict(p.split("=", 1) for p in parts[2:])
            metrics[name] = {
                "sdf_iou": float(kv["sdf_iou"]),
                "sdf_err": int(kv["sdf_err"]),
                "msdf_iou": float(kv["msdf_iou"]),
                "msdf_err": int(kv["msdf_err"]),
                "ec_fixed": int(kv["ec_fixed"]),
            }
        elif line.startswith("PROJ "):
            proj = {k: float(v) for k, v in (p.split("=", 1) for p in line.split()[1:])}
        elif line.startswith("PNG_MSDF_HEX "):
            msdf_hex = line.split(" ", 1)[1]
        elif line.startswith("PNG_MTSDF_HEX "):
            mtsdf_hex = line.split(" ", 1)[1]
    return {"metrics": metrics, "proj": proj, "msdf_hex": msdf_hex, "mtsdf_hex": mtsdf_hex}


def main() -> int:
    print("[1/5] Checking format, .mbti interfaces, and tests across wasm, wasm-gc, js, native...")
    run_cmd(["moon", "fmt", "--check"])
    run_cmd(["moon", "test", "--target", "wasm", "--deny-warn"])
    run_cmd(["moon", "test", "--target", "wasm-gc", "--deny-warn"])
    run_cmd(["moon", "test", "--target", "js", "--deny-warn"])
    run_native("moon test --target native --deny-warn")

    print("[2/5] Running demo across all 4 targets and verifying byte-for-byte parity...")
    out_wasm_lin = run_cmd(["moon", "run", "cmd/main", "--target", "wasm"]).strip()
    out_js = run_cmd(["moon", "run", "cmd/main", "--target", "js"]).strip()
    out_wasm = run_cmd(["moon", "run", "cmd/main", "--target", "wasm-gc"]).strip()
    out_native = run_native("moon run cmd/main --target native").strip()
    assert out_js == out_wasm_lin, "JS and wasm demo outputs differ!"
    assert out_js == out_wasm, "JS and wasm-gc demo outputs differ!"
    assert out_js == out_native, "JS and native demo outputs differ!"
    parsed = parse_demo_output(out_js)

    print("[3/5] Verifying MSDF > SDF metrics on all sharp-corner shapes...")
    for name, m in parsed["metrics"].items():
        assert m["msdf_iou"] > 0.985, f"{name} MSDF IoU too low: {m['msdf_iou']}"
        assert m["msdf_iou"] >= m["sdf_iou"], f"{name} MSDF did not beat SDF: {m}"
        assert m["msdf_err"] <= m["sdf_err"], f"{name} MSDF err > SDF err: {m}"
        print(
            f"  - {name}: SDF IoU={m['sdf_iou']:.6f} (err={m['sdf_err']}) -> "
            f"MSDF IoU={m['msdf_iou']:.6f} (err={m['msdf_err']}, ec_fixed={m['ec_fixed']})"
        )

    print("[4/5] Verifying PNG streams via independent CRC/zlib + Pillow + analytical Python SDF...")
    msdf_png = bytes.fromhex(parsed["msdf_hex"])
    mtsdf_png = bytes.fromhex(parsed["mtsdf_hex"])
    msdf_meta = verify_png_chunks(msdf_png)
    mtsdf_meta = verify_png_chunks(mtsdf_png)

    img_msdf = Image.open(io.BytesIO(msdf_png))
    img_msdf.load()
    assert img_msdf.mode == "RGB" and img_msdf.size == (16, 16)

    img_mtsdf = Image.open(io.BytesIO(mtsdf_png))
    img_mtsdf.load()
    assert img_mtsdf.mode == "RGBA" and img_mtsdf.size == (16, 16)

    # Cross-check MTSDF Alpha channel (true SDF) against independent Python polygon SDF
    proj = parsed["proj"]
    range_w = proj["px_range"] / min(abs(proj["scale_x"]), abs(proj["scale_y"]))
    max_alpha_diff = 0.0
    for y in range(16):
        py = 16.0 - (y + 0.5)
        sy = py / proj["scale_y"] - proj["translate_y"] if "translate_y" in proj else py / proj["scale_y"] - proj["ty"]
        for x in range(16):
            px = x + 0.5
            sx = px / proj["scale_x"] - proj["tx"]
            ref_d = independent_star_sdf(sx, sy)
            ref_norm = max(0.0, min(1.0, 0.5 + ref_d / range_w))
            got_alpha = img_mtsdf.getpixel((x, y))[3] / 255.0
            diff = abs(ref_norm - got_alpha)
            if diff > max_alpha_diff:
                max_alpha_diff = diff
    print(f"  - Independent Python SDF vs MTSDF Alpha max abs diff: {max_alpha_diff:.6f} (limit <= 0.005)")
    assert max_alpha_diff <= 0.005, f"MTSDF Alpha deviated from independent Python SDF: {max_alpha_diff}"

    print("[5/5] Negative failure-injection check (corrupted PNG byte must fail verification)...")
    corrupted = bytearray(mtsdf_png)
    corrupted[len(corrupted) // 2] ^= 0xFF
    caught = False
    try:
        verify_png_chunks(bytes(corrupted))
    except ValueError:
        caught = True
    assert caught, "Negative test failed: corrupted PNG was not rejected!"
    print("  - Corrupted PNG rejected cleanly by CRC/zlib check.")

    evidence = {
        "milestone": "M1",
        "cross_target_exact_parity": True,
        "targets_verified": ["wasm", "wasm-gc", "js", "native"],
        "metrics_32x32_to_256x256": parsed["metrics"],
        "png_verification": {
            "msdf_16x16_rgb_sha256": hashlib.sha256(msdf_png).hexdigest(),
            "msdf_chunks": msdf_meta["chunks"],
            "mtsdf_16x16_rgba_sha256": hashlib.sha256(mtsdf_png).hexdigest(),
            "mtsdf_chunks": mtsdf_meta["chunks"],
            "pillow_decoded": True,
            "negative_crc_corruption_caught": caught,
        },
        "independent_python_sdf_cross_check": {
            "shape": "sharp_star",
            "grid": "16x16",
            "max_abs_alpha_diff": round(max_alpha_diff, 6),
            "tolerance": 0.005,
            "passed": True,
        },
    }
    ev_path = REPO_ROOT / "docs" / "evidence" / "m1_vertical_slice.json"
    ev_path.parent.mkdir(parents=True, exist_ok=True)
    ev_path.write_text(json.dumps(evidence, indent=2) + "\n", encoding="utf-8")
    print(f"Evidence written to {ev_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
