///|
/// High-level facade for `dingyu824/moonmsdf`.
/// Re-exports the core pipeline: SVG/programmatic shape construction -> edge coloring ->
/// SDF/PSDF/MSDF/MTSDF field generation -> PNG/PNM export -> reconstruction & quality metrics.

///|
pub type Vec2 = @geom.Vec2

///|
pub type Bounds = @geom.Bounds

///|
pub type Projection = @geom.Projection

///|
pub type DistanceRange = @geom.DistanceRange

///|
pub type SignedDistance = @geom.SignedDistance

///|
pub type MsdfError = @shape.MsdfError

///|
pub type ResourceLimits = @shape.ResourceLimits

///|
pub type EdgeColor = @shape.EdgeColor

///|
pub type EdgeSegment = @shape.EdgeSegment

///|
pub type Contour = @shape.Contour

///|
pub type Shape = @shape.Shape

///|
pub type ShapeBuilder = @shape.ShapeBuilder

///|
pub type FillRule = @shape.FillRule

///|
pub type SvgDocument = @svg.SvgDocument

///|
pub type FloatBitmap = @image.FloatBitmap

///|
pub type ByteBitmap = @image.ByteBitmap

///|
pub type ReconstructionMetrics = @image.ReconstructionMetrics

///|
pub type FieldMode = @field.FieldMode

///|
pub type ColoringStrategy = @field.ColoringStrategy

///|
pub type ErrorCorrectionMode = @field.ErrorCorrectionMode

///|
pub type ErrorCorrectionConfig = @field.ErrorCorrectionConfig

///|
pub type ErrorCorrectionStats = @field.ErrorCorrectionStats

///|
pub type GeneratorConfig = @field.GeneratorConfig

///|
pub type GeneratedField = @field.GeneratedField

///|
/// Parses a single SVG `<path d="...">` string into a normalized, Y-up oriented `Shape`.
pub fn shape_from_svg_path(
  d : String,
  flip_y~ : Bool = true,
  mirror_y~ : Double = 0.0,
  orient~ : Bool = true,
  limits~ : ResourceLimits = @shape.ResourceLimits::default(),
) -> Result[Shape, MsdfError] {
  @svg.parse_svg_path(d, flip_y~, mirror_y~, orient~, limits~)
}

///|
/// Parses an `<svg>` document string containing one or more `<path d="...">` elements.
pub fn shape_from_svg_document(
  xml : String,
  flip_y~ : Bool = true,
  orient~ : Bool = true,
  limits~ : ResourceLimits = @shape.ResourceLimits::default(),
) -> Result[SvgDocument, MsdfError] {
  @svg.parse_svg_document(xml, flip_y~, orient~, limits~)
}

///|
/// Applies Chlumský Simple edge coloring to `shape`.
pub fn color_edges_simple(
  shape : Shape,
  angle_threshold~ : Double = 3.0,
  seed~ : UInt64 = 0UL,
) -> Result[Shape, MsdfError] {
  @coloring.edge_color_simple(shape, angle_threshold~, seed~)
}

///|
/// Applies Chlumský Ink-Trap edge coloring to `shape`.
pub fn color_edges_ink_trap(
  shape : Shape,
  angle_threshold~ : Double = 3.0,
  seed~ : UInt64 = 0UL,
) -> Result[Shape, MsdfError] {
  @coloring.edge_color_ink_trap(shape, angle_threshold~, seed~)
}

///|
/// Builds an auto-framed `GeneratorConfig` for a given `shape` and bitmap dimensions.
pub fn autoframe_config(
  shape : Shape,
  width : Int32,
  height : Int32,
  px_range~ : Double = 4.0,
  padding_px~ : Double = 4.0,
  fill_rule~ : FillRule = @shape.NonZero,
  overlap_support~ : Bool = true,
  coloring~ : ColoringStrategy = @field.Simple,
  seed~ : UInt64 = 0UL,
  error_correction~ : ErrorCorrectionConfig = @field.ErrorCorrectionConfig::default(),
  limits~ : ResourceLimits = @shape.ResourceLimits::default(),
) -> Result[GeneratorConfig, MsdfError] {
  @field.GeneratorConfig::autoframe(
    shape,
    width,
    height,
    px_range~,
    padding_px~,
    fill_rule~,
    overlap_support~,
    coloring~,
    seed~,
    error_correction~,
    limits~,
  )
}

///|
/// Generates a distance field (`Sdf`, `Psdf`, `Msdf`, or `Mtsdf`) for `shape`.
pub fn generate_field(
  shape : Shape,
  mode : FieldMode,
  config : GeneratorConfig,
) -> Result[GeneratedField, MsdfError] {
  @field.generate(shape, mode, config)
}

///|
/// Convenience helper: auto-frames `shape` and generates a 3-channel MSDF directly.
pub fn generate_msdf_auto(
  shape : Shape,
  width : Int32,
  height : Int32,
  px_range~ : Double = 4.0,
  padding_px~ : Double = 4.0,
  seed~ : UInt64 = 0UL,
  limits~ : ResourceLimits = @shape.ResourceLimits::default(),
) -> Result[GeneratedField, MsdfError] {
  let cfg = match
    autoframe_config(
      shape,
      width,
      height,
      px_range~,
      padding_px~,
      seed~,
      limits~,
    ) {
    Err(e) => return Err(e)
    Ok(c) => c
  }
  @field.generate_msdf(shape, cfg)
}

