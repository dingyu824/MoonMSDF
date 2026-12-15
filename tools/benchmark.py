#!/usr/bin/env python3
"""Alternating before/after performance & bit-exact parity benchmark for MoonMSDF.

Checks out a baseline Git commit (default: 23f75bd, immediately prior to the
AABB-pruning / zero-alloc EC / table-driven PNG CRC32 commit) via `git archive`
into a temporary directory, builds both baseline and current repository with
`moon build --target js --release`, and runs ABBA-counterbalanced fresh Node.js
subprocesses for every workload.

For every workload, this script verifies:
  1. 100% byte-for-byte identical JSON response SHA-256 (including embedded
     `pngHex` when enabled) between baseline and optimized builds.
  2. In-process `run_job_json` compute latency (via `process.hrtime.bigint()`,
     excluding Node startup) plus end-to-end wall latency and OS-reported peak
     RSS (`process.resourceUsage().maxRSS`).

Results are written to `docs/evidence/perf_comparison.json`.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import platform
import statistics
import subprocess
import sys
import tempfile
import time
import zipfile
from datetime import datetime, timezone
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
SVG_DIR = REPO_ROOT / "testdata" / "svg"
TTF_PATH = REPO_ROOT / "testdata" / "fonts" / "dejavu_sans_subset.ttf"

NODE_RUNNER = r"""
import fs from "node:fs";
import crypto from "node:crypto";
import { pathToFileURL } from "node:url";

const [modulePath, jobPath, warmupStr, itersStr] = process.argv.slice(2);
const warmup = Number(warmupStr);
const iters = Number(itersStr);
const jobText = fs.readFileSync(jobPath, "utf8");
const { run_job_json } = await import(pathToFileURL(modulePath).href);

let firstOut = null;
for (let i = 0; i < warmup; i++) {
  const r = run_job_json(jobText);
  if (firstOut === null) firstOut = r;
}

const t0 = process.hrtime.bigint();
let lastOut = null;
for (let i = 0; i < iters; i++) {
  lastOut = run_job_json(jobText);
}
const t1 = process.hrtime.bigint();

const parsed = JSON.parse(lastOut);
if (!parsed.ok) {
  console.error(`Job failed: ${lastOut}`);
  process.exit(1);
}
const sha256 = crypto.createHash("sha256").update(lastOut, "utf8").digest("hex");
let pngBytes = 0;
if (typeof parsed.pngHex === "string") {
  pngBytes = parsed.pngHex.length / 2;
}
const rawMaxRss = process.resourceUsage().maxRSS;
const peakRssMiB = process.platform === "darwin" ? rawMaxRss / (1024 * 1024) : rawMaxRss / 1024;
const perIterMs = Number(t1 - t0) / 1e6 / iters;

