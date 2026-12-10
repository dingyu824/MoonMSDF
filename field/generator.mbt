///|
/// Distance field output mode.
pub(all) enum FieldMode {
  Sdf
  Psdf
  Msdf
  Mtsdf
} derive(Eq, Debug)

///|
/// Coloring algorithm selection when auto-coloring uncolored shapes.
pub(all) enum ColoringStrategy {
  Simple
  InkTrap
} derive(Eq, Debug)

///|
/// Unified generation parameters for SDF / PSDF / MSDF / MTSDF fields.
pub(all) struct GeneratorConfig {
  width : Int
  height : Int
  projection : @geom.Projection
  px_range : Double
  fill_rule : @shape.FillRule
  overlap_support : Bool
  auto_color : Bool
  coloring : ColoringStrategy
  angle_threshold : Double
  seed : UInt64
  error_correction : ErrorCorrectionConfig
  limits : @shape.ResourceLimits
} derive(Eq, Debug)

///|
/// Creates a `GeneratorConfig` automatically framing `shape` inside `width x height`
/// with `padding_px` margin and pixel distance range `px_range`.
pub fn GeneratorConfig::autoframe(
  shape : @shape.Shape,
  width : Int,
  height : Int,
  px_range? : Double = 4.0,
  padding_px? : Double = 4.0,
  fill_rule? : @shape.FillRule = @shape.NonZero,
  overlap_support? : Bool = true,
  coloring? : ColoringStrategy = Simple,
  seed? : UInt64 = 0UL,
  error_correction? : ErrorCorrectionConfig = ErrorCorrectionConfig::default(),
  limits? : @shape.ResourceLimits = @shape.ResourceLimits::default(),
) -> Result[GeneratorConfig, @shape.MsdfError] {
  match shape.validate(limits~) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let _ = match limits.check_bitmap_size(width, height) {
    Err(e) => return Err(e)
    Ok(n) => n
  }
  if !@geom.is_finite_double(px_range) || px_range <= 0.0 {
    return Err(InvalidConfig("px_range must be finite and positive"))
  }
  if !@geom.is_finite_double(padding_px) ||
    padding_px < 0.0 ||
    2.0 * padding_px >= width.to_double() ||
    2.0 * padding_px >= height.to_double() {
    return Err(
      InvalidConfig(
        "padding_px must be non-negative and smaller than half bitmap size",
      ),
    )
  }
  let bounds = match shape.bounds() {
    None => return Err(EmptyShape)
    Some(b) => b
  }
  let projection = @geom.Projection::autoframe(
    bounds, width, height, padding_px,
  )
  Ok({
    width,
    height,
    projection,
    px_range,
    fill_rule,
    overlap_support,
    auto_color: true,
    coloring,
    angle_threshold: 3.0,
    seed,
    error_correction,
    limits,
  })
}

///|
/// Generation result bundling the floating-point distance field, active projection,
/// and error-correction diagnostics.
pub(all) struct GeneratedField {
  bitmap : @image.FloatBitmap
  projection : @geom.Projection
  px_range : Double
  error_correction_stats : ErrorCorrectionStats
} derive(Eq, Debug)

///|
priv struct ChannelDist {
  r : Double
  g : Double
  b : Double
  true_sd : Double
}

