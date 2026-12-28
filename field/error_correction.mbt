///|
/// Strategy for eliminating bilinear interpolation artifacts in MSDF / MTSDF fields.
#derive(Eq, Debug)
pub(all) enum ErrorCorrectionMode {
  Disabled
  EdgePriority
  Indiscriminate
}

///|
/// Configuration for analytical bilinear error correction.
#derive(Eq, Debug)
pub(all) struct ErrorCorrectionConfig {
  mode : ErrorCorrectionMode
  min_deviation_ratio : Double
  min_improve_ratio : Double
}

///|
/// Returns the default `EdgePriority` 1-Lipschitz bilinear error-correction configuration (`min_deviation_ratio = 10/9`).
pub fn ErrorCorrectionConfig::default() -> ErrorCorrectionConfig {
  {
    mode: EdgePriority,
    min_deviation_ratio: 1.1111111111111111,
    min_improve_ratio: 1.1111111111111111,
  }
}

///|
/// Diagnostic summary returned alongside error correction.
#derive(Eq, Debug)
pub(all) struct ErrorCorrectionStats {
  protected_pixels : Int32
  artifacts_detected : Int32
  corrected_pixels : Int32
}

///|
fn lerp_double(a : Double, b : Double, t : Double) -> Double {
  a + (b - a) * t
}

///|

///|
/// Zero-allocation helper evaluating whether pairwise channel crossing `(i, j)`
/// triggers a discontinuous 1-Lipschitz bilinear artifact.
/// Returns bitmask: bit 0 = false sign flip, bit 1 = steep clash.
fn check_artifact_pair(
  ai : Double,
  bi : Double,
  aj : Double,
  bj : Double,
  ar : Double,
  ag : Double,
  ab : Double,
  br : Double,
  bg : Double,
  bb : Double,
  ma : Double,
  mb : Double,
  same_sign : Bool,
  sign_a : Bool,
  span : Double,
  clash_thresh : Double,
) -> Int32 {
  let d0 = aj - ai
  let d1 = bj - bi
  let denom = d0 - d1
  if denom.abs() <= 1.0e-12 {
    return 0
  }
  let t = d0 / denom
  if t <= 0.01 || t >= 0.99 {
    return 0
  }
  let jump_i = (bi - ai).abs()
  let jump_j = (bj - aj).abs()
  // Any valid signed distance is 1-Lipschitz (|delta| <= span); only discontinuous
  // multi-channel Voronoi jumps exceeding `clash_thresh` can be bilinear artifacts.
  if jump_i <= clash_thresh || jump_j <= clash_thresh {
    return 0
  }
  let rt = lerp_double(ar, br, t)
  let gt = lerp_double(ag, bg, t)
  let bt = lerp_double(ab, bb, t)
  let mt = @geom.median3(rt, gt, bt)
  let mut flags = 0
  if same_sign && (mt > 0.5) != sign_a {
    flags = flags | 1
  }
  let lin_med = lerp_double(ma, mb, t)
  if (mt - lin_med).abs() > 0.25 * span {
    flags = flags | 2
  }
  flags
}

