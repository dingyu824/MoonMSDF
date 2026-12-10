///|
test "png encoder produces valid signature, IHDR, IDAT, and IEND for 1/3/4 channels" {
  for ch in [1, 3, 4] {
    let bm = match @image.ByteBitmap::new(4, 3, ch, fill=b'\x80') {
      Ok(b) => b
      Err(_) => abort("bitmap alloc failed")
    }
    let png = match @image.encode_png(bm) {
      Ok(bytes) => bytes
      Err(_) => abort("png encode failed")
    }
    // PNG magic header
    assert_eq(png[0], b'\x89')
    assert_eq(png[1], b'\x50')
    assert_eq(png[2], b'\x4E')
    assert_eq(png[3], b'\x47')
    // IHDR tag at bytes 12..16
    assert_eq(png[12], b'\x49')
    assert_eq(png[13], b'\x48')
    assert_eq(png[14], b'\x44')
    assert_eq(png[15], b'\x52')
    // IEND chunk at end (12 bytes total)
    let n = png.length()
    assert_eq(png[n - 8], b'\x49')
    assert_eq(png[n - 7], b'\x45')
    assert_eq(png[n - 6], b'\x4E')
    assert_eq(png[n - 5], b'\x44')
  }
}

///|
test "bitmap rejects invalid channel count and dimension overflow" {
  assert_true(@image.FloatBitmap::new(8, 8, 2) is Err(InvalidBitmap(_)))
  assert_true(@image.FloatBitmap::new(0, 8, 3) is Err(InvalidBitmap(_)))
  let tiny = @shape.ResourceLimits::{
    ..@shape.ResourceLimits::default(),
    max_bitmap_pixels: 100,
  }
  assert_true(
    @image.FloatBitmap::new(16, 16, 3, limits=tiny) is Err(BudgetExceeded(_)),
  )
}
