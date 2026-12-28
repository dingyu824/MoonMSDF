///|
/// Big-endian binary reader with explicit bounds checking for SFNT / TrueType buffers.
priv struct BinReader {
  data : Array[Byte]
}

///|
fn BinReader::new(data : Array[Byte]) -> BinReader {
  { data, }
}

///|
fn BinReader::len(self : BinReader) -> Int32 {
  self.data.length()
}

///|
fn BinReader::check_range(
  self : BinReader,
  offset : Int32,
  count : Int32,
) -> Result[Unit, @shape.MsdfError] {
  if offset < 0 || count < 0 || count > self.data.length() - offset {
    Err(
      InvalidTtf(
        "unexpected EOF reading \{count} bytes at offset \{offset} (buffer len=\{self.data.length()})",
      ),
    )
  } else {
    Ok(())
  }
}

///|
fn BinReader::u8(
  self : BinReader,
  offset : Int32,
) -> Result[Int32, @shape.MsdfError] {
  match self.check_range(offset, 1) {
    Err(e) => Err(e)
    Ok(_) => Ok(self.data[offset].to_int())
  }
}

///|
fn BinReader::i8(
  self : BinReader,
  offset : Int32,
) -> Result[Int32, @shape.MsdfError] {
  match self.u8(offset) {
    Err(e) => Err(e)
    Ok(v) => Ok(if v >= 128 { v - 256 } else { v })
  }
}

///|
fn BinReader::u16(
  self : BinReader,
  offset : Int32,
) -> Result[Int32, @shape.MsdfError] {
  match self.check_range(offset, 2) {
    Err(e) => Err(e)
    Ok(_) => {
      let b0 = self.data[offset].to_int()
      let b1 = self.data[offset + 1].to_int()
      Ok((b0 << 8) | b1)
    }
  }
}

///|
fn BinReader::i16(
  self : BinReader,
  offset : Int32,
) -> Result[Int32, @shape.MsdfError] {
  match self.u16(offset) {
    Err(e) => Err(e)
    Ok(v) => Ok(if v >= 32768 { v - 65536 } else { v })
  }
}

///|
fn BinReader::u32(
  self : BinReader,
  offset : Int32,
) -> Result[UInt32, @shape.MsdfError] {
  match self.check_range(offset, 4) {
    Err(e) => Err(e)
    Ok(_) => {
      let b0 = self.data[offset].to_int().reinterpret_as_uint()
      let b1 = self.data[offset + 1].to_int().reinterpret_as_uint()
      let b2 = self.data[offset + 2].to_int().reinterpret_as_uint()
      let b3 = self.data[offset + 3].to_int().reinterpret_as_uint()
      Ok((b0 << 24) | (b1 << 16) | (b2 << 8) | b3)
    }
  }
}

///|
fn BinReader::u32_as_int(
  self : BinReader,
  offset : Int32,
) -> Result[Int32, @shape.MsdfError] {
  match self.u32(offset) {
    Err(e) => Err(e)
    Ok(v) =>
      if v > 0x7FFFFFFFU {
        Err(InvalidTtf("32-bit offset exceeds supported signed Int range"))
      } else {
        Ok(v.reinterpret_as_int())
      }
  }
}

///|
fn BinReader::f2dot14(
  self : BinReader,
  offset : Int32,
) -> Result[Double, @shape.MsdfError] {
  match self.i16(offset) {
    Err(e) => Err(e)
    Ok(raw) => Ok(raw.to_double() / 16384.0)
  }
}

///|
fn BinReader::tag(
  self : BinReader,
  offset : Int32,
) -> Result[String, @shape.MsdfError] {
  match self.check_range(offset, 4) {
    Err(e) => Err(e)
    Ok(_) => {
      let sb = StringBuilder()
      for i = 0; i < 4; i = i + 1 {
        let code = self.data[offset + i].to_int()
        sb.write_char(Int32::unsafe_to_char(code))
      }
      Ok(sb.to_string())
    }
  }
}
