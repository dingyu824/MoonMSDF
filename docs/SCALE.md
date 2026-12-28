# Scale, Performance & Memory Report

All numbers below come directly from [docs/evidence/perf_comparison.json](./evidence/perf_comparison.json) and are reproducible via:

```powershell
python tools/benchmark.py --baseline 23f75bd --rounds 7
```

## 1. Optimization Summary (`23f75bd` → `be8cf16`)

Commit `be8cf16` targets three measured hot paths with **zero algorithmic approximation** and **100% bit-for-bit identical output**:

1. **Exact AABB distance pruning & prepared scanline culling (`geom/vec2.mbt`, `field/generator.mbt`)**:
   - Added `Bounds::distance_sq_to` and precomputed per-contour / per-edge `PreparedShape` bounding boxes once per generation call.
   - During scalar (`SDF`/`PSDF`) and multi-channel (`MSDF`/`MTSDF`) evaluation, edges whose AABB squared distance exceeds the current best distance squared (with a conservative `1e-9 * max(1, limit)` margin above the `1e-12` orthogonality tie-break tolerance) are skipped before solving quadratic/cubic polynomials.
   - `PreparedShape::scanline_crossings` skips contours/edges whose Y range does not intersect the scanline row and reuses an empty array on blank rows.
2. **Zero-allocation bilinear error-correction pair checks (`field/error_correction.mbt`)**:
   - Replaced per-pixel-neighbor heap `Array[(Double, Double, Double, Double)]` allocation with a stack-only `check_artifact_pair` helper returning a 2-bit flag mask, plus an early exit when fewer than 2 channels exceed `clash_thresh`.
3. **Table-driven PNG CRC-32 & deferred-modulo Adler-32 (`image/png.mbt`)**:
   - Replaced bit-by-bit CRC-32 with a precomputed 256-entry `FixedArray[UInt]` lookup table (`0xEDB88320U`).
   - Replaced per-byte `% 65521U` in `adler32` with RFC 1950 `NMAX = 5552` deferred reduction.

## 2. Measurement Methodology & Scope

- **Baseline vs. Current**: `23f75bd05bd9` (immediately prior to `be8cf16`) extracted via `git archive` vs. `be8cf1683e4c` (`HEAD`). Both built identically with `moon build --target js --release`. *(Note: `workingTreeDirty: true` in the JSON metadata reflects only the newly created untracked benchmark/replay scripts under `tools/` prior to committing; no tracked `.mbt` source files were modified.)*
- **Environment**: Windows 11 (AMD64, 32 logical CPUs), Node.js `v26.14.0`, `moonc v0.10.14+7d59c7ec9` / `moon 0.1.20260920`, target `js` (release ESM matching the thin CLI host). Cross-backend byte-for-byte parity with `wasm-gc` and `native` is verified separately by `python tools/verify_m1.py`.
- **Scheduling**: `7` ABBA-counterbalanced rounds per workload (`base, curr` on even rounds; `curr, base` on odd rounds), each inside a **fresh Node.js subprocess** to prevent directional thermal drift or cross-version V8 heap/JIT pollution.
- **Timing scope**: In-process `run_job_json` latency measured via `process.hrtime.bigint()` after warmup (excludes Node startup and disk I/O). A separate `5`-round CLI wall-clock measurement includes Node startup, JSON parsing, and PNG file output.
- **Memory scope**: OS-reported `process.resourceUsage().maxRSS` (peak resident set size of the Node.js subprocess in MiB).
- **Parity assertion**: Every round asserts identical SHA-256 across the **entire JSON response** (including embedded `pngHex` when enabled) between baseline and optimized builds.

## 3. Before / After Benchmark Results (10 Workloads)

Every workload passed **exact byte-for-byte parity** (`bitExactParity: true`, 10/10):

