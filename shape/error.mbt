///|
/// Typed error domain for all MoonMSDF operations.
pub(all) enum MsdfError {
  NonFiniteValue(String)
  InvalidSvg(String)
  InvalidTtf(String)
  UnsupportedOutlineFormat(String)
  GlyphNotFound(Int)
  EmptyShape
  InvalidConfig(String)
  InvalidBitmap(String)
  BudgetExceeded(String)
  AtlasOverflow(String)
  CompositeDepthExceeded(Int)
} derive(Eq, Debug)

///|
/// Explicit resource bounds enforced before allocation or execution.
pub(all) struct ResourceLimits {
  max_input_bytes : Int
  max_contours : Int
  max_edges : Int
  max_composite_depth : Int
  max_bitmap_pixels : Int
} derive(Eq, Debug)

///|
/// Returns default resource limits (`16 MiB` input, `4,096` contours, `65,536` edges, depth `16`, `4096x4096` pixels).
pub fn ResourceLimits::default() -> ResourceLimits {
  {
    max_input_bytes: 16 * 1024 * 1024,
    max_contours: 4096,
    max_edges: 65536,
    max_composite_depth: 16,
    max_bitmap_pixels: 4096 * 4096,
  }
}

///|
/// Validates that all configured resource limits are strictly positive.
pub fn ResourceLimits::validate(
  self : ResourceLimits,
) -> Result[Unit, MsdfError] {
  if self.max_input_bytes <= 0 ||
    self.max_contours <= 0 ||
    self.max_edges <= 0 ||
    self.max_composite_depth <= 0 ||
    self.max_bitmap_pixels <= 0 {
    Err(InvalidConfig("resource limits must be strictly positive"))
  } else {
    Ok(())
  }
}

///|
/// Checks width * height against `max_bitmap_pixels` without 32-bit overflow.
pub fn ResourceLimits::check_bitmap_size(
  self : ResourceLimits,
  width : Int,
  height : Int,
) -> Result[Int, MsdfError] {
  if width <= 0 || height <= 0 {
    return Err(InvalidBitmap("bitmap width and height must be positive"))
  }
  if width > self.max_bitmap_pixels / height {
    return Err(
      BudgetExceeded(
        "bitmap pixel count exceeds max_bitmap_pixels (\{self.max_bitmap_pixels})",
      ),
    )
  }
  Ok(width * height)
}
