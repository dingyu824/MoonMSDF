# MoonMSDF

Pure MoonBit **Multi-Channel Signed Distance Field (SDF / PSDF / MSDF / MTSDF)** generator, SVG & TrueType outline extractor, 1-Lipschitz bilinear error-correction engine, MaxRects atlas packer, and reconstruction evaluator — with **zero third-party runtime dependencies** and bit-identical cross-backend execution across `native`, `js`, and `wasm-gc`.

## Why MoonMSDF?

Single-channel Signed Distance Fields (SDF) enable scalable GPU/WASM text and vector graphics, but inevitably round off sharp corners because one distance channel cannot represent two intersecting edge gradients simultaneously.

**MoonMSDF** implements Viktor Chlumský's multi-channel signed distance field architecture natively in pure MoonBit (no FreeType/TinyXML2/libpng/C++ FFI required):
- **RGB MSDF** partitions contour edges into RGB channels so shaders reconstruct crisp corners with a single `median(r, g, b)` call even from `32×32` textures;
- **RGBA MTSDF** additionally stores the true single-channel signed distance in Alpha for outlines, drop shadows, and glows;
- **Built-in SVG & TrueType (`glyf`) parsers**, **MaxRects multi-glyph atlas packing + JSON manifest**, and **zero-dependency PNG export** work identically on `native`, `js`, and `wasm-gc`.

## Installation

Add `dingyu824/moonmsdf` to your MoonBit project:

```powershell
moon add dingyu824/moonmsdf@0.1.0
```

Then import the root facade in your `moon.pkg`:

```text
import {
  "dingyu824/moonmsdf" @msdf,
}
```

> Verified with pinned toolchain `moonc v0.10.14+7d59c7ec9` / `moon 0.1.20260920`.

## Features & Packages

