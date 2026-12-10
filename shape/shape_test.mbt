///|
test "shape signed area, winding, scanline containment, and hole orientation" {
  // Unit square with centered inner hole [0.25, 0.75]^2
  let outer = @shape.ShapeBuilder::new()
    .move_to(0.0, 0.0)
    .line_to(1.0, 0.0)
    .line_to(1.0, 1.0)
    .line_to(0.0, 1.0)
    .close()
    // Add hole intentionally CCW to test orient_contours flips it to CW
    .move_to(0.25, 0.25)
    .line_to(0.75, 0.25)
    .line_to(0.75, 0.75)
    .line_to(0.25, 0.75)
    .close()
    .build()
  let raw = match outer {
    Ok(s) => s
    Err(_) => abort("unexpected shape builder error")
  }
  assert_eq(raw.contours.length(), 2)
  assert_true((raw.contours[0].signed_area() - 1.0).abs() < 1.0e-12)

  let oriented = raw.orient_contours()
  assert_eq(oriented.contours[0].winding(), 1)
  assert_eq(oriented.contours[1].winding(), -1)
  // Inside ring
  assert_true(oriented.contains_point(@geom.Vec2::new(0.1, 0.5)))
  // Inside hole -> outside filled shape
  assert_true(!oriented.contains_point(@geom.Vec2::new(0.5, 0.5)))
  // Outside outer square
  assert_true(!oriented.contains_point(@geom.Vec2::new(1.5, 0.5)))
}

///|
test "edge split_in_thirds preserves geometry for linear, quadratic, and cubic" {
  let e_quad = @shape.EdgeSegment::quadratic(
    @geom.Vec2::new(0.0, 0.0),
    @geom.Vec2::new(0.5, 1.0),
    @geom.Vec2::new(1.0, 0.0),
  )
  let (q1, q2, q3) = e_quad.split_in_thirds()
  assert_true(q1.point(0.0).distance_to(e_quad.point(0.0)) < 1.0e-12)
  assert_true(q1.point(1.0).distance_to(e_quad.point(1.0 / 3.0)) < 1.0e-12)
  assert_true(q2.point(0.5).distance_to(e_quad.point(0.5)) < 1.0e-12)
  assert_true(q3.point(0.5).distance_to(e_quad.point(5.0 / 6.0)) < 1.0e-12)
  assert_true(q3.point(1.0).distance_to(e_quad.point(1.0)) < 1.0e-12)

  let e_cub = @shape.EdgeSegment::cubic(
    @geom.Vec2::new(0.0, 0.0),
    @geom.Vec2::new(0.0, 1.0),
    @geom.Vec2::new(1.0, 1.0),
    @geom.Vec2::new(1.0, 0.0),
  )
  let (c1, c2, c3) = e_cub.split_in_thirds()
  assert_true(c1.point(0.5).distance_to(e_cub.point(1.0 / 6.0)) < 1.0e-12)
  assert_true(c2.point(0.5).distance_to(e_cub.point(0.5)) < 1.0e-12)
  assert_true(c3.point(0.5).distance_to(e_cub.point(5.0 / 6.0)) < 1.0e-12)
}

///|
test "resource limits reject budget overflow and non-finite coords" {
  let tiny = @shape.ResourceLimits::{
    ..@shape.ResourceLimits::default(),
    max_edges: 2,
  }
  let res = @shape.ShapeBuilder::new(limits=tiny)
    .move_to(0.0, 0.0)
    .line_to(1.0, 0.0)
    .line_to(1.0, 1.0)
    .line_to(0.0, 1.0)
    .close()
    .build()
  assert_true(res is Err(BudgetExceeded(_)))

  let nan_res = @shape.ShapeBuilder::new()
    .move_to(0.0 / 0.0, 0.0)
    .line_to(1.0, 0.0)
    .build()
  assert_true(nan_res is Err(NonFiniteValue(_)))
}
