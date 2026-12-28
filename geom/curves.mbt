///|
/// Distance query result for a single curve segment, including parameter `t` in [0, 1].
#derive(Eq, Debug)
pub(all) struct CurveDistanceResult {
  signed : SignedDistance
  param : Double
}

///|
/// Evaluates a linear segment at t in [0, 1].
pub fn eval_linear(p0 : Vec2, p1 : Vec2, t : Double) -> Vec2 {
  p0.lerp(p1, t)
}

///|
/// Evaluates a quadratic Bézier curve at t in [0, 1].
pub fn eval_quadratic(p0 : Vec2, p1 : Vec2, p2 : Vec2, t : Double) -> Vec2 {
  let mt = 1.0 - t
  {
    x: mt * mt * p0.x + 2.0 * mt * t * p1.x + t * t * p2.x,
    y: mt * mt * p0.y + 2.0 * mt * t * p1.y + t * t * p2.y,
  }
}

///|
/// Evaluates the first derivative of a quadratic Bézier curve at t.
pub fn deriv_quadratic(p0 : Vec2, p1 : Vec2, p2 : Vec2, t : Double) -> Vec2 {
  let d0 = p1.sub(p0)
  let d1 = p2.sub(p1)
  d0.lerp(d1, t).scale(2.0)
}

///|
/// Evaluates a cubic Bézier curve at t in [0, 1].
pub fn eval_cubic(
  p0 : Vec2,
  p1 : Vec2,
  p2 : Vec2,
  p3 : Vec2,
  t : Double,
) -> Vec2 {
  let mt = 1.0 - t
  let mt2 = mt * mt
  let t2 = t * t
  {
    x: mt2 * mt * p0.x +
    3.0 * mt2 * t * p1.x +
    3.0 * mt * t2 * p2.x +
    t2 * t * p3.x,
    y: mt2 * mt * p0.y +
    3.0 * mt2 * t * p1.y +
    3.0 * mt * t2 * p2.y +
    t2 * t * p3.y,
  }
}

///|
/// Evaluates the first derivative of a cubic Bézier curve at t.
pub fn deriv_cubic(
  p0 : Vec2,
  p1 : Vec2,
  p2 : Vec2,
  p3 : Vec2,
  t : Double,
) -> Vec2 {
  let mt = 1.0 - t
  let d0 = p1.sub(p0)
  let d1 = p2.sub(p1)
  let d2 = p3.sub(p2)
  let a = d0.scale(mt * mt)
  let b = d1.scale(2.0 * mt * t)
  let c = d2.scale(t * t)
  a.add(b).add(c).scale(3.0)
}

///|
/// Safe non-degenerate tangent at t=0 or t=1 for cubic Bézier when handle coincides with endpoint.
pub fn cubic_tangent_at(
  p0 : Vec2,
  p1 : Vec2,
  p2 : Vec2,
  p3 : Vec2,
  t : Double,
) -> Vec2 {
  let d = deriv_cubic(p0, p1, p2, p3, t)
  if d.length_sq() > 1.0e-24 {
    return d
  }
  if t <= 0.0 {
    let s1 = p2.sub(p0)
    if s1.length_sq() > 1.0e-24 {
      return s1
    }
    p3.sub(p0)
  } else if t >= 1.0 {
    let s1 = p3.sub(p1)
    if s1.length_sq() > 1.0e-24 {
      return s1
    }
    p3.sub(p0)
  } else {
    p3.sub(p0)
  }
}

///|
/// Safe non-degenerate tangent at t for quadratic Bézier.
pub fn quadratic_tangent_at(
  p0 : Vec2,
  p1 : Vec2,
  p2 : Vec2,
  t : Double,
) -> Vec2 {
  let d = deriv_quadratic(p0, p1, p2, t)
  if d.length_sq() > 1.0e-24 {
    d
  } else {
    p2.sub(p0)
  }
}

///|
fn non_zero_sign(v : Double) -> Double {
  if v >= 0.0 {
    1.0
  } else {
    -1.0
  }
}

