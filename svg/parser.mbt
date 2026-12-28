///|
priv struct PathScanner {
  chars : Array[Char]
  mut pos : Int32
}

///|
fn PathScanner::new(s : String) -> PathScanner {
  { chars: s.to_array(), pos: 0, }
}

///|
fn is_ws(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\u{0c}'
}

///|
fn is_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
fn is_command(c : Char) -> Bool {
  match c {
    'M'
    | 'm'
    | 'L'
    | 'l'
    | 'H'
    | 'h'
    | 'V'
    | 'v'
    | 'Q'
    | 'q'
    | 'T'
    | 't'
    | 'C'
    | 'c'
    | 'S'
    | 's'
    | 'A'
    | 'a'
    | 'Z'
    | 'z' => true
    _ => false
  }
}

///|
fn PathScanner::skip_ws_and_commas(self : PathScanner) -> Unit {
  while self.pos < self.chars.length() {
    let c = self.chars[self.pos]
    if is_ws(c) || c == ',' {
      self.pos += 1
    } else {
      break
    }
  }
}

///|
fn PathScanner::peek(self : PathScanner) -> Char? {
  if self.pos < self.chars.length() {
    Some(self.chars[self.pos])
  } else {
    None
  }
}

///|
fn PathScanner::starts_number(self : PathScanner) -> Bool {
  self.skip_ws_and_commas()
  match self.peek() {
    None => false
    Some(c) => is_digit(c) || c == '+' || c == '-' || c == '.'
  }
}

///|
fn PathScanner::read_number(
  self : PathScanner,
) -> Result[Double, @shape.MsdfError] {
  self.skip_ws_and_commas()
  let start = self.pos
  let n = self.chars.length()
  if self.pos >= n {
    return Err(InvalidSvg("unexpected end of path while reading number"))
  }
  if self.chars[self.pos] == '+' || self.chars[self.pos] == '-' {
    self.pos += 1
  }
  let mut has_digits = false
  while self.pos < n && is_digit(self.chars[self.pos]) {
    has_digits = true
    self.pos += 1
  }
  if self.pos < n && self.chars[self.pos] == '.' {
    self.pos += 1
    while self.pos < n && is_digit(self.chars[self.pos]) {
      has_digits = true
      self.pos += 1
    }
  }
  if !has_digits {
    return Err(InvalidSvg("expected numeric literal at offset \{start}"))
  }
  if self.pos < n &&
    (self.chars[self.pos] == 'e' || self.chars[self.pos] == 'E') {
    let exp_pos = self.pos
    self.pos += 1
    if self.pos < n &&
      (self.chars[self.pos] == '+' || self.chars[self.pos] == '-') {
      self.pos += 1
    }
    let mut has_exp_digits = false
    while self.pos < n && is_digit(self.chars[self.pos]) {
      has_exp_digits = true
      self.pos += 1
    }
    if !has_exp_digits {
      return Err(InvalidSvg("invalid exponent at offset \{exp_pos}"))
    }
  }
  let buf = StringBuilder()
  for i = start; i < self.pos; i = i + 1 {
    buf.write_char(self.chars[i])
  }
  let token = buf.to_string()
  try @string.parse_double(token[:]) catch {
    _ => Err(InvalidSvg("failed to parse number '\{token}'"))
  } noraise {
    v =>
      if !@geom.is_finite_double(v) {
        Err(NonFiniteValue("SVG path number is non-finite: '\{token}'"))
      } else {
        Ok(v)
      }
  }
}

///|
/// Reads a single-digit SVG arc flag ('0' or '1'), supporting packed syntax like "0110".
fn PathScanner::read_flag(self : PathScanner) -> Result[Bool, @shape.MsdfError] {
  self.skip_ws_and_commas()
  match self.peek() {
    Some('0') => {
      self.pos += 1
      Ok(false)
    }
    Some('1') => {
      self.pos += 1
      Ok(true)
    }
    _ => Err(InvalidSvg("expected arc flag '0' or '1' at offset \{self.pos}"))
  }
}

