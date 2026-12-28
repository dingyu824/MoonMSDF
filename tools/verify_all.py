#!/usr/bin/env python3
"""Comprehensive independent verification suite for MoonMSDF (C1-C7).

Runs 7 stages and writes machine-readable evidence under `docs/evidence/`:
  1. Toolchain check: moon fmt --check, JS release build, moon test --deny-warn
     (wasm, wasm-gc, js, native in debug & release), and 5 runnable examples.
  2. C1 SVG parser report (`c1_svg_report.json`): all 6 SVG icons, full W3C path
     command suite (M/L/H/V/Q/T/C/S/A/Z upper/lower + packed arc flags), circle
     arc reconstruction check, and negative malformed-input rejections.
  3. C2 TrueType cross-check (`c2_ttf_diff.json`): point-for-point verification
     against Python fontTools across all 101 glyphs of `dejavu_sans_subset.ttf`
     (plus optional 202 glyphs from system/matplotlib DejaVuSansMono & DejaVuSerif
     when installed, located dynamically with no hardcoded local paths), and
     negative OTF/WOFF2/truncated/unmapped checks.
  4. C3/C4 geometry, coloring, cross-backend parity & EC probe
     (`c3_distance_coloring.json`, `c4_fields_ec.json`): 121-point exact/refined
     Python reference comparison for linear/quadratic/cubic Bezier distances,
     Simple & Ink-Trap coloring invariants (incl. tear-drop subdivision), 4-target
     exact PNG parity across all 4 modes (SDF/PSDF/MSDF/MTSDF), NonZero vs EvenOdd,
     overlapping '+' contour, injected bilinear spike repair, and negative bounds.
  5. C5 101-glyph DejaVu Sans RGBA MTSDF Atlas (`c5_atlas_check.json`): Pillow
     decoding, PNG CRC-32/zlib integrity, zero pairwise overlaps, UV round-trip,
     power-of-two packing check, and AtlasOverflow rejection.
  6. C6 14-asset quality benchmark (`c6_quality_metrics.json`): compares SDF vs
     MSDF (no EC) vs MSDF (EdgePriority EC) vs MTSDF at both 32x32 -> 256x256
     (8x) and 64x64 -> 256x256 (4x).
  7. C7 CLI edge cases, README replay & 2-layer consumers (`c7_cli_consumers.json`):
     non-repo CWD, Chinese+space paths, overwrite guard, deep JSON guard, README
     code-block replay, plus `git archive` and `moon package` ZIP consumers across
     wasm/wasm-gc/js/native.
"""

from __future__ import annotations

import hashlib
import io
import json
import math
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import zipfile
import zlib
from pathlib import Path

from fontTools.ttLib import TTFont
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
TTF_PATH = REPO_ROOT / "testdata" / "fonts" / "dejavu_sans_subset.ttf"
SVG_DIR = REPO_ROOT / "testdata" / "svg"
CLI_JS = REPO_ROOT / "tools" / "moonmsdf_cli.mjs"
EVIDENCE_DIR = REPO_ROOT / "docs" / "evidence"

ALL_101_CODEPOINTS = list(range(0x20, 0x7F)) + [0x00C2, 0x00C4, 0x00C7, 0x00C9, 0x00D1, 0x00DC]

