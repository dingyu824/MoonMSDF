///|
/// Floating-point bitmap stored in row-major top-to-bottom scanline order
/// (`y = 0` is the top row, `y = height - 1` is the bottom row).
#derive(Eq, Debug)
pub(all) struct FloatBitmap {
  width : Int32
  height : Int32
  channels : Int32
  data : Array[Double]
}

///|
/// 8-bit unsigned bitmap in row-major top-to-bottom scanline order.
#derive(Eq, Debug)
pub(all) struct ByteBitmap {
  width : Int32
  height : Int32
  channels : Int32
  data : Array[Byte]
}

///|
/// Allocates a `width x height` floating-point bitmap with `channels` (`1`, `3`, or `4`) initialized to `fill`.
pub fn FloatBitmap::new(
  width : Int32,
  height : Int32,
  channels : Int32,
  fill~ : Double = 0.0,
  limits~ : @shape.ResourceLimits = @shape.ResourceLimits::default(),
) -> Result[FloatBitmap, @shape.MsdfError] {
  if channels != 1 && channels != 3 && channels != 4 {
    return Err(InvalidBitmap("channels must be 1, 3, or 4"))
  }
  let pixels = match limits.check_bitmap_size(width, height) {
    Err(e) => return Err(e)
    Ok(n) => n
  }
  if !@geom.is_finite_double(fill) {
    return Err(NonFiniteValue("FloatBitmap fill value must be finite"))
  }
  let total = pixels * channels
  let data = Array::make(total, fill)
  Ok({ width, height, channels, data, })
}

///|
/// Returns an independent deep copy of this floating-point bitmap.
pub fn FloatBitmap::clone(self : FloatBitmap) -> FloatBitmap {
  let copy : Array[Double] = Array(capacity=self.data.length())
  for v in self.data {
    copy.push(v)
  }
  {
    width: self.width,
    height: self.height,
    channels: self.channels,
    data: copy,
  }
}

///|
/// Computes the flat array offset for pixel `(x, y)` and channel `c`.
pub fn FloatBitmap::index(
  self : FloatBitmap,
  x : Int32,
  y : Int32,
  c : Int32,
) -> Int32 {
  (y * self.width + x) * self.channels + c
}

///|
/// Reads the floating-point sample at pixel `(x, y)` and channel `c`.
pub fn FloatBitmap::get(
  self : FloatBitmap,
  x : Int32,
  y : Int32,
  c : Int32,
) -> Double {
  self.data[self.index(x, y, c)]
}

///|
/// Writes `val` to pixel `(x, y)` and channel `c`.
pub fn FloatBitmap::set(
  self : FloatBitmap,
  x : Int32,
  y : Int32,
  c : Int32,
  val : Double,
) -> Unit {
  self.data[self.index(x, y, c)] = val
}

///|
/// Writes the RGB channels `(r, g, b)` at pixel `(x, y)`.
pub fn FloatBitmap::set_rgb(
  self : FloatBitmap,
  x : Int32,
  y : Int32,
  r : Double,
  g : Double,
  b : Double,
) -> Unit {
  let base = (y * self.width + x) * self.channels
  self.data[base] = r
  self.data[base + 1] = g
  self.data[base + 2] = b
}

///|
/// Writes the RGBA channels `(r, g, b, a)` at pixel `(x, y)`.
pub fn FloatBitmap::set_rgba(
  self : FloatBitmap,
  x : Int32,
  y : Int32,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Unit {
  let base = (y * self.width + x) * self.channels
  self.data[base] = r
  self.data[base + 1] = g
  self.data[base + 2] = b
  self.data[base + 3] = a
}

///|
/// Quantizes a normalized float in [0, 1] to UNORM8 byte [0, 255].
pub fn float_to_unorm8(v : Double) -> Byte {
  let clamped = @geom.clamp(v, 0.0, 1.0)
  let q = (clamped * 255.0 + 0.5).floor().to_int()
  let clamped_i = if q < 0 { 0 } else if q > 255 { 255 } else { q }
  clamped_i.to_byte()
}

///|
/// Quantizes the entire floating-point bitmap to an 8-bit `ByteBitmap`.
pub fn FloatBitmap::to_byte_bitmap(self : FloatBitmap) -> ByteBitmap {
  let out : Array[Byte] = Array(capacity=self.data.length())
  for v in self.data {
    out.push(float_to_unorm8(v))
  }
  {
    width: self.width,
    height: self.height,
    channels: self.channels,
    data: out,
  }
}

///|
/// Allocates an 8-bit `width x height` bitmap with `channels` (`1`, `3`, or `4`) initialized to `fill`.
pub fn ByteBitmap::new(
  width : Int32,
  height : Int32,
  channels : Int32,
  fill~ : Byte = b'\x00',
  limits~ : @shape.ResourceLimits = @shape.ResourceLimits::default(),
) -> Result[ByteBitmap, @shape.MsdfError] {
  if channels != 1 && channels != 3 && channels != 4 {
    return Err(InvalidBitmap("channels must be 1, 3, or 4"))
  }
  let pixels = match limits.check_bitmap_size(width, height) {
    Err(e) => return Err(e)
    Ok(n) => n
  }
  let data = Array::make(pixels * channels, fill)
  Ok({ width, height, channels, data, })
}

///|
/// Reads the 8-bit sample at pixel `(x, y)` and channel `c`.
pub fn ByteBitmap::get(
  self : ByteBitmap,
  x : Int32,
  y : Int32,
  c : Int32,
) -> Byte {
  self.data[(y * self.width + x) * self.channels + c]
}

///|
/// Writes an 8-bit sample `val` to pixel `(x, y)` and channel `c`.
pub fn ByteBitmap::set(
  self : ByteBitmap,
  x : Int32,
  y : Int32,
  c : Int32,
  val : Byte,
) -> Unit {
  self.data[(y * self.width + x) * self.channels + c] = val
}

///|
/// Copies `src` into `dst` at top-left offset `(dst_x, dst_y)`.
pub fn ByteBitmap::blit(
  self : ByteBitmap,
  src : ByteBitmap,
  dst_x : Int32,
  dst_y : Int32,
) -> Result[Unit, @shape.MsdfError] {
  if self.channels != src.channels {
    return Err(InvalidBitmap("blit channel count mismatch"))
  }
  if dst_x < 0 ||
    dst_y < 0 ||
    dst_x + src.width > self.width ||
    dst_y + src.height > self.height {
    return Err(InvalidBitmap("blit region out of destination bounds"))
  }
  let ch = self.channels
  for sy = 0; sy < src.height; sy = sy + 1 {
    let dst_row = ((dst_y + sy) * self.width + dst_x) * ch
    let src_row = sy * src.width * ch
    for k = 0; k < src.width * ch; k = k + 1 {
      self.data[dst_row + k] = src.data[src_row + k]
    }
  }
  Ok(())
}
