///|
test "parse svg path handles all commands including compact arcs and smooth curves" {
  // Rectangle via M, h, v, H, z
  let rect = match @svg.parse_svg_path("M 0 0 h 10 v 20 H 0 z") {
    Ok(s) => s
    Err(_) => abort("unexpected rect error")
  }
  assert_eq(rect.contours.length(), 1)
  assert_eq(rect.contours[0].edges.length(), 4)
  assert_eq(rect.contours[0].winding(), 1)
  let b = rect.bounds().unwrap()
  assert_true((b.width() - 10.0).abs() < 1.0e-12)
  assert_true((b.height() - 20.0).abs() < 1.0e-12)

  // Full circle of radius 10 centered at (10, 10) via two compact SVG arcs (packed flags 01)
  let circle = match
    @svg.parse_svg_path("M0 10a10 10 0 0120 0a10 10 0 01-20 0Z", mirror_y=20.0) {
    Ok(s) => s
    Err(_) => abort("circle error")
  }
  assert_eq(circle.contours.length(), 1)
  // Two 180-deg arcs -> 4 cubic Bézier segments
  assert_eq(circle.contours[0].edges.length(), 4)
  // Area of circle r=10 is pi * 100 = 314.159265..., cubic approx within 0.05%
  let area = circle.contours[0].signed_area()
  assert_true((area - 314.1592653589793).abs() < 0.15)
  assert_true(circle.contains_point(@geom.Vec2::new(10.0, 10.0)))
  assert_true(!circle.contains_point(@geom.Vec2::new(0.5, 0.5)))

  // Quadratic Q/T and Cubic C/S
  let mixed = match
    @svg.parse_svg_path(
      "M0 0 Q5 10 10 0 T20 0 C25 -10 30 -10 35 0 S45 10 50 0 L50 20 L0 20 Z",
    ) {
    Ok(s) => s
    Err(_) => abort("mixed curve error")
  }
  assert_eq(mixed.contours.length(), 1)
  assert_eq(mixed.contours[0].edges.length(), 7)
}

///|
test "parse svg document extracts viewBox and multiple paths while skipping comments" {
  let doc_xml =
    #|<!-- sample icon -->
    #|<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">
    #|  <path d="M2 2 H22 V22 H2 Z" />
    #|  <!-- inner hole -->
    #|  <path d='M8 8 H16 V16 H8 Z' />
    #|</svg>
  let doc = match @svg.parse_svg_document(doc_xml) {
    Ok(d) => d
    Err(_) => abort("doc error")
  }
  assert_eq(doc.path_count, 2)
  assert_eq(doc.shape.contours.length(), 2)
  assert_true(doc.view_box is Some(_))
  // Center (12, 12) is inside inner hole -> outside filled shape
  assert_true(!doc.shape.contains_point(@geom.Vec2::new(12.0, 12.0)))
  // Ring point (4, 12) is inside filled shape
  assert_true(doc.shape.contains_point(@geom.Vec2::new(4.0, 12.0)))
}

///|
test "parse svg path rejects invalid syntax and budget overflow" {
  assert_true(@svg.parse_svg_path("L 10 10") is Err(InvalidSvg(_)))
  assert_true(@svg.parse_svg_path("M 0 0 L abc 10") is Err(InvalidSvg(_)))
  assert_true(@svg.parse_svg_path("") is Err(EmptyShape))
  let tiny = @shape.ResourceLimits::{
    ..@shape.ResourceLimits::default(),
    max_input_bytes: 5,
  }
  assert_true(
    @svg.parse_svg_path("M 0 0 L 10 0 L 10 10 Z", limits=tiny)
    is Err(BudgetExceeded(_)),
  )
}

///|
test "parse svg handles scientific notation, packed signs/decimals, rotated arcs, and comment-only docs" {
  // Packed signs and leading decimals + scientific notation
  let compact = @svg.parse_svg_path("M.5.5L1.5.5L1.5 1.5L.5 1.5Z").unwrap()
  let cb = compact.bounds().unwrap()
  assert_true((cb.width() - 1.0).abs() < 1.0e-12)
  assert_true((cb.height() - 1.0).abs() < 1.0e-12)

  let sci = @svg.parse_svg_path("M0 0L1e1 0 1e1 5E0 0 5e0Z").unwrap()
  let sb = sci.bounds().unwrap()
  assert_true((sb.width() - 10.0).abs() < 1.0e-12)
  assert_true((sb.height() - 5.0).abs() < 1.0e-12)

  let neg_pack = @svg.parse_svg_path("M0 0L10-5-5 10Z").unwrap()
  assert_eq(neg_pack.contours[0].edges.length(), 3)

  // Rotated elliptical arc (45 deg) across all 4 flag combinations
  for flags in ["0 0", "0 1", "1 0", "1 1"] {
    let d = "M0 0 A10 5 45 \{flags} 12 4 L0 10 Z"
    assert_true(@svg.parse_svg_path(d) is Ok(_))
  }

  // Comment-only or empty SVG rejected cleanly
  assert_true(
    @svg.parse_svg_document("<svg><!-- <path d=\"M0 0 H10 V10 Z\"/> --></svg>")
    is Err(InvalidSvg(_)),
  )
}
