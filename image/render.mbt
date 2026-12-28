///|
/// Bilinearly samples a single channel of `FloatBitmap` at pixel-space
/// coordinate `(x, y)` using GPU `GL_LINEAR` + `GL_CLAMP_TO_EDGE` conventions
/// (texel `(i, j)` center is at `(i + 0.5, j + 0.5)`).
pub fn sample_bilinear(
  bm : FloatBitmap,
  x : Double,
  y : Double,
  channel : Int32,
) -> Double {
  let fx = @geom.clamp(x - 0.5, 0.0, (bm.width - 1).to_double())
  let fy = @geom.clamp(y - 0.5, 0.0, (bm.height - 1).to_double())
  let x0 = fx.floor().to_int()
  let y0 = fy.floor().to_int()
  let x1 = if x0 + 1 < bm.width { x0 + 1 } else { x0 }
  let y1 = if y0 + 1 < bm.height { y0 + 1 } else { y0 }
  let tx = fx - x0.to_double()
  let ty = fy - y0.to_double()

  let v00 = bm.get(x0, y0, channel)
  let v10 = bm.get(x1, y0, channel)
  let v01 = bm.get(x0, y1, channel)
  let v11 = bm.get(x1, y1, channel)

  let top = v00 + (v10 - v00) * tx
  let bot = v01 + (v11 - v01) * tx
  top + (bot - top) * ty
}

///|
/// Reconstructs an anti-aliased grayscale mask from a 1-channel SDF/PSDF field.
pub fn render_sdf(
  field : FloatBitmap,
  out_width : Int32,
  out_height : Int32,
  px_range : Double,
  limits~ : @shape.ResourceLimits = @shape.ResourceLimits::default(),
) -> Result[FloatBitmap, @shape.MsdfError] {
  if field.channels != 1 {
    return Err(InvalidBitmap("render_sdf requires a 1-channel FloatBitmap"))
  }
  if !@geom.is_finite_double(px_range) || px_range <= 0.0 {
    return Err(InvalidConfig("px_range must be finite and positive"))
  }
  let out = match FloatBitmap::new(out_width, out_height, 1, limits~) {
    Err(e) => return Err(e)
    Ok(b) => b
  }
  let scale_x = out_width.to_double() / field.width.to_double()
  let scale_y = out_height.to_double() / field.height.to_double()
  let screen_px_range = px_range *
    (if scale_x < scale_y { scale_x } else { scale_y })
  for y = 0; y < out_height; y = y + 1 {
    let sy = (y.to_double() + 0.5) *
      field.height.to_double() /
      out_height.to_double()
    for x = 0; x < out_width; x = x + 1 {
      let sx = (x.to_double() + 0.5) *
        field.width.to_double() /
        out_width.to_double()
      let sd = sample_bilinear(field, sx, sy, 0)
      let screen_dist = screen_px_range * (sd - 0.5)
      let opacity = @geom.clamp(screen_dist + 0.5, 0.0, 1.0)
      out.set(x, y, 0, opacity)
    }
  }
  Ok(out)
}

///|
/// Reconstructs an anti-aliased grayscale mask from a 3-channel MSDF or
/// 4-channel MTSDF field using bilinear RGB sampling + `median(r, g, b)`.
pub fn render_msdf(
  field : FloatBitmap,
  out_width : Int32,
  out_height : Int32,
  px_range : Double,
  limits~ : @shape.ResourceLimits = @shape.ResourceLimits::default(),
) -> Result[FloatBitmap, @shape.MsdfError] {
  if field.channels != 3 && field.channels != 4 {
    return Err(
      InvalidBitmap("render_msdf requires a 3-channel MSDF or 4-channel MTSDF"),
    )
  }
  if !@geom.is_finite_double(px_range) || px_range <= 0.0 {
    return Err(InvalidConfig("px_range must be finite and positive"))
  }
  let out = match FloatBitmap::new(out_width, out_height, 1, limits~) {
    Err(e) => return Err(e)
    Ok(b) => b
  }
  let scale_x = out_width.to_double() / field.width.to_double()
  let scale_y = out_height.to_double() / field.height.to_double()
  let screen_px_range = px_range *
    (if scale_x < scale_y { scale_x } else { scale_y })
  for y = 0; y < out_height; y = y + 1 {
    let sy = (y.to_double() + 0.5) *
      field.height.to_double() /
      out_height.to_double()
    for x = 0; x < out_width; x = x + 1 {
      let sx = (x.to_double() + 0.5) *
        field.width.to_double() /
        out_width.to_double()
      let r = sample_bilinear(field, sx, sy, 0)
      let g = sample_bilinear(field, sx, sy, 1)
      let b = sample_bilinear(field, sx, sy, 2)
      let sd = @geom.median3(r, g, b)
      let screen_dist = screen_px_range * (sd - 0.5)
      let opacity = @geom.clamp(screen_dist + 0.5, 0.0, 1.0)
      out.set(x, y, 0, opacity)
    }
  }
  Ok(out)
}