///|
fn vector_angle(u : @geom.Vec2, v : @geom.Vec2) -> Double {
  let sign = if u.cross(v) < 0.0 { -1.0 } else { 1.0 }
  let denom = u.length() * v.length()
  if denom == 0.0 {
    return 0.0
  }
  let cos_a = @geom.clamp(u.dot(v) / denom, -1.0, 1.0)
  sign * @math.acos(cos_a)
}

///|
/// Converts an SVG elliptical arc from p0 to p1 into 1..4 cubic Bézier segments
/// per W3C SVG 1.1 Appendix F.6.5 and F.6.6.
fn append_svg_arc(
  builder : @shape.ShapeBuilder,
  p0 : @geom.Vec2,
  rx_in : Double,
  ry_in : Double,
  x_axis_rot_deg : Double,
  large_arc : Bool,
  sweep : Bool,
  p1 : @geom.Vec2,
) -> Unit {
  if p0.distance_to(p1) <= 1.0e-12 {
    return
  }
  let mut rx = rx_in.abs()
  let mut ry = ry_in.abs()
  if rx <= 1.0e-12 || ry <= 1.0e-12 {
    let _ = builder.line_to(p1.x, p1.y)
    return
  }
  let phi = x_axis_rot_deg * @math.PI / 180.0
  let cos_phi = @math.cos(phi)
  let sin_phi = @math.sin(phi)

  // Step 1: midpoint in rotated frame
  let dx2 = 0.5 * (p0.x - p1.x)
  let dy2 = 0.5 * (p0.y - p1.y)
  let x1p = cos_phi * dx2 + sin_phi * dy2
  let y1p = -sin_phi * dx2 + cos_phi * dy2

  // Ensure radii are large enough
  let x1p2 = x1p * x1p
  let y1p2 = y1p * y1p
  let mut rx2 = rx * rx
  let mut ry2 = ry * ry
  let lambda = x1p2 / rx2 + y1p2 / ry2
  if lambda > 1.0 {
    let s = lambda.sqrt()
    rx *= s
    ry *= s
    rx2 = rx * rx
    ry2 = ry * ry
  }

  // Step 2: compute center in rotated frame
  let num = (rx2 * ry2 - rx2 * y1p2 - ry2 * x1p2).max(0.0)
  let den = rx2 * y1p2 + ry2 * x1p2
  let coef = if den > 0.0 {
    let mag = (num / den).sqrt()
    if large_arc == sweep {
      -mag
    } else {
      mag
    }
  } else {
    0.0
  }
  let cxp = coef * (rx * y1p / ry)
  let cyp = coef * (-ry * x1p / rx)

  // Step 3: center in original frame
  let cx = cos_phi * cxp - sin_phi * cyp + 0.5 * (p0.x + p1.x)
  let cy = sin_phi * cxp + cos_phi * cyp + 0.5 * (p0.y + p1.y)

  // Step 4: start angle and sweep delta
  let v1 = @geom.Vec2::new((x1p - cxp) / rx, (y1p - cyp) / ry)
  let v2 = @geom.Vec2::new((-x1p - cxp) / rx, (-y1p - cyp) / ry)
  let theta1 = vector_angle(@geom.Vec2::new(1.0, 0.0), v1)
  let mut dtheta = vector_angle(v1, v2)
  if !sweep && dtheta > 0.0 {
    dtheta -= 2.0 * @math.PI
  } else if sweep && dtheta < 0.0 {
    dtheta += 2.0 * @math.PI
  }

  // Subdivide into segments of at most 90 degrees
  let segs_d = (dtheta.abs() / (0.5 * @math.PI)).ceil()
  let segs = if segs_d < 1.0 { 1 } else { segs_d.to_int() }
  let delta = dtheta / segs.to_double()
  let alpha = 4.0 / 3.0 * (@math.sin(delta / 4.0) / @math.cos(delta / 4.0))

  let map_ellipse = fn(ux : Double, uy : Double) -> @geom.Vec2 {
    let ex = rx * ux
    let ey = ry * uy
    @geom.Vec2::new(
      cos_phi * ex - sin_phi * ey + cx,
      sin_phi * ex + cos_phi * ey + cy,
    )
  }

  for i = 0; i < segs; i = i + 1 {
    let t1 = theta1 + i.to_double() * delta
    let t2 = t1 + delta
    let c1 = @math.cos(t1)
    let s1 = @math.sin(t1)
    let c2 = @math.cos(t2)
    let s2 = @math.sin(t2)

    let cp1 = map_ellipse(c1 - alpha * s1, s1 + alpha * c1)
    let cp2 = map_ellipse(c2 + alpha * s2, s2 - alpha * c2)
    let end_pt = if i + 1 == segs { p1 } else { map_ellipse(c2, s2) }
    let _ = builder.cubic_to(cp1.x, cp1.y, cp2.x, cp2.y, end_pt.x, end_pt.y)
  }
}

