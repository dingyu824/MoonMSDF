///|
fn write_escaped(sb : StringBuilder, s : String) -> Unit {
  sb.write_char('"')
  for c in s.to_array() {
    match c {
      '"' => sb.write_string("\\\"")
      '\\' => sb.write_string("\\\\")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      _ => sb.write_char(c)
    }
  }
  sb.write_char('"')
}

///|
let hex_byte_table : FixedArray[String] = {
  let digits = [
    '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f',
  ]
  FixedArray::makei(256, fn(i) {
    let sb = StringBuilder(capacity=2)
    sb.write_char(digits[(i >> 4) & 0xF])
    sb.write_char(digits[i & 0xF])
    sb.to_string()
  })
}

///|
fn write_hex_json_string(sb : StringBuilder, bytes : Array[Byte]) -> Unit {
  sb.write_char('"')
  for b in bytes {
    sb.write_string(hex_byte_table[b.to_int() & 0xFF])
  }
  sb.write_char('"')
}

///|
fn hex_nibble_code(code : Int32) -> Int32 {
  if code >= 48 && code <= 57 {
    code - 48
  } else if code >= 97 && code <= 102 {
    10 + code - 97
  } else if code >= 65 && code <= 70 {
    10 + code - 65
  } else {
    -1
  }
}

///|
fn hex_to_bytes(
  s : String,
  max_bytes : Int32,
) -> Result[Array[Byte], @shape.MsdfError] {
  let len = s.length()
  if (len & 1) != 0 {
    return Err(InvalidConfig("hex string length must be even"))
  }
  let out_len = len / 2
  if out_len > max_bytes {
    return Err(
      BudgetExceeded("decoded hex bytes \{out_len} exceed max_input_bytes"),
    )
  }
  let out : Array[Byte] = Array(capacity=out_len)
  for i = 0; i < len; i = i + 2 {
    let hi = hex_nibble_code(s[i].to_int())
    let lo = hex_nibble_code(s[i + 1].to_int())
    if hi < 0 || lo < 0 {
      return Err(InvalidConfig("invalid hex character at offset \{i}"))
    }
    out.push(((hi << 4) | lo).to_byte())
  }
  Ok(out)
}

///|
fn error_code_and_message(err : @shape.MsdfError) -> (String, String) {
  match err {
    NonFiniteValue(m) => ("NON_FINITE_VALUE", m)
    InvalidSvg(m) => ("INVALID_SVG", m)
    InvalidTtf(m) => ("INVALID_TTF", m)
    UnsupportedOutlineFormat(m) => ("UNSUPPORTED_OUTLINE_FORMAT", m)
    GlyphNotFound(cp) => ("GLYPH_NOT_FOUND", "glyph not found for \{cp}")
    EmptyShape => ("EMPTY_SHAPE", "shape contains no non-degenerate edges")
    InvalidConfig(m) => ("INVALID_CONFIG", m)
    InvalidBitmap(m) => ("INVALID_BITMAP", m)
    BudgetExceeded(m) => ("BUDGET_EXCEEDED", m)
    AtlasOverflow(m) => ("ATLAS_OVERFLOW", m)
    CompositeDepthExceeded(d) =>
      ("COMPOSITE_DEPTH_EXCEEDED", "composite glyph depth exceeded \{d}")
  }
}

///|
fn format_error_json(code : String, msg : String) -> String {
  let sb = StringBuilder()
  sb.write_string("{\"ok\":false,\"errorCode\":")
  write_escaped(sb, code)
  sb.write_string(",\"message\":")
  write_escaped(sb, msg)
  sb.write_string("}")
  sb.to_string()
}

///|
fn format_msdf_error(err : @shape.MsdfError) -> String {
  let (code, msg) = error_code_and_message(err)
  format_error_json(code, msg)
}

