# Real-Asset Verification & Accuracy Report

All measurements below are reproducible via `python tools/verify_all.py` and backed by JSON evidence under [docs/evidence/](./evidence/).

## 1. TrueType Outline & Metrics Cross-Check vs Python `fontTools` (`C2`)

- **Primary fixture**: `testdata/fonts/dejavu_sans_subset.ttf` (subset of DejaVu Sans Version 2.35, Bitstream Vera / DejaVu license, SHA-256 `a97b0733505f00ef2a4130d2b61bdf12b05baf151dd267f8958bc67eff6bfe98`, `numGlyphs = 126`, `numHMetrics = 123`).
- **Primary scope**: **All 101 glyphs** in the subset — printable ASCII (`U+0020..U+007E`, 95 glyphs including whitespace `' '`) plus all **6 real composite accented glyphs** (`Â`, `Ä`, `Ç`, `É`, `Ñ`, `Ü`).
- **Optional secondary real fonts** (discovered dynamically via installed `matplotlib` when present; skipped gracefully when absent, no hardcoded local paths):
  - `DejaVuSansMono.ttf` (SHA-256 `602ec86b8948cfcd956482fe64f94c36c867770149ef2f791d4613f443bcecb3`, `numGlyphs = 3,369`, `numHMetrics = 4` — exercises monospace trailing `hmtx` `leftSideBearing` lookup): **101/101 glyphs** (`150` contours, `2,074` points), `0` mismatches, `0.0` max diff.
  - `DejaVuSerif.ttf` (SHA-256 `107244956e9962b9e96faccdc551825e0ae0898ae13737133e1b921a2fd35ffa`, `numGlyphs = 3,525`, `numHMetrics = 3,525`): **101/101 glyphs** (`149` contours, `2,563` points), `0` mismatches, `0.0` max diff.
- **Result** ([c2_ttf_diff.json](./evidence/c2_ttf_diff.json)):
  - `unitsPerEm` (2048), `ascent`, `descent`: exact match across all fonts.
  - Primary fixture: **101/101 glyphs** (`6` composites, `150` contours, `2,011` points), exact `advanceWidth`, `leftSideBearing`, and `onCurve` flags; max coordinate diff **`0.0` font units**.
  - Combined with secondary fonts: **303/303 glyphs** (`18` composites, `449` contours, `6,648` points), **`0` mismatches**, max coordinate diff **`0.0` font units**.
  - Negative binary checks passed: OTF `'OTTO'` (`UNSUPPORTED_OUTLINE_FORMAT`), WOFF2 `'wOF2'` (`UNSUPPORTED_OUTLINE_FORMAT`), truncated header (`INVALID_TTF`), unmapped `U+4E2D` (`GLYPH_NOT_FOUND`).

## 2. 101-Glyph DejaVu Sans RGBA MTSDF Atlas (`C5`)

- **Input**: Printable ASCII (`U+0020..U+007E`) + 6 composite accents (`Â Ä Ç É Ñ Ü`) = **101 glyphs** (`100` non-empty placed + `1` whitespace), `32×32` per glyph, `cell_padding = 2`, `px_range = 4.0`.
- **Result** ([c5_atlas_check.json](./evidence/c5_atlas_check.json)):
  - Packed canvas: **`342 × 342` RGBA MTSDF** (PNG size `468,301` bytes, SHA-256 `9ad5ee1642a18ec33d022d8b109467f9300b839e2a634980c6874399adf45454`, decoded cleanly by third-party **Pillow** with valid `IHDR`/`IDAT`/`IEND` CRC-32 & zlib/Adler-32).
  - Controlled Node JS performance (see [SCALE.md](./SCALE.md) for 7-round ABBA benchmark): **`245.386 ms`** median in-process `run_job_json` (down from `395.689 ms`, `1.613×`), **`345.796 ms`** median end-to-end CLI wall time (down from `460.310 ms`, `1.331×`). *(Single-shot timing inside `c5_atlas_check.json` reflects unisolated verifier execution.)*
  - Pairwise overlaps: **`0`**. UV round-trip error: `< 1e-12`.
  - Power-of-two packing check: 5 glyphs (`ABCDE`, `32×32`) packed cleanly into **`128 × 128`**.
  - Overflow guard: packing 6 × `32×32` glyphs into `40×40` returns non-zero exit with `ATLAS_OVERFLOW` and writes no partial files.

## 3. Reconstruction Quality: SDF vs MSDF vs MTSDF (`C6`)

All 14 real assets (6 SVG icons + 8 `DejaVu Sans` glyphs) are evaluated against exact Y-monotone analytical scanline masks at `256 × 256` (`65,536` pixels, `px_range = 4.0`, `padding_px = 4.0`) ([c6_quality_metrics.json](./evidence/c6_quality_metrics.json)).

### 3.1 `32 × 32 → 256 × 256` (`8×` upscale)

