///|
fn main {
  let icon_paths : Array[(String, String)] = [
    (
      "star", "M50 5 L61 38 L96 38 L68 59 L79 93 L50 72 L21 93 L32 59 L4 38 L39 38 Z",
    ),
    ("bolt", "M13 2 L3 14 H12 L11 22 L21 10 H12 Z"),
    ("arrow", "M4 11 H15 L10.5 6.5 L12 5 L19 12 L12 19 L10.5 17.5 L15 13 H4 Z"),
    (
      "shield", "M12 2 L20 6 V12 C20 17.5 16.5 21 12 22 C7.5 21 4 17.5 4 12 V6 Z",
    ),
  ]
  let items : Array[@msdf.AtlasItem] = []
  for pair in icon_paths {
    let (id, d) = pair
    let sh = match @msdf.shape_from_svg_path(d) {
      Ok(s) => s
      Err(_) => abort("parse failed")
    }
    items.push({
      id,
      codepoint: None,
      shape: Some(sh),
      advance: 1.0,
      width: 32,
      height: 32,
      glyph_padding_px: 3.0,
    })
  }
  let res = match @msdf.build_atlas(items) {
    Ok(r) => r
    Err(_) => abort("atlas failed")
  }
  let png = match res.encode_png() {
    Ok(b) => b
    Err(_) => abort("png failed")
  }
  println(
    "04_atlas_pack: packed \{res.glyphs.length()} icons into \{res.bitmap.width}x\{res.bitmap.height} RGBA MTSDF (png=\{png.length()} bytes)",
  )
  println(res.to_manifest_json())
}
