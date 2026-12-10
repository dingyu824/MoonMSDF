///|
fn write_json_string(sb : StringBuilder, s : String) -> Unit {
  sb.write_char('"')
  for c in s.to_array() {
    match c {
      '"' => sb.write_string("\\\"")
      '\\' => sb.write_string("\\\\")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      _ => sb.write_char(c)
    }
  }
  sb.write_char('"')
}

///|
fn mode_name(mode : @field.FieldMode) -> String {
  match mode {
    @field.Sdf => "sdf"
    @field.Psdf => "psdf"
    @field.Msdf => "msdf"
    @field.Mtsdf => "mtsdf"
  }
}

///|
/// Serializes the atlas layout, UV coordinates, and metrics into standard JSON.
pub fn AtlasResult::to_manifest_json(self : AtlasResult) -> String {
  let sb = StringBuilder()
  sb.write_string("{\n")
  sb.write_string("  \"atlas\": {\n")
  sb.write_string("    \"type\": ")
  write_json_string(sb, mode_name(self.mode))
  sb.write_string(",\n")
  sb.write_string("    \"width\": \{self.bitmap.width},\n")
  sb.write_string("    \"height\": \{self.bitmap.height},\n")
  sb.write_string("    \"channels\": \{self.bitmap.channels},\n")
  sb.write_string("    \"pxRange\": \{self.px_range},\n")
  sb.write_string("    \"cellPadding\": \{self.cell_padding},\n")
  sb.write_string("    \"yOrigin\": \"top\"\n")
  sb.write_string("  },\n")

  match self.font_metrics {
    Some(fm) => {
      let upem = fm.units_per_em.to_double()
      sb.write_string("  \"metrics\": {\n")
      sb.write_string("    \"unitsPerEm\": \{fm.units_per_em},\n")
      sb.write_string("    \"ascender\": \{fm.ascent.to_double() / upem},\n")
      sb.write_string("    \"descender\": \{fm.descent.to_double() / upem},\n")
      sb.write_string("    \"lineGap\": \{fm.line_gap.to_double() / upem}\n")
      sb.write_string("  },\n")
    }
    None => ()
  }

  sb.write_string("  \"glyphs\": [\n")
  for i = 0; i < self.glyphs.length(); i = i + 1 {
    let g = self.glyphs[i]
    sb.write_string("    {\"id\": ")
    write_json_string(sb, g.id)
    match g.codepoint {
      Some(cp) => sb.write_string(", \"codepoint\": \{cp}")
      None => ()
    }
    sb.write_string(", \"advance\": \{g.advance}")
    match g.plane_bounds {
      Some(pb) => {
        sb.write_string(
          ", \"planeBounds\": {\"left\": \{pb.left}, \"bottom\": \{pb.bottom}, \"right\": \{pb.right}, \"top\": \{pb.top}}",
        )
        sb.write_string(
          ", \"atlasBounds\": {\"x\": \{g.atlas_x}, \"y\": \{g.atlas_y}, \"width\": \{g.atlas_w}, \"height\": \{g.atlas_h}}",
        )
        sb.write_string(
          ", \"uv\": {\"left\": \{g.uv_left}, \"top\": \{g.uv_top}, \"right\": \{g.uv_right}, \"bottom\": \{g.uv_bottom}}",
        )
      }
      None => ()
    }
    sb.write_string(if i + 1 < self.glyphs.length() { "},\n" } else { "}\n" })
  }
  sb.write_string("  ]\n")
  sb.write_string("}\n")
  sb.to_string()
}
