///|
fn push_u16_be(buf : Array[Byte], v : Int32) -> Unit {
  buf.push(((v >> 8) & 0xFF).to_byte())
  buf.push((v & 0xFF).to_byte())
}

///|
fn push_u32_be(buf : Array[Byte], v : UInt32) -> Unit {
  buf.push(((v >> 24) & 0xFFU).reinterpret_as_int().to_byte())
  buf.push(((v >> 16) & 0xFFU).reinterpret_as_int().to_byte())
  buf.push(((v >> 8) & 0xFFU).reinterpret_as_int().to_byte())
  buf.push((v & 0xFFU).reinterpret_as_int().to_byte())
}

///|
fn push_tag(buf : Array[Byte], s : String) -> Unit {
  for c in s.to_array() {
    buf.push(c.to_int().to_byte())
  }
}

///|
/// Builds a minimal valid TrueType font binary with 3 glyphs:
/// - gid 0: empty .notdef
/// - gid 1 ('A' = 65): simple triangle (0,0) -> (500,1000) -> (1000,0)
/// - gid 2 ('B' = 66): composite glyph reusing gid 1 translated by (+100, +50) and scaled by 0.5
fn build_synthetic_ttf() -> Array[Byte] {
  // head (54 bytes), unitsPerEm = 1000, indexToLocFormat = 1 (long u32)
  let head = Array::make(54, b'\x00')
  head[18] = ((1000 >> 8) & 0xFF).to_byte()
  head[19] = (1000 & 0xFF).to_byte()
  head[51] = b'\x01'

  // maxp (6 bytes), numGlyphs = 3
  let maxp : Array[Byte] = []
  push_u32_be(maxp, 0x00010000U)
  push_u16_be(maxp, 3)

  // hhea (36 bytes), ascent=800, descent=-200, numHMetrics=3
  let hhea = Array::make(36, b'\x00')
  hhea[4] = ((800 >> 8) & 0xFF).to_byte()
  hhea[5] = (800 & 0xFF).to_byte()
  hhea[6] = ((0xFF38 >> 8) & 0xFF).to_byte() // -200
  hhea[7] = (0xFF38 & 0xFF).to_byte()
  hhea[35] = b'\x03'

  // hmtx (3 * 4 = 12 bytes): adv=500/1000/600, lsb=0/20/15
  let hmtx : Array[Byte] = []
  push_u16_be(hmtx, 500)
  push_u16_be(hmtx, 0)
  push_u16_be(hmtx, 1000)
  push_u16_be(hmtx, 20)
  push_u16_be(hmtx, 600)
  push_u16_be(hmtx, 15)

  // glyf:
  // gid 0: empty (offset 0..0)
  // gid 1: simple 1-contour triangle (0,0), (500,1000), (1000,0), all on-curve
  let g1 : Array[Byte] = []
  push_u16_be(g1, 1) // numContours = 1
  push_u16_be(g1, 0)
  push_u16_be(g1, 0)
  push_u16_be(g1, 1000)
  push_u16_be(g1, 1000)
  push_u16_be(g1, 2) // endPtsOfContours[0] = 2 (3 points)
  push_u16_be(g1, 0) // instructionLength = 0
  // Flags: 3 on-curve points using 16-bit deltas (0x01)
  g1.push(b'\x01')
  g1.push(b'\x01')
  g1.push(b'\x01')
  // X deltas: 0, +500, +500
  push_u16_be(g1, 0)
  push_u16_be(g1, 500)
  push_u16_be(g1, 500)
  // Y deltas: 0, +1000, -1000
  push_u16_be(g1, 0)
  push_u16_be(g1, 1000)
  push_u16_be(g1, -1000 & 0xFFFF)

  // gid 2: composite referencing gid 1 with dx=100, dy=50, uniform scale=0.5 (8192 in F2Dot14)
  let g2 : Array[Byte] = []
  push_u16_be(g2, 0xFFFF) // numContours = -1 (composite)
  push_u16_be(g2, 100)
  push_u16_be(g2, 50)
  push_u16_be(g2, 600)
  push_u16_be(g2, 550)
  // flags = ARG_1_AND_2_ARE_WORDS (1) | ARGS_ARE_XY_VALUES (2) | WE_HAVE_A_SCALE (8) = 0x000B
  push_u16_be(g2, 0x000B)
  push_u16_be(g2, 1) // component gid = 1
  push_u16_be(g2, 100) // dx = 100
  push_u16_be(g2, 50) // dy = 50
  push_u16_be(g2, 8192) // scale = 0.5

  let glyf : Array[Byte] = []
  for b in g1 {
    glyf.push(b)
  }
  let g2_off = glyf.length()
  for b in g2 {
    glyf.push(b)
  }
  let g_end = glyf.length()

  // loca (4 u32 offsets): [0, 0, g2_off, g_end]
  let loca : Array[Byte] = []
  push_u32_be(loca, 0U)
  push_u32_be(loca, 0U)
  push_u32_be(loca, g2_off.reinterpret_as_uint())
  push_u32_be(loca, g_end.reinterpret_as_uint())

  // cmap: 1 Format 4 subtable mapping 65->1, 66->2
  let cmap : Array[Byte] = []
  push_u16_be(cmap, 0) // version
  push_u16_be(cmap, 1) // numTables
  push_u16_be(cmap, 3) // platformID = Windows
  push_u16_be(cmap, 1) // encodingID = Unicode BMP
  push_u32_be(cmap, 12U) // subtable offset
  // Format 4 subtable (2 segments: [65..66] and [0xFFFF..0xFFFF])
  push_u16_be(cmap, 4) // format
  push_u16_be(cmap, 32) // length
  push_u16_be(cmap, 0) // language
  push_u16_be(cmap, 4) // segCountX2 = 4 (2 segments)
  push_u16_be(cmap, 4) // searchRange
  push_u16_be(cmap, 1) // entrySelector
  push_u16_be(cmap, 0) // rangeShift
  // endCode
  push_u16_be(cmap, 66)
  push_u16_be(cmap, 0xFFFF)
  // reservedPad
  push_u16_be(cmap, 0)
  // startCode
  push_u16_be(cmap, 65)
  push_u16_be(cmap, 0xFFFF)
  // idDelta: 65 + (-64) = 1, 66 + (-64) = 2
  push_u16_be(cmap, -64 & 0xFFFF)
  push_u16_be(cmap, 1)
  // idRangeOffset
  push_u16_be(cmap, 0)
  push_u16_be(cmap, 0)

  // Assemble SFNT
  let tables : Array[(String, Array[Byte])] = [
    ("cmap", cmap),
    ("glyf", glyf),
    ("head", head),
    ("hhea", hhea),
    ("hmtx", hmtx),
    ("loca", loca),
    ("maxp", maxp),
  ]
  let out : Array[Byte] = []
  push_u32_be(out, 0x00010000U)
  push_u16_be(out, tables.length())
  push_u16_be(out, 64)
  push_u16_be(out, 2)
  push_u16_be(out, 48)

  let mut cur_off = 12 + tables.length() * 16
  for entry in tables {
    let (tag, bytes) = entry
    push_tag(out, tag)
    push_u32_be(out, 0U)
    push_u32_be(out, cur_off.reinterpret_as_uint())
    push_u32_be(out, bytes.length().reinterpret_as_uint())
    cur_off += bytes.length()
  }
  for entry in tables {
    let (_, bytes) = entry
    for b in bytes {
      out.push(b)
    }
  }
  out
}