///|
fn eval_contour_channels(
  contour : @shape.Contour,
  origin : @geom.Vec2,
) -> ChannelDist {
  let mut min_r = @geom.SignedDistance::infinite()
  let mut min_g = @geom.SignedDistance::infinite()
  let mut min_b = @geom.SignedDistance::infinite()
  let mut min_all = @geom.SignedDistance::infinite()

  let mut edge_r : @shape.EdgeSegment? = None
  let mut edge_g : @shape.EdgeSegment? = None
  let mut edge_b : @shape.EdgeSegment? = None

  let mut res_r : @geom.CurveDistanceResult? = None
  let mut res_g : @geom.CurveDistanceResult? = None
  let mut res_b : @geom.CurveDistanceResult? = None

  for e in contour.edges {
    let res = e.signed_distance(origin)
    if res.signed.is_closer_than(min_all) {
      min_all = res.signed
    }
    let col = e.color()
    if col.has_red() && res.signed.is_closer_than(min_r) {
      min_r = res.signed
      edge_r = Some(e)
      res_r = Some(res)
    }
    if col.has_green() && res.signed.is_closer_than(min_g) {
      min_g = res.signed
      edge_g = Some(e)
      res_g = Some(res)
    }
    if col.has_blue() && res.signed.is_closer_than(min_b) {
      min_b = res.signed
      edge_b = Some(e)
      res_b = Some(res)
    }
  }

  let r_d = match (edge_r, res_r) {
    (Some(e), Some(r)) => e.pseudo_distance(origin, r)
    _ => min_all.distance
  }
  let g_d = match (edge_g, res_g) {
    (Some(e), Some(r)) => e.pseudo_distance(origin, r)
    _ => min_all.distance
  }
  let b_d = match (edge_b, res_b) {
    (Some(e), Some(r)) => e.pseudo_distance(origin, r)
    _ => min_all.distance
  }
  { r: r_d, g: g_d, b: b_d, true_sd: min_all.distance, }
}

///|
/// Evaluates RGB multi-channel pseudo-distance + true signed distance at `origin`,
/// combining multiple contours with exact overlap & hole handling guided by the
/// exact scanline interior/exterior polarity `filled`.
fn eval_shape_channels(
  shape : @shape.Shape,
  windings : Array[Int],
  origin : @geom.Vec2,
  overlap_support : Bool,
  filled : Bool,
) -> ChannelDist {
  let nc = shape.contours.length()
  if !overlap_support || nc <= 1 {
    let mut min_r = @geom.SignedDistance::infinite()
    let mut min_g = @geom.SignedDistance::infinite()
    let mut min_b = @geom.SignedDistance::infinite()
    let mut min_all = @geom.SignedDistance::infinite()
    let mut edge_r : @shape.EdgeSegment? = None
    let mut edge_g : @shape.EdgeSegment? = None
    let mut edge_b : @shape.EdgeSegment? = None
    let mut res_r : @geom.CurveDistanceResult? = None
    let mut res_g : @geom.CurveDistanceResult? = None
    let mut res_b : @geom.CurveDistanceResult? = None

    for c in shape.contours {
      for e in c.edges {
        let res = e.signed_distance(origin)
        if res.signed.is_closer_than(min_all) {
          min_all = res.signed
        }
        let col = e.color()
        if col.has_red() && res.signed.is_closer_than(min_r) {
          min_r = res.signed
          edge_r = Some(e)
          res_r = Some(res)
        }
        if col.has_green() && res.signed.is_closer_than(min_g) {
          min_g = res.signed
          edge_g = Some(e)
          res_g = Some(res)
        }
        if col.has_blue() && res.signed.is_closer_than(min_b) {
          min_b = res.signed
          edge_b = Some(e)
          res_b = Some(res)
        }
      }
    }
    let r_d = match (edge_r, res_r) {
      (Some(e), Some(r)) => e.pseudo_distance(origin, r)
      _ => min_all.distance
    }
    let g_d = match (edge_g, res_g) {
      (Some(e), Some(r)) => e.pseudo_distance(origin, r)
      _ => min_all.distance
    }
    let b_d = match (edge_b, res_b) {
      (Some(e), Some(r)) => e.pseudo_distance(origin, r)
      _ => min_all.distance
    }
    return { r: r_d, g: g_d, b: b_d, true_sd: min_all.distance, }
  }

  let zero_cd = ChannelDist::{
    r: -1.0e240,
    g: -1.0e240,
    b: -1.0e240,
    true_sd: -1.0e240,
  }
  let mut shape_best = zero_cd
  let mut shape_med_abs = 1.0e240

  let mut has_pos_union = false
  let mut pos_union_best = zero_cd
  let mut pos_union_med = -1.0e240

  let mut has_pos_closest = false
  let mut pos_closest_best = zero_cd
  let mut pos_closest_med = 1.0e240

  let mut has_hole_outside = false
  let mut hole_outside_best = zero_cd
  let mut hole_outside_med = 1.0e240

  let mut inside_any_hole = false

  let mut has_neg_closest = false
  let mut neg_closest_best = zero_cd
  let mut neg_closest_med = -1.0e240

  for i = 0; i < nc; i = i + 1 {
    let cd = eval_contour_channels(shape.contours[i], origin)
    let med = @geom.median3(cd.r, cd.g, cd.b)
    if med.abs() < shape_med_abs {
      shape_med_abs = med.abs()
      shape_best = cd
    }
    let w = windings[i]
    if med <= 0.0 {
      if !has_neg_closest || med > neg_closest_med {
        has_neg_closest = true
        neg_closest_med = med
        neg_closest_best = cd
      }
      if w < 0 && med < 0.0 {
        inside_any_hole = true
      }
    }
    if w > 0 && med >= 0.0 {
      if !has_pos_union || med > pos_union_med {
        has_pos_union = true
        pos_union_med = med
        pos_union_best = cd
      }
      if !has_pos_closest || med < pos_closest_med {
        has_pos_closest = true
        pos_closest_med = med
        pos_closest_best = cd
      }
    } else if w < 0 && med >= 0.0 {
      if !has_hole_outside || med < hole_outside_med {
        has_hole_outside = true
        hole_outside_med = med
        hole_outside_best = cd
      }
    }
  }

  if filled {
    let (has_p, p_best, p_med) = if inside_any_hole {
      (has_pos_closest, pos_closest_best, pos_closest_med)
    } else {
      (has_pos_union, pos_union_best, pos_union_med)
    }
    if has_p && has_hole_outside {
      if hole_outside_med < p_med {
        hole_outside_best
      } else {
        p_best
      }
    } else if has_p {
      p_best
    } else if has_hole_outside {
      hole_outside_best
    } else {
      shape_best
    }
  } else if has_neg_closest {
    neg_closest_best
  } else {
    shape_best
  }
}

