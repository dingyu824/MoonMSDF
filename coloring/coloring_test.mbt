///|
fn count_bits(bits : Int32) -> Int32 {
  (bits & 1) + ((bits >> 1) & 1) + ((bits >> 2) & 1)
}

///|
test "simple edge coloring preserves sharp corner channel invariants on square and teardrop" {
  // Unit square (4 sharp 90-deg corners)
  let sq = match
    @shape.ShapeBuilder::new()
    .move_to(0.0, 0.0)
    .line_to(1.0, 0.0)
    .line_to(1.0, 1.0)
    .line_to(0.0, 1.0)
    .close()
    .build() {
    Ok(s) => s
    Err(_) => abort("square failed")
  }
  let colored = match @coloring.edge_color_simple(sq, seed=42UL) {
    Ok(s) => s
    Err(_) => abort("coloring failed")
  }
  let edges = colored.contours[0].edges
  assert_eq(edges.length(), 4)
  for i = 0; i < 4; i = i + 1 {
    let a = edges[i].color()
    let b = edges[(i + 1) % 4].color()
    assert_true(a != @shape.Black)
    assert_true(a != b)
    // Every pair of adjacent edges at a sharp corner MUST share exactly 1 channel
    let shared = a.bit_and(b).to_bits()
    assert_eq(count_bits(shared), 1)
  }

  // Deterministic output for identical seed
  let colored2 = match @coloring.edge_color_simple(sq, seed=42UL) {
    Ok(s) => s
    Err(_) => abort("coloring2 failed")
  }
  assert_eq(colored, colored2)

  // Single-edge teardrop (1 quadratic loop -> split into 3 sub-edges)
  let teardrop = @shape.Shape::new([
    @shape.Contour::new([
      @shape.EdgeSegment::cubic(
        @geom.Vec2::new(0.0, 0.0),
        @geom.Vec2::new(2.0, 1.0),
        @geom.Vec2::new(-2.0, 1.0),
        @geom.Vec2::new(0.0, 0.0),
      ),
    ]),
  ])
  let td_col = match @coloring.edge_color_simple(teardrop, seed=7UL) {
    Ok(s) => s
    Err(_) => abort("teardrop failed")
  }
  let td_edges = td_col.contours[0].edges
  assert_eq(td_edges.length(), 3)
  assert_eq(td_edges[1].color(), @shape.White)
  assert_eq(
    count_bits(td_edges[0].color().bit_and(td_edges[2].color()).to_bits()),
    1,
  )
}

///|
test "ink-trap coloring handles tiny corner notch and rejects invalid threshold" {
  // Square with a tiny 0.01 bevel notch at top-right corner
  let notched = match
    @shape.ShapeBuilder::new()
    .move_to(0.0, 0.0)
    .line_to(1.0, 0.0)
    .line_to(1.0, 0.99)
    .line_to(0.99, 1.0)
    .line_to(0.0, 1.0)
    .close()
    .build() {
    Ok(s) => s
    Err(_) => abort("notched failed")
  }
  let col = match @coloring.edge_color_ink_trap(notched, seed=1UL) {
    Ok(s) => s
    Err(_) => abort("ink trap failed")
  }
  let es = col.contours[0].edges
  assert_eq(es.length(), 5)
  for e in es {
    assert_true(e.color() != @shape.Black)
  }
  // Adjacent primary strokes around the tiny notch must differ
  assert_true(es[1].color() != es[3].color())

  assert_true(
    @coloring.edge_color_simple(notched, angle_threshold=0.0)
    is Err(InvalidConfig(_)),
  )
}
