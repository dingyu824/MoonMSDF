///|
fn main {
  let svg_xml =
    #|<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">
    #|  <path d="M12 2 A10 10 0 0 1 22 12 A10 10 0 0 1 12 22 A10 10 0 0 1 2 12 A10 10 0 0 1 12 2 Z"/>
    #|  <path d="M12 7 L17 12 L12 17 L7 12 Z"/>
    #|</svg>
  let doc = match @msdf.shape_from_svg_document(svg_xml) {
    Ok(d) => d
    Err(_) => abort("svg parse failed")
  }
  let mtsdf = match
    @msdf.generate_mtsdf_auto(doc.shape, 32, 32, px_range=4.0, padding_px=3.0) {
    Ok(f) => f
    Err(_) => abort("mtsdf failed")
  }
  let png = match @msdf.encode_field_png(mtsdf.bitmap) {
    Ok(b) => b
    Err(_) => abort("png failed")
  }
  let acc = match @msdf.evaluate_field_accuracy(doc.shape, mtsdf, 256, 256) {
    Ok(m) => m
    Err(_) => abort("eval failed")
  }
  println(
    "02_svg_icon: paths=\{doc.path_count}, contours=\{doc.shape.contours.length()}, png=\{png.length()} bytes, 8x IoU=\{acc.iou}",
  )
}
