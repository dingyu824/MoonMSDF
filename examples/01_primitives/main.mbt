///|
fn main {
  // Build a sharp acute chevron programmatically via ShapeBuilder (no file I/O)
  let shape = match
    @msdf.ShapeBuilder::new()
    .move_to(0.0, 0.0)
    .line_to(1.0, 0.5)
    .line_to(0.0, 1.0)
    .line_to(0.28, 0.5)
    .close()
    .build() {
    Ok(s) => s
    Err(_) => abort("failed to build chevron")
  }
  let msdf = match @msdf.generate_msdf_auto(shape, 32, 32, px_range=4.0) {
    Ok(f) => f
    Err(_) => abort("failed to generate msdf")
  }
  let png = match @msdf.encode_field_png(msdf.bitmap) {
    Ok(bytes) => bytes
    Err(_) => abort("failed to encode png")
  }
  let acc = match @msdf.evaluate_field_accuracy(shape, msdf, 256, 256) {
    Ok(m) => m
    Err(_) => abort("failed to evaluate")
  }
  println(
    "01_primitives: generated 32x32 MSDF (png=\{png.length()} bytes) | 8x IoU=\{acc.iou} (err=\{acc.error_pixels})",
  )
}
