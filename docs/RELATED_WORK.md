# Related Work & Mooncakes Ecosystem Gap Check

Audit date: **2026-12-10** (checked against full local `mooncakes.io` index of **4,379 modules**, live `moon search` including subpackages, and public GitHub search).

## 1. Direct Overlap Check (`mooncakes.io`)

| Query | Matches | Finding |
| --- | --- | --- |
| `msdf` / `msdfgen` / `mtsdf` / `sdfgen` / `chlumsky` | **0** | No multi-channel signed distance field library exists in MoonBit. |
| `psdf` | 1 (`cp15695540483/psdlite@0.4.0`) | Unrelated Photoshop PSD/PSB image parser. |
| `signed distance` / `distance field` | 13–20 | Only 3D CSG (`weopqrst/mooncsg`) and a pre-baked single-channel SDF font shader example (`bobzhang/games/text_font_sdf`); zero 2D vector MSDF/MTSDF generators. |

## 2. Adjacent Ecosystem Modules & Complementary Positioning

| Module | Version / License | Capabilities | Gap Filled by `MoonMSDF` |
| --- | --- | --- | --- |
| `mizchi/font` | `0.8.1` / Apache-2.0 | OpenType parsing, shaping, bounds | Provides outlines/shaping; has no MSDF/MTSDF generator or atlas packer. Callers can feed outlines directly via `ShapeBuilder`. |
| `bikallem/freetype` | `0.5.3` / Apache-2.0 | FreeType-compatible font parsing & bitmap rasterization | Rasterizes fixed-size bitmaps only; no resolution-independent MSDF/MTSDF fields. |
| `moonbitstack/moonfont` | `0.1.0` / Apache-2.0 | Font parsing & bitmap glyph rasterization | No multi-channel signed distance field or bilinear error correction. |
| `bobzhang/games` (`text_font_sdf`) | `0.9.33` | Single-channel SDF font shader demo | Relies on external pre-baked single-channel SDF atlases; `MoonMSDF` enables pure-MoonBit MSDF/MTSDF atlas generation preserving sharp corners. |
| `wzzc-dev/moui` / `xlz-star/gpui-mbt` | `0.10.7` / `0.2.0` | Cross-platform MoonBit GUI frameworks | Downstream consumers needing crisp zoom-independent text and vector icon textures across Native/WASM/JS. |

## 3. Upstream Algorithmic Reference

- **[Chlumsky/msdfgen](https://github.com/Chlumsky/msdfgen)** (MIT License): C++ reference establishing MSDF/MTSDF, orthogonality tie-breaking, pseudo-distance, Simple/Ink-Trap edge coloring, and analytical error correction.
- **Why a native MoonBit library rather than C/WASM bindings**: C++ `msdfgen-ext` depends on native C/C++ libraries (FreeType, TinyXML2, libpng, Skia), making pure `wasm`/`wasm-gc` and `js` embedding cumbersome. `MoonMSDF` provides a zero-dependency pure MoonBit core running identically on `wasm`, `wasm-gc`, `js`, and `native` with built-in SVG path parsing, read-only TrueType `glyf` extraction, atlas packing, and PNG export.
