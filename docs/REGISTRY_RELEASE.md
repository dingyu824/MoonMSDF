# Registry Release & 3-Layer Consumer Verification (`0.1.0` & `0.1.1`)

This document tracks the release history and 3-layer independent consumer verification for **`dingyu824/moonmsdf`**.

## 1. Release `0.1.1` (Current Release Candidate)

| Field | Value |
| --- | --- |
| Module | `dingyu824/moonmsdf` |
| Version | `0.1.1` |
| License | `MIT` |
| Repository | `https://github.com/dingyu824/MoonMSDF` |
| Mooncakes Page | `https://mooncakes.io/docs/dingyu824/moonmsdf` |
| Mooncakes / GitHub Owner | `dingyu824` |
| Runtime Dependencies | `0` (only `moonbitlang/core`) |
| Pinned Toolchain | `moonc v0.10.14+7d59c7ec9` / `moon 0.1.20260920` (`rr_moon_mod,rr_moon_pkg`) |
| Pre-Publish Verification | 38/38 `--deny-warn` tests (`js`/`wasm-gc`/`native`), 100% public API doc comments, `verify_m1.py`, 7-stage `verify_all.py`, `readme_check.py --source archive`, ABBA `perf_comparison_v011.json` (`dirty=false`) |
| Release Commit (`v0.1.1` tag) | *Recorded after tagging & publishing `v0.1.1`* |
| Published Archive SHA-256 | *Computed from `moon package` on the clean tagged `v0.1.1` commit* |

### Publish & Layer-3 Verification Commands for `0.1.1`

```powershell
# 1. Push main and confirm GitHub Actions 4/4 green
git push origin main

# 2. Tag and push v0.1.1, confirm `moon whoami` prints `dingyu824`, then publish
git tag -a v0.1.1 -m "Release dingyu824/moonmsdf v0.1.1"
git push origin v0.1.1
moon whoami
moon publish

# 3. Run Layer-3 standalone registry consumer + README replay across js/wasm-gc/native
python tools/registry_consumer.py --version 0.1.1 --expected-sha256 "<SHA256>" --readme
```

---

## 2. Published Release `0.1.0` (Verified Baseline on `mooncakes.io`)

| Field | Value |
| --- | --- |
| Release Commit (`v0.1.0` tag) | `75a21214161ab3ae27f19c5df438cad568577138` (`75a2121`) |
| Published Timestamp (UTC) | `2026-12-23T08:55:40Z` (`Server status: 200 OK`) |
| Published Archive | `dingyu824-moonmsdf-0.1.0.zip` (`173,124` bytes) |
| Published Archive SHA-256 | `383f1ddd1b6a9750f4d3dc2ab67fbaaeefe21da4a9b65f3cb7615dcb70ad3259` (exact match with `mooncakes.io` registry `checksum`) |
| GitHub Actions CI Run (`v0.1.0`) | [Run #51291265814](https://github.com/dingyu824/MoonMSDF/actions/runs/51291265814) (4/4 green) |
| Post-Publish Docs CI Run (`586c6d2`) | [Run #51293300368](https://github.com/dingyu824/MoonMSDF/actions/runs/51293300368) (4/4 green) |

### Completed 3-Layer Verification (`0.1.0`)

- [x] **Layer 1 (`git archive`)**: `js` / `wasm-gc` / `native` identical (`CONSUMER_OK png=852 iou=1`, [c7_cli_consumers.json](./evidence/c7_cli_consumers.json))
- [x] **Layer 2 (`moon package` ZIP)**: required files checked (`LICENSE`, `README.md`, `moon.mod`, `THIRD_PARTY.md`), `js` / `wasm-gc` / `native` identical (`CONSUMER_OK png=852 iou=1`)
- [x] **Layer 3 (`mooncakes.io` live registry + `--readme`)**: isolated temp directory with **no ancestor `moon.work`**, `moon view` checksum matched (`383f1ddd1b6a...`), `moon tree --json` confirmed `source.kind = "registry"` & `workspace_member = false`, consumer & `README.md` Quick Start both passed identically across `js`, `wasm-gc`, and `native` (`REGISTRY_CONSUMER_OK rgb=3172 rgba=1108 err=1 iou=0.9999147266990706 otf_rejected=true` & `PNG bytes=3172, 8x IoU=1`, [c7_registry_consumer.json](./evidence/c7_registry_consumer.json))