///|
test "ttf parser decodes simple and composite glyphs with exact metrics and affine transform" {
  let bytes = build_synthetic_ttf()
  let font = match @ttf.TtfFont::from_bytes(bytes) {
    Ok(f) => f
    Err(_) => abort("synthetic ttf parse failed")
  }
  let fm = font.font_metrics()
  assert_eq(fm.units_per_em, 1000)
  assert_eq(fm.num_glyphs, 3)
  assert_eq(fm.ascent, 800)
  assert_eq(fm.descent, -200)

  // Simple glyph 'A' (gid 1)
  let ga = match font.load_glyph_by_char('A', normalize_em=true) {
    Ok(g) => g
    Err(_) => abort("load 'A' failed")
  }
  assert_eq(ga.metrics.glyph_id, 1)
  assert_eq(ga.metrics.advance_width, 1000)
  assert_eq(ga.metrics.left_side_bearing, 20)
  assert_eq(ga.contour_count, 1)
  let sa = ga.shape.unwrap()
  let ba = sa.bounds().unwrap()
  assert_true((ba.left - 0.0).abs() < 1.0e-12)
  assert_true((ba.right - 1.0).abs() < 1.0e-12)
  assert_true((ba.top - 1.0).abs() < 1.0e-12)

  // Composite glyph 'B' (gid 2): scaled 0.5 and shifted (+0.1, +0.05) -> [0.1..0.6] x [0.05..0.55]
  let gb = match font.load_glyph_by_char('B', normalize_em=true) {
    Ok(g) => g
    Err(_) => abort("load 'B' failed")
  }
  assert_eq(gb.metrics.glyph_id, 2)
  assert_eq(gb.metrics.advance_width, 600)
  let sb = gb.shape.unwrap()
  let bb = sb.bounds().unwrap()
  assert_true((bb.left - 0.1).abs() < 1.0e-12)
  assert_true((bb.right - 0.6).abs() < 1.0e-12)
  assert_true((bb.bottom - 0.05).abs() < 1.0e-12)
  assert_true((bb.top - 0.55).abs() < 1.0e-12)

  // Unmapped codepoint returns GlyphNotFound
  assert_true(font.load_glyph_by_char('Z') is Err(GlyphNotFound(_)))
}

