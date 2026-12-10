///|
fn main {
  let req =
    #|{"task":"compare","svg_path":"M4 11 H15 L10.5 6.5 L12 5 L19 12 L12 19 L10.5 17.5 L15 13 H4 Z","mirror_y":24,"width":32,"height":32,"px_range":4,"padding_px":4,"upscale":8}
  let resp = @msdf.run_job_json(req)
  println("05_sdf_vs_msdf: \{resp}")
}
