# Real-Asset Verification & Accuracy Report

All measurements below are reproducible via `python tools/verify_all.py` on commit `6f89272`+ and backed by JSON evidence under `docs/evidence/`.

## 1. TrueType Outline & Metrics Cross-Check vs Python `fontTools` (`C2`)

- **Fixture**: `testdata/fonts/dejavu_sans_subset.ttf` (subset of DejaVu Sans Version 2.35, Bitstream Vera / DejaVu license, SHA-256 `a97b0733505f00ef2a4130d2b61bdf12b05baf151dd267f8958bc67eff6bfe98`).
- **Scope**: 21 glyphs — 14 simple glyphs (`A`, `M`, `W`, `V`, `X`, `#`, `&`, `K`, `O`, `B`, `g`, `e`, `@`, `8`), 1 empty whitespace glyph (`' '`), and all **6 real composite accented glyphs** (`Â`, `Ä`, `Ç`, `É`, `Ñ`, `Ü`).
- **Result** ([c2_ttf_diff.json](./evidence/c2_ttf_diff.json)):
  - `unitsPerEm` (2048), `ascent` (1901), `descent` (-483): exact match.
  - Per-glyph `advanceWidth`, `leftSideBearing`, `contourCount`, point count, and `onCurve` flags: **21/21 exact match**.
  - Maximum coordinate difference across every point of all 21 glyphs (including composite affine transforms): **`0.0` font units**.

## 2. 101-Glyph DejaVu Sans RGBA MTSDF Atlas (`C5`)

- **Input**: Printable ASCII (`U+0020..U+007E`) + 6 composite accents (`Â Ä Ç É Ñ Ü`) = **101 glyphs** (`100` non-empty placed + `1` whitespace), `32×32` per glyph, `cell_padding = 2`, `px_range = 4.0`.
- **Result** ([c5_atlas_check.json](./evidence/c5_atlas_check.json)):
  - Packed canvas: **`342 × 342` RGBA MTSDF** (PNG size `468,301` bytes, SHA-256 `9ad5ee1642a18ec33d022d8b109467f9300b839e2a634980c6874399adf45454`, decoded cleanly by third-party **Pillow** with valid `IHDR`/`IDAT`/`IEND` CRC-32 & zlib/Adler-32).
  - End-to-end Node JS runtime (including TTF parse, 100 glyph MTSDF + error correction, MaxRects packing, PNG & JSON write): **`549.8 ms`**.
  - Pairwise overlaps: **`0`**. UV round-trip error: `< 1e-12`.
  - Overflow guard: packing 6 × `32×32` glyphs into `40×40` returns non-zero exit with `ATLAS_OVERFLOW` and writes no partial files.

## 3. Low-Resolution Reconstruction Quality: SDF vs MSDF vs MTSDF (`C6`)

All 14 assets are generated at **`32 × 32`** (`px_range = 4.0`, `padding_px = 4.0`) and reconstructed at **`256 × 256`** (`8×` upscale, `65,536` pixels) against exact Y-monotone analytical scanline masks ([c6_quality_metrics.json](./evidence/c6_quality_metrics.json)):

| Asset | SDF IoU (Err px) | MSDF no-EC IoU (Err px) | MSDF + EC IoU (Err px) | EC Fixed px | Notes |
| --- | --- | --- | --- | --- | --- |
| `dejavu_sans/'A'` | `0.988000` (136) | `1.000000` (0) | **`1.000000` (0)** | 0 | Exact sharp-corner & triangle-hole recovery |
| `dejavu_sans/'M'` | `0.989000` (180) | `1.000000` (0) | **`1.000000` (0)** | 10 | Exact 0-error reconstruction |
| `dejavu_sans/'W'` | `0.982314` (196) | `1.000000` (0) | **`1.000000` (0)** | 24 | Exact 0-error reconstruction |
| `dejavu_sans/'X'` | `0.986100` (143) | `1.000000` (0) | **`1.000000` (0)** | 15 | Exact 0-error reconstruction |
| `dejavu_sans/'#'` | `0.977075` (303) | `0.975181` (325) | **`0.999542` (6)** | 114 | **EC eliminated 319 crossing-bar errors** (-98.0% vs SDF) |
| `dejavu_sans/'É'` (composite) | `0.970985` (217) | `0.995581` (33) | **`0.999328` (5)** | 67 | **EC eliminated all 28 false-positive spikes** (-97.7% vs SDF) |
| `dejavu_sans/'&'` | `0.982888` (207) | `0.885805` (1374) | **`0.994847` (62)** | 110 | **EC eliminated 1,312 proximity-artifact errors** (-70.0% vs SDF) |
| `dejavu_sans/'g'` | `0.985909` (155) | `0.992332` (84) | **`0.992332` (84)** | 0 | Double-story curved glyph (-45.8% vs SDF) |
| `svg/hollow_frame.svg` | `0.998265` (48) | `1.000000` (0) | **`1.000000` (0)** | 0 | Outer + inner 90° corners exact |
| `svg/lightning.svg` | `0.985150` (142) | `1.000000` (0) | **`1.000000` (0)** | 60 | 7 sharp corners exact |
| `svg/star.svg` | `0.980986` (224) | `0.999829` (2) | **`0.999829` (2)** | 56 | 10 sharp corners (-99.1% vs SDF) |
| `svg/shield_badge.svg` | `0.998347` (38) | `0.999652` (8) | **`0.999652` (8)** | 0 | Mixed lines + cubic Bézier (-78.9% vs SDF) |
| `svg/arrow_sharp.svg` | `0.982463` (178) | `0.993255` (68) | **`0.993652` (64)** | 31 | 1-Lipschitz EC improves both SDF and no-EC (-64.0% vs SDF) |
| `svg/arc_diamond_ring.svg` | **`0.993716` (154)** | `0.993068` (170) | `0.993068` (170) | 0 | Smooth circular outer arc has no corners (painted White); slight pseudo-distance bias on thin inner 45° diamond ring (-0.0006 IoU vs SDF) |

**Aggregate across all 14 real assets**:
- Total error pixels: **`2,321` (SDF) → `401` (MSDF/MTSDF)** (**`-82.72%`**).
- Mean IoU: **`0.985800` (SDF) → `0.998018` (MSDF/MTSDF)**.

## 4. Independent Analytical Distance & Consumer Checks (`C1`, `C7`)

- Independent Python Euclidean polygon SDF vs emitted 16×16 MTSDF Alpha channel ([m1_vertical_slice.json](./evidence/m1_vertical_slice.json)): max absolute difference **`0.001959`** (pure UNORM8 rounding limit `0.5 / 255 ≈ 0.001961`).
- Negative failure-injection checks confirmed caught: corrupted PNG CRC byte, OTF `'OTTO'` & WOFF2 font headers, JSON nesting depth `> 64`, `AtlasOverflow`, CLI existing-file overwrite refusal, and injected bilinear MSDF false-island spikes.
- 2-layer independent consumer tests ([c7_cli_consumers.json](./evidence/c7_cli_consumers.json)): both `git archive` clean checkout and real `moon package` ZIP unpacked into isolated workspaces compiled and executed identically across `js`, `wasm-gc`, and `native`.
