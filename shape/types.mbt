///|
/// RGB bitmask color assigned to contour edges for multi-channel distance fields.
#derive(Eq, Debug)
pub(all) enum EdgeColor {
  Black
  Red
  Green
  Yellow
  Blue
  Magenta
  Cyan
  White
}

///|
/// Converts an `EdgeColor` to its 3-bit RGB mask (`0..7`).
pub fn EdgeColor::to_bits(self : EdgeColor) -> Int32 {
  match self {
    Black => 0
    Red => 1
    Green => 2
    Yellow => 3
    Blue => 4
    Magenta => 5
    Cyan => 6
    White => 7
  }
}

///|
/// Converts the lower 3 bits of `bits` into an `EdgeColor`.
pub fn EdgeColor::from_bits(bits : Int32) -> EdgeColor {
  match bits & 7 {
    0 => Black
    1 => Red
    2 => Green
    3 => Yellow
    4 => Blue
    5 => Magenta
    6 => Cyan
    _ => White
  }
}

///|
/// Returns `true` if the Red channel bit is enabled.
pub fn EdgeColor::has_red(self : EdgeColor) -> Bool {
  (self.to_bits() & 1) != 0
}

///|
/// Returns `true` if the Green channel bit is enabled.
pub fn EdgeColor::has_green(self : EdgeColor) -> Bool {
  (self.to_bits() & 2) != 0
}

///|
/// Returns `true` if the Blue channel bit is enabled.
pub fn EdgeColor::has_blue(self : EdgeColor) -> Bool {
  (self.to_bits() & 4) != 0
}

///|
/// Bitwise RGB channel intersection (`self & other`).
pub fn EdgeColor::bit_and(self : EdgeColor, other : EdgeColor) -> EdgeColor {
  EdgeColor::from_bits(self.to_bits() & other.to_bits())
}

///|
/// Bitwise RGB channel union (`self | other`).
pub fn EdgeColor::bit_or(self : EdgeColor, other : EdgeColor) -> EdgeColor {
  EdgeColor::from_bits(self.to_bits() | other.to_bits())
}

///|
/// Bitwise RGB channel exclusive-or (`self ^ other`).
pub fn EdgeColor::bit_xor(self : EdgeColor, other : EdgeColor) -> EdgeColor {
  EdgeColor::from_bits(self.to_bits() ^ other.to_bits())
}

///|
/// Parametric edge segment forming a closed contour.
#derive(Eq, Debug)
pub(all) enum EdgeSegment {
  Linear(p0~ : @geom.Vec2, p1~ : @geom.Vec2, color~ : EdgeColor)
  Quadratic(
    p0~ : @geom.Vec2,
    p1~ : @geom.Vec2,
    p2~ : @geom.Vec2,
    color~ : EdgeColor,
  )
  Cubic(
    p0~ : @geom.Vec2,
    p1~ : @geom.Vec2,
    p2~ : @geom.Vec2,
    p3~ : @geom.Vec2,
    color~ : EdgeColor,
  )
}

///|
/// Constructs a linear edge segment from `p0` to `p1`.
pub fn EdgeSegment::linear(
  p0 : @geom.Vec2,
  p1 : @geom.Vec2,
  color~ : EdgeColor = White,
) -> EdgeSegment {
  Linear(p0~, p1~, color~)
}

///|
/// Constructs a quadratic Bézier edge segment with control points `(p0, p1, p2)`.
pub fn EdgeSegment::quadratic(
  p0 : @geom.Vec2,
  p1 : @geom.Vec2,
  p2 : @geom.Vec2,
  color~ : EdgeColor = White,
) -> EdgeSegment {
  Quadratic(p0~, p1~, p2~, color~)
}

///|
/// Constructs a cubic Bézier edge segment with control points `(p0, p1, p2, p3)`.
pub fn EdgeSegment::cubic(
  p0 : @geom.Vec2,
  p1 : @geom.Vec2,
  p2 : @geom.Vec2,
  p3 : @geom.Vec2,
  color~ : EdgeColor = White,
) -> EdgeSegment {
  Cubic(p0~, p1~, p2~, p3~, color~)
}

