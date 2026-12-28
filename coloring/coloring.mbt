///|
/// Deterministic SplitMix64 generator for reproducible cross-backend edge coloring.
priv struct SeedState {
  mut state : UInt64
}

///|
fn SeedState::new(seed : UInt64) -> SeedState {
  { state: seed, }
}

///|
fn SeedState::next_u64(self : SeedState) -> UInt64 {
  self.state = self.state + 0x9e3779b97f4a7c15UL
  let mut z = self.state
  z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9UL
  z = (z ^ (z >> 27)) * 0x94d049bb133111ebUL
  z ^ (z >> 31)
}

///|
fn SeedState::extract_bit(self : SeedState) -> Int32 {
  (self.next_u64() & 1UL).to_int()
}

///|
fn SeedState::extract_mod3(self : SeedState) -> Int32 {
  (self.next_u64() % 3UL).to_int()
}

///|
/// Tests whether two consecutive unit edge directions form a sharp corner
/// exceeding `angle_threshold` (with `cross_threshold = sin(angle_threshold)`).
pub fn is_corner(
  a_dir : @geom.Vec2,
  b_dir : @geom.Vec2,
  cross_threshold : Double,
) -> Bool {
  let na = a_dir.normalize()
  let nb = b_dir.normalize()
  na.dot(nb) <= 0.0 || na.cross(nb).abs() > cross_threshold
}

///|
fn init_two_channel_color(rng : SeedState) -> @shape.EdgeColor {
  match rng.extract_mod3() {
    0 => @shape.Cyan
    1 => @shape.Magenta
    _ => @shape.Yellow
  }
}

///|
/// Switches from a 2-channel color (Yellow/Cyan/Magenta) to a different 2-channel color,
/// avoiding `banned` when specified so consecutive edges always share exactly 1 channel.
fn switch_color(
  current : @shape.EdgeColor,
  rng : SeedState,
  banned : @shape.EdgeColor,
) -> @shape.EdgeColor {
  let combined = current.bit_and(banned)
  if combined == @shape.Red ||
    combined == @shape.Green ||
    combined == @shape.Blue {
    return combined.bit_xor(@shape.White)
  }
  if current == @shape.Black || current == @shape.White {
    return init_two_channel_color(rng)
  }
  let shift = 1 + rng.extract_bit()
  let bits = current.to_bits()
  let shifted = ((bits << shift) | (bits >> (3 - shift))) & 7
  @shape.EdgeColor::from_bits(shifted)
}

///|
fn find_corners(
  edges : Array[@shape.EdgeSegment],
  cross_threshold : Double,
) -> Array[Int32] {
  let corners : Array[Int32] = []
  let n = edges.length()
  if n == 0 {
    return corners
  }
  let mut prev_dir = edges[n - 1].direction(1.0)
  for i = 0; i < n; i = i + 1 {
    let cur_dir = edges[i].direction(0.0)
    if is_corner(prev_dir, cur_dir, cross_threshold) {
      corners.push(i)
    }
    prev_dir = edges[i].direction(1.0)
  }
  corners
}

///|
fn symmetrical_trichotomy(position : Int32, n : Int32) -> Int32 {
  let pos = position.to_double() + 0.5
  let denom = n.to_double()
  (3.0 + 2.875 * pos / denom - 1.4375 + 0.5).floor().to_int() - 3
}

