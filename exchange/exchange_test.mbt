///|
test "exchange runs single, compare, and atlas JSON jobs and rejects malformed inputs" {
  let single_req =
    #|{"task":"single","svg_path":"M0 0 H10 V10 H0 Z","mode":"msdf","width":16,"height":16,"px_range":4,"padding_px":2,"evaluate_scale":4,"include_png_hex":true}
  let single_out = @exchange.run_job_json(single_req)
  let single_json = try @json.parse(single_out[:]) catch {
    _ => abort("single output invalid json")
  } noraise {
    j => j
  }
  match single_json {
    Object(m) => {
      assert_true(m.get("ok") is Some(True))
      assert_true(m.get("pngHex") is Some(String(_)))
      assert_true(m.get("metrics") is Some(Object(_)))
    }
    _ => abort("expected json object")
  }

  let cmp_req =
    #|{"task":"compare","svg_path":"M50 5 L61 38 L96 38 L68 59 L79 93 L50 72 L21 93 L32 59 L4 38 L39 38 Z","mirror_y":100,"width":24,"height":24,"upscale":4}
  let cmp_out = @exchange.run_job_json(cmp_req)
  let cmp_json = try @json.parse(cmp_out[:]) catch {
    _ => abort("compare output invalid json")
  } noraise {
    j => j
  }
  match cmp_json {
    Object(m) => {
      assert_true(m.get("ok") is Some(True))
      assert_true(m.get("sdf") is Some(Object(_)))
      assert_true(m.get("msdf") is Some(Object(_)))
    }
    _ => abort("expected compare object")
  }

  let atlas_req =
    #|{"task":"atlas","mode":"mtsdf","max_width":128,"max_height":128,"items":[{"id":"sq","svg_path":"M0 0 H10 V10 H0 Z","width":16,"height":16},{"id":"tri","svg_path":"M0 0 L10 0 L5 10 Z","width":16,"height":16}]}
  let atlas_out = @exchange.run_job_json(atlas_req)
  let atlas_json = try @json.parse(atlas_out[:]) catch {
    _ => abort("atlas output invalid json")
  } noraise {
    j => j
  }
  match atlas_json {
    Object(m) => assert_true(m.get("ok") is Some(True))
    _ => abort("expected atlas object")
  }

  // Malformed JSON and unknown task return structured ok:false error
  let bad = @exchange.run_job_json("{broken")
  assert_true(bad.contains("\"ok\":false"))
  assert_true(bad.contains("INVALID_JSON"))

  let unknown = @exchange.run_job_json("{\"task\":\"nope\"}")
  assert_true(unknown.contains("\"ok\":false"))
  assert_true(unknown.contains("INVALID_CONFIG"))
}
