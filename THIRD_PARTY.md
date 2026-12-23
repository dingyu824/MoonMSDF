# Third-Party Notices & Reference Provenance

`MoonMSDF` (`dingyu824/moonmsdf`) has **zero third-party runtime Mooncakes dependencies** and uses only the MoonBit standard library (`moonbitlang/core`) bundled with the toolchain.

## 1. Algorithmic & Reference Projects

| Project | Author / Origin | License | Scope of Reference |
| --- | --- | --- | --- |
| [msdfgen](https://github.com/Chlumsky/msdfgen) | Viktor Chlumský | MIT | Algorithmic reference for multi-channel signed distance fields (MSDF/MTSDF), orthogonality tie-breaking, pseudo-distance, Simple/Ink-Trap edge coloring, scanline sign correction, and bilinear artifact error correction. Re-architected natively in pure MoonBit with algebraic types and zero C/C++ dependencies. |
| [SVG 1.1 / SVG 2 Path Data Specification](https://www.w3.org/TR/SVG/paths.html) | W3C | W3C Document License | Standard grammar for `<path d="...">` commands and Appendix F.6 elliptical arc parameterization. |
| [OpenType / TrueType Specification](https://learn.microsoft.com/en-us/typography/opentype/spec/) | Microsoft / ISO/IEC 14496-22 | Public Technical Spec | Binary layout for `head`, `maxp`, `hhea`, `hmtx`, `loca`, `glyf` (simple + composite), and `cmap` (Format 4/12) tables. |
| [PNG Specification](https://www.w3.org/TR/png/) & RFC 1950 / RFC 1951 | W3C / IETF | Public Technical Spec | Standard PNG chunk framing, IEEE CRC-32, zlib header, stored DEFLATE blocks, and Adler-32 checksum. |

## 2. Development & Independent Verification Tools (Not Redistributed)

| Tool | Purpose | License |
| --- | --- | --- |
| Python 3 standard library (`zlib`, `struct`, `json`, `math`) | Independent PNG CRC/zlib validator, dense geometric reference distance checker, and automated verification harness | PSF-2.0 |
| Pillow (`PIL`) | Independent third-party PNG decoding verification during development/testing | MIT-CMU |
| `fontTools` | Independent TrueType contour & horizontal metrics cross-check during development/testing | MIT |

## 3. Test Assets (`testdata/`)

| Asset | Source / Version | License | SHA-256 |
| --- | --- | --- | --- |
| `testdata/fonts/dejavu_sans_subset.ttf` | Subset of [DejaVu Sans](https://dejavu-fonts.github.io/) Version 2.35 (`U+0020..U+007E` + composite glyphs `Â Ä Ç É Ñ Ü`, generated via `fontTools.subset`) | Bitstream Vera / DejaVu Fonts License (full text in [LICENSE_DEJAVU.txt](./testdata/fonts/LICENSE_DEJAVU.txt)) | `a97b0733505f00ef2a4130d2b61bdf12b05baf151dd267f8958bc67eff6bfe98` |
| `testdata/svg/*.svg` | Original 6 SVG test icons (`star`, `lightning`, `shield_badge`, `hollow_frame`, `arc_diamond_ring`, `arrow_sharp`) | MIT (part of MoonMSDF) | Recorded in `testdata/PROVENANCE.json` |