///|
fn color_contour_simple(
  contour : @shape.Contour,
  cross_threshold : Double,
  rng : SeedState,
) -> @shape.Contour {
  let edges = contour.edges
  let n = edges.length()
  if n == 0 {
    return contour
  }
  let corners = find_corners(edges, cross_threshold)

  // Case 0: smooth contour with no sharp corners -> paint all edges White
  if corners.is_empty() {
    let out : Array[@shape.EdgeSegment] = Array(capacity=n)
    for e in edges {
      out.push(e.with_color(@shape.White))
    }
    return @shape.Contour::new(out)
  }

  // Case 1: single sharp corner ("tear-drop" contour)
  if corners.length() == 1 {
    let corner = corners[0]
    let c0 = switch_color(@shape.White, rng, @shape.Black)
    let c2 = switch_color(c0, rng, @shape.Black)
    let palette : Array[@shape.EdgeColor] = [c0, @shape.White, c2]
    if n >= 3 {
      let out : Array[@shape.EdgeSegment] = Array(capacity=n)
      for i = 0; i < n; i = i + 1 {
        let rel = (i - corner + n) % n
        let bucket = 1 + symmetrical_trichotomy(rel, n)
        let idx = if bucket < 0 { 0 } else if bucket > 2 { 2 } else { bucket }
        out.push(edges[i].with_color(palette[idx]))
      }
      return @shape.Contour::new(out)
    } else if n == 1 {
      let (p0, p1, p2) = edges[0].split_in_thirds()
      return @shape.Contour::new([
        p0.with_color(palette[0]),
        p1.with_color(palette[1]),
        p2.with_color(palette[2]),
      ])
    } else {
      // n == 2: split both edges into thirds (6 segments)
      let e_first = edges[corner]
      let e_second = edges[(corner + 1) % 2]
      let (a0, a1, a2) = e_first.split_in_thirds()
      let (b0, b1, b2) = e_second.split_in_thirds()
      return @shape.Contour::new([
        a0.with_color(palette[0]),
        a1.with_color(palette[0]),
        a2.with_color(palette[1]),
        b0.with_color(palette[1]),
        b1.with_color(palette[2]),
        b2.with_color(palette[2]),
      ])
    }
  }

  // Case 2: 2 or more sharp corners
  let corner_count = corners.length()
  let start_corner = corners[0]
  let initial_color = switch_color(@shape.White, rng, @shape.Black)
  let mut color = initial_color
  let out : Array[@shape.EdgeSegment] = Array(capacity=n)
  // Pre-fill placeholders then write in original edge order
  for e in edges {
    out.push(e)
  }
  let mut spline = 0
  for i = 0; i < n; i = i + 1 {
    let idx = (start_corner + i) % n
    if spline + 1 < corner_count && corners[spline + 1] == idx {
      spline += 1
      let banned = if spline == corner_count - 1 {
        initial_color
      } else {
        @shape.Black
      }
      color = switch_color(color, rng, banned)
    }
    out[idx] = edges[idx].with_color(color)
  }
  @shape.Contour::new(out)
}

///|
/// Approximates edge arc length using 8 uniform chord segments.
fn approx_edge_length(edge : @shape.EdgeSegment) -> Double {
  match edge {
    Linear(p0~, p1~, ..) => p0.distance_to(p1)
    _ => {
      let mut acc = 0.0
      let mut prev = edge.point(0.0)
      for i = 1; i <= 8; i = i + 1 {
        let cur = edge.point(i.to_double() / 8.0)
        acc += prev.distance_to(cur)
        prev = cur
      }
      acc
    }
  }
}

///|
/// Chlumský's classic Simple edge coloring algorithm.
/// Returns a new colored `Shape` without mutating the input.
pub fn edge_color_simple(
  shape : @shape.Shape,
  angle_threshold~ : Double = 3.0,
  seed~ : UInt64 = 0UL,
) -> Result[@shape.Shape, @shape.MsdfError] {
  if !@geom.is_finite_double(angle_threshold) ||
    angle_threshold <= 0.0 ||
    angle_threshold > @math.PI {
    return Err(InvalidConfig("angle_threshold must be finite and in (0, PI]"))
  }
  match shape.validate() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let cross_threshold = @math.sin(angle_threshold)
  let rng = SeedState::new(seed)
  let colored : Array[@shape.Contour] = Array(capacity=shape.contours.length())
  for c in shape.contours {
    colored.push(color_contour_simple(c, cross_threshold, rng))
  }
  Ok(@shape.Shape::new(colored, y_axis_up=shape.y_axis_up))
}