///|
/// Returns the `EdgeColor` assigned to this edge segment.
pub fn EdgeSegment::color(self : EdgeSegment) -> EdgeColor {
  match self {
    Linear(color~, ..) => color
    Quadratic(color~, ..) => color
    Cubic(color~, ..) => color
  }
}

///|
/// Returns a copy of this edge segment with its color replaced by `color`.
pub fn EdgeSegment::with_color(
  self : EdgeSegment,
  color : EdgeColor,
) -> EdgeSegment {
  match self {
    Linear(p0~, p1~, ..) => Linear(p0~, p1~, color~)
    Quadratic(p0~, p1~, p2~, ..) => Quadratic(p0~, p1~, p2~, color~)
    Cubic(p0~, p1~, p2~, p3~, ..) => Cubic(p0~, p1~, p2~, p3~, color~)
  }
}

///|
/// Returns the start endpoint `point(0.0)` of this segment.
pub fn EdgeSegment::start_point(self : EdgeSegment) -> @geom.Vec2 {
  match self {
    Linear(p0~, ..) => p0
    Quadratic(p0~, ..) => p0
    Cubic(p0~, ..) => p0
  }
}

///|
/// Returns the end endpoint `point(1.0)` of this segment.
pub fn EdgeSegment::end_point(self : EdgeSegment) -> @geom.Vec2 {
  match self {
    Linear(p1~, ..) => p1
    Quadratic(p2~, ..) => p2
    Cubic(p3~, ..) => p3
  }
}

///|
/// Returns `true` if all control points of this segment have finite coordinates.
pub fn EdgeSegment::is_finite(self : EdgeSegment) -> Bool {
  match self {
    Linear(p0~, p1~, ..) => p0.is_finite() && p1.is_finite()
    Quadratic(p0~, p1~, p2~, ..) =>
      p0.is_finite() && p1.is_finite() && p2.is_finite()
    Cubic(p0~, p1~, p2~, p3~, ..) =>
      p0.is_finite() && p1.is_finite() && p2.is_finite() && p3.is_finite()
  }
}

///|
/// Returns `true` if all control points coincide within `1e-12` (zero-length degenerate edge).
pub fn EdgeSegment::is_degenerate(self : EdgeSegment) -> Bool {
  let eps = 1.0e-12
  match self {
    Linear(p0~, p1~, ..) => p0.distance_to(p1) <= eps
    Quadratic(p0~, p1~, p2~, ..) =>
      p0.distance_to(p1) <= eps && p1.distance_to(p2) <= eps
    Cubic(p0~, p1~, p2~, p3~, ..) =>
      p0.distance_to(p1) <= eps &&
      p1.distance_to(p2) <= eps &&
      p2.distance_to(p3) <= eps
  }
}

///|
/// Evaluates the parametric point at `t` in `[0, 1]`.
pub fn EdgeSegment::point(self : EdgeSegment, t : Double) -> @geom.Vec2 {
  match self {
    Linear(p0~, p1~, ..) => @geom.eval_linear(p0, p1, t)
    Quadratic(p0~, p1~, p2~, ..) => @geom.eval_quadratic(p0, p1, p2, t)
    Cubic(p0~, p1~, p2~, p3~, ..) => @geom.eval_cubic(p0, p1, p2, p3, t)
  }
}

///|
/// Evaluates the tangent direction vector at `t` in `[0, 1]`.
pub fn EdgeSegment::direction(self : EdgeSegment, t : Double) -> @geom.Vec2 {
  match self {
    Linear(p0~, p1~, ..) => p1.sub(p0)
    Quadratic(p0~, p1~, p2~, ..) => @geom.quadratic_tangent_at(p0, p1, p2, t)
    Cubic(p0~, p1~, p2~, p3~, ..) => @geom.cubic_tangent_at(p0, p1, p2, p3, t)
  }
}

///|
/// Returns this edge segment reversed (`t -> 1 - t`), preserving its color.
pub fn EdgeSegment::reverse(self : EdgeSegment) -> EdgeSegment {
  match self {
    Linear(p0~, p1~, color~) => Linear(p0=p1, p1=p0, color~)
    Quadratic(p0~, p1~, p2~, color~) => Quadratic(p0=p2, p1~, p2=p0, color~)
    Cubic(p0~, p1~, p2~, p3~, color~) =>
      Cubic(p0=p3, p1=p2, p2=p1, p3=p0, color~)
  }
}