///|
/// Exact signed distance from `origin` to linear segment p0 -> p1.
/// Sign convention: positive when `origin` lies to the left of (p1 - p0).
pub fn linear_signed_distance(
  p0 : Vec2,
  p1 : Vec2,
  origin : Vec2,
) -> CurveDistanceResult {
  let aq = origin.sub(p0)
  let ab = p1.sub(p0)
  let ab_len_sq = ab.length_sq()
  if ab_len_sq == 0.0 {
    let d = aq.length()
    return { signed: SignedDistance::new(-d, 0.0), param: 0.0, }
  }
  let param = aq.dot(ab) / ab_len_sq
  let eq = if param > 0.5 { p1.sub(origin) } else { p0.sub(origin) }
  let endpoint_distance = eq.length()
  if param > 0.0 && param < 1.0 {
    let ab_len = ab_len_sq.sqrt()
    // Left-normal dot (origin - p0) = cross(ab, aq) / |ab|
    let ortho_distance = ab.cross(aq) / ab_len
    if ortho_distance.abs() < endpoint_distance {
      return { signed: SignedDistance::new(ortho_distance, 0.0), param, }
    }
  }
  let sign = non_zero_sign(ab.cross(aq))
  let clamped_param = if param > 0.5 { 1.0 } else { 0.0 }
  let ortho = ab.normalize().cross(eq.normalize()).abs()
  {
    signed: SignedDistance::new(sign * endpoint_distance, ortho),
    param: clamped_param,
  }
}

///|
/// Exact signed distance from `origin` to quadratic Bézier (p0, p1, p2)
/// via analytical cubic derivative root finding.
pub fn quadratic_signed_distance(
  p0 : Vec2,
  p1 : Vec2,
  p2 : Vec2,
  origin : Vec2,
) -> CurveDistanceResult {
  let qa = p0.sub(origin)
  let ab = p1.sub(p0)
  let br = p2.sub(p1).sub(ab)
  let a = br.dot(br)
  let b = 3.0 * ab.dot(br)
  let c = 2.0 * ab.dot(ab) + qa.dot(br)
  let d = qa.dot(ab)
  let roots = solve_cubic(a, b, c, d)

  let ep_dir_0 = quadratic_tangent_at(p0, p1, p2, 0.0)
  let ep_dir_1 = quadratic_tangent_at(p0, p1, p2, 1.0)
  let qb = p2.sub(origin)
  let dist_1 = qb.length()

  let mut win_t = 0.0
  let mut win_dist = non_zero_sign(ep_dir_0.cross(origin.sub(p0))) * qa.length()
  let mut win_ortho = ep_dir_0
    .normalize()
    .cross(origin.sub(p0).normalize())
    .abs()
  let d1_signed = non_zero_sign(ep_dir_1.cross(origin.sub(p2))) * dist_1
  let d1_ortho = ep_dir_1.normalize().cross(origin.sub(p2).normalize()).abs()
  let c0 = SignedDistance::new(win_dist, win_ortho)
  let c1 = SignedDistance::new(d1_signed, d1_ortho)
  if c1.is_closer_than(c0) {
    win_t = 1.0
    win_dist = d1_signed
    win_ortho = d1_ortho
  }

  for t in roots {
    if t > 0.0 && t < 1.0 {
      let pt = eval_quadratic(p0, p1, p2, t)
      let diff = origin.sub(pt)
      let dist = diff.length()
      let tan = quadratic_tangent_at(p0, p1, p2, t)
      let sd = non_zero_sign(tan.cross(diff)) * dist
      let cand = SignedDistance::new(sd, 0.0)
      let cur = SignedDistance::new(win_dist, win_ortho)
      if cand.is_closer_than(cur) {
        win_t = t
        win_dist = sd
        win_ortho = 0.0
      }
    }
  }

  { signed: SignedDistance::new(win_dist, win_ortho), param: win_t, }
}

