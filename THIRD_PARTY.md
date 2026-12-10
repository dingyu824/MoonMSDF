# Third-Party Notices & Reference Provenance

`MoonMSDF` (`dingyu/moonmsdf`) has **zero third-party runtime Mooncakes dependencies** and uses only the MoonBit standard library (`moonbitlang/core`) bundled with the toolchain.

## 1. Algorithmic & Reference Projects

| Project | Author / Origin | License | Scope of Reference |
| --- | --- | --- | --- |
| [msdfgen](https://github.com/Chlumsky/msdfgen) | Viktor Chlumský | MIT | Algorithmic reference for multi-channel signed distance fields (MSDF/MTSDF), orthogonality tie-breaking, pseudo-distance, Simple/Ink-Trap edge coloring, scanline sign correction, and bilinear artifact error correction. Re-architected natively in pure MoonBit with algebraic types and zero C/C++ dependencies. |
| [SVG 1.1 / SVG 2 Path Data Specification](https://www.w3.org/TR/SVG/paths.html) | W3C | W3C Document License | Standard grammar for `<path d="...">` commands and Appendix F.6 elliptical arc parameterization. |
| [OpenType / TrueType Specification](https://learn.microsoft.com/en-us/typography/opentype/spec/) | Microsoft / ISO/IEC 14496-22 | Public Technical Spec | Binary layout for `head`, `maxp`, `loca`, `glyf`, `cmap` (Format 4/12), and `hmtx` tables. |
| [PNG (Portable Network Graphics) Specification](https://www.w3.org/TR/png/) & RFC 1950 / RFC 1951 | W3C / IETF | Public Technical Spec | Standard PNG chunk framing, CRC-32, zlib header, stored DEFLATE blocks, and Adler-32 checksum. |

## 2. Development & Independent Verification Tools (Not Redistributed)

| Tool | Purpose | License |
| --- | --- | --- |
| Python 3 standard library (`zlib`, `struct`, `json`, `math`) | Independent PNG CRC/zlib validator, dense geometric reference distance checker, and automated verification harness | PSF-2.0 |
| Pillow (`PIL`) | Independent third-party PNG decoding verification during development/testing | MIT-CMU |
| `fontTools` | Independent TrueType contour & horizontal metrics cross-check during development/testing | MIT |

## 3. Test Assets (`testdata/`)

Open-licensed SVG icons and TrueType font fixtures will be recorded here with exact upstream URL, license, version/commit, and SHA-256 checksum as they are added in M1/M2.