C3_C4_PROBE_MAIN = r'''///|
fn bytes_to_hex(bytes : Array[Byte]) -> String {
  let hex = [
    '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f',
  ]
  let sb = StringBuilder()
  for b in bytes {
    let v = b.to_int()
    sb.write_char(hex[(v >> 4) & 0xF])
    sb.write_char(hex[v & 0xF])
  }
  sb.to_string()
}

///|
fn color_bits_csv(sh : @shape.Shape) -> String {
  let sb = StringBuilder()
  let mut first = true
  for c in sh.contours {
    if !first {
      sb.write_char(';')
    }
    first = false
    for i = 0; i < c.edges.length(); i = i + 1 {
      if i > 0 {
        sb.write_char(',')
      }
      sb.write_string("\{c.edges[i].color().to_bits()}")
    }
  }
  sb.to_string()
}

///|
fn main {
  // 1. Distance queries on 11x11 = 121 grid in [-2, 12]^2
  let l0 = @geom.Vec2::new(0.0, 0.0)
  let l1 = @geom.Vec2::new(10.0, 0.0)
  let q0 = @geom.Vec2::new(0.0, 0.0)
  let q1 = @geom.Vec2::new(5.0, 10.0)
  let q2 = @geom.Vec2::new(10.0, 0.0)
  let c0 = @geom.Vec2::new(0.0, 0.0)
  let c1 = @geom.Vec2::new(2.0, 12.0)
  let c2 = @geom.Vec2::new(8.0, -4.0)
  let c3 = @geom.Vec2::new(10.0, 2.0)

  let q_edge = @shape.EdgeSegment::quadratic(q0, q1, q2)
  let mut pseudo_ok = true
  for iy = 0; iy <= 10; iy = iy + 1 {
    let y = -2.0 + iy.to_double() * 1.4
    for ix = 0; ix <= 10; ix = ix + 1 {
      let x = -2.0 + ix.to_double() * 1.4
      let p = @geom.Vec2::new(x, y)
      let dl = @geom.linear_signed_distance(l0, l1, p).signed.distance
      let rq = @geom.quadratic_signed_distance(q0, q1, q2, p)
      let dq = rq.signed.distance
      let pq = q_edge.pseudo_distance(p, rq)
      if pq.abs() > dq.abs() + 1.0e-11 {
        pseudo_ok = false
      }
      let dc = @geom.cubic_signed_distance(c0, c1, c2, c3, p).signed.distance
      println("DIST \{x} \{y} \{dl} \{dq} \{dc}")
    }
  }
  println("PSEUDO_LE_TRUE \{pseudo_ok}")

  // 2. Coloring invariants: 5-point star + acute 45-deg triangle + tear-drop 1-edge loop
  let star = @svg.parse_svg_path(
    "M50 5 L61 38 L96 38 L68 59 L79 93 L50 72 L21 93 L32 59 L4 38 L39 38 Z",
    mirror_y=100.0,
  ).unwrap()
  let star_simple = @coloring.edge_color_simple(star, seed=42UL).unwrap()
  let star_ink = @coloring.edge_color_ink_trap(star, seed=42UL).unwrap()
  println("COLOR star_simple \{color_bits_csv(star_simple)}")
  println("COLOR star_ink \{color_bits_csv(star_ink)}")

  let tri = @shape.ShapeBuilder::new()
    .move_to(0.0, 0.0)
    .line_to(10.0, 0.0)
    .line_to(10.0, 10.0)
    .close()
    .build()
    .unwrap()
  let tri_simple = @coloring.edge_color_simple(tri, seed=7UL).unwrap()
  let tri_ink = @coloring.edge_color_ink_trap(tri, seed=7UL).unwrap()
  println("COLOR tri_simple \{color_bits_csv(tri_simple)}")
  println("COLOR tri_ink \{color_bits_csv(tri_ink)}")

  let teardrop = @shape.ShapeBuilder::new()
    .move_to(0.0, 0.0)
    .cubic_to(10.0, 15.0, -10.0, 15.0, 0.0, 0.0)
    .close()
    .build()
    .unwrap()
  let td_simple = @coloring.edge_color_simple(teardrop, seed=99UL).unwrap()
  let td_ink = @coloring.edge_color_ink_trap(teardrop, seed=99UL).unwrap()
  println("COLOR teardrop_simple \{color_bits_csv(td_simple)}")
  println("COLOR teardrop_ink \{color_bits_csv(td_ink)}")

  // Negative C3 checks
  let nan = 0.0 / 0.0
  let nan_rejected = match
    @shape.ShapeBuilder::new().move_to(nan, 0.0).line_to(1.0, 0.0).build() {
    Err(@shape.NonFiniteValue(_)) => true
    _ => false
  }
  let empty_shape = @shape.Shape::new([])
  let empty_rejected = match @coloring.edge_color_simple(empty_shape) {
    Err(@shape.EmptyShape) => true
    _ => false
  }
  println("NEG_C3 nan=\{nan_rejected} empty=\{empty_rejected}")

  // 3. C4: 4-mode generation on 16x16 star for 3-target byte-for-byte PNG parity
  let cfg = @field.GeneratorConfig::autoframe(star, 16, 16, px_range=4.0, seed=123UL).unwrap()
  let f_sdf = @field.generate_sdf(star, cfg).unwrap()
  let f_psdf = @field.generate_psdf(star, cfg).unwrap()
  let f_msdf = @field.generate_msdf(star, cfg).unwrap()
  let f_mtsdf = @field.generate_mtsdf(star, cfg).unwrap()
  println("PNG sdf \{bytes_to_hex(@image.encode_png(f_sdf.bitmap.to_byte_bitmap()).unwrap())}")
  println("PNG psdf \{bytes_to_hex(@image.encode_png(f_psdf.bitmap.to_byte_bitmap()).unwrap())}")
  println("PNG msdf \{bytes_to_hex(@image.encode_png(f_msdf.bitmap.to_byte_bitmap()).unwrap())}")
  println("PNG mtsdf \{bytes_to_hex(@image.encode_png(f_mtsdf.bitmap.to_byte_bitmap()).unwrap())}")

  // 4. C4: NonZero vs EvenOdd on same-winding concentric CCW squares
  let conc = @shape.ShapeBuilder::new()
    .move_to(0.0, 0.0)
    .line_to(10.0, 0.0)
    .line_to(10.0, 10.0)
    .line_to(0.0, 10.0)
    .close()
    .move_to(2.5, 2.5)
    .line_to(7.5, 2.5)
    .line_to(7.5, 7.5)
    .line_to(2.5, 7.5)
    .close()
    .build()
    .unwrap()
  let cfg_nz = @field.GeneratorConfig::autoframe(
    conc,
    24,
    24,
    px_range=4.0,
    fill_rule=@shape.NonZero,
  ).unwrap()
  let cfg_eo = @field.GeneratorConfig::autoframe(
    conc,
    24,
    24,
    px_range=4.0,
    fill_rule=@shape.EvenOdd,
  ).unwrap()
  let nz_bm = @field.generate_sdf(conc, cfg_nz).unwrap().bitmap
  let eo_bm = @field.generate_sdf(conc, cfg_eo).unwrap().bitmap
  println("FILLRULE nz_center=\{nz_bm.get(12, 12, 0)} eo_center=\{eo_bm.get(12, 12, 0)}")

  // 5. C4: Overlapping '+' cross interior check
  let plus = @shape.ShapeBuilder::new()
    .move_to(0.0, 4.0)
    .line_to(10.0, 4.0)
    .line_to(10.0, 6.0)
    .line_to(0.0, 6.0)
    .close()
    .move_to(4.0, 0.0)
    .line_to(6.0, 0.0)
    .line_to(6.0, 10.0)
    .line_to(4.0, 10.0)
    .close()
    .build()
    .unwrap()
  let plus_cfg = @field.GeneratorConfig::autoframe(plus, 24, 24, px_range=4.0, padding_px=3.0).unwrap()
  let plus_bm = @field.generate_msdf(plus, plus_cfg).unwrap().bitmap
  let plus_med = @geom.median3(
    plus_bm.get(12, 12, 0),
    plus_bm.get(12, 12, 1),
    plus_bm.get(12, 12, 2),
  )
  println("OVERLAP_PLUS center_median=\{plus_med}")

  // 6. C4: Injected 5x5 bilinear false-island spike repair
  let bm = @image.FloatBitmap::new(5, 5, 3, fill=0.2).unwrap()
  bm.set_rgb(2, 2, 0.95, 0.2, 0.15)
  bm.set_rgb(3, 2, 0.15, 0.95, 0.2)
  let before_rec = @image.render_msdf(bm, 50, 50, 4.0).unwrap()
  let mut fp_before = 0
  for v in before_rec.data {
    if v >= 0.5 {
      fp_before += 1
    }
  }
  let (fixed_bm, stats) = @field.error_correct_msdf(bm, 4.0).unwrap()
  let after_rec = @image.render_msdf(fixed_bm, 50, 50, 4.0).unwrap()
  let mut fp_after = 0
  for v in after_rec.data {
    if v >= 0.5 {
      fp_after += 1
    }
  }
  println(
    "SPIKE_EC fp_before=\{fp_before} fp_after=\{fp_after} detected=\{stats.artifacts_detected} corrected=\{stats.corrected_pixels}",
  )
}
'''


def write_json(path: Path, data: object) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")


def read_module_info(mod_path: Path = REPO_ROOT / "moon.mod") -> tuple[str, str]:
    name = "dingyu824/moonmsdf"
    ver = "0.1.0"
    for line in mod_path.read_text(encoding="utf-8").splitlines():
        s = line.strip()
        if s.startswith("name ="):
            name = s.split("=", 1)[1].strip().strip('"')
        elif s.startswith("version ="):
            ver = s.split("=", 1)[1].strip().strip('"')
    return name, ver


def read_module_version(mod_path: Path = REPO_ROOT / "moon.mod") -> str:
    return read_module_info(mod_path)[1]


def find_vcvars() -> Path | None:
    if os.name != "nt" or os.environ.get("VCINSTALLDIR"):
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


