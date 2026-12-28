///|
/// Table slice inside an SFNT font binary.
priv struct TableRecord {
  offset : Int32
  length : Int32
}

///|
/// Parsed global font-level vertical and scale metrics.
#derive(Eq, Debug)
pub(all) struct FontMetrics {
  units_per_em : Int32
  num_glyphs : Int32
  ascent : Int32
  descent : Int32
  line_gap : Int32
  x_min : Int32
  y_min : Int32
  x_max : Int32
  y_max : Int32
}

///|
/// Horizontal metrics for a single glyph in font units.
#derive(Eq, Debug)
pub(all) struct GlyphMetrics {
  glyph_id : Int32
  advance_width : Int32
  left_side_bearing : Int32
  units_per_em : Int32
}

///|
/// Decoded raw TrueType point (in font units, Y-up) prior to Bézier expansion.
#derive(Eq, Debug)
pub(all) struct RawGlyphPoint {
  x : Double
  y : Double
  on_curve : Bool
}

///|
/// Complete extracted glyph outline + metrics (supports empty whitespace glyphs).
#derive(Eq, Debug)
pub(all) struct ExtractedGlyph {
  metrics : GlyphMetrics
  shape : @shape.Shape?
  contour_count : Int32
  raw_contours : Array[Array[RawGlyphPoint]]
}

///|
/// Read-only TrueType (`.ttf` `glyf` outline) font handle.
struct TtfFont {
  data : Array[Byte]
  metrics : FontMetrics
  index_to_loc_format : Int32
  num_h_metrics : Int32
  loca : TableRecord
  glyf : TableRecord
  hmtx : TableRecord
  cmap : TableRecord
  limits : @shape.ResourceLimits
}

