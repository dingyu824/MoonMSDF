///|
/// Input item describing one glyph or icon to pack into an atlas.
#derive(Eq, Debug)
pub(all) struct AtlasItem {
  id : String
  codepoint : Int32?
  shape : @shape.Shape?
  advance : Double
  width : Int32
  height : Int32
  glyph_padding_px : Double
}

///|
/// Configuration for multi-glyph atlas packing and field generation.
#derive(Eq, Debug)
pub(all) struct AtlasConfig {
  max_width : Int32
  max_height : Int32
  cell_padding : Int32
  power_of_two : Bool
  mode : @field.FieldMode
  px_range : Double
  fill_rule : @shape.FillRule
  coloring : @field.ColoringStrategy
  seed : UInt64
  error_correction : @field.ErrorCorrectionConfig
  limits : @shape.ResourceLimits
}

///|
/// Returns the default atlas packing and MTSDF generation configuration (`2048x2048` max, `cell_padding = 2`, `px_range = 4.0`).
pub fn AtlasConfig::default() -> AtlasConfig {
  {
    max_width: 2048,
    max_height: 2048,
    cell_padding: 2,
    power_of_two: false,
    mode: @field.Mtsdf,
    px_range: 4.0,
    fill_rule: @shape.NonZero,
    coloring: @field.Simple,
    seed: 0UL,
    error_correction: @field.ErrorCorrectionConfig::default(),
    limits: @shape.ResourceLimits::default(),
  }
}

///|
/// Placed glyph metadata inside the generated atlas.
#derive(Eq, Debug)
pub(all) struct AtlasGlyphEntry {
  id : String
  codepoint : Int32?
  advance : Double
  plane_bounds : @geom.Bounds?
  atlas_x : Int32
  atlas_y : Int32
  atlas_w : Int32
  atlas_h : Int32
  uv_left : Double
  uv_top : Double
  uv_right : Double
  uv_bottom : Double
}

///|
/// Generated atlas image and per-glyph layout/UV manifest.
#derive(Eq, Debug)
pub(all) struct AtlasResult {
  bitmap : @image.ByteBitmap
  mode : @field.FieldMode
  px_range : Double
  cell_padding : Int32
  font_metrics : @ttf.FontMetrics?
  glyphs : Array[AtlasGlyphEntry]
}

///|
#derive(Eq)
priv struct Rect {
  x : Int32
  y : Int32
  w : Int32
  h : Int32
}

///|
fn next_pow2(n : Int32) -> Int32 {
  let mut p = 1
  while p < n && p < 1073741824 {
    p = p << 1
  }
  p
}

///|
fn rects_overlap(a : Rect, b : Rect) -> Bool {
  a.x < b.x + b.w && a.x + a.w > b.x && a.y < b.y + b.h && a.y + a.h > b.y
}

///|
fn rect_contains(outer : Rect, inner : Rect) -> Bool {
  inner.x >= outer.x &&
  inner.y >= outer.y &&
  inner.x + inner.w <= outer.x + outer.w &&
  inner.y + inner.h <= outer.y + outer.h
}