///|
/// Computes the exact signed distance and orthogonality from `origin` to this edge.
pub fn EdgeSegment::signed_distance(
  self : EdgeSegment,
  origin : @geom.Vec2,
) -> @geom.CurveDistanceResult {
  match self {
    Linear(p0~, p1~, ..) => @geom.linear_signed_distance(p0, p1, origin)
    Quadratic(p0~, p1~, p2~, ..) =>
      @geom.quadratic_signed_distance(p0, p1, p2, origin)
    Cubic(p0~, p1~, p2~, p3~, ..) =>
      @geom.cubic_signed_distance(p0, p1, p2, p3, origin)
  }
}

///|
/// Computes the extended-tangent pseudo-distance from `origin` given its `signed_distance` result `res`.
pub fn EdgeSegment::pseudo_distance(
  self : EdgeSegment,
  origin : @geom.Vec2,
  res : @geom.CurveDistanceResult,
) -> Double {
  @geom.to_pseudo_distance(
    res,
    origin,
    self.start_point(),
    self.direction(0.0),
    self.end_point(),
    self.direction(1.0),
  )
}

///|
/// Exact tight bounding box of the segment (solving derivative roots for curves).
pub fn EdgeSegment::bounds(self : EdgeSegment) -> @geom.Bounds {
  let s = self.start_point()
  let e = self.end_point()
  let mut b = @geom.Bounds::new(s.x, s.y, s.x, s.y).include_point(e)
  match self {
    Linear(..) => b
    Quadratic(p0~, p1~, p2~, ..) => {
      // B'(t) = 2*((p1 - p0) + t*(p2 - 2*p1 + p0)) = 0
      let dx_num = p0.x - p1.x
      let dx_den = p0.x - 2.0 * p1.x + p2.x
      if dx_den != 0.0 {
        let tx = dx_num / dx_den
        if tx > 0.0 && tx < 1.0 {
          b = b.include_point(self.point(tx))
        }
      }
      let dy_num = p0.y - p1.y
      let dy_den = p0.y - 2.0 * p1.y + p2.y
      if dy_den != 0.0 {
        let ty = dy_num / dy_den
        if ty > 0.0 && ty < 1.0 {
          b = b.include_point(self.point(ty))
        }
      }
      b
    }
    Cubic(p0~, p1~, p2~, p3~, ..) => {
      // B'(t)/3 = a*t^2 + 2*b*t + c = 0
      let ax = -p0.x + 3.0 * p1.x - 3.0 * p2.x + p3.x
      let bx = 2.0 * (p0.x - 2.0 * p1.x + p2.x)
      let cx = p1.x - p0.x
      for tx in @geom.solve_quadratic(ax, bx, cx) {
        if tx > 0.0 && tx < 1.0 {
          b = b.include_point(self.point(tx))
        }
      }
      let ay = -p0.y + 3.0 * p1.y - 3.0 * p2.y + p3.y
      let by = 2.0 * (p0.y - 2.0 * p1.y + p2.y)
      let cy = p1.y - p0.y
      for ty in @geom.solve_quadratic(ay, by, cy) {
        if ty > 0.0 && ty < 1.0 {
          b = b.include_point(self.point(ty))
        }
      }
      b
    }
  }
}

