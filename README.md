# MoonMSDF

[![CI](https://github.com/dingyu824/MoonMSDF/actions/workflows/ci.yml/badge.svg)](https://github.com/dingyu824/MoonMSDF/actions/workflows/ci.yml)
[![Mooncakes](https://img.shields.io/badge/mooncakes.io-dingyu824%2Fmoonmsdf-orange)](https://mooncakes.io/docs/dingyu824/moonmsdf)
[![Live Studio](https://img.shields.io/badge/Live%20Studio-GitHub%20Pages-0ea5e9)](https://dingyu824.github.io/MoonMSDF/)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](./LICENSE)
![Zero Dependencies](https://img.shields.io/badge/runtime%20deps-0-brightgreen)

Pure MoonBit **Multi-Channel Signed Distance Field (SDF / PSDF / MSDF / MTSDF)** generator, SVG & TrueType outline extractor, 1-Lipschitz bilinear error-correction engine, MaxRects atlas packer, and reconstruction evaluator — with **zero third-party runtime dependencies** and bit-identical cross-backend execution across all 4 MoonBit targets (`wasm`, `wasm-gc`, `js`, and `native`).

## Why MoonMSDF?

Single-channel Signed Distance Fields (SDF) enable scalable GPU/WASM text and vector graphics, but inevitably round off sharp corners because one distance channel cannot represent two intersecting edge gradients simultaneously.

**MoonMSDF** implements Viktor Chlumský's multi-channel signed distance field architecture natively in pure MoonBit (no FreeType/TinyXML2/libpng/C++ FFI required):
- **RGB MSDF** partitions contour edges into RGB channels so shaders reconstruct crisp corners with a single `median(r, g, b)` call even from `32×32` textures;
- **RGBA MTSDF** additionally stores the true single-channel signed distance in Alpha for outlines, drop shadows, and glows;
- **Built-in SVG & TrueType (`glyf`) parsers**, **MaxRects multi-glyph atlas packing + JSON manifest**, and **zero-dependency PNG export** work identically on `wasm`, `wasm-gc`, `js`, and `native`.

## Visual Proof (Generated Directly by MoonMSDF)

All images below are produced directly from `dingyu824/moonmsdf`'s compiled MoonBit core (`python tools/render_showcase.py`):

![MoonMSDF real-asset 32x32 to 256x256 reconstruction comparison](./docs/assets/msdf_vs_sdf_showcase.png)

*Left to right: `32×32` RGB MSDF texture, `8×` single-channel SDF (rounded corners), `8×` uncorrected MSDF (jagged cracks on `'#'`/`'&'` and composite `'É'`), and `8×` MoonMSDF + 1-Lipschitz bilinear error correction.*

![101-glyph DejaVu Sans RGBA MTSDF Atlas](./docs/assets/dejavu_101_mtsdf_atlas.png)

*Real 101-glyph `DejaVu Sans` `342×342` RGBA MTSDF atlas (RGB MSDF channels on left, Alpha true-SDF channel on right; 0 overlaps, Pillow-verified pure MoonBit PNG).*

## Installation

Add `dingyu824/moonmsdf` to your MoonBit project:

```powershell
moon add dingyu824/moonmsdf@0.1.2
```

Then import the root facade in your `moon.pkg`:

```text
import {
  "dingyu824/moonmsdf" @msdf,
}
```

> Verified with **`moonc v1.0.0-rc3+59b6157b9`** / **`moon 0.1.20261218`** across all 4 targets (`wasm`, `wasm-gc`, `js`, `native`, debug & release, `--deny-warn`, zero warning suppressions) on Ubuntu, macOS, and Windows.

## Interactive Browser Studio

Try MoonMSDF directly in your browser (compiled from pure MoonBit to standalone browser ESM with zero runtime dependencies — no backend server required):

- **Live Demo (GitHub Pages)**: [https://dingyu824.github.io/MoonMSDF/](https://dingyu824.github.io/MoonMSDF/)
- **Features**: Live SVG `<path>` / TrueType `.ttf` (built-in DejaVu Sans or drag-and-drop custom `.ttf`) MSDF/MTSDF workbench with side-by-side SDF vs. MSDF reconstruction, real-time zoom/outline/shadow preview, 101-glyph interactive RGBA MTSDF Atlas Inspector, and one-click PNG / JSON export.
- **Run locally**:

```powershell
python scripts/build-web.py
python -m http.server 8765 -d web
```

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
| `dingyu824/moonmsdf/exchange` | Structured JSON job protocol (`single`, `compare`, `atlas`, `inspect_ttf`) with streaming `pngHex` serialization and input byte / nesting depth guards |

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

### GPU Fragment Shader Integration (WGSL & GLSL)

Sample any MoonMSDF RGB (`MSDF`) or RGBA (`MTSDF`) texture with bilinear filtering (`linear`, `clamp-to-edge`) using `median(r, g, b)` for razor-sharp fills and `alpha` (MTSDF) for smooth outlines or drop shadows:

```wgsl
// WebGPU (WGSL) — MSDF fill + optional MTSDF outer outline
fn median3(r: f32, g: f32, b: f32) -> f32 {
  return max(min(r, g), min(max(r, g), b));
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
  let m = textureSample(atlas_tex, atlas_sampler, uv);
  let unit_range = vec2<f32>(u.px_range) / vec2<f32>(textureDimensions(atlas_tex));
  let screen_px_range = max(0.5 * dot(unit_range, vec2<f32>(1.0) / fwidth(uv)), 1.0);
  let fill_alpha = clamp((median3(m.r, m.g, m.b) - 0.5) * screen_px_range + 0.5, 0.0, 1.0);
  // For MTSDF outlines/shadows, use true SDF in m.a:
  let outline_alpha = clamp((m.a - (0.5 - u.outline_width)) * screen_px_range + 0.5, 0.0, 1.0);
  let color = mix(u.outline_color.rgb, u.fill_color.rgb, fill_alpha);
  return vec4<f32>(color, max(fill_alpha, outline_alpha));
}
```

```glsl
// OpenGL / WebGL2 (GLSL) — minimal MSDF sharp fill
float median(float r, float g, float b) { return max(min(r, g), min(max(r, g), b)); }
void main() {
  vec4 m = texture(u_atlas, v_uv);
  float screenPxRange = max(0.5 * dot(vec2(u_pxRange) / vec2(textureSize(u_atlas, 0)), 1.0 / fwidth(v_uv)), 1.0);
  float alpha = clamp((median(m.r, m.g, m.b) - 0.5) * screenPxRange + 0.5, 0.0, 1.0);
  fragColor = vec4(u_color.rgb, u_color.a * alpha);
}
```

### Runnable Examples

All 5 examples compile and run across `wasm`, `wasm-gc`, `js`, and `native`:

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

- **Cross-backend parity, docs & tests**: **38** `--deny-warn` unit tests (covering immutability snapshots, AABB lower-bound invariants, `cmap` Format 12, monospace `hmtx`, `CompositeDepthExceeded`, `InkTrap`, and streaming `pngHex`), 100% public API doc-comment coverage across all 10 packages, and **5** runnable examples pass across all 4 targets (`wasm`, `wasm-gc`, `js`, `native`, debug & release, zero warning suppressions). All 4 field modes (`sdf`, `psdf`, `msdf`, `mtsdf`) emit byte-for-byte identical PNGs across all 4 backends, and 121-point Bézier distances match an independent Python golden-section reference within **`2.89e-15`** with **`0.0`** cross-target float diff ([c3_distance_coloring.json](./docs/evidence/c3_distance_coloring.json), [c4_fields_ec.json](./docs/evidence/c4_fields_ec.json)).
- **TrueType parity vs Python `fontTools`**: **101/101** glyphs of `dejavu_sans_subset.ttf` (6 real composites `Â Ä Ç É Ñ Ü`, `2,011` points) — and **303/303** glyphs (`6,648` points) when optional `DejaVuSansMono.ttf` (`numHMetrics = 4`) and `DejaVuSerif.ttf` are present — match with **`0` mismatches** and **`0.0` font units max diff** ([c2_ttf_diff.json](./docs/evidence/c2_ttf_diff.json)).
- **101-glyph DejaVu Sans RGBA MTSDF Atlas**: packs into `342×342` (`468,301` bytes PNG, SHA-256 `9ad5ee1642a18ec33d022d8b109467f9300b839e2a634980c6874399adf45454`), decoded by Pillow with 0 overlaps, power-of-two packing (`128×128`), and `ATLAS_OVERFLOW` guard ([c5_atlas_check.json](./docs/evidence/c5_atlas_check.json)).
- **Two measured rounds of bit-exact optimization** (7-round ABBA benchmarks, **10/10 workloads SHA-256 identical** on both rounds, Node.js `v26.14.0`, [docs/SCALE.md](./docs/SCALE.md)):
  - **Round 1 (`v0.1.0`, `23f75bd → be8cf16`, [perf_comparison.json](./docs/evidence/perf_comparison.json))**: AABB pruning, zero-alloc EC pair check, table-driven CRC-32/Adler-32 → `'&'` `256×256` no-PNG **`347.502 → 156.997 ms`** (**`2.213×`**), 101-glyph `32×32` atlas **`395.689 → 245.386 ms`** (**`1.613×`**), `64×64` atlas **`1657.192 → 1099.540 ms`** (**`1.507×`**).
  - **Round 2 (`v0.1.1`, `75a2121 → 258ba75`, clean tree, [perf_comparison_v011.json](./docs/evidence/perf_comparison_v011.json))**: Streaming `pngHex` table & zero-copy JSON/hex indexing → 101-glyph `64×64` atlas **`1240.932 → 741.387 ms`** (**`1.674×`**, `-40.26%`) and peak RSS **`631.492 → 365.930 MiB`** (**`-265.562 MiB`**); 101-glyph `32×32` atlas **`239.799 → 206.242 ms`** (`-50.012 MiB` RSS; CLI wall **`344.381 → 302.869 ms`**).
- **Reconstruction accuracy (14 real assets: 6 SVG + 8 `DejaVu Sans` glyphs)**:
  - **`32×32 → 256×256` (`8×`)**: total error pixels **`2,321` (SDF) → `2,064` (MSDF no-EC) → `401` (MSDF/MTSDF + EC)** (**`-82.72%`** vs SDF, **`-80.57%`** vs no-EC; mean IoU `0.985800 → 0.998018`). `A`, `M`, `W`, `X`, `hollow_frame.svg`, and `lightning.svg` hit exact `IoU = 1.000000` (`0` errors); EC eliminates severe artifacts on `'#'` (`325 → 6`), `'&'` (`1,374 → 62`), and composite `'É'` (`33 → 5`).
  - **`64×64 → 256×256` (`4×`)**: total error pixels **`791` (SDF) → `266` (MSDF/MTSDF + EC)** (**`-66.37%`**; mean IoU `0.996710 → 0.999134`), with **8/14** assets reaching exact `IoU = 1.000000` (including `'#'` and `'É'`).

## Running Tests & Full Verification

```powershell
moon fmt --check
moon check --target all --deny-warn
moon test --target all --deny-warn
moon test --target all --release --deny-warn
python tools/verify_m1.py
python tools/verify_all.py
python tools/readme_check.py --target js
python tools/benchmark.py --baseline 75a2121 --rounds 7
python tools/render_showcase.py
python tools/registry_consumer.py --version 0.1.2 --readme   # After publishing to mooncakes.io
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