///|
/// Attempts deterministic MaxRects (Best Short Side Fit) packing of `(index, w, h)`
/// boxes into a fixed `bin_w x bin_h` canvas. Returns placed `(x, y)` per box or `None`.
fn try_pack_maxrects(
  boxes : Array[(Int32, Int32, Int32)],
  bin_w : Int32,
  bin_h : Int32,
) -> Array[(Int32, Int32, Int32)]? {
  let free_rects : Array[Rect] = [{ x: 0, y: 0, w: bin_w, h: bin_h, }]
  let placed : Array[(Int32, Int32, Int32)] = Array(capacity=boxes.length())

  for item in boxes {
    let (orig_idx, bw, bh) = item
    let mut best_idx = -1
    let mut best_short = 2147483647
    let mut best_long = 2147483647
    let mut best_x = 0
    let mut best_y = 0

    for i = 0; i < free_rects.length(); i = i + 1 {
      let fr = free_rects[i]
      if bw <= fr.w && bh <= fr.h {
        let rem_w = fr.w - bw
        let rem_h = fr.h - bh
        let short_side = if rem_w < rem_h { rem_w } else { rem_h }
        let long_side = if rem_w > rem_h { rem_w } else { rem_h }
        if short_side < best_short ||
          (short_side == best_short && long_side < best_long) ||
          (
            short_side == best_short &&
            long_side == best_long &&
            (fr.y < best_y || (fr.y == best_y && fr.x < best_x))
          ) {
          best_idx = i
          best_short = short_side
          best_long = long_side
          best_x = fr.x
          best_y = fr.y
        }
      }
    }
    if best_idx < 0 {
      return None
    }
    let used : Rect = { x: best_x, y: best_y, w: bw, h: bh, }
    placed.push((orig_idx, best_x, best_y))

    // Split every free rect overlapping `used`
    let next_free : Array[Rect] = []
    for fr in free_rects {
      if !rects_overlap(fr, used) {
        next_free.push(fr)
      } else {
        if used.x > fr.x {
          next_free.push({ x: fr.x, y: fr.y, w: used.x - fr.x, h: fr.h, })
        }
        if used.x + used.w < fr.x + fr.w {
          next_free.push({
            x: used.x + used.w,
            y: fr.y,
            w: fr.x + fr.w - (used.x + used.w),
            h: fr.h,
          })
        }
        if used.y > fr.y {
          next_free.push({ x: fr.x, y: fr.y, w: fr.w, h: used.y - fr.y, })
        }
        if used.y + used.h < fr.y + fr.h {
          next_free.push({
            x: fr.x,
            y: used.y + used.h,
            w: fr.w,
            h: fr.y + fr.h - (used.y + used.h),
          })
        }
      }
    }

    // Prune redundant free rectangles contained in another free rectangle
    free_rects.clear()
    let m = next_free.length()
    for i = 0; i < m; i = i + 1 {
      let mut redundant = false
      for j = 0; j < m; j = j + 1 {
        if i != j && rect_contains(next_free[j], next_free[i]) {
          // Break exact duplicates deterministically by keeping lower index
          if next_free[j] == next_free[i] && j > i {
            continue
          }
          redundant = true
          break
        }
      }
      if !redundant {
        free_rects.push(next_free[i])
      }
    }
  }
  Some(placed)
}

///|
fn channels_for_mode(mode : @field.FieldMode) -> Int32 {
  match mode {
    @field.Sdf | @field.Psdf => 1
    @field.Msdf => 3
    @field.Mtsdf => 4
  }
}