///|
/// Splits an edge into three exact sub-segments at t = 1/3 and t = 2/3.
/// Used by edge coloring for single-edge (tear-drop) and two-edge contours.
pub fn EdgeSegment::split_in_thirds(
  self : EdgeSegment,
) -> (EdgeSegment, EdgeSegment, EdgeSegment) {
  let c = self.color()
  match self {
    Linear(p0~, p1~, ..) => {
      let q1 = p0.lerp(p1, 1.0 / 3.0)
      let q2 = p0.lerp(p1, 2.0 / 3.0)
      (
        Linear(p0~, p1=q1, color=c),
        Linear(p0=q1, p1=q2, color=c),
        Linear(p0=q2, p1~, color=c),
      )
    }
    Quadratic(p0~, p1~, p2~, ..) => {
      let a1 = p0.lerp(p1, 1.0 / 3.0)
      let p13 = @geom.eval_quadratic(p0, p1, p2, 1.0 / 3.0)
      let b1 = p0.lerp(p1, 5.0 / 9.0).lerp(p1.lerp(p2, 4.0 / 9.0), 0.5)
      let p23 = @geom.eval_quadratic(p0, p1, p2, 2.0 / 3.0)
      let c1 = p1.lerp(p2, 2.0 / 3.0)
      (
        Quadratic(p0~, p1=a1, p2=p13, color=c),
        Quadratic(p0=p13, p1=b1, p2=p23, color=c),
        Quadratic(p0=p23, p1=c1, p2~, color=c),
      )
    }
    Cubic(p0~, p1~, p2~, p3~, ..) => {
      // Exact de Casteljau split at 1/3, then split right piece at 1/2
      let (left, rem) = split_cubic_at(p0, p1, p2, p3, 1.0 / 3.0, c)
      match rem {
        Cubic(p0=r0, p1=r1, p2=r2, p3=r3, ..) => {
          let (mid, right) = split_cubic_at(r0, r1, r2, r3, 0.5, c)
          (left, mid, right)
        }
        _ => (left, rem, rem)
      }
    }
  }
}

///|
fn split_cubic_at(
  p0 : @geom.Vec2,
  p1 : @geom.Vec2,
  p2 : @geom.Vec2,
  p3 : @geom.Vec2,
  t : Double,
  color : EdgeColor,
) -> (EdgeSegment, EdgeSegment) {
  let q0 = p0.lerp(p1, t)
  let q1 = p1.lerp(p2, t)
  let q2 = p2.lerp(p3, t)
  let r0 = q0.lerp(q1, t)
  let r1 = q1.lerp(q2, t)
  let s = r0.lerp(r1, t)
  (
    Cubic(p0~, p1=q0, p2=r0, p3=s, color~),
    Cubic(p0=s, p1=r1, p2=q2, p3~, color~),
  )
}

///|
/// Exact signed area contribution of one edge via Green's theorem:
/// 2 * Area = integral (x dy - y dx).
fn edge_double_signed_area(edge : EdgeSegment) -> Double {
  match edge {
    Linear(p0~, p1~, ..) => p0.x * p1.y - p1.x * p0.y
    Quadratic(p0~, p1~, p2~, ..) =>
      // Exact rational integral for quadratic Bézier:
      // 2*A = (2/3)*(p0 x p1 + p1 x p2) + (1/3)*(p0 x p2)
      (2.0 * (p0.cross(p1) + p1.cross(p2)) + p0.cross(p2)) / 3.0
    Cubic(p0~, p1~, p2~, p3~, ..) =>
      // Exact rational integral for cubic Bézier (denominator 10):
      // 2*A = (6*(p0 x p1) + 3*(p0 x p2) + (p0 x p3) + 3*(p1 x p2) + 3*(p1 x p3) + 6*(p2 x p3)) / 10
      (
        6.0 * p0.cross(p1) +
        3.0 * p0.cross(p2) +
        p0.cross(p3) +
        3.0 * p1.cross(p2) +
        3.0 * p1.cross(p3) +
        6.0 * p2.cross(p3)
      ) /
      10.0
  }
}

///|
/// Horizontal scanline crossing record: x-coordinate and crossing direction (+1 up, -1 down).
#derive(Eq, Debug)
pub(all) struct ScanlineCrossing {
  x : Double
  direction : Int32
}

///|
fn solve_y_monotone(
  edge : EdgeSegment,
  ta : Double,
  tb : Double,
  ya : Double,
  yb : Double,
  target_y : Double,
) -> Double {
  let mut lo = ta
  let mut hi = tb
  let increasing = yb > ya
  for _i = 0; _i < 54; _i = _i + 1 {
    let mid = 0.5 * (lo + hi)
    let ym = edge.point(mid).y
    if ym == target_y {
      return mid
    }
    if increasing {
      if ym < target_y {
        lo = mid
      } else {
        hi = mid
      }
    } else if ym > target_y {
      lo = mid
    } else {
      hi = mid
    }
  }
  0.5 * (lo + hi)
}

