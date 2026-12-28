///|
fn make_rect_shape(w : Double, h : Double) -> @shape.Shape {
  match
    @shape.ShapeBuilder::new()
    .move_to(0.0, 0.0)
    .line_to(w, 0.0)
    .line_to(w, h)
    .line_to(0.0, h)
    .close()
    .build() {
    Ok(s) => s
    Err(_) => abort("rect failed")
  }
}

///|
test "atlas packer produces non-overlapping layout, valid UV, PNG, and parseable JSON manifest" {
  let items : Array[@atlas.AtlasItem] = []
  // Include 1 empty whitespace glyph + 9 varied-size glyphs
  items.push({
    id: "space",
    codepoint: Some(32),
    shape: None,
    advance: 0.3,
    width: 0,
    height: 0,
    glyph_padding_px: 2.0,
  })
  for i = 0; i < 9; i = i + 1 {
    let sz = if i % 3 == 0 { 24 } else { 16 }
    items.push({
      id: "g_\{i}",
      codepoint: Some(65 + i),
      shape: Some(make_rect_shape(1.0, 1.0)),
      advance: 0.6,
      width: sz,
      height: sz,
      glyph_padding_px: 2.0,
    })
  }

  let cfg = @atlas.AtlasConfig::{
    ..@atlas.AtlasConfig::default(),
    max_width: 256,
    max_height: 256,
    cell_padding: 2,
    mode: @field.Mtsdf,
  }
  let res = match @atlas.build_atlas(items, config=cfg) {
    Ok(r) => r
    Err(_) => abort("atlas build failed")
  }
  assert_eq(res.bitmap.channels, 4)
  assert_eq(res.glyphs.length(), 10)
  assert_true(res.bitmap.width <= 256 && res.bitmap.height <= 256)

  // Verify every placed glyph lies strictly inside canvas and pairwise disjoint
  for i = 0; i < res.glyphs.length(); i = i + 1 {
    let a = res.glyphs[i]
    if a.atlas_w == 0 {
      continue
    }
    assert_true(a.atlas_x >= 0 && a.atlas_y >= 0)
    assert_true(a.atlas_x + a.atlas_w <= res.bitmap.width)
    assert_true(a.atlas_y + a.atlas_h <= res.bitmap.height)
    assert_true(a.uv_left >= 0.0 && a.uv_right <= 1.0 && a.uv_left < a.uv_right)
    assert_true(a.uv_top >= 0.0 && a.uv_bottom <= 1.0 && a.uv_top < a.uv_bottom)
    for j = i + 1; j < res.glyphs.length(); j = j + 1 {
      let b = res.glyphs[j]
      if b.atlas_w == 0 {
        continue
      }
      let overlaps = a.atlas_x < b.atlas_x + b.atlas_w &&
        a.atlas_x + a.atlas_w > b.atlas_x &&
        a.atlas_y < b.atlas_y + b.atlas_h &&
        a.atlas_y + a.atlas_h > b.atlas_y
      assert_true(!overlaps)
    }
  }

  // Verify PNG export and JSON manifest parseability
  let png = match res.encode_png() {
    Ok(bytes) => bytes
    Err(_) => abort("atlas png failed")
  }
  assert_eq(png[0], b'\x89')

  let manifest = res.to_manifest_json()
  let json_ok = try @json.parse(manifest[:]) catch {
    _ => false
  } noraise {
    _ => true
  }
  assert_true(json_ok)
}

///|
test "atlas packer returns AtlasOverflow when canvas budget is insufficient" {
  let items : Array[@atlas.AtlasItem] = []
  for i = 0; i < 6; i = i + 1 {
    items.push({
      id: "box_\{i}",
      codepoint: None,
      shape: Some(make_rect_shape(1.0, 1.0)),
      advance: 1.0,
      width: 24,
      height: 24,
      glyph_padding_px: 2.0,
    })
  }
  let tiny = @atlas.AtlasConfig::{
    ..@atlas.AtlasConfig::default(),
    max_width: 40,
    max_height: 40,
    cell_padding: 2,
  }
  assert_true(@atlas.build_atlas(items, config=tiny) is Err(AtlasOverflow(_)))
}

///|
fn is_pow2(n : Int32) -> Bool {
  n > 0 && (n & (n - 1)) == 0
}

///|
test "atlas supports power_of_two, all-whitespace inputs, and deterministic output" {
  let items : Array[@atlas.AtlasItem] = []
  for i = 0; i < 5; i = i + 1 {
    items.push({
      id: "k_\{i}",
      codepoint: None,
      shape: Some(make_rect_shape(1.0, 1.0)),
      advance: 0.5,
      width: 20,
      height: 20,
      glyph_padding_px: 2.0,
    })
  }
  let cfg = @atlas.AtlasConfig::{
    ..@atlas.AtlasConfig::default(),
    power_of_two: true,
    max_width: 256,
    max_height: 256,
  }
  let r1 = @atlas.build_atlas(items, config=cfg).unwrap()
  let r2 = @atlas.build_atlas(items, config=cfg).unwrap()
  assert_true(is_pow2(r1.bitmap.width))
  assert_true(is_pow2(r1.bitmap.height))
  assert_eq(r1.bitmap.data, r2.bitmap.data)
  assert_eq(r1.to_manifest_json(), r2.to_manifest_json())

  // All-whitespace glyph list yields a clean 1x1 blank bitmap
  let ws : Array[@atlas.AtlasItem] = [
    {
      id: "sp",
      codepoint: Some(32),
      shape: None,
      advance: 0.31,
      width: 0,
      height: 0,
      glyph_padding_px: 2.0,
    },
  ]
  let rw = @atlas.build_atlas(ws).unwrap()
  assert_eq(rw.bitmap.width, 1)
  assert_eq(rw.bitmap.height, 1)
  assert_eq(rw.glyphs.length(), 1)
  assert_true((rw.glyphs[0].advance - 0.31).abs() < 1.0e-12)
}
