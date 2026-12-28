#!/usr/bin/env python3
"""Extracts MoonBit code blocks from README.md and replays them in an isolated consumer.

Uses only the Python standard library so it can run directly in CI without pip.
"""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
FENCE_RE = re.compile(r"```moonbit\s*\r?\n(.*?)```", re.DOTALL)


def read_module_info(mod_path: Path) -> tuple[str, str]:
    name = ""
    version = ""
    for line in mod_path.read_text(encoding="utf-8").splitlines():
        s = line.strip()
        if s.startswith("name ="):
            name = s.split("=", 1)[1].strip().strip('"')
        elif s.startswith("version ="):
            version = s.split("=", 1)[1].strip().strip('"')
    if not name or not version:
        raise RuntimeError(f"Could not parse name/version from {mod_path}")
    return name, version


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


def wrap_snippet(code: str) -> str:
    stripped = code.strip() + "\n"
    if re.search(r"\bfn\s+main\b", stripped):
        return stripped
    if re.search(r"\bfn\s+example\s*\(\s*\)", stripped):
        return stripped + "\n///|\nfn main {\n  example()\n}\n"
    if re.search(r"\bfn\s+\w+", stripped):
        return stripped + "\n///|\nfn main {\n  ()\n}\n"
    indented = "\n".join(("  " + ln if ln.strip() else "") for ln in stripped.splitlines())
    return f"///|\nfn main {{\n{indented}\n}}\n"


def copy_repo_clean(dst: Path) -> None:
    ignore = shutil.ignore_patterns(".git", "_build", ".mooncakes", "__pycache__", "*.pyc")
    shutil.copytree(REPO_ROOT, dst, ignore=ignore)


def export_git_archive(dst: Path, tmp_root: Path) -> None:
    arc = tmp_root / "head.zip"
    run_cmd(["git", "archive", "--format=zip", "-o", str(arc), "HEAD"], cwd=REPO_ROOT)
    with zipfile.ZipFile(arc) as zf:
        zf.extractall(dst)


def main() -> int:
    parser = argparse.ArgumentParser(description="Compile and run all ```moonbit blocks in README.md")
    parser.add_argument("--readme", default=str(REPO_ROOT / "README.md"), help="Path to README.md")
    parser.add_argument("--target", default="js", choices=["wasm", "wasm-gc", "js", "native"], help="MoonBit target")
    parser.add_argument(
        "--source",
        default="copy",
        choices=["copy", "archive"],
        help="Use working-tree copy or clean `git archive HEAD` snapshot (default: copy)",
    )
    args = parser.parse_args()

    readme_path = Path(args.readme)
    text = readme_path.read_text(encoding="utf-8")
    blocks = FENCE_RE.findall(text)
    if not blocks:
        raise RuntimeError(f"No ```moonbit code blocks found in {readme_path}")

    mod_name, mod_ver = read_module_info(REPO_ROOT / "moon.mod")
    print(
        f"Found {len(blocks)} ```moonbit block(s) in {readme_path.name} "
        f"(module {mod_name}@{mod_ver}, target={args.target}, source={args.source})"
    )

    with tempfile.TemporaryDirectory(prefix="moonmsdf_readme_") as td:
        root = Path(td)
        pkg_dir = root / "moonmsdf_pkg"
        if args.source == "archive":
            export_git_archive(pkg_dir, root)
        else:
            copy_repo_clean(pkg_dir)

        app = root / "readme_app"
        app.mkdir()
        (app / "moon.mod").write_text(
            f'name = "test/readme_replay"\nversion = "0.1.0"\nimport {{\n  "{mod_name}@{mod_ver}",\n}}\n',
            encoding="utf-8",
        )
        (app / "moon.pkg").write_text(
            f'import {{\n  "{mod_name}" @msdf,\n}}\n\npkgtype(kind: "executable")\n',
            encoding="utf-8",
        )
        run_cmd(["moon", "work", "init", "moonmsdf_pkg", "readme_app"], cwd=root)

        vcvars = find_vcvars() if args.target == "native" else None
        for idx, code in enumerate(blocks, start=1):
            (app / "main.mbt").write_text(wrap_snippet(code), encoding="utf-8")
            if vcvars is not None:
                run_cmd(f'call "{vcvars}" >nul && moon check --target native --deny-warn', cwd=app, shell=True)
                proc = run_cmd(f'call "{vcvars}" >nul && moon run . --target native', cwd=app, shell=True)
            else:
                run_cmd(["moon", "check", "--target", args.target, "--deny-warn"], cwd=app)
                proc = run_cmd(["moon", "run", ".", "--target", args.target], cwd=app)
            print(f"  - Block #{idx}: PASS | output: {proc.stdout.strip()!r}")

    print("README MoonBit replay: ALL PASSED.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