| Workload | PNG Bytes | Baseline Median (ms) | Optimized Median (ms) | Speedup | Delta | Baseline RSS (MiB) | Optimized RSS (MiB) | Parity |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| `svg_star_32_msdf` (`32×32`, 10 edges) | 3,172 | 2.639 | 2.027 | 1.301× | -23.16% | 61.559 | 60.527 | EXACT |
| `svg_star_128_msdf` (`128×128`, 10 edges) | 49,348 | 31.784 | 25.195 | 1.262× | -20.73% | 97.641 | 101.012 | EXACT |
| `svg_shield_128_mtsdf` (`128×128`, cubic) | 65,737 | 71.347 | 56.475 | 1.263× | -20.84% | 104.496 | 103.332 | EXACT |
| `ttf_amp_32_mtsdf` (`'&'`, `32×32`) | 4,196 | 7.937 | 4.942 | 1.606× | -37.73% | 66.062 | 65.949 | EXACT |
| `ttf_eacute_64_mtsdf` (`'É'` composite, `64×64`) | 16,516 | 13.127 | 9.884 | 1.328× | -24.70% | 85.629 | 75.160 | EXACT |
| `ttf_amp_128_mtsdf` (`'&'`, `128×128`) | 65,737 | 124.386 | 63.379 | 1.963× | -49.05% | 101.656 | 104.156 | EXACT |
| `ttf_amp_256_mtsdf_nopng` (`'&'`, `256×256`, no PNG) | 0 | 347.502 | 156.997 | **2.213×** | **-54.82%** | 85.098 | 75.809 | EXACT |
| `ttf_amp_256_mtsdf_png` (`'&'`, `256×256`, + PNG) | 262,488 | 469.870 | 220.133 | **2.134×** | **-53.15%** | 198.711 | 202.758 | EXACT |
| `atlas_101_32_mtsdf` (101 glyphs, `32×32`, `342×342`) | 468,301 | 395.689 | 245.386 | **1.613×** | **-37.99%** | 238.402 | 226.242 | EXACT |
| `atlas_101_64_mtsdf` (101 glyphs, `64×64`, `662×662`) | 1,753,836 | 1657.192 | 1099.540 | **1.507×** | **-33.65%** | 558.328 | 573.336 | EXACT |

### End-to-End CLI Wall-Clock Time (`atlas_101_32`, 5 ABBA rounds)

Includes Node.js startup, reading the JSON job file, running `run_job_json`, decoding `pngHex`, and writing the PNG file to disk:

- **Baseline (`23f75bd`)**: median **`460.310 ms`** (min `454.769`, max `487.464`)
- **Optimized (`be8cf16`)**: median **`345.796 ms`** (min `311.281`, max `356.512`)
- **Speedup**: **`1.331×`** (`-24.88%`)
- **PNG SHA-256** (identical on both builds): `9ad5ee1642a18ec33d022d8b109467f9300b839e2a634980c6874399adf45454`

## 4. Honest Observations & Remaining Bottlenecks

- **Where AABB pruning shines vs. where gains are modest**:
  - High-edge-count curved glyphs (`'&'` at `128×128` and `256×256`) gain **`1.963×–2.213×`**, because most quadratic edges lie far from any given pixel and are discarded before root solving.
  - Low-edge-count shapes (`svg_star` with 10 linear segments, `svg_shield` with few large cubic edges whose bounding boxes cover much of the canvas) see more modest **`1.262×–1.301×`** gains, where per-pixel loop overhead and PNG/hex serialization dominate.
- **Isolated PNG + hex overhead at `256×256` RGBA (`262,488` bytes PNG)**:
  - Subtracting `ttf_amp_256_mtsdf_nopng` from `ttf_amp_256_mtsdf_png` shows the PNG + JSON `pngHex` portion dropped from `122.368 ms` to `63.136 ms` (`-48.40%`) thanks to table-driven CRC-32 and deferred-modulo Adler-32.
- **Peak RSS & JSON `pngHex` transport caveat**:
  - Without PNG hex encoding (`ttf_amp_256_mtsdf_nopng`), optimized peak RSS drops from `85.098` to `75.809 MiB` (`-9.29 MiB`) due to eliminating per-neighbor EC array allocations.
  - With `include_png_hex: true`, Node.js peak RSS climbs sharply (`202.758 MiB` for `256×256`, `573.336 MiB` for the `1.75 MB` `atlas_101_64` PNG), and small ±3–15 MiB fluctuations between baseline and optimized reflect V8 garbage collection timing rather than algorithmic memory leaks.
  - **Cause**: The thin JSON exchange boundary (`exchange/job.mbt`) encodes raw PNG bytes into a hexadecimal string and runs `write_escaped` / `s.to_array()` inside UTF-16 JS memory (`responseBytes = 3,546,391` for `atlas_101_64`). Callers embedding `dingyu824/moonmsdf` directly in MoonBit should call `encode_field_png` or `AtlasResult::encode_png` to obtain raw `Array[Byte]` directly without JSON hex expansion.