///|
fn eval_shape_scalar(
  shape : @shape.Shape,
  windings : Array[Int],
  origin : @geom.Vec2,
  use_pseudo : Bool,
  overlap_support : Bool,
  filled : Bool,
) -> Double {
  let nc = shape.contours.length()
  if !overlap_support || nc <= 1 {
    let mut best_sd = @geom.SignedDistance::infinite()
    let mut best_edge : @shape.EdgeSegment? = None
    let mut best_res : @geom.CurveDistanceResult? = None
    for c in shape.contours {
      for e in c.edges {
        let res = e.signed_distance(origin)
        if res.signed.is_closer_than(best_sd) {
          best_sd = res.signed
          best_edge = Some(e)
          best_res = Some(res)
        }
      }
    }
    if use_pseudo {
      match (best_edge, best_res) {
        (Some(e), Some(r)) => e.pseudo_distance(origin, r)
        _ => best_sd.distance
      }
    } else {
      best_sd.distance
    }
  } else {
    let mut best_overall = -1.0e240
    let mut has_pos_union = false
    let mut pos_union = -1.0e240
    let mut has_pos_closest = false
    let mut pos_closest = 1.0e240
    let mut has_hole_outside = false
    let mut hole_outside = 1.0e240
    let mut inside_any_hole = false
    let mut has_neg_closest = false
    let mut neg_closest = -1.0e240

    for i = 0; i < nc; i = i + 1 {
      let mut min_sd = @geom.SignedDistance::infinite()
      let mut best_e : @shape.EdgeSegment? = None
      let mut best_r : @geom.CurveDistanceResult? = None
      for e in shape.contours[i].edges {
        let r = e.signed_distance(origin)
        if r.signed.is_closer_than(min_sd) {
          min_sd = r.signed
          best_e = Some(e)
          best_r = Some(r)
        }
      }
      let d = if use_pseudo {
        match (best_e, best_r) {
          (Some(e), Some(r)) => e.pseudo_distance(origin, r)
          _ => min_sd.distance
        }
      } else {
        min_sd.distance
      }
      if d.abs() < best_overall.abs() {
        best_overall = d
      }
      let w = windings[i]
      if d <= 0.0 {
        if !has_neg_closest || d > neg_closest {
          has_neg_closest = true
          neg_closest = d
        }
        if w < 0 && d < 0.0 {
          inside_any_hole = true
        }
      }
      if w > 0 && d >= 0.0 {
        if !has_pos_union || d > pos_union {
          has_pos_union = true
          pos_union = d
        }
        if !has_pos_closest || d < pos_closest {
          has_pos_closest = true
          pos_closest = d
        }
      } else if w < 0 && d >= 0.0 {
        if !has_hole_outside || d < hole_outside {
          has_hole_outside = true
          hole_outside = d
        }
      }
    }

    if filled {
      let (has_p, p_val) = if inside_any_hole {
        (has_pos_closest, pos_closest)
      } else {
        (has_pos_union, pos_union)
      }
      if has_p && has_hole_outside {
        if hole_outside < p_val {
          hole_outside
        } else {
          p_val
        }
      } else if has_p {
        p_val
      } else if has_hole_outside {
        hole_outside
      } else {
        best_overall
      }
    } else if has_neg_closest {
      neg_closest
    } else {
      best_overall
    }
  }
}

