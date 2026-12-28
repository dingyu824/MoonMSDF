///|
fn push_u32_be(out : Array[Byte], v : UInt32) -> Unit {
  out.push(((v >> 24) & 0xFFU).reinterpret_as_int().to_byte())
  out.push(((v >> 16) & 0xFFU).reinterpret_as_int().to_byte())
  out.push(((v >> 8) & 0xFFU).reinterpret_as_int().to_byte())
  out.push((v & 0xFFU).reinterpret_as_int().to_byte())
}

///|
fn push_u16_le(out : Array[Byte], v : Int32) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
}

///|
fn build_crc32_table() -> FixedArray[UInt32] {
  let table = FixedArray::make(256, 0U)
  for n = 0; n < 256; n = n + 1 {
    let mut c = n.reinterpret_as_uint()
    for _k = 0; _k < 8; _k = _k + 1 {
      if (c & 1U) != 0U {
        c = (c >> 1) ^ 0xEDB88320U
      } else {
        c = c >> 1
      }
    }
    table[n] = c
  }
  table
}

///|
let crc32_table : FixedArray[UInt32] = build_crc32_table()

///|
/// IEEE 802.3 CRC-32 used by PNG chunks (table-driven, bit-exact).
fn crc32(bytes : Array[Byte], start : Int32, len : Int32) -> UInt32 {
  let mut crc : UInt32 = 0xFFFFFFFFU
  let end = start + len
  for i = start; i < end; i = i + 1 {
    let idx = ((crc ^ bytes[i].to_int().reinterpret_as_uint()) & 0xFFU).reinterpret_as_int()
    crc = crc32_table[idx] ^ (crc >> 8)
  }
  crc ^ 0xFFFFFFFFU
}

///|
/// Adler-32 checksum used by RFC 1950 zlib stream inside PNG IDAT.
/// Uses RFC 1950 NMAX = 5552 deferred modulo reduction (guaranteed overflow-free in UInt32).
fn adler32(bytes : Array[Byte]) -> UInt32 {
  let mod_adler : UInt32 = 65521U
  let nmax = 5552
  let mut s1 : UInt32 = 1U
  let mut s2 : UInt32 = 0U
  let n = bytes.length()
  let mut i = 0
  while i < n {
    let mut end = i + nmax
    if end > n {
      end = n
    }
    while i < end {
      s1 += bytes[i].to_int().reinterpret_as_uint()
      s2 += s1
      i += 1
    }
    s1 %= mod_adler
    s2 %= mod_adler
  }
  (s2 << 16) | s1
}

///|
fn write_png_chunk(
  out : Array[Byte],
  tag0 : Byte,
  tag1 : Byte,
  tag2 : Byte,
  tag3 : Byte,
  payload : Array[Byte],
) -> Unit {
  push_u32_be(out, payload.length().reinterpret_as_uint())
  let tag_start = out.length()
  out.push(tag0)
  out.push(tag1)
  out.push(tag2)
  out.push(tag3)
  for b in payload {
    out.push(b)
  }
  let crc = crc32(out, tag_start, 4 + payload.length())
  push_u32_be(out, crc)
}

