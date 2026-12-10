# Changelog

All notable changes to `dingyu/moonmsdf` will be documented in this file.

## [Unreleased]

### Added
- **Documentation & CI**:
  - Added [docs/ARCHITECTURE.md](./docs/ARCHITECTURE.md), [docs/CONTRACT.md](./docs/CONTRACT.md), [docs/REAL_ASSETS.md](./docs/REAL_ASSETS.md), and [docs/RELATED_WORK.md](./docs/RELATED_WORK.md).
  - Upgraded `.github/workflows/ci.yml` to run all 5 examples across Linux (`native`, `js`, `wasm-gc`), release JS CLI verification, `moon package`, and Windows native + JS CLI checks.
- **Verification & CLI**:
  - Added thin Node ESM file-I/O CLI (`tools/moonmsdf_cli.mjs`) backed by compiled MoonBit `exchange.js`.
  - Added full 5-stage independent verifier (`tools/verify_all.py`): Python `fontTools` 21-glyph TrueType point-by-point cross-check (`0.0` diff), 101-glyph DejaVu Sans RGBA MTSDF atlas + Pillow decode, 14-asset quality benchmark (`-82.72%` total errors vs SDF), Chinese/space path CLI & overwrite protection tests, and 2-layer independent consumer checks (`git archive` & `moon package` ZIP across `js`/`wasm-gc`/`native`).
- **Assets & Examples**:
  - Added open-licensed `testdata/fonts/dejavu_sans_subset.ttf` (DejaVu Sans 2.35 subset + verbatim license), 6 SVG icon fixtures, `testdata/PROVENANCE.json`, and 5 runnable MoonBit examples (`examples/01_primitives`..`05_sdf_vs_msdf`).
- **M2 Core (`ttf`, `atlas`, `exchange`)**:
  - Implemented pure MoonBit read-only TrueType (`head`/`maxp`/`hhea`/`hmtx`/`loca`/`glyf` simple + composite/`cmap` Format 4 & 12) outline extractor (`ttf/`).
  - Implemented deterministic MaxRects multi-glyph atlas packer (`atlas/`) with JSON UV/metrics manifest and PNG export.
  - Implemented structured JSON job protocol (`exchange/`) with input byte & nesting depth guards and wired all modules into root facade `dingyu/moonmsdf`.
- **M1 Core (`geom`, `shape`, `svg`, `coloring`, `field`, `image`)**:
  - Implemented exact Bézier signed/pseudo distances, orthogonality tie-breaking, Y-monotone scanlines, full W3C SVG path & document parser, SplitMix64 Chlumský Simple/Ink-Trap edge coloring, SDF/PSDF/MSDF/MTSDF generators, 1-Lipschitz bilinear artifact error correction, zero-dependency PNG/PNM encoders, and reconstruction evaluator.
- **M0 Foundation**:
  - Initialized `dingyu/moonmsdf`, MIT license, `THIRD_PARTY.md`, `AI_USAGE.md`, `.gitattributes`, and pinned multi-backend CI.

### Fixed
- Refined multi-contour hole/overlap distance combiner (`field/generator.mbt`) to accurately track ring & 3-level nested island boundaries (`hollow_square` errors dropped from 1,120 to 0).
- Enforced 1-Lipschitz distance-gradient jump guard in `EdgePriority` bilinear error correction (`field/error_correction.mbt`) so sharp diagonal tips are preserved while discontinuous Voronoi artifacts are eliminated (`sharp_star` errors dropped from 102 to 2; `lightning_bolt` dropped to 0; composite `É` false positives dropped from 28 to 0).