///|
/// Checks whether linear interpolation between two RGB texels `(ar, ag, ab)` and
/// `(br, bg, bb)` produces a false median sign flip or steep multi-channel clash.
///
/// Algebraically, `m(t) = median(lerp(a, b, t))` is piecewise-linear on [0, 1] and
/// can only achieve an interior extremum at pairwise channel intersections
/// `t_ij = (a_j - a_i) / ((a_j - a_i) - (b_j - b_i))` in (0, 1).
fn has_bilinear_artifact(
  ar : Double,
  ag : Double,
  ab : Double,
  br : Double,
  bg : Double,
  bb : Double,
  span : Double,
  min_deviation_ratio : Double,
) -> Int32 {
  let clash_thresh = span * min_deviation_ratio
  // Fast exit: unless at least two channels exceed the 1-Lipschitz jump threshold,
  // no pairwise Voronoi artifact can exist.
  let jr = (br - ar).abs() > clash_thresh
  let jg = (bg - ag).abs() > clash_thresh
  let jb = (bb - ab).abs() > clash_thresh
  if !((jr && jg) || (jg && jb) || (jb && jr)) {
    return 0
  }
  let ma = @geom.median3(ar, ag, ab)
  let mb = @geom.median3(br, bg, bb)
  let sign_a = ma > 0.5
  let same_sign = sign_a == (mb > 0.5)
  let f0 = if jr && jg {
    check_artifact_pair(
      ar, br, ag, bg, ar, ag, ab, br, bg, bb, ma, mb, same_sign, sign_a, span, clash_thresh,
    )
  } else {
    0
  }
  let f1 = if jg && jb {
    check_artifact_pair(
      ag, bg, ab, bb, ar, ag, ab, br, bg, bb, ma, mb, same_sign, sign_a, span, clash_thresh,
    )
  } else {
    0
  }
  let f2 = if jb && jr {
    check_artifact_pair(
      ab, bb, ar, br, ar, ag, ab, br, bg, bb, ma, mb, same_sign, sign_a, span, clash_thresh,
    )
  } else {
    0
  }
  f0 | f1 | f2
}

///|
/// Detects whether pixel `(x, y)` sits on a legitimate sharp corner transition
/// (where two orthogonal directions cross 0.5 cleanly without false sign flips).
fn is_protected_corner_pixel(
  bm : @image.FloatBitmap,
  x : Int32,
  y : Int32,
  span : Double,
) -> Bool {
  let r = bm.get(x, y, 0)
  let g = bm.get(x, y, 1)
  let b = bm.get(x, y, 2)
  let med = @geom.median3(r, g, b)
  // Corners only need protection near the boundary (within ~1.5 texels of 0.5)
  if (med - 0.5).abs() > 1.5 * span {
    return false
  }
  // Check whether channels actually split across the edge (distinct distance values)
  let spread = r.max(g).max(b) - r.min(g).min(b)
  if spread <= 1.0e-6 {
    return false
  }
  // Verify at least one horizontal and one vertical neighbor show smooth gradient
  let mut h_edge = false
  let mut v_edge = false
  if x > 0 {
    let ml = @geom.median3(
      bm.get(x - 1, y, 0),
      bm.get(x - 1, y, 1),
      bm.get(x - 1, y, 2),
    )
    if (ml > 0.5) != (med > 0.5) {
      h_edge = true
    }
  }
  if x + 1 < bm.width {
    let mr = @geom.median3(
      bm.get(x + 1, y, 0),
      bm.get(x + 1, y, 1),
      bm.get(x + 1, y, 2),
    )
    if (mr > 0.5) != (med > 0.5) {
      h_edge = true
    }
  }
  if y > 0 {
    let mu = @geom.median3(
      bm.get(x, y - 1, 0),
      bm.get(x, y - 1, 1),
      bm.get(x, y - 1, 2),
    )
    if (mu > 0.5) != (med > 0.5) {
      v_edge = true
    }
  }
  if y + 1 < bm.height {
    let md = @geom.median3(
      bm.get(x, y + 1, 0),
      bm.get(x, y + 1, 1),
      bm.get(x, y + 1, 2),
    )
    if (md > 0.5) != (med > 0.5) {
      v_edge = true
    }
  }
  h_edge && v_edge
}

