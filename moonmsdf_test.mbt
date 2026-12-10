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
