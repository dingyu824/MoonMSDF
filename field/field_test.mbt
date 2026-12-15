///|
test "msdf significantly outperforms single-channel sdf on sharp 5-point star reconstruction" {
  // Sharp 5-point star polygon (10 acute/reflex sharp corners)
  let star_d = "M 50 5 L 61 38 L 96 38 L 68 59 L 79 93 L 50 72 L 21 93 L 32 59 L 4 38 L 39 38 Z"
  let star = match @svg.parse_svg_path(star_d, mirror_y=100.0) {
    Ok(s) => s
    Err(_) => abort("star parse failed")
  }
  let cfg = match
    @field.GeneratorConfig::autoframe(
      star,
      24,
      24,
      px_range=4.0,
      padding_px=3.0,
    ) {
    Ok(c) => c
    Err(_) => abort("config failed")
  }
  let sdf = match @field.generate_sdf(star, cfg) {
    Ok(f) => f
    Err(_) => abort("sdf failed")
  }
  let msdf = match @field.generate_msdf(star, cfg) {
    Ok(f) => f
    Err(_) => abort("msdf failed")
  }
  let mtsdf = match @field.generate_mtsdf(star, cfg) {
    Ok(f) => f
    Err(_) => abort("mtsdf failed")
  }
  assert_eq(sdf.bitmap.channels, 1)
  assert_eq(msdf.bitmap.channels, 3)
  assert_eq(mtsdf.bitmap.channels, 4)

  // Reconstruct at 8x upscaling (192x192) and compare against exact analytical mask
  let ref_mask = match
    @image.render_reference_mask(star, cfg.projection, 24, 24, 192, 192) {
    Ok(m) => m
    Err(_) => abort("ref mask failed")
  }
  let rec_sdf = match @image.render_sdf(sdf.bitmap, 192, 192, cfg.px_range) {
    Ok(m) => m
    Err(_) => abort("render sdf failed")
  }
  let rec_msdf = match @image.render_msdf(msdf.bitmap, 192, 192, cfg.px_range) {
    Ok(m) => m
    Err(_) => abort("render msdf failed")
  }
  let m_sdf = match @image.evaluate_reconstruction(rec_sdf, ref_mask) {
    Ok(m) => m
    Err(_) => abort("eval sdf failed")
  }
  let m_msdf = match @image.evaluate_reconstruction(rec_msdf, ref_mask) {
    Ok(m) => m
    Err(_) => abort("eval msdf failed")
  }

  // Sharp-corner MSDF must strictly beat single-channel SDF in IoU and error pixels!
  assert_true(m_msdf.iou > 0.97)
  assert_true(m_msdf.iou > m_sdf.iou)
  assert_true(m_msdf.error_pixels < m_sdf.error_pixels)
}

///|
test "overlapping contours (+ cross of two overlapping bars) keep interior clean" {
  // Two overlapping CCW rectangles forming a '+' sign
  let plus = match
    @shape.ShapeBuilder::new()
    .move_to(0.0, 4.0)
    .line_to(10.0, 4.0)
    .line_to(10.0, 6.0)
    .line_to(0.0, 6.0)
    .close()
    .move_to(4.0, 0.0)
    .line_to(6.0, 0.0)
    .line_to(6.0, 10.0)
    .line_to(4.0, 10.0)
    .close()
    .build() {
    Ok(s) => s
    Err(_) => abort("plus build failed")
  }
  let cfg = match
    @field.GeneratorConfig::autoframe(
      plus,
      24,
      24,
      px_range=4.0,
      padding_px=3.0,
    ) {
    Ok(c) => c
    Err(_) => abort("plus cfg failed")
  }
  let msdf = match @field.generate_msdf(plus, cfg) {
    Ok(f) => f
    Err(_) => abort("plus msdf failed")
  }
  // Center (12, 12) must be solidly INSIDE (median > 0.5) with no seam drop
  let r = msdf.bitmap.get(12, 12, 0)
  let g = msdf.bitmap.get(12, 12, 1)
  let b = msdf.bitmap.get(12, 12, 2)
  assert_true(@geom.median3(r, g, b) > 0.7)
}

///|
test "error correction detects and repairs injected false bilinear sign-flip artifact" {
  // Construct a clean exterior 5x5 MSDF field (all values = 0.2 < 0.5)
  let bm = match @image.FloatBitmap::new(5, 5, 3, fill=0.2) {
    Ok(b) => b
    Err(_) => abort("alloc failed")
  }
  // Inject a classic MSDF bilinear false-island spike between (2,2) and (3,2):
  // Pixel (2,2) has median = 0.2 (outside), but R=0.95, G=0.2, B=0.15
  // Pixel (3,2) has median = 0.2 (outside), but R=0.15, G=0.95, B=0.2
  // At midpoint t=0.5: R=0.55, G=0.575, B=0.175 -> median = 0.55 > 0.5 (FALSE INTERIOR ISLAND!)
  bm.set_rgb(2, 2, 0.95, 0.2, 0.15)
  bm.set_rgb(3, 2, 0.15, 0.95, 0.2)

  // Confirm injected artifact produces false positive at upscaled midpoint when uncorrected
  let bad_render = match @image.render_msdf(bm, 50, 50, 4.0) {
    Ok(r) => r
    Err(_) => abort("render bad failed")
  }
  let mut max_bad = 0.0
  for v in bad_render.data {
    if v > max_bad {
      max_bad = v
    }
  }
  assert_true(max_bad > 0.5)

  // Now run error correction -> must detect & eliminate the false island!
  let (fixed, stats) = match @field.error_correct_msdf(bm, 4.0) {
    Ok(pair) => pair
    Err(_) => abort("ec failed")
  }
  assert_true(stats.artifacts_detected >= 2)
  assert_true(stats.corrected_pixels >= 2)
  let good_render = match @image.render_msdf(fixed, 50, 50, 4.0) {
    Ok(r) => r
    Err(_) => abort("render good failed")
  }
  for v in good_render.data {
    assert_true(v < 0.5)
  }
}

