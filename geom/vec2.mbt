///|
/// 2D Euclidean vector / point in double precision.
#derive(Eq, Debug)
pub(all) struct Vec2 {
  x : Double
  y : Double
}

///|
/// Creates a 2D vector `(x, y)`.
pub fn Vec2::new(x : Double, y : Double) -> Vec2 {
  { x, y, }
}

///|
/// Returns the zero vector `(0.0, 0.0)`.
pub fn Vec2::zero() -> Vec2 {
  { x: 0.0, y: 0.0, }
}

///|
/// Returns `true` if `v` is neither `NaN` nor infinite.
pub fn is_finite_double(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
/// Returns `true` if both `x` and `y` coordinates are finite.
pub fn Vec2::is_finite(self : Vec2) -> Bool {
  is_finite_double(self.x) && is_finite_double(self.y)
}

///|
/// Component-wise vector addition (`self + other`).
pub fn Vec2::add(self : Vec2, other : Vec2) -> Vec2 {
  { x: self.x + other.x, y: self.y + other.y, }
}

///|
/// Component-wise vector subtraction (`self - other`).
pub fn Vec2::sub(self : Vec2, other : Vec2) -> Vec2 {
  { x: self.x - other.x, y: self.y - other.y, }
}

///|
/// Scales both coordinates by scalar `s`.
pub fn Vec2::scale(self : Vec2, s : Double) -> Vec2 {
  { x: self.x * s, y: self.y * s, }
}

///|
/// Returns the negated vector `(-x, -y)`.
pub fn Vec2::neg(self : Vec2) -> Vec2 {
  { x: -self.x, y: -self.y, }
}

///|
/// Returns the 2D dot product `self.x * other.x + self.y * other.y`.
pub fn Vec2::dot(self : Vec2, other : Vec2) -> Double {
  self.x * other.x + self.y * other.y
}

///|
/// 2D scalar cross product (z-component): self.x * other.y - self.y * other.x.
pub fn Vec2::cross(self : Vec2, other : Vec2) -> Double {
  self.x * other.y - self.y * other.x
}

///|
/// Returns the squared Euclidean length `x*x + y*y`.
pub fn Vec2::length_sq(self : Vec2) -> Double {
  self.x * self.x + self.y * self.y
}

///|
/// Returns the Euclidean length `sqrt(x*x + y*y)`.
pub fn Vec2::length(self : Vec2) -> Double {
  self.length_sq().sqrt()
}

///|
/// Returns the Euclidean distance between `self` and `other`.
pub fn Vec2::distance_to(self : Vec2, other : Vec2) -> Double {
  self.sub(other).length()
}

///|
/// Normalize vector. If length is zero, returns (0, 0) when `allow_zero` is true,
/// or (0, 1) otherwise (matching msdfgen fallback convention).
pub fn Vec2::normalize(self : Vec2, allow_zero~ : Bool = false) -> Vec2 {
  let len = self.length()
  if len > 0.0 {
    { x: self.x / len, y: self.y / len, }
  } else if allow_zero {
    Vec2::zero()
  } else {
    { x: 0.0, y: 1.0, }
  }
}

///|
/// Linearly interpolates from `self` (`t = 0`) to `other` (`t = 1`).
pub fn Vec2::lerp(self : Vec2, other : Vec2, t : Double) -> Vec2 {
  { x: self.x + (other.x - self.x) * t, y: self.y + (other.y - self.y) * t, }
}

///|
/// Axis-aligned bounding box.
#derive(Eq, Debug)
pub(all) struct Bounds {
  left : Double
  bottom : Double
  right : Double
  top : Double
}

///|
/// Constructs an axis-aligned bounding box from `(left, bottom, right, top)`.
pub fn Bounds::new(
  left : Double,
  bottom : Double,
  right : Double,
  top : Double,
) -> Bounds {
  { left, bottom, right, top, }
}

///|
/// Returns the horizontal extent `right - left`.
pub fn Bounds::width(self : Bounds) -> Double {
  self.right - self.left
}

///|
/// Returns the vertical extent `top - bottom`.
pub fn Bounds::height(self : Bounds) -> Double {
  self.top - self.bottom
}

///|
/// Expands this bounding box to include point `p`.
pub fn Bounds::include_point(self : Bounds, p : Vec2) -> Bounds {
  {
    left: if p.x < self.left {
      p.x
    } else {
      self.left
    },
    bottom: if p.y < self.bottom {
      p.y
    } else {
      self.bottom
    },
    right: if p.x > self.right {
      p.x
    } else {
      self.right
    },
    top: if p.y > self.top {
      p.y
    } else {
      self.top
    },
  }
}

///|
/// Returns the smallest bounding box enclosing both `self` and `other`.
pub fn Bounds::union(self : Bounds, other : Bounds) -> Bounds {
  {
    left: if other.left < self.left {
      other.left
    } else {
      self.left
    },
    bottom: if other.bottom < self.bottom {
      other.bottom
    } else {
      self.bottom
    },
    right: if other.right > self.right {
      other.right
    } else {
      self.right
    },
    top: if other.top > self.top {
      other.top
    } else {
      self.top
    },
  }
}

///|
/// Exact squared Euclidean distance from point `p` to this axis-aligned box
/// (`0.0` if `p` lies inside or on the boundary). Serves as a strict lower bound
/// for any edge contained inside this box.
pub fn Bounds::distance_sq_to(self : Bounds, p : Vec2) -> Double {
  let dx = if p.x < self.left {
    self.left - p.x
  } else if p.x > self.right {
    p.x - self.right
  } else {
    0.0
  }
  let dy = if p.y < self.bottom {
    self.bottom - p.y
  } else if p.y > self.top {
    p.y - self.top
  } else {
    0.0
  }
  dx * dx + dy * dy
}

///|
/// Signed distance with orthogonality tie-breaker.
/// Positive distance means inside a positively oriented (CCW, Y-up) shape;
/// negative means outside.
#derive(Eq, Debug)
pub(all) struct SignedDistance {
  distance : Double
  orthogonality : Double
}

///|
/// Returns an initial sentinel `SignedDistance` far outside (`-1e240`, orthogonality `0`).
pub fn SignedDistance::infinite() -> SignedDistance {
  { distance: -1.0e240, orthogonality: 0.0, }
}

///|
/// Constructs a `SignedDistance` from signed `distance` and `orthogonality`.
pub fn SignedDistance::new(
  distance : Double,
  orthogonality : Double,
) -> SignedDistance {
  { distance, orthogonality, }
}

///|
/// Returns true if `self` is strictly closer to the edge than `other`,
/// breaking distance ties in favor of higher orthogonality (|sin(theta)|).
pub fn SignedDistance::is_closer_than(
  self : SignedDistance,
  other : SignedDistance,
) -> Bool {
  let da = self.distance.abs()
  let db = other.distance.abs()
  let diff = (da - db).abs()
  let scale = if da > db { da } else { db }
  let tol = 1.0e-12 * (if scale > 1.0 { scale } else { 1.0 })
  if diff <= tol {
    self.orthogonality > other.orthogonality
  } else {
    da < db
  }
}

///|
/// Maps shape-space coordinates to bitmap pixel-space coordinates:
/// pixel = scale * (shape + translate).
#derive(Eq, Debug)
pub(all) struct Projection {
  scale : Vec2
  translate : Vec2
}

///|
/// Constructs an affine `Projection` with per-axis `scale` and `translate`.
pub fn Projection::new(scale : Vec2, translate : Vec2) -> Projection {
  { scale, translate, }
}

///|
/// Maps a shape-space coordinate `coord` into pixel space.
pub fn Projection::project(self : Projection, coord : Vec2) -> Vec2 {
  {
    x: self.scale.x * (coord.x + self.translate.x),
    y: self.scale.y * (coord.y + self.translate.y),
  }
}

///|
/// Maps a pixel-space coordinate `pixel` back into shape space.
pub fn Projection::unproject(self : Projection, pixel : Vec2) -> Vec2 {
  {
    x: pixel.x / self.scale.x - self.translate.x,
    y: pixel.y / self.scale.y - self.translate.y,
  }
}

///|
/// Computes a uniform-aspect projection that centers `bounds` inside a
/// `width x height` bitmap with `padding_px` margin on every side.
pub fn Projection::autoframe(
  bounds : Bounds,
  width : Int32,
  height : Int32,
  padding_px : Double,
) -> Projection {
  let w = width.to_double()
  let h = height.to_double()
  let avail_w = w - 2.0 * padding_px
  let avail_h = h - 2.0 * padding_px
  let bw = bounds.width()
  let bh = bounds.height()
  let s = if bw <= 0.0 && bh <= 0.0 {
    1.0
  } else if bw <= 0.0 {
    avail_h / bh
  } else if bh <= 0.0 {
    avail_w / bw
  } else {
    let sx = avail_w / bw
    let sy = avail_h / bh
    if sx < sy {
      sx
    } else {
      sy
    }
  }
  let safe_s = if s > 0.0 && is_finite_double(s) { s } else { 1.0 }
  let cx = 0.5 * (bounds.left + bounds.right)
  let cy = 0.5 * (bounds.bottom + bounds.top)
  let tx = 0.5 * w / safe_s - cx
  let ty = 0.5 * h / safe_s - cy
  { scale: { x: safe_s, y: safe_s, }, translate: { x: tx, y: ty, }, }
}

///|
/// Maps signed distance in shape space to normalized [0, 1] range:
/// 0.5 + distance / range_in_shape_units.
#derive(Eq, Debug)
pub(all) struct DistanceRange {
  lower : Double
  upper : Double
}

///|
/// Constructs a symmetric `DistanceRange` spanning `[-width/2, +width/2]`.
pub fn DistanceRange::symmetric(width : Double) -> DistanceRange {
  { lower: -0.5 * width, upper: 0.5 * width, }
}

///|
/// Converts a pixel-space range `px_range` and projection `scale` into a shape-space `DistanceRange`.
pub fn DistanceRange::from_px_range(
  px_range : Double,
  scale : Vec2,
) -> DistanceRange {
  let min_scale = if scale.x.abs() < scale.y.abs() {
    scale.x.abs()
  } else {
    scale.y.abs()
  }
  let width = if min_scale > 0.0 { px_range / min_scale } else { px_range }
  DistanceRange::symmetric(width)
}

///|
/// Maps shape-space signed `distance` linearly into `[0, 1]` with `0.5` on the exact boundary.
pub fn DistanceRange::map(self : DistanceRange, distance : Double) -> Double {
  let span = self.upper - self.lower
  if span == 0.0 {
    0.5
  } else {
    (distance - self.lower) / span
  }
}

///|
/// Returns the total width `upper - lower` of the distance range.
pub fn DistanceRange::width(self : DistanceRange) -> Double {
  self.upper - self.lower
}

///|
/// Clamps `v` into the closed interval `[lo, hi]`.
pub fn clamp(v : Double, lo : Double, hi : Double) -> Double {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
/// Returns the median of three floating-point values `(a, b, c)` — the core MSDF reconstruction operator.
pub fn median3(a : Double, b : Double, c : Double) -> Double {
  let max_ab = if a > b { a } else { b }
  let min_ab = if a < b { a } else { b }
  let min_hi = if max_ab < c { max_ab } else { c }
  if min_ab > min_hi {
    min_ab
  } else {
    min_hi
  }
}

///|
/// Returns `+1.0` for `v >= 0.0` and `-1.0` for `v < 0.0` (never zero).
pub fn sign_nonzero(v : Double) -> Double {
  if v >= 0.0 {
    1.0
  } else {
    -1.0
  }
}