///|
/// Exact half-open horizontal scanline intersections at y = target_y.
/// Splits curves at Y-extrema into strictly Y-monotonic pieces so shared vertices
/// and horizontal tangents are never double-counted.
pub fn EdgeSegment::scanline_intersections(
  self : EdgeSegment,
  target_y : Double,
) -> Array[ScanlineCrossing] {
  let out : Array[ScanlineCrossing] = []
  match self {
    Linear(p0~, p1~, ..) => {
      if p0.y <= target_y && p1.y > target_y {
        let t = (target_y - p0.y) / (p1.y - p0.y)
        out.push({ x: p0.x + t * (p1.x - p0.x), direction: 1, })
      } else if p1.y <= target_y && p0.y > target_y {
        let t = (target_y - p0.y) / (p1.y - p0.y)
        out.push({ x: p0.x + t * (p1.x - p0.x), direction: -1, })
      }
      out
    }
    Quadratic(p0~, p1~, p2~, ..) => {
      let splits : Array[Double] = [0.0]
      let den = p0.y - 2.0 * p1.y + p2.y
      if den != 0.0 {
        let ty = (p0.y - p1.y) / den
        if ty > 0.0 && ty < 1.0 {
          splits.push(ty)
        }
      }
      splits.push(1.0)
      for i = 0; i + 1 < splits.length(); i = i + 1 {
        let ta = splits[i]
        let tb = splits[i + 1]
        let ya = self.point(ta).y
        let yb = self.point(tb).y
        if ya <= target_y && yb > target_y {
          let t = solve_y_monotone(self, ta, tb, ya, yb, target_y)
          out.push({ x: self.point(t).x, direction: 1, })
        } else if yb <= target_y && ya > target_y {
          let t = solve_y_monotone(self, ta, tb, ya, yb, target_y)
          out.push({ x: self.point(t).x, direction: -1, })
        }
      }
      out
    }
    Cubic(p0~, p1~, p2~, p3~, ..) => {
      let splits : Array[Double] = [0.0]
      let ay = -p0.y + 3.0 * p1.y - 3.0 * p2.y + p3.y
      let by = 2.0 * (p0.y - 2.0 * p1.y + p2.y)
      let cy = p1.y - p0.y
      let y_roots : Array[Double] = []
      for r in @geom.solve_quadratic(ay, by, cy) {
        if r > 0.0 && r < 1.0 {
          y_roots.push(r)
        }
      }
      if y_roots.length() == 2 && y_roots[0] > y_roots[1] {
        let tmp = y_roots[0]
        y_roots[0] = y_roots[1]
        y_roots[1] = tmp
      }
      for r in y_roots {
        splits.push(r)
      }
      splits.push(1.0)
      for i = 0; i + 1 < splits.length(); i = i + 1 {
        let ta = splits[i]
        let tb = splits[i + 1]
        let ya = self.point(ta).y
        let yb = self.point(tb).y
        if ya <= target_y && yb > target_y {
          let t = solve_y_monotone(self, ta, tb, ya, yb, target_y)
          out.push({ x: self.point(t).x, direction: 1, })
        } else if yb <= target_y && ya > target_y {
          let t = solve_y_monotone(self, ta, tb, ya, yb, target_y)
          out.push({ x: self.point(t).x, direction: -1, })
        }
      }
      out
    }
  }
}

///|
/// Closed contour composed of ordered edge segments.
#derive(Eq, Debug)
pub(all) struct Contour {
  edges : Array[EdgeSegment]
}

///|
/// Constructs a `Contour` from an ordered array of edge segments.
pub fn Contour::new(edges : Array[EdgeSegment]) -> Contour {
  { edges, }
}

///|
/// Exact signed area of the contour (positive for CCW in Y-up coordinates).
pub fn Contour::signed_area(self : Contour) -> Double {
  let mut sum2 = 0.0
  for e in self.edges {
    sum2 += edge_double_signed_area(e)
  }
  0.5 * sum2
}

///|
/// Returns +1 for positively oriented (CCW), -1 for negatively oriented (CW), 0 if zero area.
pub fn Contour::winding(self : Contour) -> Int32 {
  let a = self.signed_area()
  if a > 1.0e-12 {
    1
  } else if a < -1.0e-12 {
    -1
  } else {
    0
  }
}

///|
/// Reverses contour traversal order and every edge direction (flipping winding sign).
pub fn Contour::reverse(self : Contour) -> Contour {
  let n = self.edges.length()
  let rev : Array[EdgeSegment] = Array(capacity=n)
  for i = n - 1; i >= 0; i = i - 1 {
    rev.push(self.edges[i].reverse())
  }
  { edges: rev, }
}