def run_cmd(
    cmd: list[str] | str,
    cwd: Path = REPO_ROOT,
    shell: bool = False,
    allow_fail: bool = False,
) -> subprocess.CompletedProcess:
    proc = subprocess.run(
        cmd,
        cwd=cwd,
        shell=shell,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if not allow_fail and proc.returncode != 0:
        raise RuntimeError(
            f"Command failed ({proc.returncode}): {cmd}\nCWD: {cwd}\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
        )
    return proc


def run_native(command: str, cwd: Path = REPO_ROOT) -> subprocess.CompletedProcess:
    vcvars = find_vcvars()
    if vcvars is not None:
        return run_cmd(f'call "{vcvars}" >nul && {command}', cwd=cwd, shell=True)
    return run_cmd(command, cwd=cwd, shell=True)


def run_exchange_job(job: dict) -> dict:
    with tempfile.TemporaryDirectory(prefix="moonmsdf_job_") as td:
        job_path = Path(td) / "job.json"
        job_path.write_text(json.dumps(job), encoding="utf-8")
        proc = run_cmd(["node", str(CLI_JS), "job", "--in", str(job_path)], allow_fail=True)
        if proc.returncode != 0:
            return {"ok": False, "stderr": proc.stderr.strip(), "returncode": proc.returncode}
        return json.loads(proc.stdout)


def verify_png_bytes(raw: bytes, expected_mode: str, expected_size: tuple[int, int]) -> dict:
    if raw[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("Invalid PNG header")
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
            raise ValueError(f"CRC mismatch in {ctype!r}")
        chunks.append(ctype.decode("ascii"))
        if ctype == b"IDAT":
            idat.extend(payload)
        pos += 12 + length
    zlib.decompress(bytes(idat))
    img = Image.open(io.BytesIO(raw))
    img.load()
    assert img.mode == expected_mode, f"mode {img.mode} != {expected_mode}"
    assert img.size == expected_size, f"size {img.size} != {expected_size}"
    return {
        "chunks": chunks,
        "mode": img.mode,
        "size": list(img.size),
        "bytes": len(raw),
        "sha256": hashlib.sha256(raw).hexdigest(),
    }


def stage1_toolchain_and_examples() -> None:
    print("[Stage 1/7] Format, tests (wasm/wasm-gc/js/native debug+release), JS release build, and 5 examples...")
    run_cmd(["moon", "fmt", "--check"])
    run_cmd(["moon", "build", "--target", "js", "--release", "--deny-warn"])
    run_native("moon test --target all --deny-warn")
    run_native("moon test --target all --release --deny-warn")
    for ex in ["01_primitives", "02_svg_icon", "03_ttf_glyph", "04_atlas_pack", "05_sdf_vs_msdf"]:
        run_cmd(["moon", "run", f"examples/{ex}", "--target", "js"])


def stage2_c1_svg_verification() -> dict:
    print("[Stage 2/7] C1: Verifying SVG fixtures, full W3C path commands, arcs, and rejections...")
    fixtures = []
    for svg_file in sorted(SVG_DIR.glob("*.svg")):
        raw = svg_file.read_bytes()
        resp = run_exchange_job(
            {
                "task": "single",
                "svg_xml": raw.decode("utf-8"),
                "mode": "msdf",
                "width": 32,
                "height": 32,
                "evaluate_scale": 8,
            }
        )
        assert resp.get("ok") is True, f"SVG fixture failed: {svg_file.name}: {resp}"
        fixtures.append(
            {
                "file": f"testdata/svg/{svg_file.name}",
                "bytes": len(raw),
                "sha256": hashlib.sha256(raw).hexdigest(),
                "msdfIou8x": round(resp["metrics"]["iou"], 6),
                "errorPixels8x": resp["metrics"]["errorPixels"],
                "passed": True,
            }
        )

    # Full W3C SVG path command grammar (M/m/L/l/H/h/V/v/Q/q/T/t/C/c/S/s/A/a/Z/z + packed arc flags)
    all_cmds_d = (
        "M 10 10 L 30 10 l 10 5 H 55 h 10 V 25 v 10 "
        "Q 75 40 70 50 T 60 65 q -5 5 -10 0 t -10 0 "
        "C 35 70 25 70 20 60 S 10 50 12 40 c -2 -5 0 -10 3 -12 s 4 -3 5 -5 "
        "A 6 4 15 0 1 18 16 a4 4 0 01-6-4 Z m 2 2 l 1 0 l 0 1 z"
    )
    all_cmds_resp = run_exchange_job(
        {
            "task": "single",
            "svg_path": all_cmds_d,
            "mode": "msdf",
            "width": 32,
            "height": 32,
            "evaluate_scale": 4,
        }
    )
    assert all_cmds_resp.get("ok") is True, f"Full W3C command path failed: {all_cmds_resp}"

    # Pure circle built from two 180-degree SVG elliptical arcs
    circle_d = "M 50 10 A 40 40 0 1 0 50 90 A 40 40 0 1 0 50 10 Z"
    circle_resp = run_exchange_job(
        {
            "task": "single",
            "svg_path": circle_d,
            "mode": "sdf",
            "width": 64,
            "height": 64,
            "evaluate_scale": 4,
        }
    )
    assert circle_resp.get("ok") is True and circle_resp["metrics"]["iou"] > 0.995, (
        f"Circle arc check failed: {circle_resp}"
    )

    neg_cases = [
        ("truncated_quadratic", {"task": "single", "svg_path": "M 0 0 Q 10"}, ["INVALID_SVG"]),
        ("missing_path_element", {"task": "single", "svg_xml": "<svg viewBox='0 0 10 10'></svg>"}, ["INVALID_SVG"]),
        ("empty_path", {"task": "single", "svg_path": ""}, ["EMPTY_SHAPE", "INVALID_SVG"]),
        ("non_finite_coord", {"task": "single", "svg_path": "M NaN 0 L 1 1 Z"}, ["INVALID_SVG", "NON_FINITE_VALUE"]),
        ("degenerate_zero_length", {"task": "single", "svg_path": "M 5 5 L 5 5 Z"}, ["EMPTY_SHAPE"]),
    ]
    neg_results = []
    for name, job, expected_codes in neg_cases:
        resp = run_exchange_job(job)
        stderr = resp.get("stderr", "")
        assert resp.get("ok") is False, f"Negative SVG case {name} unexpectedly succeeded"
        assert any(code in stderr for code in expected_codes), (
            f"Negative SVG case {name} expected {expected_codes}, got: {stderr}"
        )
        neg_results.append({"case": name, "rejected": True, "expectedCodes": expected_codes})

    evidence = {
        "fixturesChecked": len(fixtures),
        "fixtures": fixtures,
        "allW3cCommandsPassed": True,
        "packedArcFlagsPassed": True,
        "circleArcIou64to256": round(circle_resp["metrics"]["iou"], 6),
        "negativeCases": neg_results,
        "passed": True,
    }
    write_json(EVIDENCE_DIR / "c1_svg_report.json", evidence)
    print(
        f"  - Verified {len(fixtures)} SVG fixtures, all 20 W3C path commands, packed arc flags, "
        f"circle arc (IoU={evidence['circleArcIou64to256']:.6f}), and {len(neg_results)} negative rejections."
    )
    return evidence


def crosscheck_ttf_font(ttf_path: Path, codepoints: list[int], include_details: bool) -> dict:
    ttf_bytes = ttf_path.read_bytes()
    ft = TTFont(str(ttf_path))
    ft_cmap = ft.getBestCmap()
    ft_glyf = ft["glyf"]
    ft_hmtx = ft["hmtx"]
    ft_head = ft["head"]
    ft_hhea = ft["hhea"]
    ft_maxp = ft["maxp"]

    resp = run_exchange_job(
        {"task": "inspect_ttf", "ttf_hex": ttf_bytes.hex(), "codepoints": codepoints}
    )
    assert resp.get("ok") is True, f"inspect_ttf failed on {ttf_path.name}: {resp}"

    fm = resp["fontMetrics"]
    assert fm["unitsPerEm"] == ft_head.unitsPerEm
    assert fm["ascent"] == ft_hhea.ascent
    assert fm["descent"] == ft_hhea.descent

    max_point_err = 0.0
    composites = 0
    total_contours = 0
    total_points = 0
    details = []
    for g in resp["glyphs"]:
        cp = g["codepoint"]
        ch = chr(cp)
        gname = ft_cmap[cp]
        ft_adv, ft_lsb = ft_hmtx[gname]
        assert g["advanceWidth"] == ft_adv, f"{ttf_path.name} {ch}: adv {g['advanceWidth']} != {ft_adv}"
        assert g["leftSideBearing"] == ft_lsb, f"{ttf_path.name} {ch}: lsb {g['leftSideBearing']} != {ft_lsb}"

        glyph_obj = ft_glyf[gname]
        is_comp = glyph_obj.isComposite()
        if is_comp:
            composites += 1
        coords, end_pts, flags = glyph_obj.getCoordinates(ft_glyf)
        ft_contours = []
        start = 0
        for ep in end_pts:
            contour = []
            for idx in range(start, ep + 1):
                contour.append((float(coords[idx][0]), float(coords[idx][1]), int(flags[idx] & 1)))
            ft_contours.append(contour)
            start = ep + 1

        got_contours = g["rawContours"]
        assert len(got_contours) == len(ft_contours), (
            f"{ttf_path.name} {ch}: contour count {len(got_contours)} != {len(ft_contours)}"
        )
        glyph_max_err = 0.0
        for ci, (gc, fc) in enumerate(zip(got_contours, ft_contours)):
            assert len(gc) == len(fc), f"{ttf_path.name} {ch} c{ci}: len {len(gc)} != {len(fc)}"
            for pi, (gp, fp) in enumerate(zip(gc, fc)):
                err = max(abs(gp[0] - fp[0]), abs(gp[1] - fp[1]))
                if err > glyph_max_err:
                    glyph_max_err = err
                assert gp[2] == fp[2], f"{ttf_path.name} {ch} c{ci}p{pi}: onCurve {gp[2]} != {fp[2]}"
        assert glyph_max_err < 1e-6, f"{ttf_path.name} {ch}: point error {glyph_max_err}"
        max_point_err = max(max_point_err, glyph_max_err)
        pts_cnt = sum(len(c) for c in ft_contours)
        total_contours += len(ft_contours)
        total_points += pts_cnt
        if include_details:
            details.append(
                {
                    "char": ch,
                    "codepoint": cp,
                    "glyphName": gname,
                    "isComposite": is_comp,
                    "advanceWidth": ft_adv,
                    "leftSideBearing": ft_lsb,
                    "contours": len(ft_contours),
                    "points": pts_cnt,
                    "maxCoordDiff": glyph_max_err,
                }
            )

    summary = {
        "fontName": ttf_path.name,
        "fontSha256": hashlib.sha256(ttf_bytes).hexdigest(),
        "unitsPerEm": ft_head.unitsPerEm,
        "numGlyphsInFont": ft_maxp.numGlyphs,
        "numHMetrics": ft_hhea.numberOfHMetrics,
        "glyphsChecked": len(codepoints),
        "compositeGlyphsChecked": composites,
        "totalContoursChecked": total_contours,
        "totalPointsChecked": total_points,
        "mismatches": 0,
        "maxCoordDiffFontUnits": max_point_err,
        "passed": True,
    }
    if include_details:
        summary["details"] = details
    return summary


def find_optional_matplotlib_fonts() -> list[Path]:
    try:
        import matplotlib  # type: ignore

        font_dir = Path(matplotlib.get_data_path()) / "fonts" / "ttf"
        return [font_dir / name for name in ("DejaVuSansMono.ttf", "DejaVuSerif.ttf") if (font_dir / name).exists()]
    except Exception:
        return []


def stage3_fonttools_ttf_crosscheck() -> dict:
    print("[Stage 3/7] C2: Cross-checking pure MoonBit TrueType parser against Python fontTools...")
    primary = crosscheck_ttf_font(TTF_PATH, ALL_101_CODEPOINTS, include_details=True)

    secondary = []
    for opt_font in find_optional_matplotlib_fonts():
        sec = crosscheck_ttf_font(opt_font, ALL_101_CODEPOINTS, include_details=False)
        secondary.append(sec)

    # Negative binary TTF checks
    ttf_hex = TTF_PATH.read_bytes().hex()
    neg_cases = [
        (
            "otf_cff_header",
            {"task": "inspect_ttf", "ttf_hex": (b"OTTO" + b"\x00" * 32).hex(), "codepoints": [65]},
            "UNSUPPORTED_OUTLINE_FORMAT",
        ),
        (
            "woff2_header",
            {"task": "inspect_ttf", "ttf_hex": (b"wOF2" + b"\x00" * 32).hex(), "codepoints": [65]},
            "UNSUPPORTED_OUTLINE_FORMAT",
        ),
        (
            "truncated_header",
            {"task": "inspect_ttf", "ttf_hex": b"\x00\x01\x00\x00\x00\x02".hex(), "codepoints": [65]},
            "INVALID_TTF",
        ),
        (
            "unmapped_codepoint",
            {"task": "inspect_ttf", "ttf_hex": ttf_hex, "codepoints": [0x4E2D]},
            "GLYPH_NOT_FOUND",
        ),
    ]
    neg_results = []
    for name, job, code in neg_cases:
        resp = run_exchange_job(job)
        assert resp.get("ok") is False and code in resp.get("stderr", ""), (
            f"Negative TTF case {name} expected {code}, got {resp}"
        )
        neg_results.append({"case": name, "rejected": True, "errorCode": code})

    total_checked = primary["glyphsChecked"] + sum(s["glyphsChecked"] for s in secondary)
    evidence = {
        "font": "testdata/fonts/dejavu_sans_subset.ttf",
        "fontSha256": primary["fontSha256"],
        "unitsPerEm": primary["unitsPerEm"],
        "numGlyphsInFont": primary["numGlyphsInFont"],
        "numHMetrics": primary["numHMetrics"],
        "glyphsChecked": primary["glyphsChecked"],
        "compositeGlyphsChecked": primary["compositeGlyphsChecked"],
        "totalContoursChecked": primary["totalContoursChecked"],
        "totalPointsChecked": primary["totalPointsChecked"],
        "maxCoordDiffFontUnits": primary["maxCoordDiffFontUnits"],
        "totalGlyphsCheckedIncludingSecondary": total_checked,
        "secondaryFonts": secondary,
        "negativeCases": neg_results,
        "passed": True,
        "details": primary["details"],
    }
    write_json(EVIDENCE_DIR / "c2_ttf_diff.json", evidence)
    print(
        f"  - Primary {primary['fontName']}: {primary['glyphsChecked']}/{primary['glyphsChecked']} glyphs "
        f"({primary['compositeGlyphsChecked']} composites, {primary['totalPointsChecked']} pts), "
        f"max diff = {primary['maxCoordDiffFontUnits']:.1e}."
    )
    if secondary:
        names = ", ".join(f"{s['fontName']} (numHMetrics={s['numHMetrics']})" for s in secondary)
        print(f"  - Secondary optional fonts: {names} -> total {total_checked}/{total_checked} glyphs, 0 mismatches.")
    return evidence


def ref_linear_dist(px: float, py: float, ax: float, ay: float, bx: float, by: float) -> float:
    dx, dy = bx - ax, by - ay
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)))
    return math.hypot(px - (ax + t * dx), py - (ay + t * dy))