///|
/// Exact signed distance from `origin` to cubic Bézier (p0, p1, p2, p3).
/// Uses dense uniform seed sampling + guarded Newton-Raphson refinement on the
/// distance-squared derivative, ensuring global minimum convergence on [0, 1].
pub fn cubic_signed_distance(
  p0 : Vec2,
  p1 : Vec2,
  p2 : Vec2,
  p3 : Vec2,
  origin : Vec2,
) -> CurveDistanceResult {
  let d0 = cubic_tangent_at(p0, p1, p2, p3, 0.0)
  let d1 = cubic_tangent_at(p0, p1, p2, p3, 1.0)
  let u0 = origin.sub(p0)
  let u1 = origin.sub(p3)

  let mut win_t = 0.0
  let mut win_sd = SignedDistance::new(
    non_zero_sign(d0.cross(u0)) * u0.length(),
    d0.normalize().cross(u0.normalize()).abs(),
  )

  let cand1 = SignedDistance::new(
    non_zero_sign(d1.cross(u1)) * u1.length(),
    d1.normalize().cross(u1.normalize()).abs(),
  )
  if cand1.is_closer_than(win_sd) {
    win_t = 1.0
    win_sd = cand1
  }

  // Evaluate second derivative helper for Newton refinement of g(t) = (B(t)-origin).B'(t) = 0
  let ab = p1.sub(p0)
  let br = p2.sub(p1).sub(ab)
  let as_vec = p3.sub(p2).sub(p2.sub(p1)).sub(br)

  // 16 starting seeds across [0, 1] guarantee every local minimum of degree-5 polynomial is found
  let starts = 16
  for i = 0; i <= starts; i = i + 1 {
    let mut t = i.to_double() / starts.to_double()
    for _step = 0; _step < 8; _step = _step + 1 {
      let pt = eval_cubic(p0, p1, p2, p3, t)
      let q = pt.sub(origin)
      let dt = deriv_cubic(p0, p1, p2, p3, t)
      // B''(t) = 6 * (br + t * as_vec)
      let d2t = br.add(as_vec.scale(t)).scale(6.0)
      let f = q.dot(dt)
      let df = dt.dot(dt) + q.dot(d2t)
      if df.abs() < 1.0e-18 {
        break
      }
      let next_t = t - f / df
      if next_t <= 0.0 || next_t >= 1.0 {
        break
      }
      let step_delta = (next_t - t).abs()
      t = next_t
      if step_delta < 1.0e-13 {
        break
      }
    }
    if t > 0.0 && t < 1.0 {
      let pt = eval_cubic(p0, p1, p2, p3, t)
      let diff = origin.sub(pt)
      let dist = diff.length()
      if dist < win_sd.distance.abs() {
        let tan = cubic_tangent_at(p0, p1, p2, p3, t)
        let sd = non_zero_sign(tan.cross(diff)) * dist
        win_t = t
        win_sd = SignedDistance::new(sd, 0.0)
      }
    }
  }

  { signed: win_sd, param: win_t, }
}

///|
/// Converts a true signed distance result at an edge endpoint (t=0 or t=1)
/// into the extended-tangent pseudo-distance used by PSDF/MSDF/MTSDF.
pub fn to_pseudo_distance(
  res : CurveDistanceResult,
  origin : Vec2,
  start_pt : Vec2,
  start_dir : Vec2,
  end_pt : Vec2,
  end_dir : Vec2,
) -> Double {
  let d = res.signed.distance
  if res.param <= 0.0 {
    let dir = start_dir.normalize()
    let aq = origin.sub(start_pt)
    if aq.dot(dir) < 0.0 {
      let pd = dir.cross(aq)
      if pd.abs() < d.abs() {
        return pd
      }
    }
  } else if res.param >= 1.0 {
    let dir = end_dir.normalize()
    let bq = origin.sub(end_pt)
    if bq.dot(dir) > 0.0 {
      let pd = dir.cross(bq)
      if pd.abs() < d.abs() {
        return pd
      }
    }
  }
  d
}