///|
/// Applies analytical bilinear error correction to a 3-channel MSDF or 4-channel MTSDF
/// bitmap (modifying RGB channels only; Alpha channel in MTSDF is preserved).
/// If `true_sdf` is provided (optional 1-channel reference), corrected pixels can
/// safely verify sign against the true distance field.
pub fn error_correct_msdf(
  bm : @image.FloatBitmap,
  px_range : Double,
  config~ : ErrorCorrectionConfig = ErrorCorrectionConfig::default(),
  true_sdf~ : @image.FloatBitmap? = None,
) -> Result[(@image.FloatBitmap, ErrorCorrectionStats), @shape.MsdfError] {
  if bm.channels != 3 && bm.channels != 4 {
    return Err(
      InvalidBitmap("error_correct_msdf requires a 3- or 4-channel bitmap"),
    )
  }
  if !@geom.is_finite_double(px_range) || px_range <= 0.0 {
    return Err(InvalidConfig("px_range must be finite and positive"))
  }
  if config.mode == Disabled {
    return Ok(
      (
        bm.clone(),
        { protected_pixels: 0, artifacts_detected: 0, corrected_pixels: 0, },
      ),
    )
  }
  let w = bm.width
  let h = bm.height
  let total = w * h
  let span = 1.0 / px_range
  let diag_span = span * 1.4142135623730951

  // Step 1: mark corner-protected pixels when in EdgePriority mode
  let protected_mask = Array::make(total, false)
  let mut protected_count = 0
  if config.mode == EdgePriority {
    for y = 0; y < h; y = y + 1 {
      for x = 0; x < w; x = x + 1 {
        if is_protected_corner_pixel(bm, x, y, span) {
          protected_mask[y * w + x] = true
          protected_count += 1
        }
      }
    }
  }

  // Step 2: stencil scan for bilinear artifacts across 8-connected neighbors
  let fix_mask = Array::make(total, false)
  let mut detected = 0
  let offsets : Array[(Int32, Int32, Double)] = [
    (-1, 0, span),
    (1, 0, span),
    (0, -1, span),
    (0, 1, span),
    (-1, -1, diag_span),
    (1, -1, diag_span),
    (-1, 1, diag_span),
    (1, 1, diag_span),
  ]

  for y = 0; y < h; y = y + 1 {
    for x = 0; x < w; x = x + 1 {
      let idx = y * w + x
      let ar = bm.get(x, y, 0)
      let ag = bm.get(x, y, 1)
      let ab = bm.get(x, y, 2)
      let ma = @geom.median3(ar, ag, ab)

      // Check direct disagreement with true SDF when available
      let mut must_fix = false
      match true_sdf {
        Some(sdf) => {
          let tsd = sdf.get(x, y, 0)
          if (ma > 0.5) != (tsd > 0.5) && (tsd - 0.5).abs() > 0.25 * span {
            must_fix = true
          }
        }
        None => ()
      }

      let mut has_false_flip = false
      let mut has_clash = false
      for off in offsets {
        let (dx, dy, edge_span) = off
        let nx = x + dx
        let ny = y + dy
        if nx < 0 || nx >= w || ny < 0 || ny >= h {
          continue
        }
        let br = bm.get(nx, ny, 0)
        let bg = bm.get(nx, ny, 1)
        let bb = bm.get(nx, ny, 2)
        let flags = has_bilinear_artifact(
          ar,
          ag,
          ab,
          br,
          bg,
          bb,
          edge_span,
          config.min_deviation_ratio,
        )
        if (flags & 1) != 0 {
          has_false_flip = true
        }
        if (flags & 2) != 0 {
          has_clash = true
        }
      }

      if must_fix || has_false_flip || has_clash {
        detected += 1
        let away_from_edge = (ma - 0.5).abs() > 1.5 * span
        let allow_fix = match config.mode {
          Indiscriminate => true
          EdgePriority =>
            must_fix ||
            has_false_flip ||
            (!protected_mask[idx] && away_from_edge && has_clash)
          Disabled => false
        }
        if allow_fix {
          fix_mask[idx] = true
        }
      }
    }
  }

  // Step 3: apply correction by collapsing flagged pixels to safe scalar distance
  let out = bm.clone()
  let mut corrected = 0
  for y = 0; y < h; y = y + 1 {
    for x = 0; x < w; x = x + 1 {
      let idx = y * w + x
      if fix_mask[idx] {
        let safe = match true_sdf {
          Some(sdf) => sdf.get(x, y, 0)
          None =>
            @geom.median3(out.get(x, y, 0), out.get(x, y, 1), out.get(x, y, 2))
        }
        out.set_rgb(x, y, safe, safe, safe)
        corrected += 1
      }
    }
  }

  Ok(
    (
      out,
      {
        protected_pixels: protected_count,
        artifacts_detected: detected,
        corrected_pixels: corrected,
      },
    ),
  )
}