///|
/// Convenience helper: auto-frames `shape` and generates a 4-channel MTSDF directly.
pub fn generate_mtsdf_auto(
  shape : Shape,
  width : Int32,
  height : Int32,
  px_range~ : Double = 4.0,
  padding_px~ : Double = 4.0,
  seed~ : UInt64 = 0UL,
  limits~ : ResourceLimits = @shape.ResourceLimits::default(),
) -> Result[GeneratedField, MsdfError] {
  let cfg = match
    autoframe_config(
      shape,
      width,
      height,
      px_range~,
      padding_px~,
      seed~,
      limits~,
    ) {
    Err(e) => return Err(e)
    Ok(c) => c
  }
  @field.generate_mtsdf(shape, cfg)
}

///|
/// Encodes a `FloatBitmap` to a standard zero-dependency PNG byte array (Grayscale/RGB/RGBA).
pub fn encode_field_png(
  bitmap : FloatBitmap,
  limits~ : ResourceLimits = @shape.ResourceLimits::default(),
) -> Result[Array[Byte], MsdfError] {
  @image.encode_png(bitmap.to_byte_bitmap(), limits~)
}

///|
/// Reconstructs an upscaled anti-aliased grayscale mask from a generated field.
pub fn reconstruct_field(
  field : GeneratedField,
  out_width : Int32,
  out_height : Int32,
  limits~ : ResourceLimits = @shape.ResourceLimits::default(),
) -> Result[FloatBitmap, MsdfError] {
  if field.bitmap.channels == 1 {
    @image.render_sdf(
      field.bitmap,
      out_width,
      out_height,
      field.px_range,
      limits~,
    )
  } else {
    @image.render_msdf(
      field.bitmap,
      out_width,
      out_height,
      field.px_range,
      limits~,
    )
  }
}

///|
/// Compares a generated field's upscaled reconstruction against the exact analytical shape mask.
pub fn evaluate_field_accuracy(
  shape : Shape,
  field : GeneratedField,
  out_width : Int32,
  out_height : Int32,
  fill_rule~ : FillRule = @shape.NonZero,
  limits~ : ResourceLimits = @shape.ResourceLimits::default(),
) -> Result[ReconstructionMetrics, MsdfError] {
  let rec = match reconstruct_field(field, out_width, out_height, limits~) {
    Err(e) => return Err(e)
    Ok(r) => r
  }
  let ref_mask = match
    @image.render_reference_mask(
      shape,
      field.projection,
      field.bitmap.width,
      field.bitmap.height,
      out_width,
      out_height,
      fill_rule~,
      limits~,
    ) {
    Err(e) => return Err(e)
    Ok(m) => m
  }
  @image.evaluate_reconstruction(rec, ref_mask)
}

///|
pub type TtfFont = @ttf.TtfFont

///|
pub type FontMetrics = @ttf.FontMetrics

///|
pub type GlyphMetrics = @ttf.GlyphMetrics

///|
pub type ExtractedGlyph = @ttf.ExtractedGlyph

///|
pub type AtlasItem = @atlas.AtlasItem

///|
pub type AtlasConfig = @atlas.AtlasConfig

///|
pub type AtlasGlyphEntry = @atlas.AtlasGlyphEntry

///|
pub type AtlasResult = @atlas.AtlasResult

///|
/// Parses a read-only TrueType (`.ttf` `glyf`) binary font buffer.
pub fn ttf_from_bytes(
  data : Array[Byte],
  limits~ : ResourceLimits = @shape.ResourceLimits::default(),
) -> Result[TtfFont, MsdfError] {
  @ttf.TtfFont::from_bytes(data, limits~)
}

///|
/// Packs and generates a multi-glyph distance field atlas from arbitrary shapes.
pub fn build_atlas(
  items : Array[AtlasItem],
  config~ : AtlasConfig = @atlas.AtlasConfig::default(),
  font_metrics~ : FontMetrics? = None,
) -> Result[AtlasResult, MsdfError] {
  @atlas.build_atlas(items, config~, font_metrics~)
}

///|
/// Builds a multi-glyph distance field atlas directly from a `TtfFont` and codepoint list.
pub fn build_ttf_atlas(
  font : TtfFont,
  codepoints : Array[Int32],
  glyph_size~ : Int32 = 32,
  glyph_padding_px~ : Double = 3.0,
  config~ : AtlasConfig = @atlas.AtlasConfig::default(),
) -> Result[AtlasResult, MsdfError] {
  @atlas.build_ttf_atlas(
    font,
    codepoints,
    glyph_size~,
    glyph_padding_px~,
    config~,
  )
}

///|
/// Runs a structured JSON job (`single`, `compare`, `atlas`, or `inspect_ttf`)
/// with resource budget enforcement.
pub fn run_job_json(
  input : String,
  limits~ : ResourceLimits = @shape.ResourceLimits::default(),
) -> String {
  @exchange.run_job_json(input, limits~)
}
