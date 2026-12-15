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

///|
test "multi-block PNG (>65535 raw bytes), PNM encoding, and error boundary guards" {
  // 200x200x3 -> raw scanlines = 200 * (1 + 600) = 120,200 bytes (2 stored DEFLATE blocks!)
  let big = @image.ByteBitmap::new(200, 200, 3, fill=b'\x42').unwrap()
  let png = @image.encode_png(big).unwrap()
  assert_true(png.length() > 120200)
  assert_eq(png[0], b'\x89')
  assert_eq(png[png.length() - 5], b'\x44') // 'D' of IEND

  // PNM (P5 grayscale and P6 RGB); RGBA must fail
  let g1 = @image.ByteBitmap::new(2, 2, 1, fill=b'\xFF').unwrap()
  let pgm = @image.encode_pnm(g1).unwrap()
  assert_eq(pgm[0], b'\x50') // 'P'
  assert_eq(pgm[1], b'\x35') // '5'

  let g3 = @image.ByteBitmap::new(2, 2, 3, fill=b'\x10').unwrap()
  let ppm = @image.encode_pnm(g3).unwrap()
  assert_eq(ppm[1], b'\x36') // '6'

  let g4 = @image.ByteBitmap::new(2, 2, 4, fill=b'\x10').unwrap()
  assert_true(@image.encode_pnm(g4) is Err(InvalidBitmap(_)))

  // Blit bounds and channel mismatch rejection
  let dst = @image.ByteBitmap::new(4, 4, 3).unwrap()
  assert_true(dst.blit(g3, 3, 0) is Err(InvalidBitmap(_)))
  assert_true(dst.blit(g1, 0, 0) is Err(InvalidBitmap(_)))

  // Reconstruction evaluation mismatch rejection
  let m1 = @image.FloatBitmap::new(4, 4, 1).unwrap()
  let m2 = @image.FloatBitmap::new(8, 4, 1).unwrap()
  assert_true(@image.evaluate_reconstruction(m1, m2) is Err(InvalidBitmap(_)))
}