///|
/// Computes the exact tight bounding box of all edges in this contour, or `None` if empty.
pub fn Contour::bounds(self : Contour) -> @geom.Bounds? {
  if self.edges.is_empty() {
    return None
  }
  let mut acc = self.edges[0].bounds()
  for i = 1; i < self.edges.length(); i = i + 1 {
    acc = acc.union(self.edges[i].bounds())
  }
  Some(acc)
}

///|
/// Fill rule used for scanline winding classification and sign correction.
#derive(Eq, Debug)
pub(all) enum FillRule {
  NonZero
  EvenOdd
}

///|
/// Vector shape composed of zero or more closed contours.
#derive(Eq, Debug)
pub(all) struct Shape {
  contours : Array[Contour]
  y_axis_up : Bool
}

///|
/// Constructs a `Shape` from closed `contours` and coordinate orientation flag `y_axis_up`.
pub fn Shape::new(contours : Array[Contour], y_axis_up~ : Bool = true) -> Shape {
  { contours, y_axis_up, }
}

///|
/// Returns the total number of edge segments across all contours.
pub fn Shape::edge_count(self : Shape) -> Int32 {
  let mut n = 0
  for c in self.contours {
    n += c.edges.length()
  }
  n
}

///|
/// Validates finiteness, non-emptiness, and resource budgets.
pub fn Shape::validate(
  self : Shape,
  limits~ : ResourceLimits = ResourceLimits::default(),
) -> Result[Unit, MsdfError] {
  match limits.validate() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if self.contours.length() > limits.max_contours {
    return Err(
      BudgetExceeded(
        "contour count \{self.contours.length()} exceeds max_contours (\{limits.max_contours})",
      ),
    )
  }
  let mut total_edges = 0
  for c in self.contours {
    total_edges += c.edges.length()
    if total_edges > limits.max_edges {
      return Err(
        BudgetExceeded("edge count exceeds max_edges (\{limits.max_edges})"),
      )
    }
    for e in c.edges {
      if !e.is_finite() {
        return Err(NonFiniteValue("edge contains NaN or Infinity coordinate"))
      }
    }
  }
  if total_edges == 0 {
    return Err(EmptyShape)
  }
  Ok(())
}

///|
/// Drops zero-length degenerate edges and empty contours, preserving valid geometry.
pub fn Shape::normalize(self : Shape) -> Shape {
  let clean_contours : Array[Contour] = []
  for c in self.contours {
    let clean_edges : Array[EdgeSegment] = []
    for e in c.edges {
      if !e.is_degenerate() {
        clean_edges.push(e)
      }
    }
    if !clean_edges.is_empty() {
      clean_contours.push({ edges: clean_edges, })
    }
  }
  { contours: clean_contours, y_axis_up: self.y_axis_up, }
}

///|
/// Flips all Y coordinates around `mirror_y` (y' = mirror_y - y) and reverses
/// edge winding so positive-area semantics are preserved in the flipped frame.
pub fn Shape::flip_y(self : Shape, mirror_y~ : Double = 0.0) -> Shape {
  let map_pt = fn(p : @geom.Vec2) -> @geom.Vec2 {
    @geom.Vec2::new(p.x, mirror_y - p.y)
  }
  let out_contours : Array[Contour] = []
  for c in self.contours {
    let mapped : Array[EdgeSegment] = []
    for e in c.edges {
      let ne = match e {
        Linear(p0~, p1~, color~) => Linear(p0=map_pt(p0), p1=map_pt(p1), color~)
        Quadratic(p0~, p1~, p2~, color~) =>
          Quadratic(p0=map_pt(p0), p1=map_pt(p1), p2=map_pt(p2), color~)
        Cubic(p0~, p1~, p2~, p3~, color~) =>
          Cubic(
            p0=map_pt(p0),
            p1=map_pt(p1),
            p2=map_pt(p2),
            p3=map_pt(p3),
            color~,
          )
      }
      mapped.push(ne)
    }
    // Reflection reverses orientation; reverse contour to restore consistent winding
    out_contours.push(Contour::new(mapped).reverse())
  }
  { contours: out_contours, y_axis_up: !self.y_axis_up, }
}

