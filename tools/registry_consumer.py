#!/usr/bin/env python3
"""Layer-3 standalone mooncakes.io registry consumer verifier for MoonMSDF.

Run this AFTER publishing `dingyu824/moonmsdf@<version>` via `moon publish`.

What it verifies:
  1. Creates a fresh temporary directory and asserts NO ancestor contains `moon.work`.
  2. Queries `moon view <module>@<version> --json` from the live registry.
  3. Initializes a brand-new standalone module (NO local path dependency, NO workspace),
     runs `moon add <module>@<version>`, and inspects `moon tree --json` to confirm:
       - `status == "success"`
       - `source.kind == "registry"`
       - `workspace_member == false`
       - resolved `version == <version>`
  4. Optionally verifies a downloaded archive/module digest if `--expected-sha256` is
     provided and surfaced by `moon view --json` (or `moon.pkg`/cache metadata).
  5. Compiles (`--deny-warn`) and executes an end-to-end consumer across all requested
     targets (`js`, `wasm-gc`, `native`), exercising SVG parsing, MSDF/MTSDF generation,
     PNG encoding, 8x reconstruction accuracy, and OTF rejection, asserting 100%
     identical stdout across all targets.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
FENCE_RE = re.compile(r"```moonbit\s*\r?\n(.*?)```", re.DOTALL)

CONSUMER_MAIN = r'''///|
fn main {
  let star = match
    @msdf.shape_from_svg_path(
      "M50 5 L61 38 L96 38 L68 59 L79 93 L50 72 L21 93 L32 59 L4 38 L39 38 Z",
    ) {
    Ok(s) => s
    Err(_) => abort("svg parse failed")
  }
  let msdf = match @msdf.generate_msdf_auto(star, 32, 32, px_range=4.0) {
    Ok(f) => f
    Err(_) => abort("msdf generation failed")
  }
  let mtsdf = match @msdf.generate_mtsdf_auto(star, 16, 16, px_range=4.0) {
    Ok(f) => f
    Err(_) => abort("mtsdf generation failed")
  }
  let png_rgb = match @msdf.encode_field_png(msdf.bitmap) {
    Ok(b) => b
    Err(_) => abort("png rgb encode failed")
  }
  let png_rgba = match @msdf.encode_field_png(mtsdf.bitmap) {
    Ok(b) => b
    Err(_) => abort("png rgba encode failed")
  }
  let acc = match @msdf.evaluate_field_accuracy(star, msdf, 256, 256) {
    Ok(m) => m
    Err(_) => abort("accuracy evaluation failed")
  }
  // Negative check: OTF ('OTTO') header must be rejected cleanly with typed error
  let fake_otf : Array[Byte] = [
    b'O', b'T', b'T', b'O', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00',
    b'\x00', b'\x00',
  ]
  let otf_rejected = match @msdf.ttf_from_bytes(fake_otf) {
    Err(@shape.UnsupportedOutlineFormat(_)) => true
    _ => false
  }
  if acc.iou < 0.999 ||
    png_rgb.length() != 3172 ||
    png_rgba.length() != 1108 ||
    !otf_rejected {
    abort("registry consumer assertion failed")
  }
  println(
    "REGISTRY_CONSUMER_OK rgb=\{png_rgb.length()} rgba=\{png_rgba.length()} err=\{acc.error_pixels} iou=\{acc.iou} otf_rejected=\{otf_rejected}",
  )
}
'''


def read_default_version() -> str:
    mod_path = REPO_ROOT / "moon.mod"
    if mod_path.exists():
        for line in mod_path.read_text(encoding="utf-8").splitlines():
            s = line.strip()
            if s.startswith("version ="):
                return s.split("=", 1)[1].strip().strip('"')
    return "0.1.0"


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


def run_cmd(cmd: list[str] | str, cwd: Path, shell: bool = False) -> subprocess.CompletedProcess:
    proc = subprocess.run(
        cmd,
        cwd=cwd,
        shell=shell,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if proc.returncode != 0:
        raise RuntimeError(
            f"Command failed ({proc.returncode}): {cmd}\nCWD: {cwd}\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
        )
    return proc


def assert_no_ancestor_moon_work(path: Path) -> None:
    cur = path.resolve()
    for p in [cur, *cur.parents]:
        if (p / "moon.work").exists():
            raise RuntimeError(
                f"Isolated temp directory {cur} has an ancestor moon.work at {p / 'moon.work'}! "
                "Set TMPDIR/TEMP to a directory outside any MoonBit workspace."
            )


def extract_checksum(obj: object) -> str | None:
    if isinstance(obj, dict):
        for k, v in obj.items():
            if k.lower() in {"checksum", "sha256", "digest"} and isinstance(v, str) and len(v) >= 32:
                return v.removeprefix("sha256:").lower()
            found = extract_checksum(v)
            if found:
                return found
    elif isinstance(obj, list):
        for item in obj:
            found = extract_checksum(item)
            if found:
                return found
    return None


def wrap_readme_snippet(code: str) -> str:
    stripped = code.strip() + "\n"
    if re.search(r"\bfn\s+main\b", stripped):
        return stripped
    if re.search(r"\bfn\s+example\s*\(\s*\)", stripped):
        return stripped + "\n///|\nfn main {\n  example()\n}\n"
    if re.search(r"\bfn\s+\w+", stripped):
        return stripped + "\n///|\nfn main {\n  ()\n}\n"
    indented = "\n".join(("  " + ln if ln.strip() else "") for ln in stripped.splitlines())
    return f"///|\nfn main {{\n{indented}\n}}\n"


def main() -> int:
    parser = argparse.ArgumentParser(description="Verify standalone mooncakes.io registry install for MoonMSDF")
    parser.add_argument("--module", default="dingyu824/moonmsdf", help="Module name (default: dingyu824/moonmsdf)")
    parser.add_argument("--version", default=read_default_version(), help="Published version (default: from moon.mod)")
    parser.add_argument("--expected-sha256", default="", help="Optional expected SHA-256 of published package")
    parser.add_argument("--targets", default="wasm,wasm-gc,js,native", help="Comma-separated targets to check & run")
    parser.add_argument(
        "--readme",
        action="store_true",
        help="Also replay all ```moonbit code blocks from README.md against the installed registry package",
    )
    parser.add_argument(
        "--out",
        default=str(REPO_ROOT / "docs" / "evidence" / "c7_registry_consumer.json"),
        help="Output JSON evidence path (pass empty string to skip writing)",
    )
    args = parser.parse_args()

    spec = f"{args.module}@{args.version}"
    targets = [t.strip() for t in args.targets.split(",") if t.strip()]
    print(f"[1/4] Querying live registry metadata via `moon view {spec} --json`...")

    with tempfile.TemporaryDirectory(prefix="moonmsdf_registry_") as td:
        root = Path(td).resolve()
        assert_no_ancestor_moon_work(root)

        view_proc = run_cmd(["moon", "view", spec, "--json"], cwd=root)
        view_data = json.loads(view_proc.stdout)
        registry_checksum = extract_checksum(view_data)
        print(f"  - moon view status: {view_data.get('status')!r}, checksum={registry_checksum or 'n/a'}")

        expected = args.expected_sha256.strip().lower()
        checksum_matched: bool | None = None
        if expected:
            if registry_checksum:
                if registry_checksum != expected:
                    raise RuntimeError(
                        f"Registry checksum mismatch: got {registry_checksum}, expected {expected}"
                    )
                checksum_matched = True
                print(f"  - Checksum matches expected SHA-256 ({expected[:12]}...).")
            else:
                print("  - Note: registry metadata did not expose a checksum field; checking cached zip if present.")

        print(f"[2/4] Initializing isolated consumer (no ancestor moon.work) and running `moon add {spec}`...")
        app = root / "consumer"
        app.mkdir()
        (app / "moon.mod").write_text(
            'name = "test/registry_consumer"\nversion = "0.1.0"\n',
            encoding="utf-8",
        )
        run_cmd(["moon", "add", spec], cwd=app)

        print("[3/4] Inspecting `moon tree --json` to confirm registry resolution...")
        tree_proc = run_cmd(["moon", "tree", "--json"], cwd=app)
        tree_data = json.loads(tree_proc.stdout)
        if tree_data.get("status") != "success":
            raise RuntimeError(f"moon tree failed: {tree_data}")
        modules = tree_data.get("modules", [])
        dep = next((m for m in modules if m.get("name") == args.module), None)
        if dep is None:
            raise RuntimeError(f"Module {args.module} not found in moon tree: {tree_data}")
        source = dep.get("source", {})
        if source.get("kind") != "registry":
            raise RuntimeError(f"Expected source.kind == 'registry', got: {source}")
        if dep.get("workspace_member") is not False:
            raise RuntimeError(f"Expected workspace_member == false, got: {dep}")
        if dep.get("version") != args.version:
            raise RuntimeError(f"Expected version == {args.version}, got: {dep.get('version')}")
        print(
            f"  - Confirmed: name={dep['name']} version={dep['version']} "
            f"source.kind={source['kind']} workspace_member={dep['workspace_member']}"
        )

        # Also inspect downloaded registry archive if expected SHA-256 was not in `moon view`
        if expected and checksum_matched is None:
            zip_hits = list(app.rglob(f"*{args.version}*.zip"))
            if zip_hits:
                got_sha = hashlib.sha256(zip_hits[0].read_bytes()).hexdigest()
                if got_sha != expected:
                    raise RuntimeError(f"Downloaded zip SHA-256 mismatch: {got_sha} != {expected}")
                registry_checksum = got_sha
                checksum_matched = True

        (app / "moon.pkg").write_text(
            f'import {{\n  "{args.module}" @msdf,\n  "{args.module}/shape" @shape,\n}}\n\npkgtype(kind: "executable")\n',
            encoding="utf-8",
        )
        (app / "main.mbt").write_text(CONSUMER_MAIN, encoding="utf-8")

        print(f"[4/4] Checking (--deny-warn) and running consumer across targets: {targets}...")
        outputs: dict[str, str] = {}
        vcvars = find_vcvars()
        for target in targets:
            if target == "native" and vcvars is not None:
                run_cmd(f'call "{vcvars}" >nul && moon check --target native --deny-warn', cwd=app, shell=True)
                proc = run_cmd(f'call "{vcvars}" >nul && moon run . --target native', cwd=app, shell=True)
            else:
                run_cmd(["moon", "check", "--target", target, "--deny-warn"], cwd=app)
                proc = run_cmd(["moon", "run", ".", "--target", target], cwd=app)
            out_line = proc.stdout.strip()
            if "REGISTRY_CONSUMER_OK" not in out_line:
                raise RuntimeError(f"Unexpected output on {target}: {out_line!r}")
            outputs[target] = out_line
            print(f"  - {target:8s}: PASS | {out_line}")

        unique_outs = set(outputs.values())
        if len(unique_outs) != 1:
            raise RuntimeError(f"Cross-target outputs diverged: {outputs}")

        readme_outputs: list[str] | None = None
        if args.readme:
            readme_text = (REPO_ROOT / "README.md").read_text(encoding="utf-8")
            blocks = FENCE_RE.findall(readme_text)
            if not blocks:
                raise RuntimeError("No ```moonbit code blocks found in README.md")
            readme_outputs = []
            print(f"[5/5] Replaying {len(blocks)} README.md ```moonbit block(s) against live registry package...")
            (app / "moon.pkg").write_text(
                f'import {{\n  "{args.module}" @msdf,\n}}\n\npkgtype(kind: "executable")\n',
                encoding="utf-8",
            )
            for idx, code in enumerate(blocks, start=1):
                (app / "main.mbt").write_text(wrap_readme_snippet(code), encoding="utf-8")
                block_outs: dict[str, str] = {}
                for target in targets:
                    if target == "native" and vcvars is not None:
                        run_cmd(f'call "{vcvars}" >nul && moon check --target native --deny-warn', cwd=app, shell=True)
                        proc = run_cmd(f'call "{vcvars}" >nul && moon run . --target native', cwd=app, shell=True)
                    else:
                        run_cmd(["moon", "check", "--target", target, "--deny-warn"], cwd=app)
                        proc = run_cmd(["moon", "run", ".", "--target", target], cwd=app)
                    block_outs[target] = proc.stdout.strip()
                if len(set(block_outs.values())) != 1:
                    raise RuntimeError(f"README block #{idx} diverged across targets: {block_outs}")
                out_str = next(iter(block_outs.values()))
                readme_outputs.append(out_str)
                print(f"  - README block #{idx} ({','.join(targets)}): PASS | {out_str!r}")

    moon_version = run_cmd(["moon", "version", "--all"], cwd=REPO_ROOT).stdout.replace("\r\n", "\n").strip()
    evidence = {
        "verifiedAtUtc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "module": args.module,
        "version": args.version,
        "noAncestorMoonWork": True,
        "moonVersion": moon_version,
        "resolvedDependency": dep,
        "registryChecksum": registry_checksum,
        "expectedSha256": expected or None,
        "checksumMatched": checksum_matched,
        "targets": targets,
        "crossTargetExactParity": True,
        "output": next(iter(unique_outs)),
        "readmeReplayAgainstRegistry": readme_outputs is not None,
        "readmeReplayOutputs": readme_outputs,
        "moonViewStatus": view_data.get("status"),
        "moonViewResult": view_data.get("result"),
    }
    if args.out:
        out_path = Path(args.out)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(json.dumps(evidence, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
        print(f"Evidence written to {out_path}")

    print("\nLAYER-3 REGISTRY CONSUMER VERIFICATION PASSED.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