| Asset | SDF IoU (Err px) | MSDF no-EC IoU (Err px) | MSDF + EC IoU (Err px) | EC Fixed px | Notes |
| --- | --- | --- | --- | --- | --- |
| `dejavu_sans/'A'` | `0.988000` (136) | `1.000000` (0) | **`1.000000` (0)** | 0 | Exact sharp-corner & triangle-hole recovery |
| `dejavu_sans/'M'` | `0.989000` (180) | `1.000000` (0) | **`1.000000` (0)** | 10 | Exact 0-error reconstruction |
| `dejavu_sans/'W'` | `0.982314` (196) | `1.000000` (0) | **`1.000000` (0)** | 24 | Exact 0-error reconstruction |
| `dejavu_sans/'X'` | `0.986100` (143) | `1.000000` (0) | **`1.000000` (0)** | 15 | Exact 0-error reconstruction |
| `dejavu_sans/'#'` | `0.977075` (303) | `0.975181` (325) | **`0.999542` (6)** | 114 | EC eliminated 319 crossing-bar errors (`-98.0%` vs SDF) |
| `dejavu_sans/'É'` (composite) | `0.970985` (217) | `0.995581` (33) | **`0.999328` (5)** | 67 | EC eliminated all 28 false-positive spikes (`-97.7%` vs SDF) |
| `dejavu_sans/'&'` | `0.982888` (207) | `0.885805` (1374) | **`0.994847` (62)** | 110 | EC eliminated 1,312 proximity-artifact errors (`-70.0%` vs SDF) |
| `dejavu_sans/'g'` | `0.985909` (155) | `0.992332` (84) | **`0.992332` (84)** | 0 | Double-story curved glyph (`-45.8%` vs SDF) |
| `svg/hollow_frame.svg` | `0.998265` (48) | `1.000000` (0) | **`1.000000` (0)** | 0 | Outer + inner 90° corners exact |
| `svg/lightning.svg` | `0.985150` (142) | `1.000000` (0) | **`1.000000` (0)** | 60 | 7 sharp corners exact |
| `svg/star.svg` | `0.980986` (224) | `0.999829` (2) | **`0.999829` (2)** | 56 | 10 sharp corners (`-99.1%` vs SDF) |
| `svg/shield_badge.svg` | `0.998347` (38) | `0.999652` (8) | **`0.999652` (8)** | 0 | Mixed lines + cubic Bézier (`-78.9%` vs SDF) |
| `svg/arrow_sharp.svg` | `0.982463` (178) | `0.993255` (68) | **`0.993652` (64)** | 31 | 1-Lipschitz EC improves both SDF and no-EC (`-64.0%` vs SDF) |
| `svg/arc_diamond_ring.svg` | **`0.993716` (154)** | `0.993068` (170) | `0.993068` (170) | 0 | Smooth circular outer arc (White); 1-ULP boundary tie-breaking on the exact 45° inner diamond (see note below) |

- **Aggregate (`32×32 → 256×256`)**: total error pixels **`2,321` (SDF) → `2,064` (MSDF no-EC) → `401` (MSDF/MTSDF + EC)** (**`-82.72%`** vs SDF, **`-80.57%`** vs no-EC); mean IoU **`0.985800` → `0.988193` → `0.998018`**.

### 3.2 `64 × 64 → 256 × 256` (`4×` upscale)

| Asset | SDF IoU (Err px) | MSDF no-EC IoU (Err px) | MSDF + EC IoU (Err px) | EC Fixed px |
| --- | --- | --- | --- | --- |
| `dejavu_sans/'A'` | `0.997526` (38) | `1.000000` (0) | **`1.000000` (0)** | 0 |
| `dejavu_sans/'M'` | `0.996795` (70) | `1.000000` (0) | **`1.000000` (0)** | 14 |
| `dejavu_sans/'W'` | `0.996637` (50) | `1.000000` (0) | **`1.000000` (0)** | 62 |
| `dejavu_sans/'X'` | `0.997274` (38) | `1.000000` (0) | **`1.000000` (0)** | 0 |
| `dejavu_sans/'#'` | `0.995262` (85) | `0.993239` (121) | **`1.000000` (0)** | 251 |
| `dejavu_sans/'É'` (composite) | `0.995245` (48) | `0.999703` (3) | **`1.000000` (0)** | 153 |
| `dejavu_sans/'&'` | `0.996702` (54) | `0.963441` (598) | **`0.998594` (23)** | 264 |
| `dejavu_sans/'g'` | `0.996495` (52) | `0.998718` (19) | **`0.998718` (19)** | 0 |
| `svg/hollow_frame.svg` | `0.999787` (8) | `1.000000` (0) | **`1.000000` (0)** | 0 |
| `svg/lightning.svg` | `0.996768` (42) | `1.000000` (0) | **`1.000000` (0)** | 84 |
| `svg/star.svg` | `0.996574` (55) | `0.999813` (3) | **`0.999813` (3)** | 106 |
| `svg/shield_badge.svg` | `0.999617` (12) | `0.999872` (4) | **`0.999872` (4)** | 0 |
| `svg/arrow_sharp.svg` | `0.993975` (82) | `0.995587` (60) | **`0.995587` (60)** | 47 |
| `svg/arc_diamond_ring.svg` | `0.995286` (157) | `0.995286` (157) | `0.995286` (157) | 0 |