///|
test "hollow square and 3-level nested island-in-hole achieve near-exact MSDF reconstruction" {
  // Hollow square: 8 sharp 90-deg corners (4 outer + 4 inner hole)
  let hollow_xml =
    #|<svg viewBox="0 0 24 24">
    #|  <path d="M2 2 H22 V22 H2 Z"/>
    #|  <path d="M7 7 H17 V17 H7 Z"/>
    #|</svg>
  let doc = match @svg.parse_svg_document(hollow_xml) {
    Ok(d) => d
    Err(_) => abort("hollow parse failed")
  }
  let cfg = match
    @field.GeneratorConfig::autoframe(
      doc.shape,
      32,
      32,
      px_range=4.0,
      padding_px=4.0,
    ) {
    Ok(c) => c
    Err(_) => abort("hollow cfg failed")
  }
  let sdf = match @field.generate_sdf(doc.shape, cfg) {
    Ok(f) => f
    Err(_) => abort("hollow sdf failed")
  }
  let msdf = match @field.generate_msdf(doc.shape, cfg) {
    Ok(f) => f
    Err(_) => abort("hollow msdf failed")
  }
  let ref_mask = match
    @image.render_reference_mask(doc.shape, cfg.projection, 32, 32, 256, 256) {
    Ok(m) => m
    Err(_) => abort("hollow ref failed")
  }
  let rec_sdf = match @image.render_sdf(sdf.bitmap, 256, 256, cfg.px_range) {
    Ok(m) => m
    Err(_) => abort("hollow rec sdf failed")
  }
  let rec_msdf = match @image.render_msdf(msdf.bitmap, 256, 256, cfg.px_range) {
    Ok(m) => m
    Err(_) => abort("hollow rec msdf failed")
  }
  let m_sdf = match @image.evaluate_reconstruction(rec_sdf, ref_mask) {
    Ok(m) => m
    Err(_) => abort("hollow eval sdf failed")
  }
  let m_msdf = match @image.evaluate_reconstruction(rec_msdf, ref_mask) {
    Ok(m) => m
    Err(_) => abort("hollow eval msdf failed")
  }
  assert_true(m_msdf.iou > 0.995)
  assert_true(m_msdf.iou > m_sdf.iou)
  assert_true(m_msdf.error_pixels < m_sdf.error_pixels)

  // 3-level nested shape: outer [0,20]^2, hole [4,16]^2, inner island [8,12]^2
  let nested_xml =
    #|<svg viewBox="0 0 20 20">
    #|  <path d="M0 0 H20 V20 H0 Z"/>
    #|  <path d="M4 4 H16 V16 H4 Z"/>
    #|  <path d="M8 8 H12 V12 H8 Z"/>
    #|</svg>
  let ndoc = match @svg.parse_svg_document(nested_xml) {
    Ok(d) => d
    Err(_) => abort("nested parse failed")
  }
  let ncfg = match
    @field.GeneratorConfig::autoframe(
      ndoc.shape,
      32,
      32,
      px_range=4.0,
      padding_px=4.0,
    ) {
    Ok(c) => c
    Err(_) => abort("nested cfg failed")
  }
  let nmsdf = match @field.generate_msdf(ndoc.shape, ncfg) {
    Ok(f) => f
    Err(_) => abort("nested msdf failed")
  }
  let nref = match
    @image.render_reference_mask(ndoc.shape, ncfg.projection, 32, 32, 256, 256) {
    Ok(m) => m
    Err(_) => abort("nested ref failed")
  }
  let nrec = match @image.render_msdf(nmsdf.bitmap, 256, 256, ncfg.px_range) {
    Ok(m) => m
    Err(_) => abort("nested rec failed")
  }
  let nm = match @image.evaluate_reconstruction(nrec, nref) {
    Ok(m) => m
    Err(_) => abort("nested eval failed")
  }
  assert_true(nm.iou > 0.99)
}