| Package | Summary |
| --- | --- |
| `dingyu824/moonmsdf` | Root facade re-exporting core types and one-call helpers |
| `dingyu824/moonmsdf/geom` | `Vec2`, `Bounds` (incl. `distance_sq_to`), `SignedDistance` (orthogonality tie-breaking), `Projection`, `DistanceRange`, quadratic/cubic polynomial root solvers, exact Linear/Quadratic/Cubic Bézier signed & pseudo distances |
| `dingyu824/moonmsdf/shape` | `EdgeColor`, `EdgeSegment`, `Contour` (Green's theorem signed area), `Shape`, `ShapeBuilder`, exact Y-monotone scanlines (`NonZero` / `EvenOdd`), `MsdfError`, `ResourceLimits` |
| `dingyu824/moonmsdf/svg` | Full W3C SVG `<path d="...">` parser (`M/L/H/V/Q/T/C/S/A/Z`, packed arc flags, Appendix F.6 arc-to-cubic) and `<svg>` `viewBox` + multi-path extractor |
| `dingyu824/moonmsdf/ttf` | Pure MoonBit read-only TrueType (`head`, `maxp`, `hhea`, `hmtx`, `loca` short/long, `glyf` simple + composite affine transforms, `cmap` Format 0/4/12) outline extractor |
| `dingyu824/moonmsdf/coloring` | Deterministic SplitMix64 Chlumský `Simple` and `Ink-Trap` edge coloring with single-edge tear-drop subdivision |
| `dingyu824/moonmsdf/field` | `SDF` / `PSDF` / `MSDF` / `MTSDF` generators with bit-exact AABB pruning, overlap- & hole-aware multi-contour combiner, and zero-alloc 1-Lipschitz analytical bilinear error correction |
| `dingyu824/moonmsdf/image` | `FloatBitmap`, `ByteBitmap`, zero-dependency RFC 2083 PNG (table-driven CRC-32 + RFC 1950 deferred-modulo Adler-32) & PNM encoders, GPU-equivalent bilinear reconstructors, and IoU/Dice metrics |
| `dingyu824/moonmsdf/atlas` | Deterministic MaxRects multi-glyph atlas packer (`build_atlas` / `build_ttf_atlas`, optional power-of-two sizing) with JSON UV/metrics manifest |
| `dingyu824/moonmsdf/exchange` | Structured JSON job protocol (`single`, `compare`, `atlas`, `inspect_ttf`) with input byte & nesting depth guards |

## Quick Start (MoonBit Library)

```moonbit
///|
fn example() -> Unit {
  let shape = @msdf.shape_from_svg_path("M13 2 L3 14 H12 L11 22 L21 10 H12 Z")
    .unwrap()
  let msdf = @msdf.generate_msdf_auto(shape, 32, 32, px_range=4.0).unwrap()
  let png_bytes = @msdf.encode_field_png(msdf.bitmap).unwrap()
  let metrics = @msdf.evaluate_field_accuracy(shape, msdf, 256, 256).unwrap()
  println("PNG bytes=\{png_bytes.length()}, 8x IoU=\{metrics.iou}")
}
```

### Runnable Examples

All 5 examples compile and run across `js`, `wasm-gc`, and `native`:

```powershell
moon run examples/01_primitives --target js   # Programmatic ShapeBuilder -> MSDF + PNG
moon run examples/02_svg_icon --target js     # SVG arc + diamond hole -> MTSDF + PNG
moon run examples/03_ttf_glyph --target js    # Pure MoonBit TrueType glyph -> MSDF
moon run examples/04_atlas_pack --target js   # Multi-icon RGBA MTSDF Atlas + JSON manifest
moon run examples/05_sdf_vs_msdf --target js  # JSON compare job: SDF vs MSDF vs MTSDF
```

### CLI Usage (Thin Node File Host)

```powershell
# Build compiled MoonBit JS exchange module once:
moon build --target js --release --deny-warn

# Generate 32x32 MSDF PNG from an SVG icon:
node tools/moonmsdf_cli.mjs single --svg testdata/svg/star.svg --out star_msdf.png --mode msdf --size 32

# Generate a 101-glyph DejaVu Sans RGBA MTSDF Atlas (PNG + JSON manifest):
node tools/moonmsdf_cli.mjs ttf-atlas --ttf testdata/fonts/dejavu_sans_subset.ttf --charset ascii+accents --glyph-size 32 --mode mtsdf --out-png atlas.png --out-json atlas.json

# Compare SDF vs MSDF vs MTSDF reconstruction accuracy on a real composite glyph ('É'):
node tools/moonmsdf_cli.mjs compare --ttf testdata/fonts/dejavu_sans_subset.ttf --char "É" --size 32 --upscale 8
```

## Verification & Performance Highlights

All claims below are backed by machine-readable JSON evidence under [docs/evidence/](./docs/evidence/) (full tables in [docs/REAL_ASSETS.md](./docs/REAL_ASSETS.md) and [docs/SCALE.md](./docs/SCALE.md)):

- **Cross-backend parity & tests**: **30** `--deny-warn` unit tests and **5** runnable examples pass across `js`, `wasm-gc`, and `native`. All 4 field modes (`sdf`, `psdf`, `msdf`, `mtsdf`) emit byte-for-byte identical PNGs across all three backends, and 121-point Bézier distances match an independent Python golden-section reference within **`2.89e-15`** with **`0.0`** cross-target float diff ([c3_distance_coloring.json](./docs/evidence/c3_distance_coloring.json), [c4_fields_ec.json](./docs/evidence/c4_fields_ec.json)).
- **TrueType parity vs Python `fontTools`**: **101/101** glyphs of `dejavu_sans_subset.ttf` (6 real composites `Â Ä Ç É Ñ Ü`, `2,011` points) — and **303/303** glyphs (`6,648` points) when optional `DejaVuSansMono.ttf` (`numHMetrics = 4`) and `DejaVuSerif.ttf` are present — match with **`0` mismatches** and **`0.0` font units max diff** ([c2_ttf_diff.json](./docs/evidence/c2_ttf_diff.json)).
- **101-glyph DejaVu Sans RGBA MTSDF Atlas**: packs into `342×342` (`468,301` bytes PNG, SHA-256 `9ad5ee1642a18ec33d022d8b109467f9300b839e2a634980c6874399adf45454`), decoded by Pillow with 0 overlaps, power-of-two packing (`128×128`), and `ATLAS_OVERFLOW` guard ([c5_atlas_check.json](./docs/evidence/c5_atlas_check.json)).
- **Bit-exact hotspot optimization** (7-round ABBA benchmark, 10/10 workloads **SHA-256 identical**, Node.js `v26.14.0`, [perf_comparison.json](./docs/evidence/perf_comparison.json)):
  - `'&'` `256×256` RGBA MTSDF (no PNG): **`347.502 ms → 156.997 ms`** (**`2.213×`**, `-54.82%`);
  - 101-glyph `32×32` MTSDF atlas (in-process): **`395.689 ms → 245.386 ms`** (**`1.613×`**, `-37.99%`); end-to-end CLI wall time: **`460.310 ms → 345.796 ms`** (**`1.331×`**, `-24.88%`);
  - 101-glyph `64×64` MTSDF atlas (`662×662`, `1,753,836` bytes PNG): **`1657.192 ms → 1099.540 ms`** (**`1.507×`**, `-33.65%`).
- **Reconstruction accuracy (14 real assets: 6 SVG + 8 `DejaVu Sans` glyphs)**:
  - **`32×32 → 256×256` (`8×`)**: total error pixels **`2,321` (SDF) → `2,064` (MSDF no-EC) → `401` (MSDF/MTSDF + EC)** (**`-82.72%`** vs SDF, **`-80.57%`** vs no-EC; mean IoU `0.985800 → 0.998018`). `A`, `M`, `W`, `X`, `hollow_frame.svg`, and `lightning.svg` hit exact `IoU = 1.000000` (`0` errors); EC eliminates severe artifacts on `'#'` (`325 → 6`), `'&'` (`1,374 → 62`), and composite `'É'` (`33 → 5`).
  - **`64×64 → 256×256` (`4×`)**: total error pixels **`791` (SDF) → `266` (MSDF/MTSDF + EC)** (**`-66.37%`**; mean IoU `0.996710 → 0.999134`), with **8/14** assets reaching exact `IoU = 1.000000` (including `'#'` and `'É'`).

## Running Tests & Full Verification

```powershell
moon fmt --check
moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn
moon test --target native --deny-warn
python tools/verify_m1.py
python tools/verify_all.py
python tools/readme_check.py --target js
python tools/benchmark.py --baseline 23f75bd --rounds 7
python tools/registry_consumer.py --version 0.1.0   # After publishing to mooncakes.io
```

## Documentation & Scope Boundaries

- [Architecture & Numerical Conventions](./docs/ARCHITECTURE.md)
- [API, Error & Resource Contracts (including Non-Goals)](./docs/CONTRACT.md)
- [Real-Asset Verification & Accuracy Report](./docs/REAL_ASSETS.md)
- [Scale, Performance & Memory Report](./docs/SCALE.md)
- [Registry Release & 3-Layer Consumer Verification](./docs/REGISTRY_RELEASE.md)
- [Related Work & Mooncakes Ecosystem Gap Check](./docs/RELATED_WORK.md)
- [Third-Party Notices & Provenance](./THIRD_PARTY.md) | [AI Usage Disclosure](./AI_USAGE.md) | [Changelog](./CHANGELOG.md)

## License

MIT License — see [LICENSE](./LICENSE).