///|
fn validate_config(
  shape : @shape.Shape,
  config : GeneratorConfig,
) -> Result[Unit, @shape.MsdfError] {
  match shape.validate(limits=config.limits) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let _ = match config.limits.check_bitmap_size(config.width, config.height) {
    Err(e) => return Err(e)
    Ok(n) => n
  }
  if !@geom.is_finite_double(config.px_range) || config.px_range <= 0.0 {
    return Err(InvalidConfig("px_range must be finite and positive"))
  }
  if !config.projection.scale.is_finite() ||
    !config.projection.translate.is_finite() ||
    config.projection.scale.x == 0.0 ||
    config.projection.scale.y == 0.0 {
    return Err(
      InvalidConfig(
        "projection scale and translate must be finite and non-zero",
      ),
    )
  }
  Ok(())
}

///|
fn prepare_colored_shape(
  shape : @shape.Shape,
  config : GeneratorConfig,
) -> Result[@shape.Shape, @shape.MsdfError] {
  if !config.auto_color || @coloring.is_colored(shape) {
    return Ok(shape)
  }
  match config.coloring {
    Simple =>
      @coloring.edge_color_simple(
        shape,
        angle_threshold=config.angle_threshold,
        seed=config.seed,
      )
    InkTrap =>
      @coloring.edge_color_ink_trap(
        shape,
        angle_threshold=config.angle_threshold,
        seed=config.seed,
      )
  }
}

///|
/// Generates a 1-channel true Signed Distance Field (SDF).
pub fn generate_sdf(
  shape : @shape.Shape,
  config : GeneratorConfig,
) -> Result[GeneratedField, @shape.MsdfError] {
  match validate_config(shape, config) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let bm = match
    @image.FloatBitmap::new(
      config.width,
      config.height,
      1,
      limits=config.limits,
    ) {
    Err(e) => return Err(e)
    Ok(b) => b
  }
  let range = @geom.DistanceRange::from_px_range(
    config.px_range,
    config.projection.scale,
  )
  let windings : Array[Int] = Array(capacity=shape.contours.length())
  for c in shape.contours {
    windings.push(c.winding())
  }
  let hf = config.height.to_double()
  for y = 0; y < config.height; y = y + 1 {
    let py = hf - (y.to_double() + 0.5)
    let shape_y = config.projection.unproject(@geom.Vec2::new(0.0, py)).y
    let crossings = shape.scanline_crossings(shape_y)
    let mut ci = 0
    let mut winding = 0
    for x = 0; x < config.width; x = x + 1 {
      let origin = config.projection.unproject(
        @geom.Vec2::new(x.to_double() + 0.5, py),
      )
      while ci < crossings.length() && crossings[ci].x < origin.x {
        winding += crossings[ci].direction
        ci += 1
      }
      let filled = match config.fill_rule {
        @shape.NonZero => winding != 0
        @shape.EvenOdd => (winding & 1) != 0
      }
      let d = eval_shape_scalar(
        shape,
        windings,
        origin,
        false,
        config.overlap_support,
        filled,
      )
      let mut v = range.map(d)
      if (v > 0.5) != filled {
        v = 1.0 - v
      }
      bm.set(x, y, 0, v)
    }
  }
  Ok({
    bitmap: bm,
    projection: config.projection,
    px_range: config.px_range,
    error_correction_stats: {
      protected_pixels: 0,
      artifacts_detected: 0,
      corrected_pixels: 0,
    },
  })
}