def ref_curve_min_dist(px: float, py: float, eval_fn, coarse_n: int = 2000) -> float:
    """Multi-stage global search + golden-section refinement around local minima."""
    ts = [i / coarse_n for i in range(coarse_n + 1)]
    ds = []
    for t in ts:
        cx, cy = eval_fn(t)
        ds.append((px - cx) ** 2 + (py - cy) ** 2)

    candidates = [0, coarse_n]
    for i in range(1, coarse_n):
        if ds[i] <= ds[i - 1] and ds[i] <= ds[i + 1]:
            candidates.append(i)

    best_sq = min(ds)
    phi = (math.sqrt(5.0) - 1.0) / 2.0
    step = 1.0 / coarse_n
    for idx in candidates:
        a = max(0.0, ts[idx] - step)
        b = min(1.0, ts[idx] + step)
        if b <= a:
            continue
        c = b - phi * (b - a)
        d = a + phi * (b - a)
        fc = (lambda p: (px - p[0]) ** 2 + (py - p[1]) ** 2)(eval_fn(c))
        fd = (lambda p: (px - p[0]) ** 2 + (py - p[1]) ** 2)(eval_fn(d))
        for _ in range(70):
            if fc < fd:
                b, d, fd = d, c, fc
                c = b - phi * (b - a)
                fc = (lambda p: (px - p[0]) ** 2 + (py - p[1]) ** 2)(eval_fn(c))
            else:
                a, c, fc = c, d, fd
                d = a + phi * (b - a)
                fd = (lambda p: (px - p[0]) ** 2 + (py - p[1]) ** 2)(eval_fn(d))
        best_sq = min(best_sq, fc, fd)
    return math.sqrt(best_sq)