///|
/// Computes the exact tight bounding box enclosing all contours, or `None` if empty.
pub fn Shape::bounds(self : Shape) -> @geom.Bounds? {
  let mut acc : @geom.Bounds? = None
  for c in self.contours {
    match c.bounds() {
      None => ()
      Some(cb) =>
        acc = match acc {
          None => Some(cb)
          Some(prev) => Some(prev.union(cb))
        }
    }
  }
  acc
}

///|
/// Computes all horizontal scanline crossings at `y`, sorted ascending by x.
pub fn Shape::scanline_crossings(
  self : Shape,
  y : Double,
) -> Array[ScanlineCrossing] {
  let crossings : Array[ScanlineCrossing] = []
  for c in self.contours {
    for e in c.edges {
      for cr in e.scanline_intersections(y) {
        crossings.push(cr)
      }
    }
  }
  crossings.sort_by(fn(a, b) {
    if a.x < b.x {
      -1
    } else if a.x > b.x {
      1
    } else {
      0
    }
  })
  crossings
}

///|
/// Evaluates the exact scanline winding number at point `p`.
pub fn Shape::winding_at(self : Shape, p : @geom.Vec2) -> Int32 {
  let crossings = self.scanline_crossings(p.y)
  let mut w = 0
  for cr in crossings {
    if cr.x < p.x {
      w += cr.direction
    } else {
      break
    }
  }
  w
}

///|
/// Classifies whether `p` is inside the shape under `fill_rule`.
pub fn Shape::contains_point(
  self : Shape,
  p : @geom.Vec2,
  fill_rule~ : FillRule = NonZero,
) -> Bool {
  let w = self.winding_at(p)
  match fill_rule {
    NonZero => w != 0
    EvenOdd => (w & 1) != 0
  }
}

///|
/// Orients contours using containment parity so outer contours are CCW (+1)
/// and first-level holes are CW (-1), matching standard MSDF sign conventions.
pub fn Shape::orient_contours(self : Shape) -> Shape {
  let n = self.contours.length()
  if n == 0 {
    return self
  }
  let out : Array[Contour] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    let ci = self.contours[i]
    if ci.edges.is_empty() {
      continue
    }
    // Sample an interior test point on edge 0 of contour i
    let sample = ci.edges[0].point(0.5)
    let mut depth = 0
    for j = 0; j < n; j = j + 1 {
      if i == j {
        continue
      }
      let cj = self.contours[j]
      let mut w = 0
      for e in cj.edges {
        for cr in e.scanline_intersections(sample.y) {
          if cr.x < sample.x {
            w += cr.direction
          }
        }
      }
      if w != 0 {
        depth += 1
      }
    }
    let desired_winding = if (depth & 1) == 0 { 1 } else { -1 }
    let actual = ci.winding()
    if actual != 0 && actual != desired_winding {
      out.push(ci.reverse())
    } else {
      out.push(ci)
    }
  }
  { contours: out, y_axis_up: self.y_axis_up, }
}

///|
/// Ergonomic programmatic builder for constructing vector shapes without file I/O.
pub struct ShapeBuilder {
  contours : Array[Contour]
  mut current : Array[EdgeSegment]
  mut start : @geom.Vec2?
  mut cursor : @geom.Vec2?
  mut has_error : MsdfError?
  limits : ResourceLimits
  mut total_edges : Int32
}

///|
/// Creates a new `ShapeBuilder` enforcing `limits`.
pub fn ShapeBuilder::new(
  limits~ : ResourceLimits = ResourceLimits::default(),
) -> ShapeBuilder {
  {
    contours: [],
    current: [],
    start: None,
    cursor: None,
    has_error: None,
    limits,
    total_edges: 0,
  }
}

///|
fn ShapeBuilder::record_edge(self : ShapeBuilder, edge : EdgeSegment) -> Unit {
  if self.has_error is Some(_) {
    return
  }
  if !edge.is_finite() {
    self.has_error = Some(
      NonFiniteValue("ShapeBuilder received non-finite coordinate"),
    )
    return
  }
  if self.total_edges + 1 > self.limits.max_edges {
    self.has_error = Some(
      BudgetExceeded("ShapeBuilder edge count exceeds max_edges"),
    )
    return
  }
  if !edge.is_degenerate() {
    self.current.push(edge)
    self.total_edges += 1
  }
}

