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
                      "  [\{name}] SDF IoU=\{ms.iou} (err=\{ms.error_pixels}) | MSDF IoU=\{mm.iou} (err=\{mm.error_pixels}, ec_fixed=\{msdf.error_correction_stats.corrected_pixels})",
                    )
                  _ => println("  [\{name}] evaluation failed")
                }
              _ => println("  [\{name}] generation failed")
            }
        }
    }
  }
}
