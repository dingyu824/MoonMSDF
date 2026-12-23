# Changelog

All notable changes to `dingyu824/moonmsdf` will be documented in this file.

## [Unreleased]

## [0.1.0] - 2026-12-15

First stable release of `dingyu824/moonmsdf` — zero third-party runtime dependencies, verified across `native`, `js`, and `wasm-gc` with pinned toolchain `moonc v0.10.14+7d59c7ec9` / `moon 0.1.20260920`.

### Added
- **Core Pipeline (`geom`, `shape`, `svg`, `ttf`, `coloring`, `field`, `image`, `atlas`, `exchange`, root facade)**:
  - Exact Linear/Quadratic/Cubic Bézier signed & pseudo distances, polynomial root solvers, orthogonality tie-breaking, and `Bounds::distance_sq_to` (`geom/`).
  - `Shape`, `ShapeBuilder`, Green's theorem winding/orientation, exact Y-monotone scanlines (`NonZero` / `EvenOdd`), `MsdfError`, and `ResourceLimits` (`shape/`).
  - Full W3C SVG `<path d="...">` parser (`M/L/H/V/Q/T/C/S/A/Z`, packed arc flags, Appendix F.6 arc-to-cubic) and `<svg>` `viewBox` + multi-path extractor (`svg/`).
  - Pure MoonBit read-only TrueType parser (`head`, `maxp`, `hhea`, `hmtx` incl. monospace trailing entries, `loca` short/long, `glyf` simple + composite affine transforms, `cmap` Format 0/4/12) (`ttf/`).
  - Deterministic SplitMix64 Chlumský `Simple` and `Ink-Trap` edge coloring with single-edge tear-drop subdivision (`coloring/`).
  - `SDF` / `PSDF` / `MSDF` / `MTSDF` generators, overlap- & hole-aware multi-contour combiner, and 1-Lipschitz analytical bilinear error correction (`field/`).
  - `FloatBitmap`, `ByteBitmap`, zero-dependency RFC 2083 PNG & PNM encoders (stored-DEFLATE with IEEE CRC-32 and Adler-32), GPU-equivalent bilinear reconstructors, and IoU/Dice metrics (`image/`).
  - Deterministic MaxRects multi-glyph atlas packer (`build_atlas`, `build_ttf_atlas`, optional `power_of_two`) with JSON UV/metrics manifest (`atlas/`).
  - Structured JSON job protocol (`single`, `compare`, `atlas`, `inspect_ttf`) with input byte & nesting depth (`<= 64`) guards and JS ESM export (`exchange/`).
- **Assets, Examples & CLI**:
  - Open-licensed `testdata/fonts/dejavu_sans_subset.ttf` (DejaVu Sans 2.35 subset + verbatim `LICENSE_DEJAVU.txt`), 6 original MIT SVG icons, `testdata/PROVENANCE.json`, and 5 runnable cross-target examples (`examples/01_primitives`..`05_sdf_vs_msdf`).
  - Thin Node ESM file-I/O CLI (`tools/moonmsdf_cli.mjs`) backed by compiled MoonBit `exchange.js`.
- **Verification, Benchmarks & Release Tooling**:
  - 30 `--deny-warn` unit tests across `js`, `wasm-gc`, and `native` (covering `cmap` Format 12, monospace `hmtx`, short `loca`, `PSDF`, `EvenOdd`, multi-block PNG, and power-of-two atlas).
  - `tools/verify_m1.py` (independent Python polygon SDF & PNG CRC/zlib failure-injection verifier).
  - `tools/verify_all.py` (7-stage C1–C7 verifier emitting `docs/evidence/c1_svg_report.json` through `c7_cli_consumers.json`, 101/101 primary + optional 303/303 `fontTools` cross-check, 121-point golden-section Bézier check, 3-target 4-mode PNG parity, 101-glyph atlas + Pillow decode, `32×32` and `64×64` 14-asset quality matrices, and `git archive` + `moon package` consumers).
  - `tools/benchmark.py` (ABBA-counterbalanced before/after benchmark harness with bit-exact SHA-256 parity and `maxRSS` reporting).
  - `tools/readme_check.py` (extracts and replays `README.md` MoonBit code blocks with `--deny-warn`; integrated into CI via `--source archive`).
  - `tools/registry_consumer.py` (standalone Layer-3 `mooncakes.io` registry consumer verifier).
- **Documentation & Compliance**:
  - Added `LICENSE` (MIT), `THIRD_PARTY.md`, `AI_USAGE.md`, `docs/ARCHITECTURE.md`, `docs/CONTRACT.md`, `docs/REAL_ASSETS.md`, `docs/SCALE.md`, `docs/REGISTRY_RELEASE.md`, and `docs/RELATED_WORK.md`.
  - Pinned multi-backend CI (`.github/workflows/ci.yml`) on Linux (`native`, `js`, `wasm-gc`) and Windows (`native` + JS CLI).

### Performance
- Added bit-exact AABB distance pruning, `PreparedShape` scanline Y-range culling, zero-allocation bilinear error-correction pair checks, 256-entry table-driven PNG CRC-32, and RFC 1950 deferred-modulo Adler-32 (`be8cf16`).
- Verified 100% SHA-256 output parity across 10/10 workloads with **`1.262×–2.213×`** median in-process speedup (`'&'` `256×256` `347.502 → 156.997 ms`, 101-glyph `32×32` atlas `395.689 → 245.386 ms`, CLI wall time `460.310 → 345.796 ms`, 101-glyph `64×64` atlas `1657.192 → 1099.540 ms`; see [docs/SCALE.md](./docs/SCALE.md)).

### Fixed
- Refined multi-contour hole/overlap distance combiner (`field/generator.mbt`) to track ring and 3-level nested island boundaries (`hollow_square` errors dropped from `1,120` to `0`).
- Enforced 1-Lipschitz distance-gradient jump guard in `EdgePriority` bilinear error correction (`field/error_correction.mbt`) to preserve sharp diagonal tips while removing Voronoi spikes (`sharp_star` `102 → 2`, `lightning_bolt` `→ 0`, composite `'É'` `33 → 5`).
- Pinned official CI installer version to `MOONBIT_INSTALL_VERSION: "0.10.14+7d59c7ec9"` across Linux and Windows.