///|
/// Parses a TrueType (`.ttf`) binary buffer and validates required tables
/// (`head`, `maxp`, `hhea`, `hmtx`, `loca`, `glyf`, `cmap`).
/// Explicitly rejects CFF/OTF (`OTTO`), WOFF/WOFF2, and TTC containers.
pub fn TtfFont::from_bytes(
  data : Array[Byte],
  limits~ : @shape.ResourceLimits = @shape.ResourceLimits::default(),
) -> Result[TtfFont, @shape.MsdfError] {
  match limits.validate() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if data.length() > limits.max_input_bytes {
    return Err(
      BudgetExceeded(
        "TTF buffer length \{data.length()} exceeds max_input_bytes (\{limits.max_input_bytes})",
      ),
    )
  }
  let r = BinReader::new(data)
  if r.len() < 12 {
    return Err(InvalidTtf("buffer too short for SFNT header"))
  }
  let sfnt_ver = match r.u32(0) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if sfnt_ver == 0x4F54544FU {
    return Err(
      UnsupportedOutlineFormat(
        "OpenType CFF/OTF ('OTTO') outlines are unsupported; supply TrueType glyf or build Shape via API",
      ),
    )
  }
  if sfnt_ver == 0x774F4646U || sfnt_ver == 0x774F4632U {
    return Err(
      UnsupportedOutlineFormat(
        "WOFF/WOFF2 compressed font containers are unsupported",
      ),
    )
  }
  if sfnt_ver == 0x74746366U {
    return Err(
      UnsupportedOutlineFormat(
        "TrueType Collection ('ttcf') containers are unsupported",
      ),
    )
  }
  if sfnt_ver != 0x00010000U && sfnt_ver != 0x74727565U {
    return Err(InvalidTtf("unrecognized SFNT version magic"))
  }

  let num_tables = match r.u16(4) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if num_tables <= 0 || num_tables > 512 {
    return Err(InvalidTtf("invalid SFNT table count: \{num_tables}"))
  }
  match r.check_range(12, num_tables * 16) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let mut head_tbl : TableRecord? = None
  let mut maxp_tbl : TableRecord? = None
  let mut hhea_tbl : TableRecord? = None
  let mut hmtx_tbl : TableRecord? = None
  let mut loca_tbl : TableRecord? = None
  let mut glyf_tbl : TableRecord? = None
  let mut cmap_tbl : TableRecord? = None
  let mut has_cff = false

  for i = 0; i < num_tables; i = i + 1 {
    let base = 12 + i * 16
    let tag = match r.tag(base) {
      Err(e) => return Err(e)
      Ok(t) => t
    }
    let off = match r.u32_as_int(base + 8) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let len = match r.u32_as_int(base + 12) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    match r.check_range(off, len) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    let rec : TableRecord = { offset: off, length: len, }
    match tag {
      "head" => head_tbl = Some(rec)
      "maxp" => maxp_tbl = Some(rec)
      "hhea" => hhea_tbl = Some(rec)
      "hmtx" => hmtx_tbl = Some(rec)
      "loca" => loca_tbl = Some(rec)
      "glyf" => glyf_tbl = Some(rec)
      "cmap" => cmap_tbl = Some(rec)
      "CFF " | "CFF2" => has_cff = true
      _ => ()
    }
  }

  if has_cff && glyf_tbl is None {
    return Err(
      UnsupportedOutlineFormat("font contains CFF/CFF2 outlines without glyf"),
    )
  }
  let head = match head_tbl {
    Some(t) => t
    None => return Err(InvalidTtf("missing required 'head' table"))
  }
  let maxp = match maxp_tbl {
    Some(t) => t
    None => return Err(InvalidTtf("missing required 'maxp' table"))
  }
  let hhea = match hhea_tbl {
    Some(t) => t
    None => return Err(InvalidTtf("missing required 'hhea' table"))
  }
  let hmtx = match hmtx_tbl {
    Some(t) => t
    None => return Err(InvalidTtf("missing required 'hmtx' table"))
  }
  let loca = match loca_tbl {
    Some(t) => t
    None => return Err(InvalidTtf("missing required 'loca' table"))
  }
  let glyf = match glyf_tbl {
    Some(t) => t
    None => return Err(InvalidTtf("missing required 'glyf' table"))
  }
  let cmap = match cmap_tbl {
    Some(t) => t
    None => return Err(InvalidTtf("missing required 'cmap' table"))
  }

  if head.length < 54 {
    return Err(InvalidTtf("'head' table truncated (< 54 bytes)"))
  }
  if maxp.length < 6 {
    return Err(InvalidTtf("'maxp' table truncated (< 6 bytes)"))
  }
  if hhea.length < 36 {
    return Err(InvalidTtf("'hhea' table truncated (< 36 bytes)"))
  }

  let units_per_em = match r.u16(head.offset + 18) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if units_per_em <= 0 {
    return Err(InvalidTtf("head.unitsPerEm must be positive"))
  }
  let x_min = match r.i16(head.offset + 36) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let y_min = match r.i16(head.offset + 38) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let x_max = match r.i16(head.offset + 40) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let y_max = match r.i16(head.offset + 42) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let index_to_loc_format = match r.i16(head.offset + 50) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if index_to_loc_format != 0 && index_to_loc_format != 1 {
    return Err(
      InvalidTtf("unsupported head.indexToLocFormat: \{index_to_loc_format}"),
    )
  }

  let num_glyphs = match r.u16(maxp.offset + 4) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if num_glyphs <= 0 {
    return Err(InvalidTtf("maxp.numGlyphs must be positive"))
  }

  let ascent = match r.i16(hhea.offset + 4) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let descent = match r.i16(hhea.offset + 6) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let line_gap = match r.i16(hhea.offset + 8) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let num_h_metrics = match r.u16(hhea.offset + 34) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if num_h_metrics <= 0 || num_h_metrics > num_glyphs {
    return Err(InvalidTtf("invalid hhea.numberOfHMetrics: \{num_h_metrics}"))
  }

  let needed_loca = (num_glyphs + 1) *
    (if index_to_loc_format == 0 { 2 } else { 4 })
  if loca.length < needed_loca {
    return Err(InvalidTtf("'loca' table too small for \{num_glyphs} glyphs"))
  }
  let needed_hmtx = num_h_metrics * 4 + (num_glyphs - num_h_metrics) * 2
  if hmtx.length < needed_hmtx {
    return Err(InvalidTtf("'hmtx' table too small for \{num_glyphs} glyphs"))
  }

  let copy : Array[Byte] = Array(capacity=data.length())
  for b in data {
    copy.push(b)
  }

  Ok({
    data: copy,
    metrics: {
      units_per_em,
      num_glyphs,
      ascent,
      descent,
      line_gap,
      x_min,
      y_min,
      x_max,
      y_max,
    },
    index_to_loc_format,
    num_h_metrics,
    loca,
    glyf,
    hmtx,
    cmap,
    limits,
  })
}