///|
fn get_opt_string(obj : Map[String, Json], key : String) -> String? {
  match obj.get(key) {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
fn get_opt_int(obj : Map[String, Json], key : String) -> Int32? {
  match obj.get(key) {
    Some(Number(v, ..)) => Some(v.to_int())
    _ => None
  }
}

///|
fn get_opt_double(obj : Map[String, Json], key : String) -> Double? {
  match obj.get(key) {
    Some(Number(v, ..)) => Some(v)
    _ => None
  }
}

///|
fn get_opt_bool(obj : Map[String, Json], key : String) -> Bool? {
  match obj.get(key) {
    Some(True) => Some(true)
    Some(False) => Some(false)
    _ => None
  }
}

///|
fn parse_mode(s : String) -> Result[@field.FieldMode, @shape.MsdfError] {
  match s {
    "sdf" => Ok(@field.Sdf)
    "psdf" => Ok(@field.Psdf)
    "msdf" => Ok(@field.Msdf)
    "mtsdf" => Ok(@field.Mtsdf)
    _ => Err(InvalidConfig("unknown field mode '\{s}'"))
  }
}

///|
fn parse_coloring(
  s : String,
) -> Result[@field.ColoringStrategy, @shape.MsdfError] {
  match s {
    "simple" => Ok(@field.Simple)
    "ink_trap" => Ok(@field.InkTrap)
    _ => Err(InvalidConfig("unknown coloring strategy '\{s}'"))
  }
}

///|
fn parse_ec_mode(
  s : String,
) -> Result[@field.ErrorCorrectionMode, @shape.MsdfError] {
  match s {
    "disabled" => Ok(@field.Disabled)
    "edge_priority" => Ok(@field.EdgePriority)
    "indiscriminate" => Ok(@field.Indiscriminate)
    _ => Err(InvalidConfig("unknown error_correction mode '\{s}'"))
  }
}

///|
fn parse_fill_rule(s : String) -> Result[@shape.FillRule, @shape.MsdfError] {
  match s {
    "nonzero" => Ok(@shape.NonZero)
    "evenodd" => Ok(@shape.EvenOdd)
    _ => Err(InvalidConfig("unknown fill_rule '\{s}'"))
  }
}

///|
fn load_shape_from_obj(
  obj : Map[String, Json],
  limits : @shape.ResourceLimits,
) -> Result[@shape.Shape, @shape.MsdfError] {
  match get_opt_string(obj, "svg_xml") {
    Some(xml) =>
      match @svg.parse_svg_document(xml, limits~) {
        Err(e) => return Err(e)
        Ok(doc) => return Ok(doc.shape)
      }
    None => ()
  }
  match get_opt_string(obj, "svg_path") {
    Some(d) => {
      let mirror_y = get_opt_double(obj, "mirror_y").unwrap_or(0.0)
      let flip_y = get_opt_bool(obj, "flip_y").unwrap_or(true)
      return @svg.parse_svg_path(d, flip_y~, mirror_y~, limits~)
    }
    None => ()
  }
  match (get_opt_string(obj, "ttf_hex"), get_opt_int(obj, "codepoint")) {
    (Some(hex), Some(cp)) => {
      let bytes = match hex_to_bytes(hex, limits.max_input_bytes) {
        Err(e) => return Err(e)
        Ok(b) => b
      }
      let font = match @ttf.TtfFont::from_bytes(bytes, limits~) {
        Err(e) => return Err(e)
        Ok(f) => f
      }
      let g = match font.load_glyph_by_codepoint(cp, normalize_em=true) {
        Err(e) => return Err(e)
        Ok(g) => g
      }
      match g.shape {
        Some(sh) => return Ok(sh)
        None => return Err(EmptyShape)
      }
    }
    _ =>
      Err(
        InvalidConfig(
          "job must provide 'svg_xml', 'svg_path', or ('ttf_hex' + 'codepoint')",
        ),
      )
  }
}

///|
fn write_metrics_json(
  sb : StringBuilder,
  m : @image.ReconstructionMetrics,
) -> Unit {
  sb.write_string("{\"totalPixels\":\{m.total_pixels},")
  sb.write_string("\"intersection\":\{m.intersection},")
  sb.write_string("\"unionPixels\":\{m.union_pixels},")
  sb.write_string("\"errorPixels\":\{m.error_pixels},")
  sb.write_string("\"falsePositives\":\{m.false_positives},")
  sb.write_string("\"falseNegatives\":\{m.false_negatives},")
  sb.write_string("\"iou\":\{m.iou},")
  sb.write_string("\"dice\":\{m.dice},")
  sb.write_string("\"errorRate\":\{m.error_rate},")
  sb.write_string("\"meanAbsError\":\{m.mean_abs_error}}")
}

///|
fn write_ec_stats_json(
  sb : StringBuilder,
  s : @field.ErrorCorrectionStats,
) -> Unit {
  sb.write_string(
    "{\"protectedPixels\":\{s.protected_pixels},\"artifactsDetected\":\{s.artifacts_detected},\"correctedPixels\":\{s.corrected_pixels}}",
  )
}

///|
fn run_single_job(
  obj : Map[String, Json],
  limits : @shape.ResourceLimits,
) -> String {
  let sh = match load_shape_from_obj(obj, limits) {
    Err(e) => return format_msdf_error(e)
    Ok(s) => s
  }
  let width = get_opt_int(obj, "width").unwrap_or(32)
  let height = get_opt_int(obj, "height").unwrap_or(32)
  let px_range = get_opt_double(obj, "px_range").unwrap_or(4.0)
  let padding_px = get_opt_double(obj, "padding_px").unwrap_or(4.0)
  let mode_str = get_opt_string(obj, "mode").unwrap_or("msdf")
  let mode = match parse_mode(mode_str) {
    Err(e) => return format_msdf_error(e)
    Ok(m) => m
  }
  let coloring = match
    parse_coloring(get_opt_string(obj, "coloring").unwrap_or("simple")) {
    Err(e) => return format_msdf_error(e)
    Ok(c) => c
  }
  let ec_mode = match
    parse_ec_mode(
      get_opt_string(obj, "error_correction").unwrap_or("edge_priority"),
    ) {
    Err(e) => return format_msdf_error(e)
    Ok(m) => m
  }
  let fill_rule = match
    parse_fill_rule(get_opt_string(obj, "fill_rule").unwrap_or("nonzero")) {
    Err(e) => return format_msdf_error(e)
    Ok(f) => f
  }
  let seed = get_opt_int(obj, "seed").unwrap_or(0).to_uint64()
  let include_png = get_opt_bool(obj, "include_png_hex").unwrap_or(false)
  let eval_scale = get_opt_int(obj, "evaluate_scale").unwrap_or(0)

  let cfg = match
    @field.GeneratorConfig::autoframe(
      sh,
      width,
      height,
      px_range~,
      padding_px~,
      fill_rule~,
      coloring~,
      seed~,
      error_correction=@field.ErrorCorrectionConfig::{
        ..@field.ErrorCorrectionConfig::default(),
        mode: ec_mode,
      },
      limits~,
    ) {
    Err(e) => return format_msdf_error(e)
    Ok(c) => c
  }
  let gen = match @field.generate(sh, mode, cfg) {
    Err(e) => return format_msdf_error(e)
    Ok(g) => g
  }

  let single_hint = if include_png {
    gen.bitmap.width * gen.bitmap.height * gen.bitmap.channels * 2 + 512
  } else {
    512
  }
  let sb = StringBuilder(capacity=single_hint)
  sb.write_string("{\"ok\":true,\"task\":\"single\",\"mode\":")
  write_escaped(sb, mode_str)
  sb.write_string(
    ",\"width\":\{gen.bitmap.width},\"height\":\{gen.bitmap.height},\"channels\":\{gen.bitmap.channels},\"pxRange\":\{gen.px_range}",
  )
  sb.write_string(",\"errorCorrection\":")
  write_ec_stats_json(sb, gen.error_correction_stats)

  if eval_scale > 0 {
    let ow = width * eval_scale
    let oh = height * eval_scale
    let rec = if gen.bitmap.channels == 1 {
      @image.render_sdf(gen.bitmap, ow, oh, gen.px_range, limits~)
    } else {
      @image.render_msdf(gen.bitmap, ow, oh, gen.px_range, limits~)
    }
    let rec_bm = match rec {
      Err(e) => return format_msdf_error(e)
      Ok(b) => b
    }
    let ref_bm = match
      @image.render_reference_mask(
        sh,
        gen.projection,
        width,
        height,
        ow,
        oh,
        fill_rule~,
        limits~,
      ) {
      Err(e) => return format_msdf_error(e)
      Ok(b) => b
    }
    let metrics = match @image.evaluate_reconstruction(rec_bm, ref_bm) {
      Err(e) => return format_msdf_error(e)
      Ok(m) => m
    }
    sb.write_string(",\"metrics\":")
    write_metrics_json(sb, metrics)
  }

  if include_png {
    let png = match @image.encode_png(gen.bitmap.to_byte_bitmap(), limits~) {
      Err(e) => return format_msdf_error(e)
      Ok(p) => p
    }
    sb.write_string(",\"pngHex\":")
    write_hex_json_string(sb, png)
  }
  sb.write_string("}")
  sb.to_string()
}

///|
fn run_compare_job(
  obj : Map[String, Json],
  limits : @shape.ResourceLimits,
) -> String {
  let sh = match load_shape_from_obj(obj, limits) {
    Err(e) => return format_msdf_error(e)
    Ok(s) => s
  }
  let width = get_opt_int(obj, "width").unwrap_or(32)
  let height = get_opt_int(obj, "height").unwrap_or(32)
  let px_range = get_opt_double(obj, "px_range").unwrap_or(4.0)
  let padding_px = get_opt_double(obj, "padding_px").unwrap_or(4.0)
  let upscale = get_opt_int(obj, "upscale").unwrap_or(8)
  if upscale <= 0 || upscale > 32 {
    return format_error_json("INVALID_CONFIG", "upscale must be in 1..32")
  }
  let ow = width * upscale
  let oh = height * upscale
  let seed = get_opt_int(obj, "seed").unwrap_or(0).to_uint64()
  let fill_rule = match
    parse_fill_rule(get_opt_string(obj, "fill_rule").unwrap_or("nonzero")) {
    Err(e) => return format_msdf_error(e)
    Ok(f) => f
  }

  let cfg = match
    @field.GeneratorConfig::autoframe(
      sh,
      width,
      height,
      px_range~,
      padding_px~,
      fill_rule~,
      seed~,
      limits~,
    ) {
    Err(e) => return format_msdf_error(e)
    Ok(c) => c
  }
  let cfg_no_ec = @field.GeneratorConfig::{
    ..cfg,
    error_correction: @field.ErrorCorrectionConfig::{
      ..cfg.error_correction,
      mode: @field.Disabled,
    },
  }
  let f_sdf = match @field.generate_sdf(sh, cfg) {
    Err(e) => return format_msdf_error(e)
    Ok(f) => f
  }
  let f_msdf = match @field.generate_msdf(sh, cfg) {
    Err(e) => return format_msdf_error(e)
    Ok(f) => f
  }
  let f_msdf_no_ec = match @field.generate_msdf(sh, cfg_no_ec) {
    Err(e) => return format_msdf_error(e)
    Ok(f) => f
  }
  let f_mtsdf = match @field.generate_mtsdf(sh, cfg) {
    Err(e) => return format_msdf_error(e)
    Ok(f) => f
  }
  let ref_mask = match
    @image.render_reference_mask(
      sh,
      cfg.projection,
      width,
      height,
      ow,
      oh,
      fill_rule~,
      limits~,
    ) {
    Err(e) => return format_msdf_error(e)
    Ok(m) => m
  }
  let eval_one = fn(
    f : @field.GeneratedField,
  ) -> Result[@image.ReconstructionMetrics, @shape.MsdfError] {
    let rec = if f.bitmap.channels == 1 {
      @image.render_sdf(f.bitmap, ow, oh, f.px_range, limits~)
    } else {
      @image.render_msdf(f.bitmap, ow, oh, f.px_range, limits~)
    }
    match rec {
      Err(e) => Err(e)
      Ok(r) => @image.evaluate_reconstruction(r, ref_mask)
    }
  }
  let m_sdf = match eval_one(f_sdf) {
    Err(e) => return format_msdf_error(e)
    Ok(m) => m
  }
  let m_msdf = match eval_one(f_msdf) {
    Err(e) => return format_msdf_error(e)
    Ok(m) => m
  }
  let m_msdf_no_ec = match eval_one(f_msdf_no_ec) {
    Err(e) => return format_msdf_error(e)
    Ok(m) => m
  }
  let m_mtsdf = match eval_one(f_mtsdf) {
    Err(e) => return format_msdf_error(e)
    Ok(m) => m
  }

  let sb = StringBuilder()
  sb.write_string(
    "{\"ok\":true,\"task\":\"compare\",\"fieldSize\":[\{width},\{height}],\"reconstructSize\":[\{ow},\{oh}],\"pxRange\":\{px_range}",
  )
  sb.write_string(",\"sdf\":")
  write_metrics_json(sb, m_sdf)
  sb.write_string(",\"msdf\":")
  write_metrics_json(sb, m_msdf)
  sb.write_string(",\"msdfNoEc\":")
  write_metrics_json(sb, m_msdf_no_ec)
  sb.write_string(",\"mtsdf\":")
  write_metrics_json(sb, m_mtsdf)
  sb.write_string(",\"ecStats\":")
  write_ec_stats_json(sb, f_msdf.error_correction_stats)
  sb.write_string("}")
  sb.to_string()
}

///|
fn parse_int_array(
  obj : Map[String, Json],
  key : String,
) -> Result[Array[Int32], @shape.MsdfError] {
  match obj.get(key) {
    Some(Array(arr)) => {
      let out : Array[Int32] = Array(capacity=arr.length())
      for item in arr {
        match item {
          Number(v, ..) => out.push(v.to_int())
          _ =>
            return Err(InvalidConfig("'\{key}' array elements must be numbers"))
        }
      }
      Ok(out)
    }
    _ => Err(InvalidConfig("missing required integer array '\{key}'"))
  }
}

///|
fn run_inspect_ttf_job(
  obj : Map[String, Json],
  limits : @shape.ResourceLimits,
) -> String {
  let hex = match get_opt_string(obj, "ttf_hex") {
    Some(h) => h
    None =>
      return format_error_json("INVALID_CONFIG", "missing required 'ttf_hex'")
  }
  let codepoints = match parse_int_array(obj, "codepoints") {
    Err(e) => return format_msdf_error(e)
    Ok(cps) => cps
  }
  let bytes = match hex_to_bytes(hex, limits.max_input_bytes) {
    Err(e) => return format_msdf_error(e)
    Ok(b) => b
  }
  let font = match @ttf.TtfFont::from_bytes(bytes, limits~) {
    Err(e) => return format_msdf_error(e)
    Ok(f) => f
  }
  let fm = font.font_metrics()
  let sb = StringBuilder()
  sb.write_string("{\"ok\":true,\"task\":\"inspect_ttf\",\"fontMetrics\":{")
  sb.write_string("\"unitsPerEm\":\{fm.units_per_em},")
  sb.write_string("\"numGlyphs\":\{fm.num_glyphs},")
  sb.write_string("\"ascent\":\{fm.ascent},")
  sb.write_string("\"descent\":\{fm.descent},")
  sb.write_string("\"lineGap\":\{fm.line_gap}},\"glyphs\":[")

  for i = 0; i < codepoints.length(); i = i + 1 {
    let cp = codepoints[i]
    let g = match
      font.load_glyph_by_codepoint(cp, normalize_em=false, orient=false) {
      Err(e) => return format_msdf_error(e)
      Ok(res) => res
    }
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string("{\"codepoint\":\{cp},\"glyphId\":\{g.metrics.glyph_id},")
    sb.write_string("\"advanceWidth\":\{g.metrics.advance_width},")
    sb.write_string("\"leftSideBearing\":\{g.metrics.left_side_bearing},")
    sb.write_string("\"contourCount\":\{g.raw_contours.length()},")
    sb.write_string("\"rawContours\":[")
    for ci = 0; ci < g.raw_contours.length(); ci = ci + 1 {
      if ci > 0 {
        sb.write_char(',')
      }
      sb.write_char('[')
      let rc = g.raw_contours[ci]
      for pi = 0; pi < rc.length(); pi = pi + 1 {
        if pi > 0 {
          sb.write_char(',')
        }
        let pt = rc[pi]
        let on_flag = if pt.on_curve { 1 } else { 0 }
        sb.write_string("[\{pt.x},\{pt.y},\{on_flag}]")
      }
      sb.write_char(']')
    }
    sb.write_string("]}")
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
fn run_atlas_job(
  obj : Map[String, Json],
  limits : @shape.ResourceLimits,
) -> String {
  let mode = match parse_mode(get_opt_string(obj, "mode").unwrap_or("mtsdf")) {
    Err(e) => return format_msdf_error(e)
    Ok(m) => m
  }
  let max_width = get_opt_int(obj, "max_width").unwrap_or(2048)
  let max_height = get_opt_int(obj, "max_height").unwrap_or(2048)
  let cell_padding = get_opt_int(obj, "cell_padding").unwrap_or(2)
  let power_of_two = get_opt_bool(obj, "power_of_two").unwrap_or(false)
  let px_range = get_opt_double(obj, "px_range").unwrap_or(4.0)
  let include_png = get_opt_bool(obj, "include_png_hex").unwrap_or(false)
  let glyph_padding_px = get_opt_double(obj, "glyph_padding_px").unwrap_or(3.0)

  let cfg = @atlas.AtlasConfig::{
    ..@atlas.AtlasConfig::default(),
    max_width,
    max_height,
    cell_padding,
    power_of_two,
    mode,
    px_range,
    limits,
  }

  let atlas_res = match get_opt_string(obj, "ttf_hex") {
    Some(hex) => {
      let codepoints = match parse_int_array(obj, "codepoints") {
        Err(e) => return format_msdf_error(e)
        Ok(cps) => cps
      }
      let glyph_size = get_opt_int(obj, "glyph_size").unwrap_or(32)
      let bytes = match hex_to_bytes(hex, limits.max_input_bytes) {
        Err(e) => return format_msdf_error(e)
        Ok(b) => b
      }
      let font = match @ttf.TtfFont::from_bytes(bytes, limits~) {
        Err(e) => return format_msdf_error(e)
        Ok(f) => f
      }
      match
        @atlas.build_ttf_atlas(
          font,
          codepoints,
          glyph_size~,
          glyph_padding_px~,
          config=cfg,
        ) {
        Err(e) => return format_msdf_error(e)
        Ok(r) => r
      }
    }
    None =>
      match obj.get("items") {
        Some(Array(raw_items)) => {
          let items : Array[@atlas.AtlasItem] = Array(
            capacity=raw_items.length(),
          )
          for i = 0; i < raw_items.length(); i = i + 1 {
            match raw_items[i] {
              Object(it_obj) => {
                let id = get_opt_string(it_obj, "id").unwrap_or("item_\{i}")
                let w = get_opt_int(it_obj, "width").unwrap_or(32)
                let h = get_opt_int(it_obj, "height").unwrap_or(32)
                let adv = get_opt_double(it_obj, "advance").unwrap_or(1.0)
                let cp = get_opt_int(it_obj, "codepoint")
                let sh = match load_shape_from_obj(it_obj, limits) {
                  Err(EmptyShape) => None
                  Err(e) => return format_msdf_error(e)
                  Ok(s) => Some(s)
                }
                items.push({
                  id,
                  codepoint: cp,
                  shape: sh,
                  advance: adv,
                  width: w,
                  height: h,
                  glyph_padding_px,
                })
              }
              _ =>
                return format_error_json(
                  "INVALID_CONFIG", "each entry in 'items' must be a JSON object",
                )
            }
          }
          match @atlas.build_atlas(items, config=cfg) {
            Err(e) => return format_msdf_error(e)
            Ok(r) => r
          }
        }
        _ =>
          return format_error_json(
            "INVALID_CONFIG", "atlas task requires 'ttf_hex' + 'codepoints' or 'items'",
          )
      }
  }

  let manifest_json = atlas_res.to_manifest_json()
  let png_opt : Array[Byte]? = if include_png {
    match atlas_res.encode_png(limits~) {
      Err(e) => return format_msdf_error(e)
      Ok(p) => Some(p)
    }
  } else {
    None
  }
  let hint = manifest_json.length() +
    64 +
    (match png_opt {
      Some(p) => p.length() * 2 + 16
      None => 0
    })
  let sb = StringBuilder(capacity=hint)
  sb.write_string("{\"ok\":true,\"task\":\"atlas\",\"manifest\":")
  sb.write_string(manifest_json)
  match png_opt {
    Some(png) => {
      sb.write_string(",\"pngHex\":")
      write_hex_json_string(sb, png)
    }
    None => ()
  }
  sb.write_string("}")
  sb.to_string()
}

///|
/// Executes a JSON job request (`single`, `compare`, `atlas`, or `inspect_ttf`)
/// with strict pre-allocation resource budgets and JSON nesting depth protection.
pub fn run_job_json(
  input : String,
  limits~ : @shape.ResourceLimits = @shape.ResourceLimits::default(),
) -> String {
  match limits.validate() {
    Err(e) => return format_msdf_error(e)
    Ok(_) => ()
  }
  if input.length() > limits.max_input_bytes {
    return format_error_json(
      "BUDGET_EXCEEDED",
      "JSON job length \{input.length()} exceeds max_input_bytes (\{limits.max_input_bytes})",
    )
  }
  let mut depth = 0
  let mut in_str = false
  let mut esc = false
  let input_len = input.length()
  for i = 0; i < input_len; i = i + 1 {
    let code = input[i].to_int()
    if in_str {
      if esc {
        esc = false
      } else if code == 92 {
        esc = true
      } else if code == 34 {
        in_str = false
      }
    } else if code == 34 {
      in_str = true
    } else if code == 123 || code == 91 {
      depth += 1
      if depth > 64 {
        return format_error_json(
          "BUDGET_EXCEEDED", "JSON nesting depth exceeds limit (64)",
        )
      }
    } else if code == 125 || code == 93 {
      if depth > 0 {
        depth -= 1
      }
    }
  }
  let parsed : Result[Json, String] = try @json.parse(input[:]) catch {
    e => Err(e.to_string())
  } noraise {
    j => Ok(j)
  }
  let root = match parsed {
    Err(msg) => return format_error_json("INVALID_JSON", msg)
    Ok(Object(m)) => m
    Ok(_) =>
      return format_error_json(
        "INVALID_CONFIG", "job root must be a JSON object",
      )
  }
  let task = match get_opt_string(root, "task") {
    Some(t) => t
    None => return format_error_json("INVALID_CONFIG", "missing 'task' field")
  }
  match task {
    "single" => run_single_job(root, limits)
    "compare" => run_compare_job(root, limits)
    "atlas" => run_atlas_job(root, limits)
    "inspect_ttf" => run_inspect_ttf_job(root, limits)
    _ => format_error_json("INVALID_CONFIG", "unsupported task '\{task}'")
  }
}

///|
/// Foreign-library JS export entrypoint invoking `run_job_json` with default resource limits.
#export_name("run_job_json")
pub fn run_job_json_export(input : String) -> String {
  run_job_json(input)
}
