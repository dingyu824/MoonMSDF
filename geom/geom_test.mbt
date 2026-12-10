///|
test "linear signed distance sign convention and acute tip orthogonality" {
  // Unit square bottom edge (0,0) -> (1,0)
  let r_in = @geom.linear_signed_distance(
    @geom.Vec2::new(0.0, 0.0),
    @geom.Vec2::new(1.0, 0.0),
    @geom.Vec2::new(0.5, 0.25),
  )
  assert_true((r_in.signed.distance - 0.25).abs() < 1.0e-12)

  let r_out = @geom.linear_signed_distance(
    @geom.Vec2::new(0.0, 0.0),
    @geom.Vec2::new(1.0, 0.0),
    @geom.Vec2::new(0.5, -0.25),
  )
  assert_true((r_out.signed.distance + 0.25).abs() < 1.0e-12)

  // Acute convex tip at (0, 0): Edge 1 (1, 0.5)->(0, 0), Edge 2 (0, 0)->(1, -0.5)
  // Query (-0.5, -0.4) is strictly outside; both edges tie at distance sqrt(0.41).
  // Orthogonality tie-breaking MUST pick Edge 2 (negative/outside).
  let p = @geom.Vec2::new(-0.5, -0.4)
  let e1 = @geom.linear_signed_distance(
    @geom.Vec2::new(1.0, 0.5),
    @geom.Vec2::new(0.0, 0.0),
    p,
  )
  let e2 = @geom.linear_signed_distance(
    @geom.Vec2::new(0.0, 0.0),
    @geom.Vec2::new(1.0, -0.5),
    p,
  )
  assert_true(e2.signed.is_closer_than(e1.signed))
  assert_true(e2.signed.distance < 0.0)
  let expected = (0.5 * 0.5 + 0.4 * 0.4).sqrt()
  assert_true((e2.signed.distance + expected).abs() < 1.0e-12)
}

///|
test "quadratic and cubic bezier analytical closest point" {
  // Symmetric parabola: (0,0), (0.5, 1.0), (1,0); apex at t=0.5 is (0.5, 0.5)
  let q_above = @geom.quadratic_signed_distance(
    @geom.Vec2::new(0.0, 0.0),
    @geom.Vec2::new(0.5, 1.0),
    @geom.Vec2::new(1.0, 0.0),
    @geom.Vec2::new(0.5, 0.8),
  )
  assert_true((q_above.param - 0.5).abs() < 1.0e-12)
  assert_true((q_above.signed.distance - 0.3).abs() < 1.0e-12)

  // Symmetric cubic arch: (0,0), (0, 4/3), (1, 4/3), (1,0); apex at t=0.5 is (0.5, 1.0)
  let c_above = @geom.cubic_signed_distance(
    @geom.Vec2::new(0.0, 0.0),
    @geom.Vec2::new(0.0, 4.0 / 3.0),
    @geom.Vec2::new(1.0, 4.0 / 3.0),
    @geom.Vec2::new(1.0, 0.0),
    @geom.Vec2::new(0.5, 1.25),
  )
  assert_true((c_above.param - 0.5).abs() < 1.0e-10)
  assert_true((c_above.signed.distance - 0.25).abs() < 1.0e-10)
}

///|
test "pseudo distance extends tangent past endpoints" {
  // Bottom edge (0,0)->(1,0); query (-0.5, 0.2) is before start
  let p = @geom.Vec2::new(-0.5, 0.2)
  let res = @geom.linear_signed_distance(
    @geom.Vec2::new(0.0, 0.0),
    @geom.Vec2::new(1.0, 0.0),
    p,
  )
  let pd = @geom.to_pseudo_distance(
    res,
    p,
    @geom.Vec2::new(0.0, 0.0),
    @geom.Vec2::new(1.0, 0.0),
    @geom.Vec2::new(1.0, 0.0),
    @geom.Vec2::new(1.0, 0.0),
  )
  assert_true((pd - 0.2).abs() < 1.0e-12)
}

///|
test "cubic root solver covers 3 real roots and 1 real root" {
  // (x - 1)(x - 2)(x - 3) = x^3 - 6x^2 + 11x - 6
  let r3 = @geom.solve_cubic(1.0, -6.0, 11.0, -6.0)
  assert_eq(r3.length(), 3)
  for r in r3 {
    let val = r * r * r - 6.0 * r * r + 11.0 * r - 6.0
    assert_true(val.abs() < 1.0e-11)
  }

  // x^3 - 8 = 0 -> single real root 2
  let r1 = @geom.solve_cubic(1.0, 0.0, 0.0, -8.0)
  assert_eq(r1.length(), 1)
  assert_true((r1[0] - 2.0).abs() < 1.0e-12)
}