///|
/// Returns font-wide vertical and unit metrics (`units_per_em`, `ascent`, `descent`, `line_gap`, `num_glyphs`).
pub fn TtfFont::font_metrics(self : TtfFont) -> FontMetrics {
  self.metrics
}

///|
/// Returns horizontal metrics (`advance_width`, `left_side_bearing`) for `glyph_id`.
pub fn TtfFont::glyph_metrics(
  self : TtfFont,
  glyph_id : Int32,
) -> Result[GlyphMetrics, @shape.MsdfError] {
  if glyph_id < 0 || glyph_id >= self.metrics.num_glyphs {
    return Err(GlyphNotFound(glyph_id))
  }
  let r = BinReader::new(self.data)
  if glyph_id < self.num_h_metrics {
    let off = self.hmtx.offset + glyph_id * 4
    let adv = match r.u16(off) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let lsb = match r.i16(off + 2) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    Ok({
      glyph_id,
      advance_width: adv,
      left_side_bearing: lsb,
      units_per_em: self.metrics.units_per_em,
    })
  } else {
    let last_adv_off = self.hmtx.offset + (self.num_h_metrics - 1) * 4
    let adv = match r.u16(last_adv_off) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let lsb_off = self.hmtx.offset +
      self.num_h_metrics * 4 +
      (glyph_id - self.num_h_metrics) * 2
    let lsb = match r.i16(lsb_off) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    Ok({
      glyph_id,
      advance_width: adv,
      left_side_bearing: lsb,
      units_per_em: self.metrics.units_per_em,
    })
  }
}

