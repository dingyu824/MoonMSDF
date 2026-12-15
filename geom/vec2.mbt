///|
/// 2D Euclidean vector / point in double precision.
pub(all) struct Vec2 {
  x : Double
  y : Double
} derive(Eq, Debug)

///|
pub fn Vec2::new(x : Double, y : Double) -> Vec2 {
  { x, y, }
}

///|
pub fn Vec2::zero() -> Vec2 {
  { x: 0.0, y: 0.0, }
}

///|
pub fn is_finite_double(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
pub fn Vec2::is_finite(self : Vec2) -> Bool {
  is_finite_double(self.x) && is_finite_double(self.y)
}

///|
pub fn Vec2::add(self : Vec2, other : Vec2) -> Vec2 {
  { x: self.x + other.x, y: self.y + other.y, }
}

///|
pub fn Vec2::sub(self : Vec2, other : Vec2) -> Vec2 {
  { x: self.x - other.x, y: self.y - other.y, }
}

///|
pub fn Vec2::scale(self : Vec2, s : Double) -> Vec2 {
  { x: self.x * s, y: self.y * s, }
}

///|
pub fn Vec2::neg(self : Vec2) -> Vec2 {
  { x: -self.x, y: -self.y, }
}

///|
pub fn Vec2::dot(self : Vec2, other : Vec2) -> Double {
  self.x * other.x + self.y * other.y
}

///|
/// 2D scalar cross product (z-component): self.x * other.y - self.y * other.x.
pub fn Vec2::cross(self : Vec2, other : Vec2) -> Double {
  self.x * other.y - self.y * other.x
}

///|
pub fn Vec2::length_sq(self : Vec2) -> Double {
  self.x * self.x + self.y * self.y
}

///|
pub fn Vec2::length(self : Vec2) -> Double {
  self.length_sq().sqrt()
}

///|
pub fn Vec2::distance_to(self : Vec2, other : Vec2) -> Double {
  self.sub(other).length()
}

///|
/// Normalize vector. If length is zero, returns (0, 0) when `allow_zero` is true,
/// or (0, 1) otherwise (matching msdfgen fallback convention).
pub fn Vec2::normalize(self : Vec2, allow_zero? : Bool = false) -> Vec2 {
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
pub fn Vec2::lerp(self : Vec2, other : Vec2, t : Double) -> Vec2 {
  { x: self.x + (other.x - self.x) * t, y: self.y + (other.y - self.y) * t, }
}

///|
/// Axis-aligned bounding box.
pub(all) struct Bounds {
  left : Double
  bottom : Double
  right : Double
  top : Double
} derive(Eq, Debug)

///|
pub fn Bounds::new(
  left : Double,
  bottom : Double,
  right : Double,
  top : Double,
) -> Bounds {
  { left, bottom, right, top, }
}

///|
pub fn Bounds::width(self : Bounds) -> Double {
  self.right - self.left
}

///|
pub fn Bounds::height(self : Bounds) -> Double {
  self.top - self.bottom
}

///|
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
pub(all) struct SignedDistance {
  distance : Double
  orthogonality : Double
} derive(Eq, Debug)

///|
pub fn SignedDistance::infinite() -> SignedDistance {
  { distance: -1.0e240, orthogonality: 0.0, }
}

///|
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
pub(all) struct Projection {
  scale : Vec2
  translate : Vec2
} derive(Eq, Debug)

///|
pub fn Projection::new(scale : Vec2, translate : Vec2) -> Projection {
  { scale, translate, }
}

///|
pub fn Projection::project(self : Projection, coord : Vec2) -> Vec2 {
  {
    x: self.scale.x * (coord.x + self.translate.x),
    y: self.scale.y * (coord.y + self.translate.y),
  }
}

///|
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
  width : Int,
  height : Int,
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
pub(all) struct DistanceRange {
  lower : Double
  upper : Double
} derive(Eq, Debug)

///|
pub fn DistanceRange::symmetric(width : Double) -> DistanceRange {
  { lower: -0.5 * width, upper: 0.5 * width, }
}

///|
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
pub fn DistanceRange::map(self : DistanceRange, distance : Double) -> Double {
  let span = self.upper - self.lower
  if span == 0.0 {
    0.5
  } else {
    (distance - self.lower) / span
  }
}

///|
pub fn DistanceRange::width(self : DistanceRange) -> Double {
  self.upper - self.lower
}

///|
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
pub fn sign_nonzero(v : Double) -> Double {
  if v >= 0.0 {
    1.0
  } else {
    -1.0
  }
}
