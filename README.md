# MoonMSDF

Pure MoonBit **Multi-Channel Signed Distance Field (SDF / PSDF / MSDF / MTSDF)** generator, SVG & TrueType outline extractor, bilinear artifact error-correction engine, atlas packer, and reconstruction evaluator — with **zero third-party runtime dependencies** and deterministic cross-backend support (`native`, `js`, `wasm-gc`).

> Status: **M1 Vertical Slice Verified** (`0.1.0-alpha.0`). See [CHANGELOG.md](./CHANGELOG.md) for milestone progress.

## Motivation

Single-channel Signed Distance Fields (SDF) allow resolution-independent scaling for GPU/WASM text and vector graphics, but round off sharp corners because a single distance channel cannot preserve two intersecting edge gradients simultaneously.

**MoonMSDF** implements multi-channel signed distance fields (referencing Viktor Chlumský's MIT-licensed `msdfgen` methodology) natively in pure MoonBit:
- **RGB MSDF** stores signed distances to color-partitioned contour edges so shaders reconstruct crisp sharp corners via `median(r, g, b)` even from compact `32×32` textures;
- **RGBA MTSDF** additionally stores the true single-channel signed distance in the Alpha channel for smooth outlines, drop shadows, and glow effects;
- **Zero C/FFI dependencies** so the exact same library runs identically across `native`, `js`, and `wasm-gc`.

## Implemented Packages (M1)

| Package | Responsibility |
| --- | --- |
| `dingyu/moonmsdf/geom` | `Vec2`, `Bounds`, `SignedDistance` (orthogonality tie-breaking), `Projection`, `DistanceRange`, analytical quadratic/cubic root solvers, exact Linear/Quadratic/Cubic Bézier signed distance & pseudo-distance |
| `dingyu/moonmsdf/shape` | `EdgeColor`, `EdgeSegment` (`Linear`/`Quadratic`/`Cubic`), `Contour` (Green's theorem signed area & winding), `Shape`, `ShapeBuilder`, exact Y-monotone scanline crossings, `MsdfError`, `ResourceLimits` |
| `dingyu/moonmsdf/svg` | Full W3C SVG `<path d="...">` parser (`M/L/H/V/Q/T/C/S/A/Z`, packed arc flags, Appendix F.6 elliptical arc to cubic Bézier) and `<svg>` `viewBox` + multi-`<path>` document extractor |
| `dingyu/moonmsdf/coloring` | Deterministic SplitMix64 Chlumský `Simple` and `Ink-Trap` edge coloring with single-edge tear-drop subdivision |
| `dingyu/moonmsdf/field` | `generate_sdf`, `generate_psdf`, `generate_msdf`, `generate_mtsdf`, multi-contour overlap & hole combiner, scanline fill-rule sign correction, and analytical bilinear artifact `error_correct_msdf` |
| `dingyu/moonmsdf/image` | `FloatBitmap`, `ByteBitmap`, zero-dependency RFC 2083 PNG & PNM encoders, GPU-equivalent bilinear `render_sdf`/`render_msdf`, analytical reference mask & IoU/Dice metrics |
| `dingyu/moonmsdf` | Root facade re-exporting core types and end-to-end helper functions |

## Measured M1 Accuracy (32×32 Field → 256×256 8× Reconstruction)

Verified byte-for-byte identically across `js`, `wasm-gc`, and `native` (see [docs/evidence/m1_vertical_slice.json](./docs/evidence/m1_vertical_slice.json)):

| Shape | Single-Channel SDF IoU (Error px) | MSDF IoU (Error px) | Error Reduction |
| --- | --- | --- | --- |
| `sharp_star` (10 sharp corners) | `0.980986` (224 px) | **`0.991314`** (102 px) | **-54.5%** |
| `lightning_bolt` (7 sharp corners) | `0.985150` (142 px) | **`0.988257`** (112 px) | **-21.1%** |
| `hollow_square` (8 corners + hole) | `0.998265` (48 px) | **`0.999783`** (6 px) | **-87.5%** |
| `curved_badge` (lines + cubic Bézier) | `0.998347` (38 px) | **`0.999652`** (8 px) | **-78.9%** |

Independent Python verification (`tools/verify_m1.py`) further confirms:
- Zero-dependency RGB MSDF & RGBA MTSDF PNG exports decode cleanly in third-party **Pillow** (`IHDR`/`IDAT`/`IEND`, CRC-32, zlib/Adler-32);
- MTSDF Alpha channel matches an independent Python analytical polygon SDF within **`0.001959`** (pure 8-bit quantization bound `0.5 / 255 = 0.001961`);
- Corrupted PNG injection is detected and rejected.

## Quick Verification

```powershell
moon version --all
moon fmt --check
moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn
moon run cmd/main --target js
python tools/verify_m1.py
```

## Upcoming Milestones

- **M2**: Pure MoonBit read-only TrueType (`.ttf` `head`/`maxp`/`loca`/`glyf`/`cmap`/`hmtx`) outline extractor (simple + composite glyphs), multi-glyph atlas packing with JSON metadata, and real open-licensed `.ttf`/`.svg` asset benchmarks.
- **M3–M4**: JSON job exchange & CLI, scale/performance benchmarks, 3-layer independent consumer verification (`git archive` / `moon package` ZIP / `mooncakes.io`), and `0.1.0` registry release.

## License

MIT License — see [LICENSE](./LICENSE). Algorithmic provenance and third-party notices are documented in [THIRD_PARTY.md](./THIRD_PARTY.md).
