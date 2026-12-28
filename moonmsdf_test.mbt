///|
test "end-to-end root facade pipeline: svg -> msdf/mtsdf -> png -> accuracy metrics" {
  // Sharp SVG lightning bolt icon with 7 sharp corners
  let bolt_svg =
    #|<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">
    #|  <path d="M13 2 L3 14 H12 L11 22 L21 10 H12 Z" />
    #|</svg>
  let doc = match @moonmsdf.shape_from_svg_document(bolt_svg) {
    Ok(d) => d
    Err(_) => abort("bolt svg failed")
  }
  let cfg = match
    @moonmsdf.autoframe_config(doc.shape, 32, 32, px_range=4.0, padding_px=4.0) {
    Ok(c) => c
    Err(_) => abort("cfg failed")
  }
  let sdf = match @moonmsdf.generate_field(doc.shape, Sdf, cfg) {
    Ok(f) => f
    Err(_) => abort("sdf failed")
  }
  let msdf = match @moonmsdf.generate_field(doc.shape, Msdf, cfg) {
    Ok(f) => f
    Err(_) => abort("msdf failed")
  }
  let mtsdf = match @moonmsdf.generate_field(doc.shape, Mtsdf, cfg) {
    Ok(f) => f
    Err(_) => abort("mtsdf failed")
  }

  let png_msdf = match @moonmsdf.encode_field_png(msdf.bitmap) {
    Ok(b) => b
    Err(_) => abort("png msdf failed")
  }
  let png_mtsdf = match @moonmsdf.encode_field_png(mtsdf.bitmap) {
    Ok(b) => b
    Err(_) => abort("png mtsdf failed")
  }
  assert_true(png_msdf.length() > 32 * 32 * 3)
  assert_true(png_mtsdf.length() > 32 * 32 * 4)

  let m_sdf = match
    @moonmsdf.evaluate_field_accuracy(doc.shape, sdf, 256, 256) {
    Ok(m) => m
    Err(_) => abort("eval sdf failed")
  }
  let m_msdf = match
    @moonmsdf.evaluate_field_accuracy(doc.shape, msdf, 256, 256) {
    Ok(m) => m
    Err(_) => abort("eval msdf failed")
  }
  assert_true(m_msdf.iou > 0.98)
  assert_true(m_msdf.iou > m_sdf.iou)
  assert_true(m_msdf.error_pixels < m_sdf.error_pixels)
}

///|
test "root API preserves caller-owned Shape immutability across coloring, generation, and atlas" {
  let shape = @moonmsdf.shape_from_svg_path(
    "M50 5 L61 38 L96 38 L68 59 L79 93 L50 72 L21 93 L32 59 L4 38 L39 38 Z",
    mirror_y=100.0,
  ).unwrap()
  let snapshot = @moonmsdf.shape_from_svg_path(
    "M50 5 L61 38 L96 38 L68 59 L79 93 L50 72 L21 93 L32 59 L4 38 L39 38 Z",
    mirror_y=100.0,
  ).unwrap()
  assert_eq(shape, snapshot)

  let _ = @moonmsdf.color_edges_simple(shape, seed=7UL).unwrap()
  assert_eq(shape, snapshot)
  let _ = @moonmsdf.color_edges_ink_trap(shape, seed=7UL).unwrap()
  assert_eq(shape, snapshot)
  let _ = @moonmsdf.generate_msdf_auto(shape, 24, 24).unwrap()
  assert_eq(shape, snapshot)
  let _ = @moonmsdf.generate_mtsdf_auto(shape, 24, 24).unwrap()
  assert_eq(shape, snapshot)
  let _ = @moonmsdf.build_atlas([
    {
      id: "star",
      codepoint: None,
      shape: Some(shape),
      advance: 1.0,
      width: 24,
      height: 24,
      glyph_padding_px: 3.0,
    },
  ]).unwrap()
  assert_eq(shape, snapshot)
}

///|
test "InkTrap and Simple coloring both yield >0.99 MSDF accuracy on notched sharp geometry" {
  let notched = @moonmsdf.ShapeBuilder::new()
    .move_to(0.0, 0.0)
    .line_to(10.0, 0.0)
    .line_to(10.0, 9.7)
    .line_to(9.7, 10.0)
    .line_to(0.0, 10.0)
    .close()
    .build()
    .unwrap()

  let cfg_simple = @moonmsdf.autoframe_config(
    notched,
    32,
    32,
    px_range=4.0,
    coloring=Simple,
    seed=11UL,
  ).unwrap()
  let cfg_ink = @moonmsdf.autoframe_config(
    notched,
    32,
    32,
    px_range=4.0,
    coloring=InkTrap,
    seed=11UL,
  ).unwrap()

  let f_simple = @moonmsdf.generate_field(notched, Msdf, cfg_simple).unwrap()
  let f_ink = @moonmsdf.generate_field(notched, Msdf, cfg_ink).unwrap()
  let m_simple = @moonmsdf.evaluate_field_accuracy(notched, f_simple, 256, 256).unwrap()
  let m_ink = @moonmsdf.evaluate_field_accuracy(notched, f_ink, 256, 256).unwrap()
  assert_true(m_simple.iou > 0.99)
  assert_true(m_ink.iou > 0.99)
}

///|
test "root facade enforces typed error contracts on invalid configs, empty shapes, and overflow" {
  let sq = @moonmsdf.shape_from_svg_path("M0 0 H10 V10 H0 Z").unwrap()
  assert_true(
    @moonmsdf.generate_msdf_auto(sq, 32, 32, px_range=0.0)
    is Err(InvalidConfig(_)),
  )
  assert_true(@moonmsdf.generate_msdf_auto(sq, 0, 32) is Err(InvalidBitmap(_)))
  assert_true(@moonmsdf.shape_from_svg_path("M5 5 L5 5 Z") is Err(EmptyShape))
  let tiny_limits = @moonmsdf.ResourceLimits::{
    ..@moonmsdf.ResourceLimits::default(),
    max_bitmap_pixels: 64,
  }
  assert_true(
    @moonmsdf.generate_msdf_auto(sq, 16, 16, limits=tiny_limits)
    is Err(BudgetExceeded(_)),
  )
  let tiny_atlas = @moonmsdf.AtlasConfig::{
    ..@moonmsdf.AtlasConfig::default(),
    max_width: 20,
    max_height: 20,
  }
  assert_true(
    @moonmsdf.build_atlas(
      [
        {
          id: "a",
          codepoint: None,
          shape: Some(sq),
          advance: 1.0,
          width: 32,
          height: 32,
          glyph_padding_px: 2.0,
        },
      ],
      config=tiny_atlas,
    )
    is Err(AtlasOverflow(_)),
  )
}
