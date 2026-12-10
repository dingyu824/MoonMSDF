# MoonMSDF

Pure MoonBit **Multi-Channel Signed Distance Field (SDF / PSDF / MSDF / MTSDF)** generator, SVG & TrueType outline extractor, bilinear artifact error-correction engine, atlas packer, and reconstruction evaluator — with **zero third-party runtime dependencies** and deterministic cross-backend support (`native`, `js`, `wasm-gc`).

> Status: Early development (`0.1.0-alpha.0`). See `CHANGELOG.md` for milestone progress.

## Motivation

Single-channel Signed Distance Fields (SDF) allow resolution-independent scaling for GPU/WASM text and vector graphics, but round off sharp corners because a single distance channel cannot preserve two intersecting edge gradients simultaneously.

**MoonMSDF** implements multi-channel signed distance fields (following Viktor Chlumský's `msdfgen` methodology) natively in pure MoonBit:
- **RGB MSDF** stores signed distances to color-partitioned contour edges so shaders reconstruct crisp sharp corners via `median(r, g, b)` even from compact `32×32` textures;
- **RGBA MTSDF** additionally stores the true single-channel signed distance in the Alpha channel for smooth outlines, drop shadows, and glow effects;
- **Zero C/FFI dependencies** so the same library runs identically across `native`, `js`, and `wasm-gc`.

## Planned Core Capabilities

1. Vector `Shape` / `Contour` / `EdgeSegment` (`Linear`, `Quadratic`, `Cubic`) model & full SVG `<path d="...">` parser (including elliptical arc conversion).
2. Read-only TrueType (`.ttf`) outline extractor (`head`, `maxp`, `loca`, `glyf` simple + composite glyphs, `cmap` Format 4/12, `hmtx`).
3. Exact Bézier signed distance, pseudo-distance, scanline winding sign correction, and Chlumský `Simple` / `Ink-Trap` edge coloring.
4. `SDF`, `PSDF`, `MSDF`, and `MTSDF` field generation with analytical bilinear artifact error correction.
5. Multi-glyph atlas packing with JSON UV/metrics metadata and zero-dependency PNG / PPM / PGM export.
6. Pure MoonBit bilinear reconstruction renderer and quantitative MSDF vs SDF accuracy metrics (IoU, Dice, corner error).

## Quick Verification

```powershell
moon version --all
moon fmt --check
moon check --target js --deny-warn
moon test --target js --deny-warn
```

## License

MIT License — see [LICENSE](./LICENSE). Algorithmic provenance and third-party notices are documented in [THIRD_PARTY.md](./THIRD_PARTY.md).