///|
/// Parses a single SVG `<path d="...">` string into a `Shape`.
/// When `flip_y` is true (default), flips SVG Y-down coordinates into Y-up space
/// and auto-orients contours so outer loops are CCW and holes are CW.
pub fn parse_svg_path(
  d : String,
  flip_y~ : Bool = true,
  mirror_y~ : Double = 0.0,
  orient~ : Bool = true,
  limits~ : @shape.ResourceLimits = @shape.ResourceLimits::default(),
) -> Result[@shape.Shape, @shape.MsdfError] {
  match limits.validate() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if d.length() > limits.max_input_bytes {
    return Err(
      BudgetExceeded(
        "SVG path length \{d.length()} exceeds max_input_bytes (\{limits.max_input_bytes})",
      ),
    )
  }
  let sc = PathScanner::new(d)
  let builder = @shape.ShapeBuilder::new(limits~)
  let mut cur = @geom.Vec2::zero()
  let mut start = @geom.Vec2::zero()
  let mut last_quad_ctrl : @geom.Vec2? = None
  let mut last_cubic_ctrl : @geom.Vec2? = None
  let mut cmd : Char? = None
  let mut has_moved = false

  while true {
    sc.skip_ws_and_commas()
    match sc.peek() {
      None => break
      Some(c) =>
        if is_command(c) {
          cmd = Some(c)
          sc.pos += 1
        } else if cmd is None {
          return Err(
            InvalidSvg("SVG path must start with a command, got '\{c}'"),
          )
        }
    }
    let active = match cmd {
      Some(c) => c
      None => break
    }
    match active {
      'Z' | 'z' => {
        if !has_moved {
          return Err(InvalidSvg("closepath 'Z' before initial moveto"))
        }
        let _ = builder.close()
        cur = start
        last_quad_ctrl = None
        last_cubic_ctrl = None
        cmd = None
      }
      'M' | 'm' => {
        let is_rel = active == 'm'
        let x = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let y = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let nx = if is_rel && has_moved { cur.x + x } else { x }
        let ny = if is_rel && has_moved { cur.y + y } else { y }
        cur = @geom.Vec2::new(nx, ny)
        start = cur
        has_moved = true
        let _ = builder.move_to(cur.x, cur.y)
        last_quad_ctrl = None
        last_cubic_ctrl = None
        // Subsequent coordinate pairs are treated as implicit L / l
        cmd = Some(if is_rel { 'l' } else { 'L' })
      }
      'L' | 'l' => {
        if !has_moved {
          return Err(InvalidSvg("lineto before moveto"))
        }
        let is_rel = active == 'l'
        let x = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let y = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let next = if is_rel {
          @geom.Vec2::new(cur.x + x, cur.y + y)
        } else {
          @geom.Vec2::new(x, y)
        }
        let _ = builder.line_to(next.x, next.y)
        cur = next
        last_quad_ctrl = None
        last_cubic_ctrl = None
      }
      'H' | 'h' => {
        if !has_moved {
          return Err(InvalidSvg("horizontal lineto before moveto"))
        }
        let x = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let nx = if active == 'h' { cur.x + x } else { x }
        cur = @geom.Vec2::new(nx, cur.y)
        let _ = builder.line_to(cur.x, cur.y)
        last_quad_ctrl = None
        last_cubic_ctrl = None
      }
      'V' | 'v' => {
        if !has_moved {
          return Err(InvalidSvg("vertical lineto before moveto"))
        }
        let y = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let ny = if active == 'v' { cur.y + y } else { y }
        cur = @geom.Vec2::new(cur.x, ny)
        let _ = builder.line_to(cur.x, cur.y)
        last_quad_ctrl = None
        last_cubic_ctrl = None
      }
      'Q' | 'q' => {
        if !has_moved {
          return Err(InvalidSvg("quadratic curveto before moveto"))
        }
        let is_rel = active == 'q'
        let x1 = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let y1 = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let x = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let y = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let ctrl = if is_rel {
          @geom.Vec2::new(cur.x + x1, cur.y + y1)
        } else {
          @geom.Vec2::new(x1, y1)
        }
        let end_pt = if is_rel {
          @geom.Vec2::new(cur.x + x, cur.y + y)
        } else {
          @geom.Vec2::new(x, y)
        }
        let _ = builder.quad_to(ctrl.x, ctrl.y, end_pt.x, end_pt.y)
        cur = end_pt
        last_quad_ctrl = Some(ctrl)
        last_cubic_ctrl = None
      }
      'T' | 't' => {
        if !has_moved {
          return Err(InvalidSvg("smooth quadratic curveto before moveto"))
        }
        let is_rel = active == 't'
        let x = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let y = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let ctrl = match last_quad_ctrl {
          Some(prev) =>
            @geom.Vec2::new(2.0 * cur.x - prev.x, 2.0 * cur.y - prev.y)
          None => cur
        }
        let end_pt = if is_rel {
          @geom.Vec2::new(cur.x + x, cur.y + y)
        } else {
          @geom.Vec2::new(x, y)
        }
        let _ = builder.quad_to(ctrl.x, ctrl.y, end_pt.x, end_pt.y)
        cur = end_pt
        last_quad_ctrl = Some(ctrl)
        last_cubic_ctrl = None
      }
      'C' | 'c' => {
        if !has_moved {
          return Err(InvalidSvg("cubic curveto before moveto"))
        }
        let is_rel = active == 'c'
        let x1 = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let y1 = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let x2 = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let y2 = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let x = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let y = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let c1 = if is_rel {
          @geom.Vec2::new(cur.x + x1, cur.y + y1)
        } else {
          @geom.Vec2::new(x1, y1)
        }
        let c2 = if is_rel {
          @geom.Vec2::new(cur.x + x2, cur.y + y2)
        } else {
          @geom.Vec2::new(x2, y2)
        }
        let end_pt = if is_rel {
          @geom.Vec2::new(cur.x + x, cur.y + y)
        } else {
          @geom.Vec2::new(x, y)
        }
        let _ = builder.cubic_to(c1.x, c1.y, c2.x, c2.y, end_pt.x, end_pt.y)
        cur = end_pt
        last_cubic_ctrl = Some(c2)
        last_quad_ctrl = None
      }
      'S' | 's' => {
        if !has_moved {
          return Err(InvalidSvg("smooth cubic curveto before moveto"))
        }
        let is_rel = active == 's'
        let x2 = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let y2 = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let x = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let y = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let c1 = match last_cubic_ctrl {
          Some(prev) =>
            @geom.Vec2::new(2.0 * cur.x - prev.x, 2.0 * cur.y - prev.y)
          None => cur
        }
        let c2 = if is_rel {
          @geom.Vec2::new(cur.x + x2, cur.y + y2)
        } else {
          @geom.Vec2::new(x2, y2)
        }
        let end_pt = if is_rel {
          @geom.Vec2::new(cur.x + x, cur.y + y)
        } else {
          @geom.Vec2::new(x, y)
        }
        let _ = builder.cubic_to(c1.x, c1.y, c2.x, c2.y, end_pt.x, end_pt.y)
        cur = end_pt
        last_cubic_ctrl = Some(c2)
        last_quad_ctrl = None
      }
      'A' | 'a' => {
        if !has_moved {
          return Err(InvalidSvg("elliptical arc before moveto"))
        }
        let is_rel = active == 'a'
        let rx = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let ry = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let rot = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let large_arc = match sc.read_flag() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let sweep = match sc.read_flag() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let x = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let y = match sc.read_number() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let end_pt = if is_rel {
          @geom.Vec2::new(cur.x + x, cur.y + y)
        } else {
          @geom.Vec2::new(x, y)
        }
        append_svg_arc(builder, cur, rx, ry, rot, large_arc, sweep, end_pt)
        cur = end_pt
        last_quad_ctrl = None
        last_cubic_ctrl = None
      }
      _ => return Err(InvalidSvg("unsupported SVG path command '\{active}'"))
    }
    if !sc.starts_number() {
      // Next iteration will inspect if another command exists
      ()
    }
  }

  let built = match builder.build(y_axis_up=false) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let positioned = if flip_y { built.flip_y(mirror_y~) } else { built }
  let final_shape = if orient {
    positioned.orient_contours()
  } else {
    positioned
  }
  Ok(final_shape)
}