process.stdout.write(
  JSON.stringify({
    perIterMs,
    iters,
    warmup,
    peakRssMiB,
    responseBytes: Buffer.byteLength(lastOut, "utf8"),
    pngBytes,
    sha256,
  }),
);
"""


def run_cmd(cmd: list[str], cwd: Path = REPO_ROOT) -> str:
    proc = subprocess.run(
        cmd,
        cwd=cwd,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if proc.returncode != 0:
        raise RuntimeError(
            f"Command failed ({proc.returncode}): {cmd}\nCWD: {cwd}\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
        )
    return proc.stdout.strip()


def build_workloads() -> list[dict]:
    star_svg = (SVG_DIR / "star.svg").read_text(encoding="utf-8")
    shield_svg = (SVG_DIR / "shield_badge.svg").read_text(encoding="utf-8")
    ttf_hex = TTF_PATH.read_bytes().hex()
    cps_101 = list(range(0x20, 0x7F)) + [0x00C2, 0x00C4, 0x00C7, 0x00C9, 0x00D1, 0x00DC]

    return [
        {
            "id": "svg_star_32_msdf",
            "description": "star.svg (10 linear edges), 32x32 RGB MSDF + PNG",
            "warmup": 2,
            "iters": 10,
            "job": {
                "task": "single",
                "svg_xml": star_svg,
                "mode": "msdf",
                "width": 32,
                "height": 32,
                "include_png_hex": True,
            },
        },
        {
            "id": "svg_star_128_msdf",
            "description": "star.svg (10 linear edges), 128x128 RGB MSDF + PNG",
            "warmup": 1,
            "iters": 3,
            "job": {
                "task": "single",
                "svg_xml": star_svg,
                "mode": "msdf",
                "width": 128,
                "height": 128,
                "include_png_hex": True,
            },
        },
        {
            "id": "svg_shield_128_mtsdf",
            "description": "shield_badge.svg (lines + cubic Bezier), 128x128 RGBA MTSDF + PNG",
            "warmup": 1,
            "iters": 2,
            "job": {
                "task": "single",
                "svg_xml": shield_svg,
                "mode": "mtsdf",
                "width": 128,
                "height": 128,
                "include_png_hex": True,
            },
        },
        {
            "id": "ttf_amp_32_mtsdf",
            "description": "DejaVu Sans '&' (U+0026, curved + heavy EC), 32x32 RGBA MTSDF + PNG",
            "warmup": 2,
            "iters": 8,
            "job": {
                "task": "single",
                "ttf_hex": ttf_hex,
                "codepoint": ord("&"),
                "mode": "mtsdf",
                "width": 32,
                "height": 32,
                "include_png_hex": True,
            },
        },
        {
            "id": "ttf_eacute_64_mtsdf",
            "description": "DejaVu Sans 'É' (U+00C9, composite glyph), 64x64 RGBA MTSDF + PNG",
            "warmup": 1,
            "iters": 5,
            "job": {
                "task": "single",
                "ttf_hex": ttf_hex,
                "codepoint": ord("É"),
                "mode": "mtsdf",
                "width": 64,
                "height": 64,
                "include_png_hex": True,
            },
        },
        {
            "id": "ttf_amp_128_mtsdf",
            "description": "DejaVu Sans '&' (U+0026), 128x128 RGBA MTSDF + PNG",
            "warmup": 1,
            "iters": 2,
            "job": {
                "task": "single",
                "ttf_hex": ttf_hex,
                "codepoint": ord("&"),
                "mode": "mtsdf",
                "width": 128,
                "height": 128,
                "include_png_hex": True,
            },
        },
        {
            "id": "ttf_amp_256_mtsdf_nopng",
            "description": "DejaVu Sans '&' (U+0026), 256x256 RGBA MTSDF (no PNG encode)",
            "warmup": 1,
            "iters": 1,
            "job": {
                "task": "single",
                "ttf_hex": ttf_hex,
                "codepoint": ord("&"),
                "mode": "mtsdf",
                "width": 256,
                "height": 256,
                "include_png_hex": False,
            },
        },
        {
            "id": "ttf_amp_256_mtsdf_png",
            "description": "DejaVu Sans '&' (U+0026), 256x256 RGBA MTSDF + PNG (262 KiB)",
            "warmup": 1,
            "iters": 1,
            "job": {
                "task": "single",
                "ttf_hex": ttf_hex,
                "codepoint": ord("&"),
                "mode": "mtsdf",
                "width": 256,
                "height": 256,
                "include_png_hex": True,
            },
        },
        {
            "id": "atlas_101_32_mtsdf",
            "description": "101-glyph DejaVu Sans atlas, 32x32/glyph, RGBA MTSDF + PNG (342x342)",
            "warmup": 1,
            "iters": 1,
            "job": {
                "task": "atlas",
                "ttf_hex": ttf_hex,
                "codepoints": cps_101,
                "glyph_size": 32,
                "mode": "mtsdf",
                "max_width": 1024,
                "max_height": 1024,
                "cell_padding": 2,
                "px_range": 4.0,
                "include_png_hex": True,
            },
        },
        {
            "id": "atlas_101_64_mtsdf",
            "description": "101-glyph DejaVu Sans atlas, 64x64/glyph, RGBA MTSDF + PNG",
            "warmup": 1,
            "iters": 1,
            "job": {
                "task": "atlas",
                "ttf_hex": ttf_hex,
                "codepoints": cps_101,
                "glyph_size": 64,
                "mode": "mtsdf",
                "max_width": 2048,
                "max_height": 2048,
                "cell_padding": 2,
                "px_range": 4.0,
                "include_png_hex": True,
            },
        },
    ]


def summarize(samples: list[float]) -> dict:
    return {
        "median": round(statistics.median(samples), 3),
        "min": round(min(samples), 3),
        "max": round(max(samples), 3),
        "mean": round(statistics.mean(samples), 3),
        "samples": [round(x, 3) for x in samples],
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="MoonMSDF alternating before/after benchmark")
    parser.add_argument("--baseline", default="23f75bd", help="Baseline git commit ref (default: 23f75bd)")
    parser.add_argument("--rounds", type=int, default=7, help="Alternating rounds per workload (default: 7)")
    parser.add_argument(
        "--out",
        default=str(REPO_ROOT / "docs" / "evidence" / "perf_comparison.json"),
        help="Output JSON path",
    )
    args = parser.parse_args()

    baseline_sha = run_cmd(["git", "rev-parse", "--verify", f"{args.baseline}^{{commit}}"])
    current_sha = run_cmd(["git", "rev-parse", "HEAD"])
    moon_version = run_cmd(["moon", "version", "--all"]).replace("\r\n", "\n")
    node_version = run_cmd(["node", "--version"])
    dirty = bool(run_cmd(["git", "status", "--porcelain"]))

    print(f"Baseline : {baseline_sha[:12]} (ref={args.baseline})")
    print(f"Current  : {current_sha[:12]} (dirty={dirty})")
    print(f"Rounds   : {args.rounds} (ABBA counterbalanced fresh Node processes)")

    with tempfile.TemporaryDirectory(prefix="moonmsdf_bench_") as td:
        td_path = Path(td)
        base_zip = td_path / "baseline.zip"
        base_dir = td_path / "baseline"
        run_cmd(["git", "archive", "--format=zip", "-o", str(base_zip), baseline_sha])
        with zipfile.ZipFile(base_zip) as zf:
            zf.extractall(base_dir)

        print("Building baseline (--target js --release)...")
        run_cmd(["moon", "build", "--target", "js", "--release"], cwd=base_dir)
        base_mod = base_dir / "_build" / "js" / "release" / "build" / "exchange" / "exchange.js"
        assert base_mod.exists(), f"Missing baseline module: {base_mod}"

        print("Building current (--target js --release --deny-warn)...")
        run_cmd(["moon", "build", "--target", "js", "--release", "--deny-warn"], cwd=REPO_ROOT)
        curr_mod = REPO_ROOT / "_build" / "js" / "release" / "build" / "exchange" / "exchange.js"
        assert curr_mod.exists(), f"Missing current module: {curr_mod}"

        runner_path = td_path / "runner.mjs"
        runner_path.write_text(NODE_RUNNER, encoding="utf-8")

        workloads = build_workloads()
        results = []

        for wl in workloads:
            job_path = td_path / f"{wl['id']}.json"
            job_path.write_text(json.dumps(wl["job"]), encoding="utf-8")

            base_ms: list[float] = []
            curr_ms: list[float] = []
            base_rss: list[float] = []
            curr_rss: list[float] = []
            base_sha_out = None
            curr_sha_out = None
            png_bytes = 0
            resp_bytes = 0

            for r in range(args.rounds):
                # ABBA counterbalancing eliminates directional drift
                order = ("base", "curr") if (r % 2 == 0) else ("curr", "base")
                for side in order:
                    mod = base_mod if side == "base" else curr_mod
                    out_raw = run_cmd(
                        [
                            "node",
                            str(runner_path),
                            str(mod),
                            str(job_path),
                            str(wl["warmup"]),
                            str(wl["iters"]),
                        ]
                    )
                    rec = json.loads(out_raw)
                    if side == "base":
                        base_ms.append(rec["perIterMs"])
                        base_rss.append(rec["peakRssMiB"])
                        if base_sha_out is None:
                            base_sha_out = rec["sha256"]
                        else:
                            assert base_sha_out == rec["sha256"], f"Non-deterministic baseline output on {wl['id']}"
                    else:
                        curr_ms.append(rec["perIterMs"])
                        curr_rss.append(rec["peakRssMiB"])
                        if curr_sha_out is None:
                            curr_sha_out = rec["sha256"]
                            png_bytes = rec["pngBytes"]
                            resp_bytes = rec["responseBytes"]
                        else:
                            assert curr_sha_out == rec["sha256"], f"Non-deterministic current output on {wl['id']}"

            assert base_sha_out == curr_sha_out, (
                f"BIT-EXACT PARITY FAILURE on {wl['id']}: base={base_sha_out} != curr={curr_sha_out}"
            )

            b_med = statistics.median(base_ms)
            c_med = statistics.median(curr_ms)
            speedup = b_med / c_med if c_med > 0 else 0.0
            delta_pct = ((c_med - b_med) / b_med * 100.0) if b_med > 0 else 0.0
            b_rss_med = statistics.median(base_rss)
            c_rss_med = statistics.median(curr_rss)

            print(
                f"  - {wl['id']:26s}: {b_med:7.2f} ms -> {c_med:7.2f} ms "
                f"({speedup:5.2f}x, {delta_pct:+6.1f}%) | "
                f"RSS {b_rss_med:5.1f} -> {c_rss_med:5.1f} MiB | parity=EXACT"
            )
            results.append(
                {
                    "id": wl["id"],
                    "description": wl["description"],
                    "warmup": wl["warmup"],
                    "itersPerRound": wl["iters"],
                    "rounds": args.rounds,
                    "responseBytes": resp_bytes,
                    "pngBytes": png_bytes,
                    "outputSha256": curr_sha_out,
                    "bitExactParity": True,
                    "baselineMs": summarize(base_ms),
                    "currentMs": summarize(curr_ms),
                    "speedup": round(speedup, 3),
                    "latencyDeltaPct": round(delta_pct, 2),
                    "baselinePeakRssMiB": summarize(base_rss),
                    "currentPeakRssMiB": summarize(curr_rss),
                }
            )

        # Also measure end-to-end single-shot CLI wall time (including Node startup & file I/O)
        cli_wall_base: list[float] = []
        cli_wall_curr: list[float] = []
        cli_job_path = td_path / "atlas_101_32_mtsdf.json"
        for r in range(5):
            order = ("base", "curr") if (r % 2 == 0) else ("curr", "base")
            for side in order:
                cli_script = (base_dir if side == "base" else REPO_ROOT) / "tools" / "moonmsdf_cli.mjs"
                out_png = td_path / f"cli_{side}_{r}.png"
                t0 = time.perf_counter()
                run_cmd(
                    [
                        "node",
                        str(cli_script),
                        "job",
                        "--in",
                        str(cli_job_path),
                        "--out-png",
                        str(out_png),
                    ]
                )
                elapsed = (time.perf_counter() - t0) * 1000.0
                if side == "base":
                    cli_wall_base.append(elapsed)
                else:
                    cli_wall_curr.append(elapsed)

        # Verify CLI PNG bytes match identically
        b_png_sha = hashlib.sha256((td_path / "cli_base_0.png").read_bytes()).hexdigest()
        c_png_sha = hashlib.sha256((td_path / "cli_curr_0.png").read_bytes()).hexdigest()
        assert b_png_sha == c_png_sha, f"CLI PNG SHA mismatch: {b_png_sha} != {c_png_sha}"
        print(
            f"  - [CLI wall] atlas_101_32  : {statistics.median(cli_wall_base):7.2f} ms -> "
            f"{statistics.median(cli_wall_curr):7.2f} ms | pngSha256={c_png_sha[:12]}..."
        )

    payload = {
        "generatedAtUtc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "environment": {
            "os": f"{platform.system()} {platform.release()}",
            "arch": platform.machine(),
            "cpuCount": os.cpu_count(),
            "nodeVersion": node_version,
            "moonVersion": moon_version,
            "target": "js (release ESM via Node.js)",
        },
        "methodology": {
            "baselineRef": args.baseline,
            "baselineCommit": baseline_sha,
            "currentCommit": current_sha,
            "workingTreeDirty": dirty,
            "scheduling": "ABBA-counterbalanced fresh Node.js subprocesses per round and version",
            "rounds": args.rounds,
            "timingScope": "in-process run_job_json via process.hrtime.bigint() after warmup (excludes Node startup/file I/O); separate CLI wall-clock section includes startup & file I/O",
            "memoryScope": "OS-reported process.resourceUsage().maxRSS (peak resident set size of the Node subprocess, MiB)",
            "parityAssertion": "SHA-256 of complete JSON response (including embedded pngHex) asserted identical on every workload",
        },
        "allBitExactParity": True,
        "workloads": results,
        "cliEndToEndAtlas101x32": {
            "rounds": 5,
            "pngSha256": c_png_sha,
            "bitExactParity": True,
            "baselineWallMs": summarize(cli_wall_base),
            "currentWallMs": summarize(cli_wall_curr),
            "speedup": round(statistics.median(cli_wall_base) / statistics.median(cli_wall_curr), 3),
            "latencyDeltaPct": round(
                (statistics.median(cli_wall_curr) - statistics.median(cli_wall_base))
                / statistics.median(cli_wall_base)
                * 100.0,
                2,
            ),
        },
    }
    out_path = Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"\nBenchmark complete. Evidence written to {out_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