///|
/// Chlumský's Ink-Trap edge coloring variant: identifies ultra-short bevel /
/// ink-trap splines between sharp corners and prevents them from consuming a
/// channel switch needed by adjacent primary strokes.
pub fn edge_color_ink_trap(
  shape : @shape.Shape,
  angle_threshold~ : Double = 3.0,
  seed~ : UInt64 = 0UL,
) -> Result[@shape.Shape, @shape.MsdfError] {
  if !@geom.is_finite_double(angle_threshold) ||
    angle_threshold <= 0.0 ||
    angle_threshold > @math.PI {
    return Err(InvalidConfig("angle_threshold must be finite and in (0, PI]"))
  }
  match shape.validate() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let cross_threshold = @math.sin(angle_threshold)
  let rng = SeedState::new(seed)
  let colored : Array[@shape.Contour] = Array(capacity=shape.contours.length())

  for contour in shape.contours {
    let edges = contour.edges
    let n = edges.length()
    let corners = find_corners(edges, cross_threshold)
    if corners.length() < 3 {
      colored.push(color_contour_simple(contour, cross_threshold, rng))
      continue
    }
    // Compute spline lengths between consecutive corners
    let m = corners.length()
    let spline_lens : Array[Double] = Array(capacity=m)
    let mut total_len = 0.0
    for s = 0; s < m; s = s + 1 {
      let c_start = corners[s]
      let c_end = corners[(s + 1) % m]
      let mut len = 0.0
      let mut idx = c_start
      while true {
        len += approx_edge_length(edges[idx])
        idx = (idx + 1) % n
        if idx == c_end {
          break
        }
      }
      spline_lens.push(len)
      total_len += len
    }
    // Find longest spline to anchor coloring cleanly
    let mut best_s = 0
    for s = 1; s < m; s = s + 1 {
      if spline_lens[s] > spline_lens[best_s] {
        best_s = s
      }
    }
    let short_limit = 0.03 * total_len
    let spline_colors : Array[@shape.EdgeColor] = Array(capacity=m)
    for _s = 0; _s < m; _s = _s + 1 {
      spline_colors.push(@shape.White)
    }
    let initial_color = switch_color(@shape.White, rng, @shape.Black)
    let mut cur_color = initial_color
    spline_colors[best_s] = cur_color
    for step = 1; step < m; step = step + 1 {
      let s = (best_s + step) % m
      let prev_s = (best_s + step - 1) % m
      let is_last = step == m - 1
      let is_ink_trap = spline_lens[s] < short_limit &&
        spline_lens[prev_s] >= short_limit
      if is_ink_trap && !is_last {
        // Assign third color to short ink-trap edge so primary strokes keep distinct colors
        let next_primary = switch_color(cur_color, rng, initial_color)
        let trap_color = switch_color(cur_color, rng, next_primary)
        spline_colors[s] = trap_color
      } else {
        let banned = if is_last { initial_color } else { @shape.Black }
        cur_color = switch_color(cur_color, rng, banned)
        spline_colors[s] = cur_color
      }
    }
    // Paint edges according to assigned spline colors
    let out : Array[@shape.EdgeSegment] = Array(capacity=n)
    for e in edges {
      out.push(e)
    }
    for s = 0; s < m; s = s + 1 {
      let c_start = corners[s]
      let c_end = corners[(s + 1) % m]
      let sc = spline_colors[s]
      let mut idx = c_start
      while true {
        out[idx] = edges[idx].with_color(sc)
        idx = (idx + 1) % n
        if idx == c_end {
          break
        }
      }
    }
    colored.push(@shape.Contour::new(out))
  }
  Ok(@shape.Shape::new(colored, y_axis_up=shape.y_axis_up))
}

///|
/// Checks whether every contour already has non-Black colors and at least one
/// non-White color (indicating edge coloring has been applied to cornered shapes).
pub fn is_colored(shape : @shape.Shape) -> Bool {
  let mut has_non_white = false
  for c in shape.contours {
    for e in c.edges {
      let col = e.color()
      if col == @shape.Black {
        return false
      }
      if col != @shape.White {
        has_non_white = true
      }
    }
  }
  has_non_white
}