///|
fn cmap_lookup_format4(
  r : BinReader,
  sub_off : Int32,
  codepoint : Int32,
) -> Result[Int32?, @shape.MsdfError] {
  if codepoint < 0 || codepoint > 0xFFFF {
    return Ok(None)
  }
  let seg_count_x2 = match r.u16(sub_off + 6) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let seg_count = seg_count_x2 / 2
  let end_codes_off = sub_off + 14
  let start_codes_off = end_codes_off + seg_count_x2 + 2
  let id_delta_off = start_codes_off + seg_count_x2
  let id_range_off = id_delta_off + seg_count_x2

  for i = 0; i < seg_count; i = i + 1 {
    let end_c = match r.u16(end_codes_off + i * 2) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    if codepoint > end_c {
      continue
    }
    let start_c = match r.u16(start_codes_off + i * 2) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    if codepoint < start_c {
      return Ok(None)
    }
    let id_delta = match r.i16(id_delta_off + i * 2) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let range_pos = id_range_off + i * 2
    let range_val = match r.u16(range_pos) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let gid = if range_val == 0 {
      (codepoint + id_delta) & 0xFFFF
    } else {
      let glyph_addr = range_pos + range_val + (codepoint - start_c) * 2
      let raw_gid = match r.u16(glyph_addr) {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      if raw_gid == 0 {
        0
      } else {
        (raw_gid + id_delta) & 0xFFFF
      }
    }
    return Ok(if gid == 0 { None } else { Some(gid) })
  }
  Ok(None)
}

///|
fn cmap_lookup_format12(
  r : BinReader,
  sub_off : Int32,
  codepoint : Int32,
) -> Result[Int32?, @shape.MsdfError] {
  if codepoint < 0 {
    return Ok(None)
  }
  let num_groups = match r.u32_as_int(sub_off + 12) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let cp_u = codepoint.reinterpret_as_uint()
  let mut lo = 0
  let mut hi = num_groups - 1
  while lo <= hi {
    let mid = lo + (hi - lo) / 2
    let g_off = sub_off + 16 + mid * 12
    let start_c = match r.u32(g_off) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let end_c = match r.u32(g_off + 4) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    if cp_u < start_c {
      hi = mid - 1
    } else if cp_u > end_c {
      lo = mid + 1
    } else {
      let start_gid = match r.u32_as_int(g_off + 8) {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let gid = start_gid + (cp_u - start_c).reinterpret_as_int()
      return Ok(if gid == 0 { None } else { Some(gid) })
    }
  }
  Ok(None)
}

///|
/// Maps a Unicode scalar value (`codepoint`) to its glyph ID via `cmap`
/// (preferring Format 12 full Unicode, then Format 4 BMP).
pub fn TtfFont::lookup_glyph_id(
  self : TtfFont,
  codepoint : Int32,
) -> Result[Int32?, @shape.MsdfError] {
  let r = BinReader::new(self.data)
  if self.cmap.length < 4 {
    return Err(InvalidTtf("'cmap' table truncated"))
  }
  let num_sub = match r.u16(self.cmap.offset + 2) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let mut best_f12 : Int32? = None
  let mut best_f4 : Int32? = None
  let mut best_f0 : Int32? = None

  for i = 0; i < num_sub; i = i + 1 {
    let rec_off = self.cmap.offset + 4 + i * 8
    let platform = match r.u16(rec_off) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let encoding = match r.u16(rec_off + 2) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let rel_off = match r.u32_as_int(rec_off + 4) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let sub_off = self.cmap.offset + rel_off
    let fmt = match r.u16(sub_off) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    if fmt == 12 &&
      (
        (platform == 3 && encoding == 10) ||
        (platform == 0 && (encoding == 4 || encoding == 6))
      ) {
      best_f12 = Some(sub_off)
    } else if fmt == 4 &&
      ((platform == 3 && encoding == 1) || platform == 0) &&
      best_f4 is None {
      best_f4 = Some(sub_off)
    } else if fmt == 0 && best_f0 is None {
      best_f0 = Some(sub_off)
    }
  }

  match best_f12 {
    Some(off) => return cmap_lookup_format12(r, off, codepoint)
    None => ()
  }
  match best_f4 {
    Some(off) => return cmap_lookup_format4(r, off, codepoint)
    None => ()
  }
  match best_f0 {
    Some(off) =>
      if codepoint >= 0 && codepoint < 256 {
        let gid = match r.u8(off + 6 + codepoint) {
          Err(e) => return Err(e)
          Ok(v) => v
        }
        return Ok(if gid == 0 { None } else { Some(gid) })
      } else {
        return Ok(None)
      }
    None =>
      Err(
        UnsupportedOutlineFormat(
          "cmap contains no supported Unicode subtable (Format 4, 12, or 0)",
        ),
      )
  }
}

///|
fn TtfFont::glyf_slice(
  self : TtfFont,
  glyph_id : Int32,
) -> Result[(Int32, Int32), @shape.MsdfError] {
  let r = BinReader::new(self.data)
  let (s_off, e_off) = if self.index_to_loc_format == 0 {
    let a = match r.u16(self.loca.offset + glyph_id * 2) {
      Err(e) => return Err(e)
      Ok(v) => v * 2
    }
    let b = match r.u16(self.loca.offset + (glyph_id + 1) * 2) {
      Err(e) => return Err(e)
      Ok(v) => v * 2
    }
    (a, b)
  } else {
    let a = match r.u32_as_int(self.loca.offset + glyph_id * 4) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let b = match r.u32_as_int(self.loca.offset + (glyph_id + 1) * 4) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    (a, b)
  }
  if s_off < 0 || e_off < s_off || e_off > self.glyf.length {
    return Err(
      InvalidTtf(
        "invalid glyf offset range [\{s_off}, \{e_off}) for glyph \{glyph_id}",
      ),
    )
  }
  Ok((self.glyf.offset + s_off, e_off - s_off))
}

///|
fn TtfFont::decode_raw_contours(
  self : TtfFont,
  glyph_id : Int32,
  depth : Int32,
) -> Result[Array[Array[RawGlyphPoint]], @shape.MsdfError] {
  if depth > self.limits.max_composite_depth {
    return Err(CompositeDepthExceeded(depth))
  }
  if glyph_id < 0 || glyph_id >= self.metrics.num_glyphs {
    return Err(GlyphNotFound(glyph_id))
  }
  let (g_off, g_len) = match self.glyf_slice(glyph_id) {
    Err(e) => return Err(e)
    Ok(p) => p
  }
  if g_len == 0 {
    return Ok([])
  }
  if g_len < 10 {
    return Err(
      InvalidTtf("glyf entry for glyph \{glyph_id} truncated (< 10 bytes)"),
    )
  }
  let r = BinReader::new(self.data)
  let num_contours = match r.i16(g_off) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if num_contours == 0 {
    return Ok([])
  }

  if num_contours > 0 {
    if num_contours > self.limits.max_contours {
      return Err(BudgetExceeded("glyph contour count exceeds max_contours"))
    }
    let mut cursor = g_off + 10
    let end_pts : Array[Int32] = Array(capacity=num_contours)
    let mut prev_end = -1
    for _c = 0; _c < num_contours; _c = _c + 1 {
      let ep = match r.u16(cursor) {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      if ep <= prev_end {
        return Err(InvalidTtf("non-monotonic endPtsOfContours in simple glyph"))
      }
      end_pts.push(ep)
      prev_end = ep
      cursor += 2
    }
    let num_pts = prev_end + 1
    if num_pts > self.limits.max_edges {
      return Err(BudgetExceeded("glyph point count exceeds max_edges"))
    }
    let instr_len = match r.u16(cursor) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    cursor += 2 + instr_len
    if cursor > g_off + g_len {
      return Err(InvalidTtf("glyph instructionLength exceeds glyf slice"))
    }

    // Read point flags with repeat expansion
    let flags : Array[Int32] = Array(capacity=num_pts)
    while flags.length() < num_pts {
      let fl = match r.u8(cursor) {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      cursor += 1
      flags.push(fl)
      if (fl & 0x08) != 0 {
        let rep = match r.u8(cursor) {
          Err(e) => return Err(e)
          Ok(v) => v
        }
        cursor += 1
        if flags.length() + rep > num_pts {
          return Err(
            InvalidTtf("glyph flag repeat count overflows point count"),
          )
        }
        for _k = 0; _k < rep; _k = _k + 1 {
          flags.push(fl)
        }
      }
    }

    // Read X deltas
    let xs : Array[Double] = Array(capacity=num_pts)
    let mut x_acc = 0
    for i = 0; i < num_pts; i = i + 1 {
      let fl = flags[i]
      let dx = if (fl & 0x02) != 0 {
        let mag = match r.u8(cursor) {
          Err(e) => return Err(e)
          Ok(v) => v
        }
        cursor += 1
        if (fl & 0x10) != 0 {
          mag
        } else {
          -mag
        }
      } else if (fl & 0x10) != 0 {
        0
      } else {
        let v = match r.i16(cursor) {
          Err(e) => return Err(e)
          Ok(v) => v
        }
        cursor += 2
        v
      }
      x_acc += dx
      xs.push(x_acc.to_double())
    }

    // Read Y deltas
    let ys : Array[Double] = Array(capacity=num_pts)
    let mut y_acc = 0
    for i = 0; i < num_pts; i = i + 1 {
      let fl = flags[i]
      let dy = if (fl & 0x04) != 0 {
        let mag = match r.u8(cursor) {
          Err(e) => return Err(e)
          Ok(v) => v
        }
        cursor += 1
        if (fl & 0x20) != 0 {
          mag
        } else {
          -mag
        }
      } else if (fl & 0x20) != 0 {
        0
      } else {
        let v = match r.i16(cursor) {
          Err(e) => return Err(e)
          Ok(v) => v
        }
        cursor += 2
        v
      }
      y_acc += dy
      ys.push(y_acc.to_double())
    }

    let contours : Array[Array[RawGlyphPoint]] = Array(capacity=num_contours)
    let mut p_start = 0
    for ep in end_pts {
      let pts : Array[RawGlyphPoint] = Array(capacity=ep - p_start + 1)
      for idx = p_start; idx <= ep; idx = idx + 1 {
        pts.push({ x: xs[idx], y: ys[idx], on_curve: (flags[idx] & 0x01) != 0, })
      }
      contours.push(pts)
      p_start = ep + 1
    }
    return Ok(contours)
  }

  // Composite glyph (numberOfContours < 0)
  let mut cursor = g_off + 10
  let combined : Array[Array[RawGlyphPoint]] = []
  let flat_points : Array[RawGlyphPoint] = []
  let mut more = true
  while more {
    let flags = match r.u16(cursor) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let comp_gid = match r.u16(cursor + 2) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    cursor += 4

    let args_are_words = (flags & 0x0001) != 0
    let args_are_xy = (flags & 0x0002) != 0
    let (arg1, arg2) = if args_are_words {
      let v1 = if args_are_xy {
        match r.i16(cursor) {
          Err(e) => return Err(e)
          Ok(v) => v
        }
      } else {
        match r.u16(cursor) {
          Err(e) => return Err(e)
          Ok(v) => v
        }
      }
      let v2 = if args_are_xy {
        match r.i16(cursor + 2) {
          Err(e) => return Err(e)
          Ok(v) => v
        }
      } else {
        match r.u16(cursor + 2) {
          Err(e) => return Err(e)
          Ok(v) => v
        }
      }
      cursor += 4
      (v1, v2)
    } else {
      let v1 = if args_are_xy {
        match r.i8(cursor) {
          Err(e) => return Err(e)
          Ok(v) => v
        }
      } else {
        match r.u8(cursor) {
          Err(e) => return Err(e)
          Ok(v) => v
        }
      }
      let v2 = if args_are_xy {
        match r.i8(cursor + 1) {
          Err(e) => return Err(e)
          Ok(v) => v
        }
      } else {
        match r.u8(cursor + 1) {
          Err(e) => return Err(e)
          Ok(v) => v
        }
      }
      cursor += 2
      (v1, v2)
    }

    let mut a = 1.0
    let mut b = 0.0
    let mut c = 0.0
    let mut d = 1.0
    if (flags & 0x0008) != 0 {
      // WE_HAVE_A_SCALE
      let s = match r.f2dot14(cursor) {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      cursor += 2
      a = s
      d = s
    } else if (flags & 0x0040) != 0 {
      // WE_HAVE_AN_X_AND_Y_SCALE
      a = match r.f2dot14(cursor) {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      d = match r.f2dot14(cursor + 2) {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      cursor += 4
    } else if (flags & 0x0080) != 0 {
      // WE_HAVE_A_TWO_BY_TWO
      a = match r.f2dot14(cursor) {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      b = match r.f2dot14(cursor + 2) {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      c = match r.f2dot14(cursor + 4) {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      d = match r.f2dot14(cursor + 6) {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      cursor += 8
    }

    let sub_contours = match self.decode_raw_contours(comp_gid, depth + 1) {
      Err(e) => return Err(e)
      Ok(cs) => cs
    }
    let sub_flat : Array[RawGlyphPoint] = []
    for sc in sub_contours {
      for pt in sc {
        sub_flat.push(pt)
      }
    }

    let scaled_offset = (flags & 0x0800) != 0
    let (dx, dy) = if args_are_xy {
      let raw_dx = arg1.to_double()
      let raw_dy = arg2.to_double()
      if scaled_offset {
        (a * raw_dx + c * raw_dy, b * raw_dx + d * raw_dy)
      } else {
        (raw_dx, raw_dy)
      }
    } else if arg1 >= 0 &&
      arg1 < flat_points.length() &&
      arg2 >= 0 &&
      arg2 < sub_flat.length() {
      let parent_pt = flat_points[arg1]
      let child_pt = sub_flat[arg2]
      let tx = a * child_pt.x + c * child_pt.y
      let ty = b * child_pt.x + d * child_pt.y
      (parent_pt.x - tx, parent_pt.y - ty)
    } else {
      (0.0, 0.0)
    }

    for sc in sub_contours {
      if combined.length() + 1 > self.limits.max_contours {
        return Err(
          BudgetExceeded("composite glyph contour count exceeds limit"),
        )
      }
      let mapped : Array[RawGlyphPoint] = Array(capacity=sc.length())
      for pt in sc {
        let nx = a * pt.x + c * pt.y + dx
        let ny = b * pt.x + d * pt.y + dy
        let np : RawGlyphPoint = { x: nx, y: ny, on_curve: pt.on_curve, }
        mapped.push(np)
        flat_points.push(np)
      }
      combined.push(mapped)
    }
    more = (flags & 0x0020) != 0
  }
  Ok(combined)
}

///|
/// Converts TrueType on-curve / off-curve contour points into exact `Linear` and
/// `Quadratic` Bézier edges (expanding implicit midpoints between consecutive off-curve points).
fn raw_contour_to_edges(
  pts : Array[RawGlyphPoint],
  scale : Double,
) -> @shape.Contour {
  let n = pts.length()
  if n < 2 {
    return @shape.Contour::new([])
  }
  let to_vec = fn(p : RawGlyphPoint) -> @geom.Vec2 {
    @geom.Vec2::new(p.x * scale, p.y * scale)
  }

  // Locate a guaranteed on-curve starting anchor
  let mut first_on = -1
  for i = 0; i < n; i = i + 1 {
    if pts[i].on_curve {
      first_on = i
      break
    }
  }

  let edges : Array[@shape.EdgeSegment] = []
  let mut cur : @geom.Vec2 = @geom.Vec2::zero()
  let mut idx = 0
  let mut remaining = n

  if first_on >= 0 {
    cur = to_vec(pts[first_on])
    idx = (first_on + 1) % n
    remaining = n
  } else {
    // All points are off-curve: anchor at implicit midpoint between last and first
    cur = to_vec(pts[n - 1]).lerp(to_vec(pts[0]), 0.5)
    idx = 0
    remaining = n
  }

  let start_anchor = cur
  let mut pending_ctrl : @geom.Vec2? = None

  for _step = 0; _step < remaining; _step = _step + 1 {
    let pt = pts[idx]
    let v = to_vec(pt)
    if pt.on_curve {
      match pending_ctrl {
        None => {
          let e = @shape.EdgeSegment::linear(cur, v)
          if !e.is_degenerate() {
            edges.push(e)
          }
          cur = v
        }
        Some(ctrl) => {
          let e = @shape.EdgeSegment::quadratic(cur, ctrl, v)
          if !e.is_degenerate() {
            edges.push(e)
          }
          cur = v
          pending_ctrl = None
        }
      }
    } else {
      match pending_ctrl {
        None => pending_ctrl = Some(v)
        Some(prev_ctrl) => {
          let mid = prev_ctrl.lerp(v, 0.5)
          let e = @shape.EdgeSegment::quadratic(cur, prev_ctrl, mid)
          if !e.is_degenerate() {
            edges.push(e)
          }
          cur = mid
          pending_ctrl = Some(v)
        }
      }
    }
    idx = (idx + 1) % n
  }

  // Close contour back to start_anchor if trailing off-curve control exists
  match pending_ctrl {
    Some(ctrl) => {
      let e = @shape.EdgeSegment::quadratic(cur, ctrl, start_anchor)
      if !e.is_degenerate() {
        edges.push(e)
      }
    }
    None =>
      if cur.distance_to(start_anchor) > 1.0e-9 {
        let e = @shape.EdgeSegment::linear(cur, start_anchor)
        if !e.is_degenerate() {
          edges.push(e)
        }
      }
  }

  @shape.Contour::new(edges)
}

///|
/// Extracts outline and metrics for `glyph_id`.
/// - `normalize_em`: when true (default), divides font units by `units_per_em`.
/// - `orient`: when true (default), orients contours to MoonMSDF CCW-outer / CW-hole convention.
pub fn TtfFont::load_glyph_by_id(
  self : TtfFont,
  glyph_id : Int32,
  normalize_em~ : Bool = true,
  orient~ : Bool = true,
) -> Result[ExtractedGlyph, @shape.MsdfError] {
  let metrics = match self.glyph_metrics(glyph_id) {
    Err(e) => return Err(e)
    Ok(m) => m
  }
  let raw_contours = match self.decode_raw_contours(glyph_id, 0) {
    Err(e) => return Err(e)
    Ok(rc) => rc
  }
  if raw_contours.is_empty() {
    return Ok({ metrics, shape: None, contour_count: 0, raw_contours, })
  }
  let scale = if normalize_em {
    1.0 / self.metrics.units_per_em.to_double()
  } else {
    1.0
  }
  let contours : Array[@shape.Contour] = Array(capacity=raw_contours.length())
  for rc in raw_contours {
    let c = raw_contour_to_edges(rc, scale)
    if !c.edges.is_empty() {
      contours.push(c)
    }
  }
  if contours.is_empty() {
    return Ok({ metrics, shape: None, contour_count: 0, raw_contours, })
  }
  let raw_shape = @shape.Shape::new(contours, y_axis_up=true).normalize()
  let final_shape = if orient { raw_shape.orient_contours() } else { raw_shape }
  match final_shape.validate(limits=self.limits) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  Ok({
    metrics,
    shape: Some(final_shape),
    contour_count: final_shape.contours.length(),
    raw_contours,
  })
}

///|
/// Extracts outline and metrics for a Unicode scalar value (`codepoint`).
pub fn TtfFont::load_glyph_by_codepoint(
  self : TtfFont,
  codepoint : Int32,
  normalize_em~ : Bool = true,
  orient~ : Bool = true,
) -> Result[ExtractedGlyph, @shape.MsdfError] {
  match self.lookup_glyph_id(codepoint) {
    Err(e) => Err(e)
    Ok(None) => Err(GlyphNotFound(codepoint))
    Ok(Some(gid)) => self.load_glyph_by_id(gid, normalize_em~, orient~)
  }
}

///|
/// Convenience helper loading a glyph by `Char`.
pub fn TtfFont::load_glyph_by_char(
  self : TtfFont,
  ch : Char,
  normalize_em~ : Bool = true,
  orient~ : Bool = true,
) -> Result[ExtractedGlyph, @shape.MsdfError] {
  self.load_glyph_by_codepoint(ch.to_int(), normalize_em~, orient~)
}