///|
/// Packs and generates a multi-glyph distance field atlas.
pub fn build_atlas(
  items : Array[AtlasItem],
  config~ : AtlasConfig = AtlasConfig::default(),
  font_metrics~ : @ttf.FontMetrics? = None,
) -> Result[AtlasResult, @shape.MsdfError] {
  match config.limits.validate() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if config.max_width <= 0 || config.max_height <= 0 {
    return Err(InvalidConfig("atlas max_width and max_height must be positive"))
  }
  if config.cell_padding < 0 {
    return Err(InvalidConfig("atlas cell_padding must be non-negative"))
  }
  let _ = match
    config.limits.check_bitmap_size(config.max_width, config.max_height) {
    Err(e) => return Err(e)
    Ok(n) => n
  }
  if !@geom.is_finite_double(config.px_range) || config.px_range <= 0.0 {
    return Err(InvalidConfig("atlas px_range must be finite and positive"))
  }
  if items.is_empty() {
    return Err(EmptyShape)
  }

  let pad = config.cell_padding
  // Collect non-empty boxes for packing
  let pack_boxes : Array[(Int32, Int32, Int32)] = []
  let mut total_area = 0
  let mut min_w = 0
  let mut min_h = 0

  for i = 0; i < items.length(); i = i + 1 {
    let it = items[i]
    match it.shape {
      None => ()
      Some(_) => {
        if it.width <= 0 || it.height <= 0 {
          return Err(
            InvalidConfig(
              "non-empty atlas item '\{it.id}' must have positive size",
            ),
          )
        }
        let bw = it.width + pad
        let bh = it.height + pad
        if bw + pad > config.max_width || bh + pad > config.max_height {
          return Err(
            AtlasOverflow(
              "glyph '\{it.id}' (\{it.width}x\{it.height}) exceeds atlas max bounds \{config.max_width}x\{config.max_height}",
            ),
          )
        }
        pack_boxes.push((i, bw, bh))
        total_area += bw * bh
        if bw + pad > min_w {
          min_w = bw + pad
        }
        if bh + pad > min_h {
          min_h = bh + pad
        }
      }
    }
  }

  // Sort boxes deterministically: tallest first, then widest, then original index
  pack_boxes.sort_by(fn(a, b) {
    if a.2 != b.2 {
      b.2 - a.2
    } else if a.1 != b.1 {
      b.1 - a.1
    } else {
      a.0 - b.0
    }
  })

  // Handle all-whitespace glyph list cleanly with a 1x1 blank bitmap
  if pack_boxes.is_empty() {
    let ch = channels_for_mode(config.mode)
    let bm = match
      @image.ByteBitmap::new(1, 1, ch, fill=b'\x00', limits=config.limits) {
      Err(e) => return Err(e)
      Ok(b) => b
    }
    let entries : Array[AtlasGlyphEntry] = Array(capacity=items.length())
    for it in items {
      entries.push({
        id: it.id,
        codepoint: it.codepoint,
        advance: it.advance,
        plane_bounds: None,
        atlas_x: 0,
        atlas_y: 0,
        atlas_w: 0,
        atlas_h: 0,
        uv_left: 0.0,
        uv_top: 0.0,
        uv_right: 0.0,
        uv_bottom: 0.0,
      })
    }
    return Ok({
      bitmap: bm,
      mode: config.mode,
      px_range: config.px_range,
      cell_padding: pad,
      font_metrics,
      glyphs: entries,
    })
  }

  // Search for minimal fitting canvas dimensions up to (max_width, max_height)
  let side_est = total_area.to_double().sqrt().ceil().to_int() + pad
  let mut try_w = if side_est > min_w { side_est } else { min_w }
  let mut try_h = if side_est > min_h { side_est } else { min_h }
  if config.power_of_two {
    try_w = next_pow2(try_w)
    try_h = next_pow2(try_h)
  }
  if try_w > config.max_width {
    try_w = config.max_width
  }
  if try_h > config.max_height {
    try_h = config.max_height
  }

  let mut final_w = try_w
  let mut final_h = try_h
  let mut placements : Array[(Int32, Int32, Int32)]? = None

  for _attempt = 0; _attempt < 24; _attempt = _attempt + 1 {
    let usable_w = final_w - pad
    let usable_h = final_h - pad
    if usable_w > 0 && usable_h > 0 {
      match try_pack_maxrects(pack_boxes, usable_w, usable_h) {
        Some(pl) => {
          placements = Some(pl)
          break
        }
        None => ()
      }
    }
    if final_w >= config.max_width && final_h >= config.max_height {
      break
    }
    if config.power_of_two {
      if final_w <= final_h && final_w < config.max_width {
        final_w = (final_w * 2).min(config.max_width)
      } else if final_h < config.max_height {
        final_h = (final_h * 2).min(config.max_height)
      } else {
        final_w = (final_w * 2).min(config.max_width)
      }
    } else {
      let grow_w = final_w + (final_w / 4).max(16)
      let grow_h = final_h + (final_h / 4).max(16)
      if final_w <= final_h && final_w < config.max_width {
        final_w = grow_w.min(config.max_width)
      } else if final_h < config.max_height {
        final_h = grow_h.min(config.max_height)
      } else {
        final_w = grow_w.min(config.max_width)
      }
    }
  }

  let placed = match placements {
    None =>
      return Err(
        AtlasOverflow(
          "failed to pack \{pack_boxes.length()} glyphs within \{config.max_width}x\{config.max_height}",
        ),
      )
    Some(p) => p
  }

  // Tighten canvas to used extent when power_of_two is disabled
  if !config.power_of_two {
    let mut used_w = 0
    let mut used_h = 0
    for pl in placed {
      let (idx, px, py) = pl
      let right = pad + px + items[idx].width + pad
      let bottom = pad + py + items[idx].height + pad
      if right > used_w {
        used_w = right
      }
      if bottom > used_h {
        used_h = bottom
      }
    }
    if used_w > 0 && used_w < final_w {
      final_w = used_w
    }
    if used_h > 0 && used_h < final_h {
      final_h = used_h
    }
  }

  let ch = channels_for_mode(config.mode)
  let atlas_bm = match
    @image.ByteBitmap::new(
      final_w,
      final_h,
      ch,
      fill=b'\x00',
      limits=config.limits,
    ) {
    Err(e) => return Err(e)
    Ok(b) => b
  }

  // Record placement lookup by original item index
  let pos_map : Array[(Bool, Int32, Int32)] = Array::make(
    items.length(),
    (false, 0, 0),
  )
  for pl in placed {
    let (idx, px, py) = pl
    pos_map[idx] = (true, pad + px, pad + py)
  }

  let entries : Array[AtlasGlyphEntry] = Array(capacity=items.length())
  let fw_d = final_w.to_double()
  let fh_d = final_h.to_double()

  for i = 0; i < items.length(); i = i + 1 {
    let it = items[i]
    let (has_pos, ax, ay) = pos_map[i]
    match (it.shape, has_pos) {
      (Some(sh), true) => {
        let g_cfg = match
          @field.GeneratorConfig::autoframe(
            sh,
            it.width,
            it.height,
            px_range=config.px_range,
            padding_px=it.glyph_padding_px,
            fill_rule=config.fill_rule,
            coloring=config.coloring,
            seed=config.seed + i.to_uint64(),
            error_correction=config.error_correction,
            limits=config.limits,
          ) {
          Err(e) => return Err(e)
          Ok(c) => c
        }
        let gen = match @field.generate(sh, config.mode, g_cfg) {
          Err(e) => return Err(e)
          Ok(g) => g
        }
        let byte_tile = gen.bitmap.to_byte_bitmap()
        match atlas_bm.blit(byte_tile, ax, ay) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        // Compute exact plane bounds corresponding to the full tile rectangle [0..w] x [0..h]
        let p_bl = gen.projection.unproject(@geom.Vec2::new(0.0, 0.0))
        let p_tr = gen.projection.unproject(
          @geom.Vec2::new(it.width.to_double(), it.height.to_double()),
        )
        let plane = @geom.Bounds::new(p_bl.x, p_bl.y, p_tr.x, p_tr.y)
        entries.push({
          id: it.id,
          codepoint: it.codepoint,
          advance: it.advance,
          plane_bounds: Some(plane),
          atlas_x: ax,
          atlas_y: ay,
          atlas_w: it.width,
          atlas_h: it.height,
          uv_left: ax.to_double() / fw_d,
          uv_top: ay.to_double() / fh_d,
          uv_right: (ax + it.width).to_double() / fw_d,
          uv_bottom: (ay + it.height).to_double() / fh_d,
        })
      }
      _ =>
        entries.push({
          id: it.id,
          codepoint: it.codepoint,
          advance: it.advance,
          plane_bounds: None,
          atlas_x: 0,
          atlas_y: 0,
          atlas_w: 0,
          atlas_h: 0,
          uv_left: 0.0,
          uv_top: 0.0,
          uv_right: 0.0,
          uv_bottom: 0.0,
        })
    }
  }

  Ok({
    bitmap: atlas_bm,
    mode: config.mode,
    px_range: config.px_range,
    cell_padding: pad,
    font_metrics,
    glyphs: entries,
  })
}

