///|
/// Cube root with exact sign handling and one Newton refinement step.
fn cbrt_real(x : Double) -> Double {
  if x == 0.0 {
    return 0.0
  }
  let sign = if x < 0.0 { -1.0 } else { 1.0 }
  let ax = x.abs()
  let mut r = @math.pow(ax, 1.0 / 3.0)
  if r > 0.0 {
    r = (2.0 * r + ax / (r * r)) / 3.0
    r = (2.0 * r + ax / (r * r)) / 3.0
  }
  sign * r
}

///|
/// Solves a * x^2 + b * x + c = 0 and returns all distinct real roots.
pub fn solve_quadratic(a : Double, b : Double, c : Double) -> Array[Double] {
  let roots : Array[Double] = []
  if a == 0.0 || a.abs() < 1.0e-14 * (b.abs() + c.abs()) {
    if b != 0.0 {
      roots.push(-c / b)
    }
    return roots
  }
  let disc = b * b - 4.0 * a * c
  if disc > 0.0 {
    let s = disc.sqrt()
    // Citardauq-stable quadratic formula avoids catastrophic cancellation
    let q = if b >= 0.0 { -0.5 * (b + s) } else { -0.5 * (b - s) }
    if q != 0.0 {
      roots.push(q / a)
      roots.push(c / q)
    } else {
      roots.push((-b + s) / (2.0 * a))
      roots.push((-b - s) / (2.0 * a))
    }
  } else if disc == 0.0 {
    roots.push(-b / (2.0 * a))
  }
  roots
}

///|
/// Solves monic cubic x^3 + a*x^2 + b*x + c = 0 (real roots only).
pub fn solve_cubic_normed(a : Double, b : Double, c : Double) -> Array[Double] {
  let roots : Array[Double] = []
  let a2 = a * a
  let q = (a2 - 3.0 * b) / 9.0
  let r = (a * (2.0 * a2 - 9.0 * b) + 27.0 * c) / 54.0
  let r2 = r * r
  let q3 = q * q * q
  let a_div_3 = a / 3.0
  if r2 < q3 {
    let mut t = r / q3.sqrt()
    t = clamp(t, -1.0, 1.0)
    let theta = @math.acos(t)
    let factor = -2.0 * q.sqrt()
    roots.push(factor * @math.cos(theta / 3.0) - a_div_3)
    roots.push(factor * @math.cos((theta + 2.0 * @math.PI) / 3.0) - a_div_3)
    roots.push(factor * @math.cos((theta - 2.0 * @math.PI) / 3.0) - a_div_3)
  } else {
    let u = -cbrt_real(r.abs() + (r2 - q3).sqrt())
    let u_signed = if r < 0.0 { -u } else { u }
    let v = if u_signed == 0.0 { 0.0 } else { q / u_signed }
    roots.push(u_signed + v - a_div_3)
    if (u_signed - v).abs() <= 1.0e-12 * (u_signed.abs() + v.abs() + 1.0) &&
      u_signed != 0.0 {
      roots.push(-0.5 * (u_signed + v) - a_div_3)
    }
  }
  roots
}

///|
/// Solves a*x^3 + b*x^2 + c*x + d = 0 (real roots only).
pub fn solve_cubic(
  a : Double,
  b : Double,
  c : Double,
  d : Double,
) -> Array[Double] {
  if a != 0.0 {
    let bn = b / a
    let cn = c / a
    let dn = d / a
    if bn.abs() < 1.0e6 && cn.abs() < 1.0e6 && dn.abs() < 1.0e6 {
      return solve_cubic_normed(bn, cn, dn)
    }
  }
  solve_quadratic(b, c, d)
}
