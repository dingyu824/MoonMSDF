# Registry Release & 3-Layer Consumer Verification (`0.1.2`, `0.1.1` & `0.1.0`)

This document tracks the release history and 3-layer independent consumer verification for **`dingyu824/moonmsdf`**.

## 1. Published Release `0.1.2` (Latest on `mooncakes.io`)

| Field | Value |
| --- | --- |
| Module | `dingyu824/moonmsdf` |
| Version | `0.1.2` (`latest_version`) |
| License | `MIT` |
| Repository | `https://github.com/dingyu824/MoonMSDF` |
| GitHub Release | [v0.1.2](https://github.com/dingyu824/MoonMSDF/releases/tag/v0.1.2) |
| Live Browser Studio (GitHub Pages) | [https://dingyu824.github.io/MoonMSDF/](https://dingyu824.github.io/MoonMSDF/) ([Pages Run #52272812780](https://github.com/dingyu824/MoonMSDF/actions/runs/52272812780)) |
| Mooncakes Page | `https://mooncakes.io/docs/dingyu824/moonmsdf` |
| Mooncakes / GitHub Owner | `dingyu824` |
| Runtime Dependencies | `0` (only `moonbitlang/core`) |
| Toolchain | `moonc v1.0.0-rc3+59b6157b9` / `moon 0.1.20261218` (zero warning suppressions) |
| Verified Targets | `wasm`, `wasm-gc`, `js`, `native` (debug & release, `--deny-warn`) |
| Release Commit (`v0.1.2` tag) | `0d247ed8668bdd2228d26cc4a496b39774aea696` (`0d247ed`) |
| Published Timestamp (UTC) | `2026-12-28T09:52:39Z` |
| Published Archive | `dingyu824-moonmsdf-0.1.2.zip` (`435,922` bytes; `.moonignore` excludes `web/` & `scripts/`) |
| Published Archive SHA-256 | `d42bb31e4285937e02731fc962d54db21a330aa153e875e24457193372f472f9` (exact match with `mooncakes.io` registry `checksum`) |

### Completed 3-Layer Verification (`0.1.2`)

Executed on `2026-12-28T09:53:34Z` via `python tools/verify_m1.py`, `python tools/verify_all.py`, `python tools/readme_check.py --source archive`, and:

```powershell
python tools/registry_consumer.py --version 0.1.2 --expected-sha256 d42bb31e4285937e02731fc962d54db21a330aa153e875e24457193372f472f9 --readme
```

- [x] `moon fmt --check`, `moon info` (`.mbti` clean), `38/38` `--deny-warn` unit tests across all 4 targets (`wasm`, `wasm-gc`, `js`, `native`) in both debug and release modes, 5 examples across all 4 targets
- [x] **Layer 1 (`git archive`)**: `wasm` / `wasm-gc` / `js` / `native` identical (`CONSUMER_OK png=852 iou=1`, [c7_cli_consumers.json](./evidence/c7_cli_consumers.json))
- [x] **Layer 2 (`moon package` ZIP)**: required files verified (`LICENSE`, `README.md`, `moon.mod`, `THIRD_PARTY.md`), `.moonignore` verified (`web/` & `scripts/` excluded), `wasm` / `wasm-gc` / `js` / `native` identical (`CONSUMER_OK png=852 iou=1`)
- [x] **Layer 3 (`mooncakes.io` live registry + `--readme`)** ([c7_registry_consumer.json](./evidence/c7_registry_consumer.json)):
  - Isolated temporary directory confirmed **no ancestor `moon.work`** (`noAncestorMoonWork: true`).
  - `moon view dingyu824/moonmsdf@0.1.2 --json` returned `status: "success"` with registry `checksum = d42bb31e4285937e02731fc962d54db21a330aa153e875e24457193372f472f9` (`checksumMatched: true`).
  - `moon add dingyu824/moonmsdf@0.1.2` + `moon tree --json` resolved `name = "dingyu824/moonmsdf"`, `version = "0.1.2"`, `source.kind = "registry"`, `workspace_member = false`.
  - Consumer compiled (`--deny-warn`) and ran identically across `wasm`, `wasm-gc`, `js`, and `native`: `REGISTRY_CONSUMER_OK rgb=3172 rgba=1108 err=1 iou=0.9999147266990706 otf_rejected=true`.
  - `README.md` Quick Start replayed (`--deny-warn`) against the live registry package identically across `wasm`, `wasm-gc`, `js`, and `native`: `PNG bytes=3172, 8x IoU=1`.

---

## 2. Published Release `0.1.1` (Previously Published on `mooncakes.io`)

| Field | Value |
| --- | --- |
| Module | `dingyu824/moonmsdf` |
| Version | `0.1.1` (`latest_version`) |
| License | `MIT` |
| Repository | `https://github.com/dingyu824/MoonMSDF` |
| GitHub Release | [v0.1.1](https://github.com/dingyu824/MoonMSDF/releases/tag/v0.1.1) |
| Mooncakes Page | `https://mooncakes.io/docs/dingyu824/moonmsdf` |
| Mooncakes / GitHub Owner | `dingyu824` |
| Runtime Dependencies | `0` (only `moonbitlang/core`) |
| Pinned Toolchain | `moonc v0.10.14+7d59c7ec9` / `moon 0.1.20260920` (`rr_moon_mod,rr_moon_pkg`) |
| Release Commit (`v0.1.1` tag) | `69a105f088dc43c8be1c7fb6ed5cd6d1f685beb0` (`69a105f`) |
| Published Timestamp (UTC) | `2026-12-28T09:08:32Z` |
| Published Archive | `dingyu824-moonmsdf-0.1.1.zip` (`433,822` bytes) |
| Published Archive SHA-256 | `4f967f0bae31e2d01a8c4126f8c8ba8fd9ff8cd8b35566994ade3e5faf7ee6ef` (exact match with `mooncakes.io` registry `checksum`) |
| GitHub Actions CI Run (`v0.1.1`) | [Run #52256220206](https://github.com/dingyu824/MoonMSDF/actions/runs/52256220206) (4/4 green across Linux `native`/`js`/`wasm-gc` and Windows `native + js CLI`) |

### Completed 3-Layer Verification (`0.1.1`)

Executed on `2026-12-28T09:09:47Z` via `python tools/verify_m1.py`, `python tools/verify_all.py`, `python tools/readme_check.py --source archive`, and:

```powershell
python tools/registry_consumer.py --version 0.1.1 --expected-sha256 4f967f0bae31e2d01a8c4126f8c8ba8fd9ff8cd8b35566994ade3e5faf7ee6ef --readme
```

- [x] `moon fmt --check`, `moon info` (`.mbti` clean), `38/38` `--deny-warn` unit tests across `js`, `wasm-gc`, and `native`, 100% public API doc comments across all 10 packages, 5 examples on all 3 targets
- [x] **Layer 1 (`git archive`)**: `js` / `wasm-gc` / `native` identical (`CONSUMER_OK png=852 iou=1`, [c7_cli_consumers.json](./evidence/c7_cli_consumers.json))
- [x] **Layer 2 (`moon package` ZIP)**: required files verified (`LICENSE`, `README.md`, `moon.mod`, `THIRD_PARTY.md`), `js` / `wasm-gc` / `native` identical (`CONSUMER_OK png=852 iou=1`)
- [x] **Layer 3 (`mooncakes.io` live registry + `--readme`)** ([c7_registry_consumer.json](./evidence/c7_registry_consumer.json)):
  - Isolated temporary directory confirmed **no ancestor `moon.work`** (`noAncestorMoonWork: true`).
  - `moon view dingyu824/moonmsdf@0.1.1 --json` returned `status: "success"` with registry `checksum = 4f967f0bae31e2d01a8c4126f8c8ba8fd9ff8cd8b35566994ade3e5faf7ee6ef` (`checksumMatched: true`).
  - `moon add dingyu824/moonmsdf@0.1.1` + `moon tree --json` resolved `name = "dingyu824/moonmsdf"`, `version = "0.1.1"`, `source.kind = "registry"`, `workspace_member = false`.
  - Consumer compiled (`--deny-warn`) and ran identically across `js`, `wasm-gc`, and `native`: `REGISTRY_CONSUMER_OK rgb=3172 rgba=1108 err=1 iou=0.9999147266990706 otf_rejected=true`.
  - `README.md` Quick Start replayed (`--deny-warn`) against the live registry package identically across `js`, `wasm-gc`, and `native`: `PNG bytes=3172, 8x IoU=1`.

---

## 3. Published Release `0.1.0` (Initial Stable Baseline)

| Field | Value |
| --- | --- |
| Release Commit (`v0.1.0` tag) | `75a21214161ab3ae27f19c5df438cad568577138` (`75a2121`) |
| GitHub Release | [v0.1.0](https://github.com/dingyu824/MoonMSDF/releases/tag/v0.1.0) |
| Published Timestamp (UTC) | `2026-12-23T08:55:40Z` (`Server status: 200 OK`) |
| Published Archive | `dingyu824-moonmsdf-0.1.0.zip` (`173,124` bytes) |
| Published Archive SHA-256 | `383f1ddd1b6a9750f4d3dc2ab67fbaaeefe21da4a9b65f3cb7615dcb70ad3259` (exact match with `mooncakes.io` registry `checksum`) |
| GitHub Actions CI Run (`v0.1.0`) | [Run #51291265814](https://github.com/dingyu824/MoonMSDF/actions/runs/51291265814) (4/4 green) |
| Post-Publish Docs CI Run (`586c6d2`) | [Run #51293300368](https://github.com/dingyu824/MoonMSDF/actions/runs/51293300368) (4/4 green) |