///|
test "EdgePriority error correction preserves sharp 45-degree corners on arrow_sharp" {
  let arrow = match
    @svg.parse_svg_path(
      "M4 11 H15 L10.5 6.5 L12 5 L19 12 L12 19 L10.5 17.5 L15 13 H4 Z",
      mirror_y=24.0,
    ) {
    Ok(s) => s
    Err(_) => abort("arrow parse failed")
  }
  let cfg = match
    @field.GeneratorConfig::autoframe(
      arrow,
      32,
      32,
      px_range=4.0,
      padding_px=4.0,
    ) {
    Ok(c) => c
    Err(_) => abort("arrow cfg failed")
  }
  let sdf = match @field.generate_sdf(arrow, cfg) {
    Ok(f) => f
    Err(_) => abort("arrow sdf failed")
  }
  let msdf = match @field.generate_msdf(arrow, cfg) {
    Ok(f) => f
    Err(_) => abort("arrow msdf failed")
  }
  let ref_mask = match
    @image.render_reference_mask(arrow, cfg.projection, 32, 32, 256, 256) {
    Ok(m) => m
    Err(_) => abort("arrow ref failed")
  }
  let m_sdf = match
    @image.evaluate_reconstruction(
      @image.render_sdf(sdf.bitmap, 256, 256, cfg.px_range).unwrap(),
      ref_mask,
    ) {
    Ok(m) => m
    Err(_) => abort("eval sdf failed")
  }
  let m_msdf = match
    @image.evaluate_reconstruction(
      @image.render_msdf(msdf.bitmap, 256, 256, cfg.px_range).unwrap(),
      ref_mask,
    ) {
    Ok(m) => m
    Err(_) => abort("eval msdf failed")
  }
  assert_true(m_msdf.iou > 0.992)
  assert_true(m_msdf.error_pixels * 2 < m_sdf.error_pixels)
}

///|
test "PSDF, MTSDF alpha parity, EvenOdd vs NonZero fill rule, and invalid config rejection" {
  // Overlapping '+' bars: center is INSIDE under NonZero, OUTSIDE under EvenOdd
  let plus = match
    @shape.ShapeBuilder::new()
    .move_to(0.0, 4.0)
    .line_to(10.0, 4.0)
    .line_to(10.0, 6.0)
    .line_to(0.0, 6.0)
    .close()
    .move_to(4.0, 0.0)
    .line_to(6.0, 0.0)
    .line_to(6.0, 10.0)
    .line_to(4.0, 10.0)
    .close()
    .build() {
    Ok(s) => s
    Err(_) => abort("plus failed")
  }
  let cfg_nz = @field.GeneratorConfig::autoframe(
    plus,
    25,
    25,
    px_range=4.0,
    padding_px=2.0,
    fill_rule=@shape.NonZero,
  ).unwrap()
  let cfg_eo = @field.GeneratorConfig::autoframe(
    plus,
    25,
    25,
    px_range=4.0,
    padding_px=2.0,
    fill_rule=@shape.EvenOdd,
  ).unwrap()
  let sdf_nz = @field.generate_sdf(plus, cfg_nz).unwrap()
  let sdf_eo = @field.generate_sdf(plus, cfg_eo).unwrap()
  assert_true(sdf_nz.bitmap.get(12, 12, 0) > 0.5)
  assert_true(sdf_eo.bitmap.get(12, 12, 0) < 0.5)

  // Verify PSDF generates 1-channel field and MTSDF Alpha matches SDF on a sharp star
  let star = @svg.parse_svg_path(
    "M50 5 L61 38 L96 38 L68 59 L79 93 L50 72 L21 93 L32 59 L4 38 L39 38 Z",
    mirror_y=100.0,
  ).unwrap()
  let scfg = @field.GeneratorConfig::autoframe(
    star,
    24,
    24,
    px_range=4.0,
    padding_px=3.0,
  ).unwrap()
  let sdf = @field.generate_sdf(star, scfg).unwrap()
  let psdf = @field.generate_psdf(star, scfg).unwrap()
  let mtsdf = @field.generate_mtsdf(star, scfg).unwrap()
  assert_eq(psdf.bitmap.channels, 1)
  for y = 0; y < 24; y = y + 1 {
    for x = 0; x < 24; x = x + 1 {
      let a = mtsdf.bitmap.get(x, y, 3)
      let s = sdf.bitmap.get(x, y, 0)
      assert_true((a - s).abs() < 1.0e-12)
    }
  }

  // Disabled error correction produces zero stats
  let cfg_dis = @field.GeneratorConfig::{
    ..scfg,
    error_correction: @field.ErrorCorrectionConfig::{
      ..@field.ErrorCorrectionConfig::default(),
      mode: @field.Disabled,
    },
  }
  let msdf_dis = @field.generate_msdf(star, cfg_dis).unwrap()
  assert_eq(msdf_dis.error_correction_stats.corrected_pixels, 0)
  assert_eq(msdf_dis.error_correction_stats.artifacts_detected, 0)

  // Invalid config guards
  assert_true(
    @field.GeneratorConfig::autoframe(star, 16, 16, px_range=0.0)
    is Err(InvalidConfig(_)),
  )
  assert_true(
    @field.GeneratorConfig::autoframe(star, 16, 16, padding_px=8.0)
    is Err(InvalidConfig(_)),
  )
}