///|
/// Generates a 1-channel Pseudo Signed Distance Field (PSDF).
pub fn generate_psdf(
  shape : @shape.Shape,
  config : GeneratorConfig,
) -> Result[GeneratedField, @shape.MsdfError] {
  match validate_config(shape, config) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let bm = match
    @image.FloatBitmap::new(
      config.width,
      config.height,
      1,
      limits=config.limits,
    ) {
    Err(e) => return Err(e)
    Ok(b) => b
  }
  let range = @geom.DistanceRange::from_px_range(
    config.px_range,
    config.projection.scale,
  )
  let windings : Array[Int] = Array(capacity=shape.contours.length())
  for c in shape.contours {
    windings.push(c.winding())
  }
  let hf = config.height.to_double()
  for y = 0; y < config.height; y = y + 1 {
    let py = hf - (y.to_double() + 0.5)
    let shape_y = config.projection.unproject(@geom.Vec2::new(0.0, py)).y
    let crossings = shape.scanline_crossings(shape_y)
    let mut ci = 0
    let mut winding = 0
    for x = 0; x < config.width; x = x + 1 {
      let origin = config.projection.unproject(
        @geom.Vec2::new(x.to_double() + 0.5, py),
      )
      while ci < crossings.length() && crossings[ci].x < origin.x {
        winding += crossings[ci].direction
        ci += 1
      }
      let filled = match config.fill_rule {
        @shape.NonZero => winding != 0
        @shape.EvenOdd => (winding & 1) != 0
      }
      let d = eval_shape_scalar(
        shape,
        windings,
        origin,
        true,
        config.overlap_support,
        filled,
      )
      let mut v = range.map(d)
      if (v > 0.5) != filled {
        v = 1.0 - v
      }
      bm.set(x, y, 0, v)
    }
  }
  Ok({
    bitmap: bm,
    projection: config.projection,
    px_range: config.px_range,
    error_correction_stats: {
      protected_pixels: 0,
      artifacts_detected: 0,
      corrected_pixels: 0,
    },
  })
}

///|
/// Generates a 3-channel RGB Multi-Channel Signed Distance Field (MSDF),
/// automatically applying edge coloring (unless pre-colored), scanline sign
/// correction, and configured bilinear artifact error correction.
pub fn generate_msdf(
  shape : @shape.Shape,
  config : GeneratorConfig,
) -> Result[GeneratedField, @shape.MsdfError] {
  match validate_config(shape, config) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let colored = match prepare_colored_shape(shape, config) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let bm = match
    @image.FloatBitmap::new(
      config.width,
      config.height,
      3,
      limits=config.limits,
    ) {
    Err(e) => return Err(e)
    Ok(b) => b
  }
  let true_sdf = match
    @image.FloatBitmap::new(
      config.width,
      config.height,
      1,
      limits=config.limits,
    ) {
    Err(e) => return Err(e)
    Ok(b) => b
  }
  let range = @geom.DistanceRange::from_px_range(
    config.px_range,
    config.projection.scale,
  )
  let windings : Array[Int] = Array(capacity=colored.contours.length())
  for c in colored.contours {
    windings.push(c.winding())
  }
  let hf = config.height.to_double()
  for y = 0; y < config.height; y = y + 1 {
    let py = hf - (y.to_double() + 0.5)
    let shape_y = config.projection.unproject(@geom.Vec2::new(0.0, py)).y
    let crossings = colored.scanline_crossings(shape_y)
    let mut ci = 0
    let mut winding = 0
    for x = 0; x < config.width; x = x + 1 {
      let origin = config.projection.unproject(
        @geom.Vec2::new(x.to_double() + 0.5, py),
      )
      while ci < crossings.length() && crossings[ci].x < origin.x {
        winding += crossings[ci].direction
        ci += 1
      }
      let filled = match config.fill_rule {
        @shape.NonZero => winding != 0
        @shape.EvenOdd => (winding & 1) != 0
      }
      let cd = eval_shape_channels(
        colored,
        windings,
        origin,
        config.overlap_support,
        filled,
      )
      let mut r = range.map(cd.r)
      let mut g = range.map(cd.g)
      let mut b = range.map(cd.b)
      if (@geom.median3(r, g, b) > 0.5) != filled {
        r = 1.0 - r
        g = 1.0 - g
        b = 1.0 - b
      }
      bm.set_rgb(x, y, r, g, b)
      let mut ts = range.map(cd.true_sd)
      if (ts > 0.5) != filled {
        ts = 1.0 - ts
      }
      true_sdf.set(x, y, 0, ts)
    }
  }
  let (final_bm, stats) = match
    error_correct_msdf(
      bm,
      config.px_range,
      config=config.error_correction,
      true_sdf=Some(true_sdf),
    ) {
    Err(e) => return Err(e)
    Ok(pair) => pair
  }
  Ok({
    bitmap: final_bm,
    projection: config.projection,
    px_range: config.px_range,
    error_correction_stats: stats,
  })
}

