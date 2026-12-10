# Changelog

All notable changes to `dingyu/moonmsdf` will be documented in this file.

## [Unreleased]

### Added
- **M1 Vertical Slice**:
  - `geom`: `Vec2`, `Bounds`, `SignedDistance` (orthogonality tie-breaker), `Projection::autoframe`, `DistanceRange`, quadratic/cubic polynomial root solvers, exact Linear/Quadratic/Cubic Bézier signed distance and extended-tangent pseudo-distance.
  - `shape`: `EdgeColor`, `EdgeSegment` (with exact de Casteljau `split_in_thirds`), `Contour` (exact Green's theorem signed area), `Shape`, `ShapeBuilder`, exact Y-monotone scanline crossings, `MsdfError`, and `ResourceLimits`.
  - `svg`: Complete W3C SVG `<path d="...">` parser (`M/L/H/V/Q/T/C/S/A/Z`, packed arc flags, elliptical arc to cubic Bézier) and `<svg>` `viewBox`/multi-path document extractor.
  - `coloring`: Deterministic SplitMix64 Chlumský `Simple` and `Ink-Trap` edge coloring with tear-drop subdivision.
  - `field`: `generate_sdf`, `generate_psdf`, `generate_msdf`, `generate_mtsdf`, overlap- and hole-aware multi-contour combiner, scanline fill-rule sign correction, and analytical bilinear artifact error correction (`ErrorCorrectionMode::Disabled` / `EdgePriority` / `Indiscriminate`).
  - `image`: `FloatBitmap`, `ByteBitmap`, zero-dependency RFC 2083 PNG & PNM encoders, bilinear reconstruction renderers (`render_sdf`, `render_msdf`), analytical reference mask, and IoU/Dice metrics.
  - Root facade (`dingyu/moonmsdf`), cross-target demo (`cmd/main`), independent Python verifier (`tools/verify_m1.py`), and `docs/evidence/m1_vertical_slice.json`.
- **M0 Foundation**:
  - Initialized `dingyu/moonmsdf` module (`moon.mod`), MIT license, `THIRD_PARTY.md`, `AI_USAGE.md`, `.gitattributes`, and pinned multi-backend GitHub Actions CI (`native`, `js`, `wasm-gc`, Windows native).
