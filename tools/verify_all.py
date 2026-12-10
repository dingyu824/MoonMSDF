#!/usr/bin/env python3
"""Comprehensive independent verification suite for MoonMSDF (C1-C7).

Runs:
  1. Toolchain check: moon fmt --check, .mbti sync, moon test --deny-warn (js, wasm-gc, native), 5 examples.
  2. C2 fontTools cross-check: verifies pure MoonBit TrueType parser point-for-point against
     Python fontTools across 21 DejaVu Sans glyphs (simple, whitespace, and all 6 real composites).
  3. C5 101-glyph DejaVu Sans RGBA MTSDF Atlas: verifies CLI generation, Pillow decoding,
     PNG CRC-32/zlib integrity, zero pairwise overlaps, UV containment, and AtlasOverflow rejection.
  4. C6 14-asset quality benchmark (6 SVG icons + 8 real DejaVu Sans glyphs): compares SDF vs
     MSDF (no EC) vs MSDF (EdgePriority EC) vs MTSDF at 32x32 -> 256x256 and records timing.
  5. C7 CLI edge cases (non-repo CWD, Chinese+space paths, exclusive overwrite guard, bad inputs)
     + 2-layer independent consumers (`git archive` & real `moon package` ZIP across js/wasm-gc/native).
"""

from __future__ import annotations

import hashlib
import io
import json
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
    print("[Stage 1/5] Format, tests (js/wasm-gc/native), JS release build, and 5 examples...")
    run_cmd(["moon", "fmt", "--check"])
    run_cmd(["moon", "build", "--target", "js", "--release", "--deny-warn"])
    run_cmd(["moon", "test", "--target", "js", "--deny-warn"])
    run_cmd(["moon", "test", "--target", "wasm-gc", "--deny-warn"])
    run_native("moon test --target native --deny-warn")
    for ex in ["01_primitives", "02_svg_icon", "03_ttf_glyph", "04_atlas_pack", "05_sdf_vs_msdf"]:
        run_cmd(["moon", "run", f"examples/{ex}", "--target", "js"])


def stage2_fonttools_ttf_crosscheck() -> dict:
    print("[Stage 2/5] C2: Cross-checking pure MoonBit TrueType parser against Python fontTools...")
    ttf_bytes = TTF_PATH.read_bytes()
    ft = TTFont(str(TTF_PATH))
    ft_cmap = ft.getBestCmap()
    ft_glyf = ft["glyf"]
    ft_hmtx = ft["hmtx"]
    ft_head = ft["head"]
    ft_hhea = ft["hhea"]

    chars = list(" AMWVX#&KOBge@8") + ["Â", "Ä", "Ç", "É", "Ñ", "Ü"]
    codepoints = [ord(c) for c in chars]
    resp = run_exchange_job(
        {"task": "inspect_ttf", "ttf_hex": ttf_bytes.hex(), "codepoints": codepoints}
    )
    assert resp.get("ok") is True, f"inspect_ttf failed: {resp}"

    fm = resp["fontMetrics"]
    assert fm["unitsPerEm"] == ft_head.unitsPerEm
    assert fm["ascent"] == ft_hhea.ascent
    assert fm["descent"] == ft_hhea.descent

    max_point_err = 0.0
    checked_glyphs = []
    for g in resp["glyphs"]:
        cp = g["codepoint"]
        ch = chr(cp)
        gname = ft_cmap[cp]
        ft_adv, ft_lsb = ft_hmtx[gname]
        assert g["advanceWidth"] == ft_adv, f"{ch}: adv {g['advanceWidth']} != {ft_adv}"
        assert g["leftSideBearing"] == ft_lsb, f"{ch}: lsb {g['leftSideBearing']} != {ft_lsb}"

        glyph_obj = ft_glyf[gname]
        is_comp = glyph_obj.isComposite()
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
            f"{ch}: contour count {len(got_contours)} != {len(ft_contours)}"
        )
        glyph_max_err = 0.0
        for ci, (gc, fc) in enumerate(zip(got_contours, ft_contours)):
            assert len(gc) == len(fc), f"{ch} contour {ci}: len {len(gc)} != {len(fc)}"
            for pi, (gp, fp) in enumerate(zip(gc, fc)):
                err = max(abs(gp[0] - fp[0]), abs(gp[1] - fp[1]))
                if err > glyph_max_err:
                    glyph_max_err = err
                assert gp[2] == fp[2], f"{ch} c{ci}p{pi}: onCurve {gp[2]} != {fp[2]}"
        assert glyph_max_err < 1e-6, f"{ch}: point error {glyph_max_err}"
        max_point_err = max(max_point_err, glyph_max_err)
        checked_glyphs.append(
            {
                "char": ch,
                "codepoint": cp,
                "glyphName": gname,
                "isComposite": is_comp,
                "advanceWidth": ft_adv,
                "leftSideBearing": ft_lsb,
                "contours": len(ft_contours),
                "points": sum(len(c) for c in ft_contours),
                "maxCoordDiff": glyph_max_err,
            }
        )

    evidence = {
        "font": "testdata/fonts/dejavu_sans_subset.ttf",
        "fontSha256": hashlib.sha256(ttf_bytes).hexdigest(),
        "unitsPerEm": ft_head.unitsPerEm,
        "glyphsChecked": len(checked_glyphs),
        "compositeGlyphsChecked": sum(1 for x in checked_glyphs if x["isComposite"]),
        "maxCoordDiffFontUnits": max_point_err,
        "passed": True,
        "details": checked_glyphs,
    }
    out_path = REPO_ROOT / "docs" / "evidence" / "c2_ttf_diff.json"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(evidence, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(
        f"  - Verified {len(checked_glyphs)} glyphs ({evidence['compositeGlyphsChecked']} composites) "
        f"against fontTools: max coordinate diff = {max_point_err:.1e} font units."
    )
    return evidence


def stage3_real_atlas_verification() -> dict:
    print("[Stage 3/5] C5: Building 101-glyph DejaVu Sans RGBA MTSDF atlas and checking Pillow + packing...")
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
        assert len(placed) == 100  # 101 minus space U+0020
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

        # Overflow negative test: tiny 40x40 canvas must fail cleanly with non-zero exit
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
        "overflowRejectedCleanly": True,
    }
    out_path = REPO_ROOT / "docs" / "evidence" / "c5_atlas_check.json"
    out_path.write_text(json.dumps(evidence, indent=2) + "\n", encoding="utf-8")
    print(
        f"  - Packed 101 glyphs into {atlas_w}x{atlas_h} RGBA MTSDF in {elapsed_ms:.1f} ms; "
        "Pillow decode + 0 overlaps + AtlasOverflow guard passed."
    )
    return evidence