///|
/// Encodes a 1-channel (Grayscale), 3-channel (RGB), or 4-channel (RGBA)
/// `ByteBitmap` into a standard RFC 2083 PNG byte stream with zero dependencies.
/// Uses RFC 1950/1951 uncompressed stored DEFLATE blocks with valid Adler-32 & CRC-32.
pub fn encode_png(
  bm : ByteBitmap,
  limits~ : @shape.ResourceLimits = @shape.ResourceLimits::default(),
) -> Result[Array[Byte], @shape.MsdfError] {
  let pixels = match limits.check_bitmap_size(bm.width, bm.height) {
    Err(e) => return Err(e)
    Ok(n) => n
  }
  let color_type : Byte = match bm.channels {
    1 => b'\x00'
    3 => b'\x02'
    4 => b'\x06'
    _ => return Err(InvalidBitmap("PNG supports 1, 3, or 4 channels"))
  }
  if bm.data.length() != pixels * bm.channels {
    return Err(InvalidBitmap("ByteBitmap buffer length mismatch"))
  }

  let row_bytes = bm.width * bm.channels
  let raw_len = bm.height * (1 + row_bytes)
  let raw : Array[Byte] = Array(capacity=raw_len)
  for y = 0; y < bm.height; y = y + 1 {
    raw.push(b'\x00') // Filter type 0 (None)
    let row_off = y * row_bytes
    for i = 0; i < row_bytes; i = i + 1 {
      raw.push(bm.data[row_off + i])
    }
  }

  // Wrap raw scanlines in RFC 1950 zlib stream with RFC 1951 stored DEFLATE blocks
  let max_block = 65535
  let num_blocks = if raw_len == 0 {
    1
  } else {
    (raw_len + max_block - 1) / max_block
  }
  let idat : Array[Byte] = Array(capacity=2 + raw_len + num_blocks * 5 + 4)
  // CMF = 0x78 (deflate, 32K), FLG = 0x01 (no dict, FCHECK valid: 0x7801 % 31 == 0)
  idat.push(b'\x78')
  idat.push(b'\x01')

  let mut offset = 0
  for b_idx = 0; b_idx < num_blocks; b_idx = b_idx + 1 {
    let remaining = raw_len - offset
    let chunk_len = if remaining > max_block { max_block } else { remaining }
    let is_final = b_idx + 1 == num_blocks
    idat.push(if is_final { b'\x01' } else { b'\x00' })
    push_u16_le(idat, chunk_len)
    push_u16_le(idat, chunk_len ^ 0xFFFF)
    for k = 0; k < chunk_len; k = k + 1 {
      idat.push(raw[offset + k])
    }
    offset += chunk_len
  }
  push_u32_be(idat, adler32(raw))

  let out : Array[Byte] = Array(capacity=64 + idat.length())
  // Standard 8-byte PNG signature
  out.push(b'\x89')
  out.push(b'\x50')
  out.push(b'\x4E')
  out.push(b'\x47')
  out.push(b'\x0D')
  out.push(b'\x0A')
  out.push(b'\x1A')
  out.push(b'\x0A')

  // IHDR chunk (13 bytes)
  let ihdr : Array[Byte] = Array(capacity=13)
  push_u32_be(ihdr, bm.width.reinterpret_as_uint())
  push_u32_be(ihdr, bm.height.reinterpret_as_uint())
  ihdr.push(b'\x08') // bit depth = 8
  ihdr.push(color_type)
  ihdr.push(b'\x00') // compression = deflate
  ihdr.push(b'\x00') // filter = adaptive
  ihdr.push(b'\x00') // interlace = none
  write_png_chunk(out, b'\x49', b'\x48', b'\x44', b'\x52', ihdr)

  // IDAT chunk
  write_png_chunk(out, b'\x49', b'\x44', b'\x41', b'\x54', idat)

  // IEND chunk
  write_png_chunk(out, b'\x49', b'\x45', b'\x4E', b'\x44', [])

  Ok(out)
}

///|
/// Encodes a 1-channel bitmap as binary PGM (P5) or 3-channel bitmap as binary PPM (P6).
pub fn encode_pnm(bm : ByteBitmap) -> Result[Array[Byte], @shape.MsdfError] {
  let magic = match bm.channels {
    1 => "P5"
    3 => "P6"
    _ => return Err(InvalidBitmap("PNM supports 1 (PGM) or 3 (PPM) channels"))
  }
  let header = "\{magic}\n\{bm.width} \{bm.height}\n255\n"
  let h_chars = header.to_array()
  let out : Array[Byte] = Array(capacity=h_chars.length() + bm.data.length())
  for c in h_chars {
    out.push(c.to_int().to_byte())
  }
  for b in bm.data {
    out.push(b)
  }
  Ok(out)
}
