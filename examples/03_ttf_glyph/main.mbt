///|
fn push_u16(buf : Array[Byte], v : Int32) -> Unit {
  buf.push(((v >> 8) & 0xFF).to_byte())
  buf.push((v & 0xFF).to_byte())
}

///|
fn push_u32(buf : Array[Byte], v : UInt32) -> Unit {
  buf.push(((v >> 24) & 0xFFU).reinterpret_as_int().to_byte())
  buf.push(((v >> 16) & 0xFFU).reinterpret_as_int().to_byte())
  buf.push(((v >> 8) & 0xFFU).reinterpret_as_int().to_byte())
  buf.push((v & 0xFFU).reinterpret_as_int().to_byte())
}

///|
fn demo_ttf_bytes() -> Array[Byte] {
  let head = Array::make(54, b'\x00')
  head[18] = ((1000 >> 8) & 0xFF).to_byte()
  head[19] = (1000 & 0xFF).to_byte()
  head[51] = b'\x01'

  let maxp : Array[Byte] = []
  push_u32(maxp, 0x00010000U)
  push_u16(maxp, 2)

  let hhea = Array::make(36, b'\x00')
  hhea[4] = ((800 >> 8) & 0xFF).to_byte()
  hhea[5] = (800 & 0xFF).to_byte()
  hhea[35] = b'\x02'

  let hmtx : Array[Byte] = []
  push_u16(hmtx, 500)
  push_u16(hmtx, 0)
  push_u16(hmtx, 900)
  push_u16(hmtx, 50)

  // Glyph 1 ('A'): stylized triangle with sharp apex
  let g1 : Array[Byte] = []
  push_u16(g1, 1)
  push_u16(g1, 50)
  push_u16(g1, 0)
  push_u16(g1, 850)
  push_u16(g1, 800)
  push_u16(g1, 2)
  push_u16(g1, 0)
  g1.push(b'\x01')
  g1.push(b'\x01')
  g1.push(b'\x01')
  push_u16(g1, 50)
  push_u16(g1, 400)
  push_u16(g1, 400)
  push_u16(g1, 0)
  push_u16(g1, 800)
  push_u16(g1, -800 & 0xFFFF)

  let loca : Array[Byte] = []
  push_u32(loca, 0U)
  push_u32(loca, 0U)
  push_u32(loca, g1.length().reinterpret_as_uint())

  let cmap : Array[Byte] = []
  push_u16(cmap, 0)
  push_u16(cmap, 1)
  push_u16(cmap, 3)
  push_u16(cmap, 1)
  push_u32(cmap, 12U)
  push_u16(cmap, 4)
  push_u16(cmap, 32)
  push_u16(cmap, 0)
  push_u16(cmap, 4)
  push_u16(cmap, 4)
  push_u16(cmap, 1)
  push_u16(cmap, 0)
  push_u16(cmap, 65)
  push_u16(cmap, 0xFFFF)
  push_u16(cmap, 0)
  push_u16(cmap, 65)
  push_u16(cmap, 0xFFFF)
  push_u16(cmap, -64 & 0xFFFF)
  push_u16(cmap, 1)
  push_u16(cmap, 0)
  push_u16(cmap, 0)

  let tables : Array[(String, Array[Byte])] = [
    ("cmap", cmap),
    ("glyf", g1),
    ("head", head),
    ("hhea", hhea),
    ("hmtx", hmtx),
    ("loca", loca),
    ("maxp", maxp),
  ]
  let out : Array[Byte] = []
  push_u32(out, 0x00010000U)
  push_u16(out, tables.length())
  push_u16(out, 64)
  push_u16(out, 2)
  push_u16(out, 48)
  let mut off = 12 + tables.length() * 16
  for t in tables {
    let (tag, bytes) = t
    for c in tag.to_array() {
      out.push(c.to_int().to_byte())
    }
    push_u32(out, 0U)
    push_u32(out, off.reinterpret_as_uint())
    push_u32(out, bytes.length().reinterpret_as_uint())
    off += bytes.length()
  }
  for t in tables {
    for b in t.1 {
      out.push(b)
    }
  }
  out
}

///|
fn main {
  let font = match @msdf.ttf_from_bytes(demo_ttf_bytes()) {
    Ok(f) => f
    Err(_) => abort("ttf load failed")
  }
  let glyph = match font.load_glyph_by_char('A') {
    Ok(g) => g
    Err(_) => abort("glyph 'A' failed")
  }
  let sh = glyph.shape.unwrap()
  let field = match @msdf.generate_msdf_auto(sh, 32, 32) {
    Ok(f) => f
    Err(_) => abort("msdf failed")
  }
  let acc = match @msdf.evaluate_field_accuracy(sh, field, 256, 256) {
    Ok(m) => m
    Err(_) => abort("eval failed")
  }
  println(
    "03_ttf_glyph: gid=\{glyph.metrics.glyph_id}, advance=\{glyph.metrics.advance_width}/\{glyph.metrics.units_per_em}, 8x IoU=\{acc.iou}",
  )
}