///|
/// Builds a multi-glyph atlas directly from a parsed `TtfFont` and list of Unicode codepoints.
pub fn build_ttf_atlas(
  font : @ttf.TtfFont,
  codepoints : Array[Int32],
  glyph_size~ : Int32 = 32,
  glyph_padding_px~ : Double = 3.0,
  config~ : AtlasConfig = AtlasConfig::default(),
) -> Result[AtlasResult, @shape.MsdfError] {
  if glyph_size <= 0 {
    return Err(InvalidConfig("glyph_size must be positive"))
  }
  let fm = font.font_metrics()
  let upem = fm.units_per_em.to_double()
  let items : Array[AtlasItem] = Array(capacity=codepoints.length())

  for cp in codepoints {
    let extracted = match font.load_glyph_by_codepoint(cp, normalize_em=true) {
      Err(e) => return Err(e)
      Ok(g) => g
    }
    let adv = extracted.metrics.advance_width.to_double() / upem
    items.push({
      id: "U+\{cp}",
      codepoint: Some(cp),
      shape: extracted.shape,
      advance: adv,
      width: glyph_size,
      height: glyph_size,
      glyph_padding_px,
    })
  }
  build_atlas(items, config~, font_metrics=Some(fm))
}

///|
/// Encodes the packed atlas bitmap into a standard zero-dependency PNG stream.
pub fn AtlasResult::encode_png(
  self : AtlasResult,
  limits~ : @shape.ResourceLimits = @shape.ResourceLimits::default(),
) -> Result[Array[Byte], @shape.MsdfError] {
  @image.encode_png(self.bitmap, limits~)
}