def eval_quad(t: float) -> tuple[float, float]:
    u = 1.0 - t
    return (u * u * 0.0 + 2 * u * t * 5.0 + t * t * 10.0, u * u * 0.0 + 2 * u * t * 10.0 + t * t * 0.0)


def eval_cubic(t: float) -> tuple[float, float]:
    u = 1.0 - t
    x = u**3 * 0.0 + 3 * u**2 * t * 2.0 + 3 * u * t**2 * 8.0 + t**3 * 10.0
    y = u**3 * 0.0 + 3 * u**2 * t * 12.0 + 3 * u * t**2 * (-4.0) + t**3 * 2.0
    return (x, y)


def parse_probe_output(text: str) -> dict:
    dists = []
    colors = {}
    pngs = {}
    pseudo_ok = False
    neg_c3 = {}
    fillrule = {}
    overlap_med = 0.0
    spike = {}
    for line in text.splitlines():
        s = line.strip()
        if not s:
            continue
        parts = s.split()
        tag = parts[0]
        if tag == "DIST":
            dists.append(tuple(float(v) for v in parts[1:6]))
        elif tag == "PSEUDO_LE_TRUE":
            pseudo_ok = parts[1] == "true"
        elif tag == "COLOR":
            colors[parts[1]] = [[int(x) for x in c.split(",") if x] for c in parts[2].split(";")]
        elif tag == "NEG_C3":
            neg_c3 = {k: v == "true" for k, v in (p.split("=") for p in parts[1:])}
        elif tag == "PNG":
            pngs[parts[1]] = hashlib.sha256(bytes.fromhex(parts[2])).hexdigest()
        elif tag == "FILLRULE":
            fillrule = {k: float(v) for k, v in (p.split("=") for p in parts[1:])}
        elif tag == "OVERLAP_PLUS":
            overlap_med = float(parts[1].split("=")[1])
        elif tag == "SPIKE_EC":
            spike = {k: int(v) for k, v in (p.split("=") for p in parts[1:])}
    return {
        "dists": dists,
        "pseudo_ok": pseudo_ok,
        "colors": colors,
        "neg_c3": neg_c3,
        "pngs": pngs,
        "fillrule": fillrule,
        "overlap_med": overlap_med,
        "spike": spike,
    }


def stage4_c3_c4_probe() -> tuple[dict, dict]:
    print("[Stage 4/7] C3/C4: Running 4-target geometry, coloring, parity & EC probe...")
    ver = read_module_version()
    with tempfile.TemporaryDirectory(prefix="moonmsdf_probe_") as td:
        root = Path(td)
        lib_dir = root / "moonmsdf_pkg"
        shutil.copytree(REPO_ROOT, lib_dir, ignore=shutil.ignore_patterns(".git", "_build", ".mooncakes", "__pycache__"))
        app = root / "probe_app"
        app.mkdir()
        (app / "moon.mod").write_text(
            f'name = "test/probe"\nversion = "0.1.0"\nimport {{\n  "dingyu824/moonmsdf@{ver}",\n}}\n',
            encoding="utf-8",
        )
        (app / "moon.pkg").write_text(
            'import {\n'
            '  "dingyu824/moonmsdf/geom" @geom,\n'
            '  "dingyu824/moonmsdf/shape" @shape,\n'
            '  "dingyu824/moonmsdf/svg" @svg,\n'
            '  "dingyu824/moonmsdf/coloring" @coloring,\n'
            '  "dingyu824/moonmsdf/field" @field,\n'
            '  "dingyu824/moonmsdf/image" @image,\n'
            '}\n\npkgtype(kind: "executable")\n',
            encoding="utf-8",
        )
        (app / "main.mbt").write_text(C3_C4_PROBE_MAIN, encoding="utf-8")
        run_cmd(["moon", "work", "init", "moonmsdf_pkg", "probe_app"], cwd=root)

        parsed_by_target = {}
        for target in ("wasm", "wasm-gc", "js", "native"):
            if target == "native":
                run_native("moon check --target native --deny-warn", cwd=app)
                out = run_native("moon run . --target native", cwd=app).stdout
            else:
                run_cmd(["moon", "check", "--target", target, "--deny-warn"], cwd=app)
                out = run_cmd(["moon", "run", ".", "--target", target], cwd=app).stdout
            parsed_by_target[target] = parse_probe_output(out)

    wasm_lin = parsed_by_target["wasm"]
    js = parsed_by_target["js"]
    wasm = parsed_by_target["wasm-gc"]
    nat = parsed_by_target["native"]

    # Cross-target exact distance parity (< 1e-12) across all 4 targets
    max_cross_float_diff = 0.0
    assert len(js["dists"]) == 121
    for a, b, c, d in zip(js["dists"], wasm["dists"], nat["dists"], wasm_lin["dists"]):
        for idx in (2, 3, 4):
            max_cross_float_diff = max(
                max_cross_float_diff,
                abs(a[idx] - b[idx]),
                abs(a[idx] - c[idx]),
                abs(a[idx] - d[idx]),
            )
    assert max_cross_float_diff < 1e-12, f"Cross-target float diff too high: {max_cross_float_diff}"

    # Independent Python golden-section Bezier distance verification
    max_lin_err = 0.0
    max_quad_err = 0.0
    max_cub_err = 0.0
    for x, y, dl, dq, dc in js["dists"]:
        max_lin_err = max(max_lin_err, abs(abs(dl) - ref_linear_dist(x, y, 0.0, 0.0, 10.0, 0.0)))
        max_quad_err = max(max_quad_err, abs(abs(dq) - ref_curve_min_dist(x, y, eval_quad)))
        max_cub_err = max(max_cub_err, abs(abs(dc) - ref_curve_min_dist(x, y, eval_cubic)))
    assert max_lin_err < 1e-9, f"Linear dist error {max_lin_err}"
    assert max_quad_err < 1e-9, f"Quadratic dist error {max_quad_err}"
    assert max_cub_err < 1e-6, f"Cubic dist error {max_cub_err}"
    assert js["pseudo_ok"] and wasm["pseudo_ok"] and nat["pseudo_ok"] and wasm_lin["pseudo_ok"]

    # Coloring invariants & 4-target exact determinism
    assert js["colors"] == wasm["colors"] == nat["colors"] == wasm_lin["colors"], "Coloring differs across targets!"
    for label, contours in js["colors"].items():
        for edges in contours:
            assert all(bits != 0 for bits in edges), f"Black edge in {label}: {edges}"
            n = len(edges)
            if "teardrop" in label:
                assert n == 3, f"Tear-drop expected 3 split edges, got {n}"
            else:
                for i in range(n):
                    shared = edges[i] & edges[(i + 1) % n]
                    assert bin(shared).count("1") == 1, (
                        f"Sharp corner in {label} idx {i} shares {bin(shared).count('1')} channels: {edges}"
                    )
    assert js["neg_c3"]["nan"] and js["neg_c3"]["empty"]

    c3_evidence = {
        "queryGridPoints": len(js["dists"]),
        "maxAbsErrorVsPythonRef": {
            "linear": max_lin_err,
            "quadratic": max_quad_err,
            "cubic": max_cub_err,
        },
        "tolerances": {"linear": 1e-9, "quadratic": 1e-9, "cubic": 1e-6},
        "crossTargetMaxFloatDiff": max_cross_float_diff,
        "pseudoDistanceBoundedByTrueDistance": True,
        "coloringCrossTargetIdentical": True,
        "coloringInvariants": {
            "starSimpleEdges": len(js["colors"]["star_simple"][0]),
            "starInkTrapEdges": len(js["colors"]["star_ink"][0]),
            "triangleSimpleEdges": len(js["colors"]["tri_simple"][0]),
            "teardropSimpleSubdividedEdges": len(js["colors"]["teardrop_simple"][0]),
            "teardropInkTrapSubdividedEdges": len(js["colors"]["teardrop_ink"][0]),
            "zeroBlackEdges": True,
            "everySharpCornerSharesExactlyOneChannel": True,
        },
        "negativeCases": js["neg_c3"],
        "passed": True,
    }
    write_json(EVIDENCE_DIR / "c3_distance_coloring.json", c3_evidence)

    # C4 assertions
    assert js["pngs"] == wasm["pngs"] == nat["pngs"] == wasm_lin["pngs"], "4-mode PNG outputs differ across targets!"
    assert js["fillrule"]["nz_center"] > 0.5 and js["fillrule"]["eo_center"] < 0.5, js["fillrule"]
    assert js["overlap_med"] > 0.7, js["overlap_med"]
    assert js["spike"]["fp_before"] > 0 and js["spike"]["fp_after"] == 0, js["spike"]

    # Negative C4 bounds via exchange JSON
    neg_c4_cases = [
        ("zero_width", {"task": "single", "svg_path": "M0 0 H10 V10 H0 Z", "width": 0, "height": 16}, ["INVALID_CONFIG", "INVALID_BITMAP"]),
        ("negative_px_range", {"task": "single", "svg_path": "M0 0 H10 V10 H0 Z", "px_range": -2.0}, ["INVALID_CONFIG"]),
        ("overflow_dimensions", {"task": "single", "svg_path": "M0 0 H10 V10 H0 Z", "width": 100000, "height": 100000}, ["BUDGET_EXCEEDED"]),
    ]
    neg_c4_results = []
    for name, job, codes in neg_c4_cases:
        resp = run_exchange_job(job)
        assert resp.get("ok") is False and any(c in resp.get("stderr", "") for c in codes), resp
        neg_c4_results.append({"case": name, "rejected": True, "expectedCodes": codes})

    # Real-asset EC failure-injection check on '#' and '&'
    ttf_hex = TTF_PATH.read_bytes().hex()
    ec_real = {}
    for ch in ("#", "&"):
        cmp_r = run_exchange_job(
            {"task": "compare", "ttf_hex": ttf_hex, "codepoint": ord(ch), "width": 32, "height": 32, "upscale": 8}
        )
        assert cmp_r["msdf"]["errorPixels"] < cmp_r["msdfNoEc"]["errorPixels"]
        ec_real[ch] = {
            "disabledErrorPixels": cmp_r["msdfNoEc"]["errorPixels"],
            "edgePriorityErrorPixels": cmp_r["msdf"]["errorPixels"],
            "correctedPixels": cmp_r["ecStats"]["correctedPixels"],
        }

    c4_evidence = {
        "targetsVerified": ["wasm", "wasm-gc", "js", "native"],
        "fourModePngExactParity": True,
        "fourModeStar16x16PngSha256": js["pngs"],
        "fillRuleConcentricSquares": {
            "nonZeroCenter": round(js["fillrule"]["nz_center"], 6),
            "evenOddCenter": round(js["fillrule"]["eo_center"], 6),
            "passed": True,
        },
        "overlappingPlusCrossCenterMedian": round(js["overlap_med"], 6),
        "injectedSpikeRepair5x5to50x50": js["spike"],
        "realAssetEcFailureInjection": ec_real,
        "negativeCases": neg_c4_results,
        "passed": True,
    }
    write_json(EVIDENCE_DIR / "c4_fields_ec.json", c4_evidence)
    print(
        f"  - C3 max dist err vs Python ref: linear={max_lin_err:.2e}, quad={max_quad_err:.2e}, "
        f"cubic={max_cub_err:.2e}; cross-target diff={max_cross_float_diff:.2e}."
    )
    print(
        f"  - C4 4-mode PNG parity=EXACT across wasm/wasm-gc/js/native; injected spike "
        f"{js['spike']['fp_before']} -> {js['spike']['fp_after']} px (corrected={js['spike']['corrected']})."
    )
    return c3_evidence, c4_evidence