///|
/// Generates a 4-channel RGBA Multi-Channel + True Signed Distance Field (MTSDF):
/// RGB holds the sharp-corner MSDF and Alpha holds the true single-channel SDF.
pub fn generate_mtsdf(
  shape : @shape.Shape,
  config : GeneratorConfig,
) -> Result[GeneratedField, @shape.MsdfError] {
  match validate_config(shape, config) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let colored = match prepare_colored_shape(shape, config) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let bm = match
    @image.FloatBitmap::new(
      config.width,
      config.height,
      4,
      limits=config.limits,
    ) {
    Err(e) => return Err(e)
    Ok(b) => b
  }
  let true_sdf = match
    @image.FloatBitmap::new(
      config.width,
      config.height,
      1,
      limits=config.limits,
    ) {
    Err(e) => return Err(e)
    Ok(b) => b
  }
  let range = @geom.DistanceRange::from_px_range(
    config.px_range,
    config.projection.scale,
  )
  let windings : Array[Int] = Array(capacity=colored.contours.length())
  for c in colored.contours {
    windings.push(c.winding())
  }
  let hf = config.height.to_double()
  for y = 0; y < config.height; y = y + 1 {
    let py = hf - (y.to_double() + 0.5)
    let shape_y = config.projection.unproject(@geom.Vec2::new(0.0, py)).y
    let crossings = colored.scanline_crossings(shape_y)
    let mut ci = 0
    let mut winding = 0
    for x = 0; x < config.width; x = x + 1 {
      let origin = config.projection.unproject(
        @geom.Vec2::new(x.to_double() + 0.5, py),
      )
      while ci < crossings.length() && crossings[ci].x < origin.x {
        winding += crossings[ci].direction
        ci += 1
      }
      let filled = match config.fill_rule {
        @shape.NonZero => winding != 0
        @shape.EvenOdd => (winding & 1) != 0
      }
      let cd = eval_shape_channels(
        colored,
        windings,
        origin,
        config.overlap_support,
        filled,
      )
      let mut r = range.map(cd.r)
      let mut g = range.map(cd.g)
      let mut b = range.map(cd.b)
      if (@geom.median3(r, g, b) > 0.5) != filled {
        r = 1.0 - r
        g = 1.0 - g
        b = 1.0 - b
      }
      let mut a = range.map(cd.true_sd)
      if (a > 0.5) != filled {
        a = 1.0 - a
      }
      bm.set_rgba(x, y, r, g, b, a)
      true_sdf.set(x, y, 0, a)
    }
  }
  let (final_bm, stats) = match
    error_correct_msdf(
      bm,
      config.px_range,
      config=config.error_correction,
      true_sdf=Some(true_sdf),
    ) {
    Err(e) => return Err(e)
    Ok(pair) => pair
  }
  Ok({
    bitmap: final_bm,
    projection: config.projection,
    px_range: config.px_range,
    error_correction_stats: stats,
  })
}

///|
/// Unified dispatch entrypoint for all four field modes.
pub fn generate(
  shape : @shape.Shape,
  mode : FieldMode,
  config : GeneratorConfig,
) -> Result[GeneratedField, @shape.MsdfError] {
  match mode {
    Sdf => generate_sdf(shape, config)
    Psdf => generate_psdf(shape, config)
    Msdf => generate_msdf(shape, config)
    Mtsdf => generate_mtsdf(shape, config)
  }
}