- **Aggregate (`64×64 → 256×256`)**: total error pixels **`791` (SDF) → `965` (MSDF no-EC) → `266` (MSDF/MTSDF + EC)** (**`-66.37%`** vs SDF, **`-72.44%`** vs no-EC); mean IoU **`0.996710` → `0.996118` → `0.999134`**. Eight of 14 assets hit exact `0` errors (`IoU = 1.000000`), including `'#'` and composite `'É'`.

> **Boundary-case note on `svg/arc_diamond_ring.svg`**: Isolated diagnosis shows the smooth circular outer arc has identical accuracy in SDF and MSDF, and the inner 45° diamond (`|x - c| + |y - c| = r`) aligns pixel centers directly onto the exact threshold `d = 0.5 ± 1e-16` on even `32×32 → 256×256` and `64×64 → 256×256` grids, where 1-ULP floating-point rounding flips binary `>= 0.5` membership. At `32×32` this produces a 16-pixel difference (`154` vs `170`, `-0.000648` IoU); at `64×64` SDF and MSDF tie identically at `157` pixels (`0.995286` IoU). Excluding this exact-diagonal tie-breaking case, the remaining 13 assets at `64×64` drop from `634` (SDF) to `109` (MSDF+EC) error pixels (`-82.81%`).

## 4. Independent Geometry, Parity, Failure-Injection & Consumer Checks (`C1`, `C3`, `C4`, `C7`)

- **SVG grammar & arcs (`C1`, [c1_svg_report.json](./evidence/c1_svg_report.json))**: All 6 SVG fixtures, all 20 W3C `<path>` commands (`M/m/L/l/H/h/V/v/Q/q/T/t/C/c/S/s/A/a/Z/z`), packed arc flags, pure two-arc circle (`IoU = 0.999594` at `64×64 → 256×256`), and 5 malformed-input rejections passed.
- **Exact Bézier distances & coloring (`C3`, [c3_distance_coloring.json](./evidence/c3_distance_coloring.json))**: Across a 121-point query grid (`[-2, 12]^2`), max absolute error vs. independent Python golden-section reference is **`1.78e-15`** (linear), **`2.78e-15`** (quadratic), and **`2.89e-15`** (cubic), with **`0.0`** max float diff across `wasm`, `wasm-gc`, `js`, and `native`. Pseudo-distance stays bounded by true distance, `Simple` & `Ink-Trap` coloring are bit-identical across all 4 targets, zero edges are black, every sharp corner shares exactly 1 channel, and a single-edge tear-drop loop subdivides cleanly into 3 edges.
- **4-mode cross-backend parity & EC (`C4`, [c4_fields_ec.json](./evidence/c4_fields_ec.json))**: `16×16` `star` PNG streams for `sdf`, `psdf`, `msdf`, and `mtsdf` are byte-for-byte identical across `wasm`, `wasm-gc`, `js`, and `native`. Concentric same-winding squares yield `NonZero` center `2.375` (inside) vs. `EvenOdd` `-0.375` (outside); overlapping `+` cross center median is `0.825` (inside); injected `5×5 → 50×50` bilinear spike drops from `2 → 0` false-positive pixels (`detected = 2`, `corrected = 2`).
- **Independent Python SDF (`M1`, [m1_vertical_slice.json](./evidence/m1_vertical_slice.json))**: Independent Euclidean polygon SDF vs. `16×16` MTSDF Alpha channel max absolute diff **`0.001959`** (pure UNORM8 rounding limit `0.5 / 255 ≈ 0.001961`); corrupted PNG CRC byte caught.
- **CLI, README replay & independent consumers (`C7`, [c7_cli_consumers.json](./evidence/c7_cli_consumers.json))**: Unicode/space paths, non-repo CWD, overwrite refusal, deep JSON nesting (`> 64`), README MoonBit code-block replay (`--deny-warn`), Layer 1 (`git archive`), and Layer 2 (`moon package` ZIP, `.moonignore` excluding `web/` & `scripts/`) all pass identically across `wasm`, `wasm-gc`, `js`, and `native` (`CONSUMER_OK png=852 iou=1`). Layer 3 standalone registry verification is documented in [REGISTRY_RELEASE.md](./REGISTRY_RELEASE.md) via `tools/registry_consumer.py`.
