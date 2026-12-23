# Registry Release & 3-Layer Consumer Verification (`0.1.0`)

This document tracks the release checklist and 3-layer independent consumer verification for **`dingyu824/moonmsdf@0.1.0`**.

## 1. Release Metadata

| Field | Value |
| --- | --- |
| Module | `dingyu824/moonmsdf` |
| Version | `0.1.0` |
| License | `MIT` |
| Repository | `https://github.com/dingyu824/MoonMSDF` |
| Target Mooncakes Owner | `dingyu824` |
| Target GitHub Owner | `dingyu824` |
| Runtime Dependencies | `0` (only `moonbitlang/core`) |
| Pinned Toolchain | `moonc v0.10.14+7d59c7ec9` / `moon 0.1.20260920` (`rr_moon_mod,rr_moon_pkg`) |
| Pre-freeze Verification Base | `de7c282` |
| Release Commit (`v0.1.0` tag) | *Recorded after tagging & publishing (see Section 4)* |
| Published ZIP SHA-256 | *Computed from `moon package` on the clean tagged `v0.1.0` commit* |
| GitHub Actions CI Run (`v0.1.0`) | *Recorded after pushing `main` (see Section 4)* |

> **Note on archive digest**: Because `moon package` includes `docs/` inside `dingyu824-moonmsdf-0.1.0.zip`, embedding the ZIP's own SHA-256 inside a tracked file before packaging would create a circular hash change. The exact post-tag `dingyu824-moonmsdf-0.1.0.zip` SHA-256, `v0.1.0` commit SHA, CI run URL, and live `c7_registry_consumer.json` are recorded immediately after publishing.

## 2. Pre-Publish Verification Checklist (Layers 1 & 2)

Executed via `python tools/verify_m1.py`, `python tools/verify_all.py`, and `python tools/readme_check.py`:

- [x] `moon fmt --check` and `moon info` (`.mbti` snapshots up to date)
- [x] `moon test --deny-warn` passes (`30/30`) on `js`, `wasm-gc`, and `native`
- [x] All 5 examples (`01_primitives`..`05_sdf_vs_msdf`) run cleanly
- [x] `C1`–`C7` evidence files generated under `docs/evidence/` (`c1_svg_report.json`..`c7_cli_consumers.json`, `m1_vertical_slice.json`, `perf_comparison.json`)
- [x] `README.md` MoonBit code block replays cleanly in an isolated consumer with `--deny-warn`
- [x] **Layer 1 (`git archive HEAD`)** consumer passes identically on `js`, `wasm-gc`, and `native` (`CONSUMER_OK png=852 iou=1`)
- [x] **Layer 2 (`moon package` ZIP)** contains `LICENSE`, `README.md`, `moon.mod`, `THIRD_PARTY.md`, and passes identically on `js`, `wasm-gc`, and `native` (`CONSUMER_OK png=852 iou=1`)
- [ ] Push `main` and tag `v0.1.0` as `dingyu824`; confirm GitHub Actions 4/4 green
- [ ] Verify `moon whoami` prints `dingyu824` and run `moon publish`
- [ ] **Layer 3 (`mooncakes.io` registry)** standalone consumer passes (Section 4)

## 3. Publish Procedure (Run Manually by `dingyu824`)

```powershell
# 1. Confirm local git identity is strictly repo-local `dingyu824`
git config --list --local
git log -1 --format="%h %an <%ae> %s"

# 2. Push `main` and wait for GitHub Actions (4/4 jobs) to turn green
git push origin main

# 3. Build and record the exact archive SHA-256 from the clean frozen commit
Remove-Item -ErrorAction SilentlyContinue _build\publish\dingyu824-moonmsdf-*.zip
moon package
Get-FileHash _build\publish\dingyu824-moonmsdf-0.1.0.zip -Algorithm SHA256

# 4. Tag the release commit and push the tag
git tag -a v0.1.0 -m "Release dingyu824/moonmsdf v0.1.0"
git push origin v0.1.0

# 5. Confirm Mooncakes login identity BEFORE publishing (must print `dingyu824`)
moon whoami
# If not `dingyu824`, run `moon login` as `dingyu824` first and re-check `moon whoami`.

# 6. Publish to mooncakes.io
moon publish
```

## 4. Layer 3: Post-Publish Standalone Registry Verification

Run from the repository root (the script allocates a fresh temporary directory, asserts **no ancestor directory contains `moon.work`**, runs `moon view`, `moon add`, `moon tree --json`, and compiles/runs across `js`, `wasm-gc`, and `native`):

```powershell
python tools/registry_consumer.py --version 0.1.0 --expected-sha256 "<SHA256_FROM_STEP_3>"
```

Expected assertions recorded to `docs/evidence/c7_registry_consumer.json`:
- `moon view dingyu824/moonmsdf@0.1.0 --json` returns status `success`.
- `moon tree --json` resolves `dingyu824/moonmsdf@0.1.0` with `source.kind == "registry"` and `workspace_member == false`.
- Identical output across `js`, `wasm-gc`, and `native` with `--deny-warn`:
  `REGISTRY_CONSUMER_OK rgb=3172 rgba=1108 err=1 iou=0.9999147266990706 otf_rejected=true`.