- **Uncompressed PNG file size**:
  - By explicit contract ([CONTRACT.md](./CONTRACT.md)), the zero-dependency PNG encoder writes RFC 1950/1951 stored-DEFLATE blocks. A `342×342` RGBA atlas is `468,301` bytes (~`468 KB`, vs. `342 × 342 × 4 = 467,856` raw pixel bytes), and callers requiring smaller transfer sizes can pass the output through any downstream lossless PNG optimizer or use the raw bitmap directly.

## 5. Continued Optimization — `v0.1.1` (`75a2121` → `258ba75`)

Acting directly on the `pngHex` memory/serialization bottleneck identified in Section 4, commit `258ba75` optimizes `exchange/job.mbt` with **100% bit-exact output parity**:

- Replaced `write_escaped(sb, bytes_to_hex(png))` (which built a temporary hex string and allocated a full `Array[Char]` via `s.to_array()`) with a 256-entry `hex_byte_table` streamed directly into a pre-sized `StringBuilder(size_hint=...)`.
- Replaced `s.to_array()` in `hex_to_bytes` and `run_job_json`'s nesting-depth scanner with direct code-unit indexing (`s[i].to_int()`).

Measured on a clean working tree (`workingTreeDirty: false`) via `python tools/benchmark.py --baseline 75a2121 --rounds 7 --out docs/evidence/perf_comparison_v011.json` ([perf_comparison_v011.json](./evidence/perf_comparison_v011.json)):

| Workload | `v0.1.0` Median (ms) | `258ba75` Median (ms) | Speedup | Latency Delta | `v0.1.0` RSS (MiB) | `258ba75` RSS (MiB) | RSS Delta | Parity |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| `svg_star_32_msdf` | 2.486 | 2.232 | 1.114× | -10.23% | 61.324 | 58.766 | -2.558 MiB | EXACT |
| `svg_star_128_msdf` | 36.427 | 27.106 | 1.344× | -25.59% | 104.039 | 76.223 | -27.816 MiB | EXACT |
| `svg_shield_128_mtsdf` | 73.227 | 59.803 | 1.224× | -18.33% | 103.719 | 80.395 | -23.324 MiB | EXACT |
| `ttf_amp_32_mtsdf` | 6.976 | 6.063 | 1.151× | -13.10% | 67.621 | 58.762 | -8.859 MiB | EXACT |
| `ttf_eacute_64_mtsdf` | 15.601 | 10.086 | 1.547× | -35.35% | 73.230 | 69.918 | -3.312 MiB | EXACT |
| `ttf_amp_128_mtsdf` | 93.832 | 73.170 | 1.282× | -22.02% | 103.344 | 80.719 | -22.625 MiB | EXACT |
| `ttf_amp_256_mtsdf_nopng` *(control)* | 163.733 | 166.689 | 0.982× | +1.81% | 83.426 | 83.371 | -0.055 MiB | EXACT |
| `ttf_amp_256_mtsdf_png` | 246.056 | 194.110 | 1.268× | -21.11% | 204.145 | 181.859 | -22.286 MiB | EXACT |
| `atlas_101_32_mtsdf` | 239.799 | 206.242 | 1.163× | -13.99% | 226.684 | 176.672 | **-50.012 MiB** | EXACT |
| `atlas_101_64_mtsdf` | 1240.932 | 741.387 | **1.674×** | **-40.26%** | 631.492 | 365.930 | **-265.562 MiB** | EXACT |

- **End-to-end CLI wall time (`atlas_101_32`, 5 ABBA rounds)**: **`344.381 ms → 302.869 ms`** (`1.137×`, `-12.05%`), PNG SHA-256 `9ad5ee1642a18ec33d022d8b109467f9300b839e2a634980c6874399adf45454` unchanged.
- **Control verification**: `ttf_amp_256_mtsdf_nopng` (which does not emit `pngHex`) stayed within run-to-run noise (`+1.81%` latency, `-0.055 MiB` RSS), confirming the `-265.562 MiB` RSS and `-40.26%` latency reductions on `atlas_101_64_mtsdf` come cleanly from streaming hex serialization without altering any distance computation.