def stage5_real_atlas_verification() -> dict:
    print("[Stage 5/7] C5: Building 101-glyph DejaVu Sans RGBA MTSDF atlas and checking Pillow + packing...")
    with tempfile.TemporaryDirectory(prefix="moonmsdf_atlas_") as td:
        out_png = Path(td) / "dejavu_101_mtsdf.png"
        out_json = Path(td) / "dejavu_101_mtsdf.json"
        t0 = time.perf_counter()
        run_cmd(
            [
                "node",
                str(CLI_JS),
                "ttf-atlas",
                "--ttf",
                str(TTF_PATH),
                "--charset",
                "ascii+accents",
                "--glyph-size",
                "32",
                "--mode",
                "mtsdf",
                "--max-size",
                "1024",
                "--out-png",
                str(out_png),
                "--out-json",
                str(out_json),
            ]
        )
        elapsed_ms = (time.perf_counter() - t0) * 1000.0
        manifest = json.loads(out_json.read_text(encoding="utf-8"))
        atlas_w = manifest["atlas"]["width"]
        atlas_h = manifest["atlas"]["height"]
        png_info = verify_png_bytes(out_png.read_bytes(), "RGBA", (atlas_w, atlas_h))

        placed = [g for g in manifest["glyphs"] if "atlasBounds" in g]
        assert len(manifest["glyphs"]) == 101
        assert len(placed) == 100
        for i, a in enumerate(placed):
            ab = a["atlasBounds"]
            uv = a["uv"]
            assert 0 <= ab["x"] and ab["x"] + ab["width"] <= atlas_w
            assert 0 <= ab["y"] and ab["y"] + ab["height"] <= atlas_h
            assert abs(uv["left"] - ab["x"] / atlas_w) < 1e-12
            assert abs(uv["right"] - (ab["x"] + ab["width"]) / atlas_w) < 1e-12
            for j in range(i + 1, len(placed)):
                bb = placed[j]["atlasBounds"]
                overlap = (
                    ab["x"] < bb["x"] + bb["width"]
                    and ab["x"] + ab["width"] > bb["x"]
                    and ab["y"] < bb["y"] + bb["height"]
                    and ab["y"] + ab["height"] > bb["y"]
                )
                assert not overlap, f"Overlap between {a['id']} and {placed[j]['id']}"

        # Power-of-two packing check
        pot_resp = run_exchange_job(
            {
                "task": "atlas",
                "ttf_hex": TTF_PATH.read_bytes().hex(),
                "codepoints": [ord(c) for c in "ABCDE"],
                "glyph_size": 32,
                "mode": "msdf",
                "power_of_two": True,
                "max_width": 512,
                "max_height": 512,
                "include_png_hex": False,
            }
        )
        assert pot_resp.get("ok") is True
        pw = pot_resp["manifest"]["atlas"]["width"]
        ph = pot_resp["manifest"]["atlas"]["height"]
        assert (pw & (pw - 1)) == 0 and (ph & (ph - 1)) == 0, f"Not power of two: {pw}x{ph}"

        # Overflow negative test
        overflow_proc = run_cmd(
            [
                "node",
                str(CLI_JS),
                "ttf-atlas",
                "--ttf",
                str(TTF_PATH),
                "--charset",
                "ABCDEF",
                "--glyph-size",
                "32",
                "--max-size",
                "40",
                "--out-png",
                str(Path(td) / "fail.png"),
                "--out-json",
                str(Path(td) / "fail.json"),
            ],
            allow_fail=True,
        )
        assert overflow_proc.returncode != 0 and "ATLAS_OVERFLOW" in overflow_proc.stderr
        assert not (Path(td) / "fail.png").exists()

    evidence = {
        "charset": "ASCII U+0020..U+007E + 6 composite accents (101 glyphs)",
        "placedGlyphs": len(placed),
        "emptyGlyphs": len(manifest["glyphs"]) - len(placed),
        "atlasSize": [atlas_w, atlas_h],
        "mode": manifest["atlas"]["type"],
        "elapsedMs": round(elapsed_ms, 1),
        "png": png_info,
        "zeroOverlapsVerified": True,
        "uvRoundtripVerified": True,
        "powerOfTwoVerified": True,
        "powerOfTwoSampleSize": [pw, ph],
        "overflowRejectedCleanly": True,
    }
    write_json(EVIDENCE_DIR / "c5_atlas_check.json", evidence)
    print(
        f"  - Packed 101 glyphs into {atlas_w}x{atlas_h} RGBA MTSDF in {elapsed_ms:.1f} ms; "
        f"POT={pw}x{ph}, Pillow decode + 0 overlaps + AtlasOverflow guard passed."
    )
    return evidence