///|
test "ttf parser rejects OTF/CFF, WOFF, truncated buffers, and composite depth overflow" {
  // OTF 'OTTO' magic
  let otto : Array[Byte] = [
    b'\x4F', b'\x54', b'\x54', b'\x4F', b'\x00', b'\x01', b'\x00', b'\x00', b'\x00',
    b'\x00', b'\x00', b'\x00',
  ]
  assert_true(
    @ttf.TtfFont::from_bytes(otto) is Err(UnsupportedOutlineFormat(_)),
  )

  // WOFF2 'wOF2' magic
  let wof2 : Array[Byte] = [
    b'\x77', b'\x4F', b'\x46', b'\x32', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00',
    b'\x00', b'\x00', b'\x00',
  ]
  assert_true(
    @ttf.TtfFont::from_bytes(wof2) is Err(UnsupportedOutlineFormat(_)),
  )

  // Truncated header
  assert_true(
    @ttf.TtfFont::from_bytes([b'\x00', b'\x01']) is Err(InvalidTtf(_)),
  )

  // Budget limit on input bytes
  let tiny = @shape.ResourceLimits::{
    ..@shape.ResourceLimits::default(),
    max_input_bytes: 16,
  }
  assert_true(
    @ttf.TtfFont::from_bytes(build_synthetic_ttf(), limits=tiny)
    is Err(BudgetExceeded(_)),
  )
}

