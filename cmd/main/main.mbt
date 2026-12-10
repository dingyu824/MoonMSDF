///|
fn bytes_to_hex(bytes : Array[Byte]) -> String {
  let hex = [
    '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f',
  ]
  let sb = StringBuilder()
  for b in bytes {
    let v = b.to_int()
    sb.write_char(hex[(v >> 4) & 0xF])
    sb.write_char(hex[v & 0xF])
  }
  sb.to_string()
}

///|
fn main {
  let shapes : Array[(String, String)] = [
    (
      "sharp_star", "<svg viewBox=\"0 0 100 100\"><path d=\"M50 5 L61 38 L96 38 L68 59 L79 93 L50 72 L21 93 L32 59 L4 38 L39 38 Z\"/></svg>",
    ),
    (
      "lightning_bolt", "<svg viewBox=\"0 0 24 24\"><path d=\"M13 2 L3 14 H12 L11 22 L21 10 H12 Z\"/></svg>",
    ),
    (
      "hollow_square", "<svg viewBox=\"0 0 24 24\"><path d=\"M2 2 H22 V22 H2 Z\"/><path d=\"M7 7 H17 V17 H7 Z\"/></svg>",
    ),
    (
      "curved_badge", "<svg viewBox=\"0 0 24 24\"><path d=\"M12 2 L20 6 V12 C20 17.5 16.5 21 12 22 C7.5 21 4 17.5 4 12 V6 Z\"/></svg>",
    ),
  ]
  println(
    "MoonMSDF M1 Vertical Slice — 32x32 Field -> 256x256 (8x) Reconstruction",
  )
  for item in shapes {
    let (name, xml) = item
    match @msdf.shape_from_svg_document(xml) {
      Err(_) => println("  [\{name}] parse failed")
      Ok(doc) =>
        match
          @msdf.autoframe_config(
            doc.shape,
            32,
            32,
            px_range=4.0,
            padding_px=4.0,
          ) {
          Err(_) => println("  [\{name}] config failed")
          Ok(cfg) =>
            match
              (
                @msdf.generate_field(doc.shape, Sdf, cfg),
                @msdf.generate_field(doc.shape, Msdf, cfg),
              ) {
              (Ok(sdf), Ok(msdf)) =>
                match
                  (
                    @msdf.evaluate_field_accuracy(doc.shape, sdf, 256, 256),
                    @msdf.evaluate_field_accuracy(doc.shape, msdf, 256, 256),
                  ) {
                  (Ok(ms), Ok(mm)) =>
                    println(
                      "METRIC \{name} sdf_iou=\{ms.iou} sdf_err=\{ms.error_pixels} msdf_iou=\{mm.iou} msdf_err=\{mm.error_pixels} ec_fixed=\{msdf.error_correction_stats.corrected_pixels}",
                    )
                  _ => println("  [\{name}] evaluation failed")
                }
              _ => println("  [\{name}] generation failed")
            }
        }
    }
  }

  // Emit deterministic 16x16 MSDF (RGB) and MTSDF (RGBA) PNGs for sharp_star
  // so external tools (e.g. Pillow + independent analytical SDF checker) can verify them.
  let star_xml = "<svg viewBox=\"0 0 100 100\"><path d=\"M50 5 L61 38 L96 38 L68 59 L79 93 L50 72 L21 93 L32 59 L4 38 L39 38 Z\"/></svg>"
  match @msdf.shape_from_svg_document(star_xml) {
    Ok(doc) =>
      match
        @msdf.autoframe_config(doc.shape, 16, 16, px_range=4.0, padding_px=2.0) {
        Ok(cfg) => {
          println(
            "PROJ scale_x=\{cfg.projection.scale.x} scale_y=\{cfg.projection.scale.y} tx=\{cfg.projection.translate.x} ty=\{cfg.projection.translate.y} px_range=\{cfg.px_range}",
          )
          match @msdf.generate_field(doc.shape, Msdf, cfg) {
            Ok(f) =>
              match @msdf.encode_field_png(f.bitmap) {
                Ok(png) => println("PNG_MSDF_HEX \{bytes_to_hex(png)}")
                Err(_) => println("PNG_MSDF_ERR")
              }
            Err(_) => println("MSDF_ERR")
          }
          match @msdf.generate_field(doc.shape, Mtsdf, cfg) {
            Ok(f) =>
              match @msdf.encode_field_png(f.bitmap) {
                Ok(png) => println("PNG_MTSDF_HEX \{bytes_to_hex(png)}")
                Err(_) => println("PNG_MTSDF_ERR")
              }
            Err(_) => println("MTSDF_ERR")
          }
        }
        Err(_) => println("CFG_ERR")
      }
    Err(_) => println("PARSE_ERR")
  }
}
