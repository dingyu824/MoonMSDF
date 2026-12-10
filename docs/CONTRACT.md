# Public API, Error & Resource Contracts

## 1. Input Ownership & Error Safety

- All geometry, coloring, field generation, atlas packing, and encoding functions treat caller-owned `Shape`, `TtfFont`, and `FloatBitmap` inputs as immutable and return fresh result values (`Result[T, MsdfError]`).
- All public fallible operations validate parameters, finiteness (`!is_nan() && !is_inf()`), and resource limits **before** allocating pixel arrays or running generation loops.
- Malformed external inputs (SVG syntax, TrueType headers/tables, JSON jobs, oversized dimensions) return typed `MsdfError` variants or structured `{"ok": false, "errorCode": "...", "message": "..."}` responses without panicking.

## 2. Typed Error Codes (`MsdfError`)

| Variant | JSON `errorCode` | Trigger Condition |
| --- | --- | --- |
| `NonFiniteValue(String)` | `NON_FINITE_VALUE` | `NaN` or `Infinity` coordinate or parameter |
| `InvalidSvg(String)` | `INVALID_SVG` | Malformed SVG `<path>` grammar or missing `<path d="...">` |
| `InvalidTtf(String)` | `INVALID_TTF` | Truncated buffer, invalid SFNT magic, missing required table, corrupt `loca`/`glyf` |
| `UnsupportedOutlineFormat(String)` | `UNSUPPORTED_OUTLINE_FORMAT` | OTF/CFF (`OTTO`), WOFF/WOFF2, TTC, or unsupported `cmap` format |
| `GlyphNotFound(Int)` | `GLYPH_NOT_FOUND` | Unmapped codepoint or out-of-range glyph ID |
| `EmptyShape` | `EMPTY_SHAPE` | Shape contains zero non-degenerate edges |
| `InvalidConfig(String)` | `INVALID_CONFIG` | Non-positive `px_range`, invalid `padding_px`, invalid `angle_threshold`, unknown task/mode |
| `InvalidBitmap(String)` | `INVALID_BITMAP` | Non-positive dimensions, unsupported channel count (not 1/3/4), mismatched dimensions |
| `BudgetExceeded(String)` | `BUDGET_EXCEEDED` | Input bytes, contour count, edge count, JSON depth (`> 64`), or bitmap pixels exceed limits |
| `AtlasOverflow(String)` | `ATLAS_OVERFLOW` | Glyphs cannot pack inside `(max_width, max_height)` without overlap |
| `CompositeDepthExceeded(Int)` | `COMPOSITE_DEPTH_EXCEEDED` | TrueType composite glyph nesting exceeds `max_composite_depth` |

## 3. Default Resource Limits (`ResourceLimits::default()`)

| Limit | Default | Checked At |
| --- | --- | --- |
| `max_input_bytes` | `16 MiB` (`16,777,216`) | SVG string, TTF buffer, hex decode, JSON job input |
| `max_contours` | `4,096` | `Shape::validate`, `ShapeBuilder`, SVG/TTF loaders |
| `max_edges` | `65,536` | `Shape::validate`, `ShapeBuilder`, SVG/TTF loaders |
| `max_composite_depth` | `16` | Recursive TrueType composite glyph decoding |
| `max_bitmap_pixels` | `4096 × 4096` (`16,777,216`) | Overflow-safe `width > max / height` before bitmap allocation |
| JSON nesting depth | `64` | Pre-parse structural scan in `exchange::run_job_json` |

## 4. Explicit Non-Goals (Scope Boundaries)

- No CFF/OTF (`CFF`/`CFF2`), WOFF/WOFF2 decompression, variable fonts (`fvar`/`gvar`), or OpenType GSUB/GPOS text shaping.
- No full SVG DOM/CSS styling, filters, gradients, or embedded raster images.
- No GPU/windowing runtime bindings (outputs portable textures, JSON manifests, and pure CPU reconstruction metrics).
- Zero-dependency PNG encoding uses RFC 1950/1951 uncompressed stored DEFLATE blocks (100% lossless and standard-compliant, trading file size for zero compression dependency).