///|
test "ttf parser handles cmap format 12, short loca, monospace hmtx, all-off-curve contour, and cycle overflow" {
  // Build font with:
  // - indexToLocFormat = 0 (short u16 * 2)
  // - numberOfHMetrics = 1 (monospace trailing LSBs for gid 1, 2, 3)
  // - cmap Format 12 mapping U+1F600 (128512) -> gid 1, U+1F601 -> gid 2
  // - gid 1: all-off-curve 4-point oval using REPEAT_FLAG (0x08) & short 1-byte deltas
  // - gid 2: self-referencing composite glyph (triggers CompositeDepthExceeded)
  let head = Array::make(54, b'\x00')
  head[18] = ((1000 >> 8) & 0xFF).to_byte()
  head[19] = (1000 & 0xFF).to_byte()
  // indexToLocFormat = 0 (bytes 50..51 already 0)

  let maxp : Array[Byte] = []
  push_u32_be(maxp, 0x00010000U)
  push_u16_be(maxp, 3)

  let hhea = Array::make(36, b'\x00')
  hhea[4] = ((800 >> 8) & 0xFF).to_byte()
  hhea[5] = (800 & 0xFF).to_byte()
  hhea[35] = b'\x01' // numberOfHMetrics = 1

  // hmtx: 1 full hMetric (adv=600, lsb=10) + 2 trailing lsb (25, -15)
  let hmtx : Array[Byte] = []
  push_u16_be(hmtx, 600)
  push_u16_be(hmtx, 10)
  push_u16_be(hmtx, 25)
  push_u16_be(hmtx, -15 & 0xFFFF)

  // gid 1: 4 off-curve points (0,0), (200,0), (200,200), (0,200) -> all on_curve = 0
  // Use REPEAT_FLAG: flag = 0x08 (off-curve + repeat), count = 3 -> 4 copies
  let g1 : Array[Byte] = []
  push_u16_be(g1, 1)
  push_u16_be(g1, 0)
  push_u16_be(g1, 0)
  push_u16_be(g1, 200)
  push_u16_be(g1, 200)
  push_u16_be(g1, 3) // endPts = 3 (4 points)
  push_u16_be(g1, 0) // instrLen = 0
  g1.push(b'\x08') // repeat flag, 16-bit deltas, off-curve
  g1.push(b'\x03') // repeat 3 more times (total 4)
  // X deltas: 0, +200, 0, -200
  push_u16_be(g1, 0)
  push_u16_be(g1, 200)
  push_u16_be(g1, 0)
  push_u16_be(g1, -200 & 0xFFFF)
  // Y deltas: 0, 0, +200, 0
  push_u16_be(g1, 0)
  push_u16_be(g1, 0)
  push_u16_be(g1, 200)
  push_u16_be(g1, 0)
  if (g1.length() & 1) != 0 {
    g1.push(b'\x00')
  }

  // gid 2: composite referencing itself (gid 2) -> infinite recursion caught by depth guard
  let g2 : Array[Byte] = []
  push_u16_be(g2, 0xFFFF)
  push_u16_be(g2, 0)
  push_u16_be(g2, 0)
  push_u16_be(g2, 100)
  push_u16_be(g2, 100)
  push_u16_be(g2, 0x0002) // ARGS_ARE_XY_VALUES (i8)
  push_u16_be(g2, 2) // self gid = 2
  g2.push(b'\x00')
  g2.push(b'\x00')
  if (g2.length() & 1) != 0 {
    g2.push(b'\x00')
  }

  let glyf : Array[Byte] = []
  for b in g1 {
    glyf.push(b)
  }
  let g2_off = glyf.length()
  for b in g2 {
    glyf.push(b)
  }
  let g_end = glyf.length()

  // short loca (offsets divided by 2)
  let loca : Array[Byte] = []
  push_u16_be(loca, 0)
  push_u16_be(loca, 0)
  push_u16_be(loca, g2_off / 2)
  push_u16_be(loca, g_end / 2)

  // cmap Format 12: platform 3, encoding 10, 1 group [0x1F600..0x1F601] -> startGlyphID 1
  let cmap : Array[Byte] = []
  push_u16_be(cmap, 0)
  push_u16_be(cmap, 1)
  push_u16_be(cmap, 3)
  push_u16_be(cmap, 10)
  push_u32_be(cmap, 12U)
  push_u16_be(cmap, 12) // format
  push_u16_be(cmap, 0) // reserved
  push_u32_be(cmap, 28U) // length = 16 + 12
  push_u32_be(cmap, 0U) // language
  push_u32_be(cmap, 1U) // numGroups
  push_u32_be(cmap, 0x1F600U)
  push_u32_be(cmap, 0x1F601U)
  push_u32_be(cmap, 1U)

  let tables : Array[(String, Array[Byte])] = [
    ("cmap", cmap),
    ("glyf", glyf),
    ("head", head),
    ("hhea", hhea),
    ("hmtx", hmtx),
    ("loca", loca),
    ("maxp", maxp),
  ]
  let out : Array[Byte] = []
  push_u32_be(out, 0x00010000U)
  push_u16_be(out, tables.length())
  push_u16_be(out, 64)
  push_u16_be(out, 2)
  push_u16_be(out, 48)
  let mut cur_off = 12 + tables.length() * 16
  for entry in tables {
    push_tag(out, entry.0)
    push_u32_be(out, 0U)
    push_u32_be(out, cur_off.reinterpret_as_uint())
    push_u32_be(out, entry.1.length().reinterpret_as_uint())
    cur_off += entry.1.length()
  }
  for entry in tables {
    for b in entry.1 {
      out.push(b)
    }
  }

  let font = match @ttf.TtfFont::from_bytes(out) {
    Ok(f) => f
    Err(_) => abort("format12 ttf parse failed")
  }
  // Verify monospace trailing hmtx & all-off-curve 4-segment quadratic expansion
  let g_smile = match font.load_glyph_by_codepoint(0x1F600) {
    Ok(g) => g
    Err(_) => abort("load U+1F600 failed")
  }
  assert_eq(g_smile.metrics.glyph_id, 1)
  assert_eq(g_smile.metrics.advance_width, 600)
  assert_eq(g_smile.metrics.left_side_bearing, 25)
  let sh = g_smile.shape.unwrap()
  assert_eq(sh.contours.length(), 1)
  assert_eq(sh.contours[0].edges.length(), 4)
  assert_true(sh.contains_point(@geom.Vec2::new(0.1, 0.1)))

  // Verify second glyph trailing negative LSB and composite cycle guard
  let m2 = match font.glyph_metrics(2) {
    Ok(m) => m
    Err(_) => abort("metrics 2 failed")
  }
  assert_eq(m2.advance_width, 600)
  assert_eq(m2.left_side_bearing, -15)
  assert_true(
    font.load_glyph_by_codepoint(0x1F601) is Err(CompositeDepthExceeded(_)),
  )
}