def run_quality_matrix(field_size: int, upscale: int) -> dict:
    results = []
    for svg_file in sorted(SVG_DIR.glob("*.svg")):
        t0 = time.perf_counter()
        proc = run_cmd(
            [
                "node",
                str(CLI_JS),
                "compare",
                "--svg",
                str(svg_file),
                "--size",
                str(field_size),
                "--upscale",
                str(upscale),
            ]
        )
        ms = (time.perf_counter() - t0) * 1000.0
        data = json.loads(proc.stdout)
        assert data["ok"] is True
        results.append(
            {
                "asset": f"svg/{svg_file.name}",
                "kind": "svg",
                "elapsedMs": round(ms, 1),
                "sdfIou": round(data["sdf"]["iou"], 6),
                "sdfErr": data["sdf"]["errorPixels"],
                "msdfNoEcIou": round(data["msdfNoEc"]["iou"], 6),
                "msdfNoEcErr": data["msdfNoEc"]["errorPixels"],
                "msdfIou": round(data["msdf"]["iou"], 6),
                "msdfErr": data["msdf"]["errorPixels"],
                "mtsdfIou": round(data["mtsdf"]["iou"], 6),
                "ecFixed": data["ecStats"]["correctedPixels"],
            }
        )

    for ch in ["A", "M", "W", "X", "#", "&", "g", "É"]:
        t0 = time.perf_counter()
        proc = run_cmd(
            [
                "node",
                str(CLI_JS),
                "compare",
                "--ttf",
                str(TTF_PATH),
                "--char",
                ch,
                "--size",
                str(field_size),
                "--upscale",
                str(upscale),
            ]
        )
        ms = (time.perf_counter() - t0) * 1000.0
        data = json.loads(proc.stdout)
        assert data["ok"] is True
        results.append(
            {
                "asset": f"dejavu_sans/'{ch}' (U+{ord(ch):04X})",
                "kind": "ttf",
                "elapsedMs": round(ms, 1),
                "sdfIou": round(data["sdf"]["iou"], 6),
                "sdfErr": data["sdf"]["errorPixels"],
                "msdfNoEcIou": round(data["msdfNoEc"]["iou"], 6),
                "msdfNoEcErr": data["msdfNoEc"]["errorPixels"],
                "msdfIou": round(data["msdf"]["iou"], 6),
                "msdfErr": data["msdf"]["errorPixels"],
                "mtsdfIou": round(data["mtsdf"]["iou"], 6),
                "ecFixed": data["ecStats"]["correctedPixels"],
            }
        )

    total_sdf_err = sum(r["sdfErr"] for r in results)
    total_no_ec_err = sum(r["msdfNoEcErr"] for r in results)
    total_msdf_err = sum(r["msdfErr"] for r in results)
    avg_sdf_iou = sum(r["sdfIou"] for r in results) / len(results)
    avg_no_ec_iou = sum(r["msdfNoEcIou"] for r in results) / len(results)
    avg_msdf_iou = sum(r["msdfIou"] for r in results) / len(results)
    return {
        "fieldSize": [field_size, field_size],
        "reconstructSize": [field_size * upscale, field_size * upscale],
        "pxRange": 4.0,
        "assetCount": len(results),
        "totalSdfErrorPixels": total_sdf_err,
        "totalMsdfNoEcErrorPixels": total_no_ec_err,
        "totalMsdfErrorPixels": total_msdf_err,
        "aggregateErrorReductionPct": round((1.0 - total_msdf_err / total_sdf_err) * 100.0, 2),
        "aggregateErrorReductionVsNoEcPct": round((1.0 - total_msdf_err / total_no_ec_err) * 100.0, 2),
        "meanSdfIou": round(avg_sdf_iou, 6),
        "meanMsdfNoEcIou": round(avg_no_ec_iou, 6),
        "meanMsdfIou": round(avg_msdf_iou, 6),
        "assets": results,
    }


def stage6_real_asset_quality_benchmark() -> dict:
    print("[Stage 6/7] C6: Running 14-asset SDF vs MSDF vs MTSDF benchmark (32x32->256x256 and 64x64->256x256)...")
    evidence = run_quality_matrix(32, 8)
    assert evidence["totalMsdfErrorPixels"] < evidence["totalSdfErrorPixels"] * 0.35

    res64 = run_quality_matrix(64, 4)
    assert res64["totalMsdfErrorPixels"] < res64["totalSdfErrorPixels"] * 0.50
    evidence["additionalResolution64x64"] = res64

    write_json(EVIDENCE_DIR / "c6_quality_metrics.json", evidence)
    print(
        f"  - 32x32->256x256: SDF {evidence['totalSdfErrorPixels']} -> "
        f"MSDF+EC {evidence['totalMsdfErrorPixels']} (-{evidence['aggregateErrorReductionPct']}%), "
        f"mean IoU {evidence['meanSdfIou']:.6f} -> {evidence['meanMsdfIou']:.6f}"
    )
    print(
        f"  - 64x64->256x256: SDF {res64['totalSdfErrorPixels']} -> "
        f"MSDF+EC {res64['totalMsdfErrorPixels']} (-{res64['aggregateErrorReductionPct']}%), "
        f"mean IoU {res64['meanSdfIou']:.6f} -> {res64['meanMsdfIou']:.6f}"
    )
    return evidence