///|
/// Renders an exact analytical binary inside/outside mask of `shape` at
/// `(out_width x out_height)` scaled cleanly from a field projection `(field_w x field_h)`.
pub fn render_reference_mask(
  shape : @shape.Shape,
  proj : @geom.Projection,
  field_width : Int32,
  field_height : Int32,
  out_width : Int32,
  out_height : Int32,
  fill_rule~ : @shape.FillRule = @shape.NonZero,
  limits~ : @shape.ResourceLimits = @shape.ResourceLimits::default(),
) -> Result[FloatBitmap, @shape.MsdfError] {
  match shape.validate(limits~) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let out = match FloatBitmap::new(out_width, out_height, 1, limits~) {
    Err(e) => return Err(e)
    Ok(b) => b
  }
  let fw = field_width.to_double()
  let fh = field_height.to_double()
  let ow = out_width.to_double()
  let oh = out_height.to_double()
  for y = 0; y < out_height; y = y + 1 {
    let fy = (y.to_double() + 0.5) * fh / oh
    let shape_y = proj.unproject(@geom.Vec2::new(0.0, fh - fy)).y
    let crossings = shape.scanline_crossings(shape_y)
    let mut ci = 0
    let mut winding = 0
    for x = 0; x < out_width; x = x + 1 {
      let fx = (x.to_double() + 0.5) * fw / ow
      let shape_x = proj.unproject(@geom.Vec2::new(fx, 0.0)).x
      while ci < crossings.length() && crossings[ci].x < shape_x {
        winding += crossings[ci].direction
        ci += 1
      }
      let inside = match fill_rule {
        @shape.NonZero => winding != 0
        @shape.EvenOdd => (winding & 1) != 0
      }
      out.set(x, y, 0, if inside { 1.0 } else { 0.0 })
    }
  }
  Ok(out)
}

///|
/// Quantitative accuracy summary comparing a reconstructed mask against a reference mask.
#derive(Eq, Debug)
pub(all) struct ReconstructionMetrics {
  total_pixels : Int32
  intersection : Int32
  union_pixels : Int32
  error_pixels : Int32
  false_positives : Int32
  false_negatives : Int32
  iou : Double
  dice : Double
  error_rate : Double
  mean_abs_error : Double
}

///|
/// Evaluates binary thresholded (at `threshold = 0.5`) IoU, Dice, error pixel counts,
/// and continuous mean absolute error between `reconstructed` and `reference`.
pub fn evaluate_reconstruction(
  reconstructed : FloatBitmap,
  reference : FloatBitmap,
  threshold~ : Double = 0.5,
) -> Result[ReconstructionMetrics, @shape.MsdfError] {
  if reconstructed.channels != 1 || reference.channels != 1 {
    return Err(
      InvalidBitmap("evaluate_reconstruction requires 1-channel masks"),
    )
  }
  if reconstructed.width != reference.width ||
    reconstructed.height != reference.height {
    return Err(
      InvalidBitmap("reconstructed and reference mask dimensions must match"),
    )
  }
  let total = reconstructed.width * reconstructed.height
  let mut inter = 0
  let mut uni = 0
  let mut fp = 0
  let mut fn_cnt = 0
  let mut pred_pos = 0
  let mut ref_pos = 0
  let mut mae_sum = 0.0

  for i = 0; i < total; i = i + 1 {
    let pv = reconstructed.data[i]
    let rv = reference.data[i]
    mae_sum += (pv - rv).abs()
    let p_in = pv >= threshold
    let r_in = rv >= threshold
    if p_in {
      pred_pos += 1
    }
    if r_in {
      ref_pos += 1
    }
    if p_in && r_in {
      inter += 1
    }
    if p_in || r_in {
      uni += 1
    }
    if p_in && !r_in {
      fp += 1
    } else if !p_in && r_in {
      fn_cnt += 1
    }
  }
  let errs = fp + fn_cnt
  let iou = if uni == 0 { 1.0 } else { inter.to_double() / uni.to_double() }
  let denom_dice = pred_pos + ref_pos
  let dice = if denom_dice == 0 {
    1.0
  } else {
    2.0 * inter.to_double() / denom_dice.to_double()
  }
  let error_rate = errs.to_double() / total.to_double()
  let mean_abs_error = mae_sum / total.to_double()
  Ok({
    total_pixels: total,
    intersection: inter,
    union_pixels: uni,
    error_pixels: errs,
    false_positives: fp,
    false_negatives: fn_cnt,
    iou,
    dice,
    error_rate,
    mean_abs_error,
  })
}