///|
fn ShapeBuilder::finish_open_contour(self : ShapeBuilder) -> Unit {
  if self.current.is_empty() {
    return
  }
  match (self.cursor, self.start) {
    (Some(cur), Some(st)) =>
      if cur.distance_to(st) > 1.0e-9 {
        self.record_edge(EdgeSegment::linear(cur, st))
      }
    _ => ()
  }
  if self.contours.length() + 1 > self.limits.max_contours {
    self.has_error = Some(
      BudgetExceeded("ShapeBuilder contour count exceeds max_contours"),
    )
    return
  }
  if !self.current.is_empty() {
    self.contours.push(Contour::new(self.current))
    self.current = []
  }
}

///|
/// Starts a new subpath at `(x, y)`, auto-closing any open contour.
pub fn ShapeBuilder::move_to(
  self : ShapeBuilder,
  x : Double,
  y : Double,
) -> ShapeBuilder {
  self.finish_open_contour()
  let p = @geom.Vec2::new(x, y)
  if !p.is_finite() {
    self.has_error = Some(NonFiniteValue("move_to received non-finite coord"))
  } else {
    self.start = Some(p)
    self.cursor = Some(p)
  }
  self
}

///|
/// Appends a linear segment from the current cursor to `(x, y)`.
pub fn ShapeBuilder::line_to(
  self : ShapeBuilder,
  x : Double,
  y : Double,
) -> ShapeBuilder {
  let p1 = @geom.Vec2::new(x, y)
  match self.cursor {
    None => {
      self.start = Some(p1)
      self.cursor = Some(p1)
    }
    Some(p0) => {
      self.record_edge(EdgeSegment::linear(p0, p1))
      self.cursor = Some(p1)
    }
  }
  self
}

///|
/// Appends a quadratic Bézier segment with control point `(cx, cy)` and endpoint `(x, y)`.
pub fn ShapeBuilder::quad_to(
  self : ShapeBuilder,
  cx : Double,
  cy : Double,
  x : Double,
  y : Double,
) -> ShapeBuilder {
  let p1 = @geom.Vec2::new(cx, cy)
  let p2 = @geom.Vec2::new(x, y)
  match self.cursor {
    None =>
      self.has_error = Some(InvalidConfig("quad_to called before move_to"))
    Some(p0) => {
      self.record_edge(EdgeSegment::quadratic(p0, p1, p2))
      self.cursor = Some(p2)
    }
  }
  self
}

///|
/// Appends a cubic Bézier segment with control points `(c1x, c1y)`, `(c2x, c2y)` and endpoint `(x, y)`.
pub fn ShapeBuilder::cubic_to(
  self : ShapeBuilder,
  c1x : Double,
  c1y : Double,
  c2x : Double,
  c2y : Double,
  x : Double,
  y : Double,
) -> ShapeBuilder {
  let p1 = @geom.Vec2::new(c1x, c1y)
  let p2 = @geom.Vec2::new(c2x, c2y)
  let p3 = @geom.Vec2::new(x, y)
  match self.cursor {
    None =>
      self.has_error = Some(InvalidConfig("cubic_to called before move_to"))
    Some(p0) => {
      self.record_edge(EdgeSegment::cubic(p0, p1, p2, p3))
      self.cursor = Some(p3)
    }
  }
  self
}

///|
/// Explicitly closes the current contour back to its starting point.
pub fn ShapeBuilder::close(self : ShapeBuilder) -> ShapeBuilder {
  self.finish_open_contour()
  self.cursor = self.start
  self
}

///|
/// Finalizes, normalizes, and validates the constructed `Shape`.
pub fn ShapeBuilder::build(
  self : ShapeBuilder,
  y_axis_up~ : Bool = true,
) -> Result[Shape, MsdfError] {
  self.finish_open_contour()
  match self.has_error {
    Some(e) => Err(e)
    None => {
      let s = Shape::new(self.contours, y_axis_up~).normalize()
      match s.validate(limits=self.limits) {
        Err(e) => Err(e)
        Ok(_) => Ok(s)
      }
    }
  }
}