def run_consumer_test(pkg_dir: Path, label: str) -> dict:
    with tempfile.TemporaryDirectory(prefix=f"moonmsdf_consumer_{label}_") as td:
        root = Path(td)
        lib_dir = root / "moonmsdf_pkg"
        shutil.copytree(pkg_dir, lib_dir)
        mod_name, ver = read_module_info(lib_dir / "moon.mod")
        app = root / "consumer_app"
        app.mkdir()
        (app / "moon.mod").write_text(
            f'name = "test/consumer"\nversion = "0.1.0"\nimport {{\n  "{mod_name}@{ver}",\n}}\n',
            encoding="utf-8",
        )
        (app / "moon.pkg").write_text(
            f'import {{\n  "{mod_name}" @msdf,\n}}\n\npkgtype(kind: "executable")\n',
            encoding="utf-8",
        )
        (app / "main.mbt").write_text(
            """///|
fn main {
  let sh = match @msdf.shape_from_svg_path("M0 0 H10 V10 H0 Z") {
    Ok(s) => s
    Err(_) => abort("svg failed")
  }
  let f = match @msdf.generate_msdf_auto(sh, 16, 16) {
    Ok(x) => x
    Err(_) => abort("msdf failed")
  }
  let png = match @msdf.encode_field_png(f.bitmap) {
    Ok(b) => b
    Err(_) => abort("png failed")
  }
  let acc = match @msdf.evaluate_field_accuracy(sh, f, 128, 128) {
    Ok(m) => m
    Err(_) => abort("eval failed")
  }
  if acc.iou < 0.99 || png.length() < 100 {
    abort("consumer assertion failed")
  }
  println("CONSUMER_OK png=\\{png.length()} iou=\\{acc.iou}")
}
""",
            encoding="utf-8",
        )
        run_cmd(["moon", "work", "init", "moonmsdf_pkg", "consumer_app"], cwd=root)
        outputs = {}
        for target in ["wasm", "wasm-gc", "js"]:
            run_cmd(["moon", "check", "--target", target, "--deny-warn"], cwd=app)
            proc = run_cmd(["moon", "run", ".", "--target", target], cwd=app)
            assert "CONSUMER_OK" in proc.stdout
            outputs[target] = proc.stdout.strip()
        proc_nat = run_native("moon run . --target native", cwd=app)
        assert "CONSUMER_OK" in proc_nat.stdout
        outputs["native"] = proc_nat.stdout.strip()
        assert outputs["wasm"] == outputs["js"] == outputs["wasm-gc"] == outputs["native"]
        return {"label": label, "targets": ["wasm", "wasm-gc", "js", "native"], "output": outputs["js"]}


def stage7_cli_edge_cases_and_consumers() -> dict:
    print("[Stage 7/7] C7: CLI edge cases, README replay & 2-layer consumers...")
    with tempfile.TemporaryDirectory(prefix="moonmsdf_cli_") as td:
        unicode_dir = Path(td) / "测试 输出 路径"
        unicode_dir.mkdir(parents=True)
        out_png = unicode_dir / "星形 图标.png"
        run_cmd(
            [
                "node",
                str(CLI_JS),
                "single",
                "--svg",
                str(SVG_DIR / "star.svg"),
                "--out",
                str(out_png),
                "--mode",
                "msdf",
                "--size",
                "32",
            ],
            cwd=unicode_dir,
        )
        verify_png_bytes(out_png.read_bytes(), "RGB", (32, 32))

        refuse = run_cmd(
            [
                "node",
                str(CLI_JS),
                "single",
                "--svg",
                str(SVG_DIR / "star.svg"),
                "--out",
                str(out_png),
            ],
            cwd=unicode_dir,
            allow_fail=True,
        )
        assert refuse.returncode != 0, "CLI should refuse overwriting existing file without --force"

        deep_job = unicode_dir / "deep.json"
        deep_job.write_text("[" * 70 + "]" * 70, encoding="utf-8")
        deep_proc = run_cmd(
            ["node", str(CLI_JS), "job", "--in", str(deep_job)],
            cwd=unicode_dir,
            allow_fail=True,
        )
        assert deep_proc.returncode != 0 and "BUDGET_EXCEEDED" in deep_proc.stderr

    # README MoonBit block replay
    run_cmd([sys.executable, str(REPO_ROOT / "tools" / "readme_check.py"), "--target", "js"])
    print("  - README MoonBit code-block replay passed on js (--deny-warn).")

    # Layer 1 consumer: git archive HEAD
    with tempfile.TemporaryDirectory(prefix="moonmsdf_git_archive_") as td:
        tar_path = Path(td) / "head.zip"
        run_cmd(["git", "archive", "--format=zip", "-o", str(tar_path), "HEAD"])
        src_dir = Path(td) / "unpacked"
        with zipfile.ZipFile(tar_path) as zf:
            zf.extractall(src_dir)
        git_consumer = run_consumer_test(src_dir, "git_archive")
        print(f"  - Layer 1 (git archive) consumer passed on wasm/wasm-gc/js/native: {git_consumer['output']}")

    # Layer 2 consumer: real `moon package` archive
    with tempfile.TemporaryDirectory(prefix="moonmsdf_pkg_") as td:
        publish_dir = REPO_ROOT / "_build" / "publish"
        if publish_dir.exists():
            for old in publish_dir.glob("dingyu824-moonmsdf-*.zip"):
                old.unlink()
        pkg_proc = run_cmd(["moon", "package"])
        zips = sorted(publish_dir.glob("dingyu824-moonmsdf-*.zip"))
        assert zips, f"moon package did not produce zip:\n{pkg_proc.stdout}"
        pkg_out = zips[-1]
        pkg_sha256 = hashlib.sha256(pkg_out.read_bytes()).hexdigest()
        unpack_dir = Path(td) / "pkg_src"
        with zipfile.ZipFile(pkg_out) as zf:
            names = set(zf.namelist())
            for required in ["LICENSE", "README.md", "moon.mod", "THIRD_PARTY.md"]:
                assert any(n == required or n.endswith("/" + required) for n in names), (
                    f"Missing required file {required} in moon package ZIP"
                )
            leaked_ignored = [
                n for n in sorted(names)
                if n.startswith("web/") or "/web/" in n or n.startswith("scripts/") or "/scripts/" in n
            ]
            assert not leaked_ignored, f".moonignore failed to exclude web/scripts: {leaked_ignored[:5]}"
            zf.extractall(unpack_dir)
        mod_files = list(unpack_dir.rglob("moon.mod"))
        assert len(mod_files) == 1, f"Expected 1 moon.mod in package zip, got {mod_files}"
        pkg_consumer = run_consumer_test(mod_files[0].parent, "moon_package")
        print(
            f"  - Layer 2 (moon package ZIP {pkg_out.name}, sha256={pkg_sha256[:12]}...) consumer passed on "
            f"wasm/wasm-gc/js/native (.moonignore verified): {pkg_consumer['output']}"
        )

    evidence = {
        "moduleVersion": read_module_version(),
        "cliUnicodeAndSpacePathPassed": True,
        "cliOverwriteProtectionPassed": True,
        "jsonNestingDepthLimitPassed": True,
        "readmeReplayPassed": True,
        "gitArchiveConsumer": git_consumer,
        "moonPackageZipName": pkg_out.name,
        "moonPackageZipBytes": pkg_out.stat().st_size,
        "moonPackageZipSha256": pkg_sha256,
        "moonIgnoreWebScriptsExcluded": True,
        "moonPackageConsumer": pkg_consumer,
    }
    write_json(EVIDENCE_DIR / "c7_cli_consumers.json", evidence)
    return evidence


def main() -> int:
    stage1_toolchain_and_examples()
    stage2_c1_svg_verification()
    stage3_fonttools_ttf_crosscheck()
    stage4_c3_c4_probe()
    stage5_real_atlas_verification()
    stage6_real_asset_quality_benchmark()
    stage7_cli_edge_cases_and_consumers()
    print("\nALL 7 VERIFICATION STAGES PASSED SUCCESSFULLY.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
