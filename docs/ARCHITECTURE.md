# MoonMSDF Architecture & Numerical Conventions

## 1. Package Dependency DAG

`dingyu824/moonmsdf` has **zero third-party Mooncakes runtime dependencies** and compiles identically to all 4 targets (`wasm`, `wasm-gc`, `js`, and `native`):

```text
geom       (Vec2, Bounds, SignedDistance, Projection, DistanceRange, polynomial roots, Bézier distances)
  ↑
shape      (EdgeColor, EdgeSegment, Contour, Shape, ShapeBuilder, Y-monotone scanlines, MsdfError, ResourceLimits)
  ↑
  ├── svg        (W3C SVG <path d="..."> full parser, Appendix F.6 arc-to-cubic, <svg> document extractor)
  ├── ttf        (Read-only TrueType head/maxp/hhea/hmtx/loca/glyf[simple+composite]/cmap[4/12] parser)
  ├── coloring   (Deterministic SplitMix64 Chlumský Simple & Ink-Trap edge coloring, tear-drop subdivision)
  └── image      (FloatBitmap, ByteBitmap, RFC 2083 zero-dep PNG & PNM encoders, bilinear renderer, IoU/Dice)
        ↑
field      (generate_sdf/psdf/msdf/mtsdf, overlap/hole multi-contour combiner, 1-Lipschitz bilinear EC)
  ↑
atlas      (Deterministic MaxRects packer, build_atlas / build_ttf_atlas, JSON UV/metrics manifest)
  ↑
exchange   (Structured JSON job protocol with depth/byte budgets + JS ESM link export for thin CLI host)
  ↑
moonmsdf   (Root public facade re-exporting core types and convenience entrypoints)
```

## 2. Coordinate, Orientation & Distance Conventions

- **Shape space**: Right-handed Y-up (`y_axis_up = true`). Outer solid contours are oriented counter-clockwise (`winding = +1`), first-level holes clockwise (`winding = -1`), and islands inside holes counter-clockwise (`+1`). Both `svg` and `ttf` loaders auto-orient contours by containment parity (`Shape::orient_contours`) by default.
- **Signed distance polarity**: Positive distance (`d > 0`) means **inside** the filled shape; negative (`d < 0`) means **outside**. Normalized distance values map via `0.5 + d / range_in_shape_units` into `[0, 1]`, with `0.5` on the exact boundary.
- **Bitmap storage**: Row-major top-to-bottom (`y = 0` is top scanline, matching PNG/WebGPU/Canvas). Pixel center `(x, y)` maps to shape coordinates `projection.unproject(Vec2(x + 0.5, height - y - 0.5))`.
- **Orthogonality tie-breaking**: When two edges meet at a shared corner with equal Euclidean distance (within `1e-12 * max(1, |d|)`), `SignedDistance::is_closer_than` selects the edge with higher orthogonality `|cross(unit_tangent, unit_offset)|`, preventing acute-corner sign leaks.
- **Exact Y-monotone scanlines**: Quadratic and cubic Bézier curves are split at `dy/dt = 0` extrema into strictly Y-monotonic pieces before solving horizontal crossings via half-open `[y_min, y_max)` intervals. Shared vertices and horizontal tangents are never double-counted.
- **1-Lipschitz analytical bilinear error correction**: Any true Euclidean distance field is 1-Lipschitz (`|d(B) - d(A)| <= span`). `error_correct_msdf` algebraically solves every pairwise channel crossing `t_ij` along 8-connected neighbors and flags bilinear sign-flip/clash artifacts only when two crossing channels simultaneously violate the 1-Lipschitz bound (`jump > min_deviation_ratio * span`). In `EdgePriority` mode, sharp diagonal corners and thin tips whose channels remain 1-Lipschitz are preserved intact while discontinuous Voronoi spikes are eliminated.
