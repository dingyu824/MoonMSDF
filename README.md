# MoonMSDF

Pure MoonBit **Multi-Channel Signed Distance Field (SDF / PSDF / MSDF / MTSDF)** generator, SVG & TrueType outline extractor, 1-Lipschitz bilinear error-correction engine, MaxRects atlas packer, and reconstruction evaluator — with **zero third-party runtime dependencies** and bit-identical cross-backend execution across `native`, `js`, and `wasm-gc`.

## Why MoonMSDF?

Single-channel Signed Distance Fields (SDF) enable scalable GPU/WASM text and vector graphics, but inevitably round off sharp corners because one distance channel cannot represent two intersecting edge gradients simultaneously.

**MoonMSDF** implements Viktor Chlumský's multi-channel signed distance field architecture natively in pure MoonBit (no FreeType/TinyXML2/libpng/C++ FFI required):
- **RGB MSDF** partitions contour edges into RGB channels so shaders reconstruct crisp corners with a single `median(r, g, b)` call even from `32×32` textures;
- **RGBA MTSDF** additionally stores the true single-channel signed distance in Alpha for outlines, drop shadows, and glows;
- **Built-in SVG & TrueType (`glyf`) parsers**, **MaxRects multi-glyph atlas packing + JSON manifest**, and **zero-dependency PNG export** work identically on `native`, `js`, and `wasm-gc`.

## Features & Packages

| Package | Summary |
| --- | --- |
| `dingyu/moonmsdf` | Root facade re-exporting core types and one-call helpers |
| `dingyu/moonmsdf/geom` | `Vec2`, `Bounds`, `SignedDistance` (orthogonality tie-breaking), `Projection`, `DistanceRange`, quadratic/cubic polynomial root solvers, exact Linear/Quadratic/Cubic Bézier signed & pseudo distances |
| `dingyu/moonmsdf/shape` | `EdgeColor`, `EdgeSegment`, `Contour` (Green's theorem signed area), `Shape`, `ShapeBuilder`, exact Y-monotone scanlines, `MsdfError`, `ResourceLimits` |
| `dingyu/moonmsdf/svg` | Full W3C SVG `<path d="...">` parser (`M/L/H/V/Q/T/C/S/A/Z`, packed arc flags, Appendix F.6 arc-to-cubic) and `<svg>` `viewBox` + multi-path extractor |
| `dingyu/moonmsdf/ttf` | Pure MoonBit read-only TrueType (`head`, `maxp`, `hhea`, `hmtx`, `loca`, `glyf` simple + composite affine transforms, `cmap` Format 4/12) outline extractor |
| `dingyu/moonmsdf/coloring` | Deterministic SplitMix64 Chlumský `Simple` and `Ink-Trap` edge coloring with single-edge tear-drop subdivision |
| `dingyu/moonmsdf/field` | `SDF` / `PSDF` / `MSDF` / `MTSDF` generators, overlap- & hole-aware multi-contour combiner, and 1-Lipschitz analytical bilinear error correction |
| `dingyu/moonmsdf/image` | `FloatBitmap`, `ByteBitmap`, zero-dependency RFC 2083 PNG & PNM encoders, GPU-equivalent bilinear reconstructors, and IoU/Dice metrics |
| `dingyu/moonmsdf/atlas` | Deterministic MaxRects multi-glyph atlas packer (`build_atlas` / `build_ttf_atlas`) with JSON UV/metrics manifest |
| `dingyu/moonmsdf/exchange` | Structured JSON job protocol (`single`, `compare`, `atlas`, `inspect_ttf`) with input byte & nesting depth guards |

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

## Real-Asset Verification Highlights

Measured at `32×32 → 256×256` (`8×` upscale, `65,536` pixels) across 14 real assets (6 SVG icons + 8 `DejaVu Sans` `.ttf` glyphs — full table in [docs/REAL_ASSETS.md](./docs/REAL_ASSETS.md)):

- **TrueType parity vs Python `fontTools`**: 21 glyphs (including all 6 real composite accented glyphs `Â Ä Ç É Ñ Ü`) verified point-for-point with **`0.0` font units max coordinate diff** ([c2_ttf_diff.json](./docs/evidence/c2_ttf_diff.json)).
- **101-glyph DejaVu Sans RGBA MTSDF Atlas**: packs into `342×342` (`468,301` bytes PNG) in **`~550 ms`** on Node JS, verified by Pillow with 0 overlaps ([c5_atlas_check.json](./docs/evidence/c5_atlas_check.json)).
- **Aggregate reconstruction accuracy**: total error pixels dropped from **`2,321` (SDF) → `401` (MSDF/MTSDF)** (**`-82.72%`**); real `DejaVu Sans` glyphs `A`, `M`, `W`, `X` hit exact **`IoU = 1.000000`** (`0` errors out of `65,536`), while 1-Lipschitz bilinear error correction eliminated severe proximity/crossing artifacts on `'#'` (`325 → 6` errors), `'&'` (`1,374 → 62` errors), and composite glyph `'É'` (`33 → 5` errors, `IoU = 0.999328`) ([c6_quality_metrics.json](./docs/evidence/c6_quality_metrics.json)).

## Running Tests & Full Verification

```powershell
moon fmt --check
moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn
moon test --target native --deny-warn
python tools/verify_m1.py
python tools/verify_all.py
```

## Documentation & Scope Boundaries

- [Architecture & Numerical Conventions](./docs/ARCHITECTURE.md)
- [API, Error & Resource Contracts (including Non-Goals)](./docs/CONTRACT.md)
- [Real-Asset Verification & Accuracy Report](./docs/REAL_ASSETS.md)
- [Related Work & Mooncakes Ecosystem Gap Check](./docs/RELATED_WORK.md)
- [Third-Party Notices & Provenance](./THIRD_PARTY.md) | [AI Usage Disclosure](./AI_USAGE.md) | [Changelog](./CHANGELOG.md)

## License

MIT License — see [LICENSE](./LICENSE).