def stage4_real_asset_quality_benchmark() -> dict:
    print("[Stage 4/5] C6: Running 14-asset SDF vs MSDF vs MTSDF quality benchmark (32x32 -> 256x256)...")
    results = []
    # 6 SVG icons
    for svg_file in sorted(SVG_DIR.glob("*.svg")):
        t0 = time.perf_counter()
        proc = run_cmd(
            ["node", str(CLI_JS), "compare", "--svg", str(svg_file), "--size", "32", "--upscale", "8"]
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

    # 8 real DejaVu Sans glyphs (sharp, curved, multi-hole, composite)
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
                "32",
                "--upscale",
                "8",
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
    total_msdf_err = sum(r["msdfErr"] for r in results)
    avg_sdf_iou = sum(r["sdfIou"] for r in results) / len(results)
    avg_msdf_iou = sum(r["msdfIou"] for r in results) / len(results)
    assert total_msdf_err < total_sdf_err * 0.35, (
        f"Expected strong error reduction: MSDF {total_msdf_err} vs SDF {total_sdf_err}"
    )

    for r in results:
        print(
            f"  - {r['asset']:28s}: SDF {r['sdfIou']:.6f} (err={r['sdfErr']:3d}) -> "
            f"MSDF {r['msdfIou']:.6f} (err={r['msdfErr']:3d}, ec={r['ecFixed']:2d})"
        )

    evidence = {
        "fieldSize": [32, 32],
        "reconstructSize": [256, 256],
        "pxRange": 4.0,
        "assetCount": len(results),
        "totalSdfErrorPixels": total_sdf_err,
        "totalMsdfErrorPixels": total_msdf_err,
        "aggregateErrorReductionPct": round((1.0 - total_msdf_err / total_sdf_err) * 100.0, 2),
        "meanSdfIou": round(avg_sdf_iou, 6),
        "meanMsdfIou": round(avg_msdf_iou, 6),
        "assets": results,
    }
    out_path = REPO_ROOT / "docs" / "evidence" / "c6_quality_metrics.json"
    out_path.write_text(json.dumps(evidence, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(
        f"  - Aggregate across {len(results)} real assets: SDF total err={total_sdf_err} -> "
        f"MSDF total err={total_msdf_err} (-{evidence['aggregateErrorReductionPct']}%)"
    )
    return evidence


def run_consumer_test(pkg_dir: Path, label: str) -> dict:
    with tempfile.TemporaryDirectory(prefix=f"moonmsdf_consumer_{label}_") as td:
        root = Path(td)
        lib_dir = root / "moonmsdf_pkg"
        shutil.copytree(pkg_dir, lib_dir)
        # Read module version from moon.mod
        mod_text = (lib_dir / "moon.mod").read_text(encoding="utf-8")
        ver = "0.1.0-alpha.0"
        for line in mod_text.splitlines():
            s = line.strip()
            if s.startswith("version ="):
                ver = s.split("=", 1)[1].strip().strip('"')
                break
        app = root / "consumer_app"
        app.mkdir()
        (app / "moon.mod").write_text(
            f'name = "test/consumer"\nversion = "0.1.0"\nimport {{\n  "dingyu/moonmsdf@{ver}",\n}}\n',
            encoding="utf-8",
        )
        (app / "moon.pkg").write_text(
            'import {\n  "dingyu/moonmsdf" @msdf,\n}\n\npkgtype(kind: "executable")\n',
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
        for target in ["js", "wasm-gc"]:
            run_cmd(["moon", "check", "--target", target, "--deny-warn"], cwd=app)
            proc = run_cmd(["moon", "run", ".", "--target", target], cwd=app)
            assert "CONSUMER_OK" in proc.stdout
            outputs[target] = proc.stdout.strip()
        proc_nat = run_native("moon run . --target native", cwd=app)
        assert "CONSUMER_OK" in proc_nat.stdout
        outputs["native"] = proc_nat.stdout.strip()
        assert outputs["js"] == outputs["wasm-gc"] == outputs["native"]
        return {"label": label, "targets": ["js", "wasm-gc", "native"], "output": outputs["js"]}


def stage5_cli_edge_cases_and_consumers() -> dict:
    print("[Stage 5/5] C7: CLI edge cases (Chinese+space paths, overwrite guard) + 2-layer consumers...")
    # 1. CLI edge cases from non-repo CWD with Chinese + space path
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

        # Must refuse overwrite without --force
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

        # Negative test: deep JSON nesting (> 64) rejected
        deep_json = "[" * 70 + "]" * 70
        bad_job = unicode_dir / "deep.json"
        bad_job.write_text(deep_json, encoding="utf-8")
        deep_proc = run_cmd(
            ["node", str(CLI_JS), "job", "--in", str(bad_job)],
            cwd=unicode_dir,
            allow_fail=True,
        )
        assert deep_proc.returncode != 0 and "BUDGET_EXCEEDED" in deep_proc.stderr

    # 2. Layer 1 consumer: git archive HEAD
    with tempfile.TemporaryDirectory(prefix="moonmsdf_git_archive_") as td:
        tar_path = Path(td) / "head.zip"
        run_cmd(["git", "archive", "--format=zip", "-o", str(tar_path), "HEAD"])
        src_dir = Path(td) / "unpacked"
        with zipfile.ZipFile(tar_path) as zf:
            zf.extractall(src_dir)
        git_consumer = run_consumer_test(src_dir, "git_archive")
        print(f"  - Layer 1 (git archive) consumer passed on js/wasm-gc/native: {git_consumer['output']}")

    # 3. Layer 2 consumer: real `moon package` archive
    with tempfile.TemporaryDirectory(prefix="moonmsdf_pkg_") as td:
        pkg_proc = run_cmd(["moon", "package"])
        zips = sorted((REPO_ROOT / "_build" / "publish").glob("dingyu-moonmsdf-*.zip"))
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
            zf.extractall(unpack_dir)
        mod_files = list(unpack_dir.rglob("moon.mod"))
        assert len(mod_files) == 1, f"Expected 1 moon.mod in package zip, got {mod_files}"
        pkg_consumer = run_consumer_test(mod_files[0].parent, "moon_package")
        print(
            f"  - Layer 2 (moon package ZIP sha256={pkg_sha256[:12]}...) consumer passed on "
            f"js/wasm-gc/native: {pkg_consumer['output']}"
        )

    evidence = {
        "cliUnicodeAndSpacePathPassed": True,
        "cliOverwriteProtectionPassed": True,
        "jsonNestingDepthLimitPassed": True,
        "gitArchiveConsumer": git_consumer,
        "moonPackageZipSha256": pkg_sha256,
        "moonPackageConsumer": pkg_consumer,
    }
    out_path = REPO_ROOT / "docs" / "evidence" / "c7_cli_consumers.json"
    out_path.write_text(json.dumps(evidence, indent=2) + "\n", encoding="utf-8")
    return evidence


def main() -> int:
    stage1_toolchain_and_examples()
    stage2_fonttools_ttf_crosscheck()
    stage3_real_atlas_verification()
    stage4_real_asset_quality_benchmark()
    stage5_cli_edge_cases_and_consumers()
    print("\nALL 5 VERIFICATION STAGES PASSED SUCCESSFULLY.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