///|
/// Extracted SVG document summary (all `<path d="...">` contours + optional viewBox).
#derive(Eq, Debug)
pub(all) struct SvgDocument {
  shape : @shape.Shape
  view_box : @geom.Bounds?
  path_count : Int32
}

///|
fn slice_chars(chars : Array[Char], start : Int32, end : Int32) -> String {
  let sb = StringBuilder()
  for i = start; i < end; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn match_literal(chars : Array[Char], pos : Int32, lit : String) -> Bool {
  let l = lit.to_array()
  if pos + l.length() > chars.length() {
    return false
  }
  for i = 0; i < l.length(); i = i + 1 {
    if chars[pos + i] != l[i] {
      return false
    }
  }
  true
}

///|
/// Extracts an attribute value (`name="..."` or `name='...'`) inside a single XML tag string.
fn extract_attr(tag : String, attr_name : String) -> String? {
  let chars = tag.to_array()
  let n = chars.length()
  let target = attr_name.to_array()
  let mut i = 0
  while i < n {
    // Advance to attribute start (preceded by whitespace)
    while i < n && !is_ws(chars[i]) {
      i += 1
    }
    while i < n && is_ws(chars[i]) {
      i += 1
    }
    if i >= n {
      break
    }
    let name_start = i
    while i < n &&
          !is_ws(chars[i]) &&
          chars[i] != '=' &&
          chars[i] != '>' &&
          chars[i] != '/' {
      i += 1
    }
    let name_end = i
    while i < n && is_ws(chars[i]) {
      i += 1
    }
    if i >= n || chars[i] != '=' {
      continue
    }
    i += 1
    while i < n && is_ws(chars[i]) {
      i += 1
    }
    if i >= n || (chars[i] != '"' && chars[i] != '\'') {
      continue
    }
    let quote = chars[i]
    i += 1
    let val_start = i
    while i < n && chars[i] != quote {
      i += 1
    }
    let val_end = i
    if i < n {
      i += 1
    }
    if name_end - name_start == target.length() {
      let mut eq = true
      for k = 0; k < target.length(); k = k + 1 {
        if chars[name_start + k] != target[k] {
          eq = false
          break
        }
      }
      if eq {
        return Some(slice_chars(chars, val_start, val_end))
      }
    }
  }
  None
}

///|
/// Parses a lightweight `<svg>` document, extracting optional `viewBox` and all `<path d="...">` elements.
pub fn parse_svg_document(
  xml : String,
  flip_y~ : Bool = true,
  orient~ : Bool = true,
  limits~ : @shape.ResourceLimits = @shape.ResourceLimits::default(),
) -> Result[SvgDocument, @shape.MsdfError] {
  match limits.validate() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if xml.length() > limits.max_input_bytes {
    return Err(
      BudgetExceeded(
        "SVG document length \{xml.length()} exceeds max_input_bytes (\{limits.max_input_bytes})",
      ),
    )
  }
  let chars = xml.to_array()
  let n = chars.length()
  let mut i = 0
  let mut view_box : @geom.Bounds? = None
  let path_ds : Array[String] = []

  while i < n {
    if chars[i] != '<' {
      i += 1
      continue
    }
    // Skip XML comments <!-- ... -->
    if match_literal(chars, i, "<!--") {
      i += 4
      while i + 2 < n && !match_literal(chars, i, "-->") {
        i += 1
      }
      i += 3
      continue
    }
    let tag_start = i
    let mut in_quote : Char? = None
    i += 1
    while i < n {
      let c = chars[i]
      match in_quote {
        Some(q) => {
          if c == q {
            in_quote = None
          }
          i += 1
        }
        None =>
          if c == '"' || c == '\'' {
            in_quote = Some(c)
            i += 1
          } else if c == '>' {
            i += 1
            break
          } else {
            i += 1
          }
      }
    }
    let tag_str = slice_chars(chars, tag_start, i)
    if match_literal(chars, tag_start, "<svg") &&
      tag_start + 4 < n &&
      (is_ws(chars[tag_start + 4]) || chars[tag_start + 4] == '>') {
      match extract_attr(tag_str, "viewBox") {
        Some(vb_str) => {
          let sc = PathScanner::new(vb_str)
          match
            (
              sc.read_number(),
              sc.read_number(),
              sc.read_number(),
              sc.read_number(),
            ) {
            (Ok(vx), Ok(vy), Ok(vw), Ok(vh)) =>
              if vw > 0.0 && vh > 0.0 {
                view_box = Some(@geom.Bounds::new(vx, vy, vx + vw, vy + vh))
              }
            _ => ()
          }
        }
        None => ()
      }
    } else if match_literal(chars, tag_start, "<path") &&
      tag_start + 5 < n &&
      (
        is_ws(chars[tag_start + 5]) ||
        chars[tag_start + 5] == '/' ||
        chars[tag_start + 5] == '>'
      ) {
      match extract_attr(tag_str, "d") {
        Some(d_val) => path_ds.push(d_val)
        None => ()
      }
    }
  }

  if path_ds.is_empty() {
    return Err(InvalidSvg("SVG document contains no <path d=\"...\"> elements"))
  }

  let mirror_y = match view_box {
    Some(vb) => vb.bottom + vb.top
    None => 0.0
  }
  let all_contours : Array[@shape.Contour] = []
  let mut total_edges = 0
  for d_val in path_ds {
    let sub = match
      parse_svg_path(d_val, flip_y~, mirror_y~, orient=false, limits~) {
      Err(e) => return Err(e)
      Ok(s) => s
    }
    for c in sub.contours {
      total_edges += c.edges.length()
      if all_contours.length() + 1 > limits.max_contours {
        return Err(BudgetExceeded("SVG document contour count exceeds limit"))
      }
      if total_edges > limits.max_edges {
        return Err(BudgetExceeded("SVG document edge count exceeds limit"))
      }
      all_contours.push(c)
    }
  }
  let combined = @shape.Shape::new(all_contours, y_axis_up=flip_y).normalize()
  let final_shape = if orient { combined.orient_contours() } else { combined }
  match final_shape.validate(limits~) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  Ok({ shape: final_shape, view_box, path_count: path_ds.length(), })
}
