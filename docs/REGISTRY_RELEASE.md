# Registry Release & 3-Layer Consumer Verification (`0.1.0`)

This document tracks the release checklist and completed 3-layer independent consumer verification for **`dingyu824/moonmsdf@0.1.0`**.

## 1. Release Metadata

| Field | Value |
| --- | --- |
| Module | `dingyu824/moonmsdf` |
| Version | `0.1.0` |
| License | `MIT` |
| Repository | `https://github.com/dingyu824/MoonMSDF` |
| Mooncakes Page | `https://mooncakes.io/docs/dingyu824/moonmsdf` |
| Mooncakes Owner | `dingyu824` |
| GitHub Owner | `dingyu824` |
| Runtime Dependencies | `0` (only `moonbitlang/core`) |
| Pinned Toolchain | `moonc v0.10.14+7d59c7ec9` / `moon 0.1.20260920` (`rr_moon_mod,rr_moon_pkg`) |
| Release Commit (`v0.1.0` tag) | `75a21214161ab3ae27f19c5df438cad568577138` (`75a2121`) |
| Published Timestamp (UTC) | `2026-12-23T08:55:40Z` (`Server status: 200 OK`) |
| Published Archive | `dingyu824-moonmsdf-0.1.0.zip` (`173,124` bytes) |
| Published Archive SHA-256 | `383f1ddd1b6a9750f4d3dc2ab67fbaaeefe21da4a9b65f3cb7615dcb70ad3259` (exact match with `mooncakes.io` registry `checksum`) |
| GitHub Actions CI Run (`v0.1.0`) | [Run #51291265814](https://github.com/dingyu824/MoonMSDF/actions/runs/51291265814) (verified for `75a2121`) |

> **Note on archive digest**: Because `moon package` includes `docs/` inside `dingyu824-moonmsdf-0.1.0.zip`, this post-publish ledger update and `docs/evidence/c7_registry_consumer.json` are committed on `main` after tagging & publishing `v0.1.0` (`75a2121`), keeping the tagged `v0.1.0` archive SHA-256 (`383f1ddd1b6a...`) cryptographically matched 1:1 against the live `mooncakes.io` registry.

## 2. 3-Layer Verification Checklist

Executed via `python tools/verify_m1.py`, `python tools/verify_all.py`, `python tools/readme_check.py`, and `python tools/registry_consumer.py`:

- [x] `moon fmt --check` and `moon info` (`.mbti` snapshots up to date)
- [x] `moon test --deny-warn` passes (`30/30`) on `js`, `wasm-gc`, and `native`
- [x] All 5 examples (`01_primitives`..`05_sdf_vs_msdf`) run cleanly across targets
- [x] `C1`–`C7` evidence files generated under `docs/evidence/` (`c1_svg_report.json`..`c7_cli_consumers.json`, `c7_registry_consumer.json`, `m1_vertical_slice.json`, `perf_comparison.json`)
- [x] `README.md` MoonBit code block replays cleanly from `git archive` with `--deny-warn`
- [x] **Layer 1 (`git archive HEAD`)** consumer passes identically on `js`, `wasm-gc`, and `native` (`CONSUMER_OK png=852 iou=1`, [c7_cli_consumers.json](./evidence/c7_cli_consumers.json))
- [x] **Layer 2 (`moon package` ZIP)** contains `LICENSE`, `README.md`, `moon.mod`, `THIRD_PARTY.md`, and passes identically on `js`, `wasm-gc`, and `native` (`CONSUMER_OK png=852 iou=1`, [c7_cli_consumers.json](./evidence/c7_cli_consumers.json))
- [x] Push `main` and tag `v0.1.0` (`75a2121`) as `dingyu824`
- [x] Confirm `moon whoami` prints `dingyu824` and publish `dingyu824/moonmsdf@0.1.0` (`Server status: 200 OK`)
- [x] **Layer 3 (`mooncakes.io` registry)** standalone consumer passes identically on `js`, `wasm-gc`, and `native` ([c7_registry_consumer.json](./evidence/c7_registry_consumer.json))

## 3. Layer-3 Standalone Registry Verification Result

Command executed on `2026-12-23T08:56:46Z`:

```powershell
python tools/registry_consumer.py --version 0.1.0 --expected-sha256 383f1ddd1b6a9750f4d3dc2ab67fbaaeefe21da4a9b65f3cb7615dcb70ad3259
```

Verified assertions recorded in [docs/evidence/c7_registry_consumer.json](./evidence/c7_registry_consumer.json):
- Isolated temporary directory verified to have **no ancestor `moon.work`** (`noAncestorMoonWork: true`).
- `moon view dingyu824/moonmsdf@0.1.0 --json` returned `status: "success"` with registry `checksum = 383f1ddd1b6a9750f4d3dc2ab67fbaaeefe21da4a9b65f3cb7615dcb70ad3259` (`checksumMatched: true`).
- `moon add dingyu824/moonmsdf@0.1.0` + `moon tree --json` resolved:
  - `name = "dingyu824/moonmsdf"`
  - `version = "0.1.0"`
  - `source.kind = "registry"`
  - `workspace_member = false`
- `moon check --deny-warn` & `moon run` across `js`, `wasm-gc`, and `native` produced 100% identical output:
  `REGISTRY_CONSUMER_OK rgb=3172 rgba=1108 err=1 iou=0.9999147266990706 otf_rejected=true`.
