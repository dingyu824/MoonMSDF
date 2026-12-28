import { run_job_json } from "./exchange.js";

const $ = (id) => document.getElementById(id);

const state = {
  ttfHex: "",
  ttfName: "dejavu_sans_subset.ttf",
  svgs: {},
  source: { kind: "ttf", char: "&" },
  lastCompare: null,
  lastMtsdfBytes: null,
  lastFields: null, // { sdf, noec, mtsdf } decoded ImageData
  lastAtlasPngBytes: null,
  lastAtlasManifest: null,
  atlasRgbImage: null,
};

function bytesToHex(u8) {
  const hex = new Array(u8.length);
  for (let i = 0; i < u8.length; i++) {
    hex[i] = u8[i].toString(16).padStart(2, "0");
  }
  return hex.join("");
}

function hexToBytes(hex) {
  const out = new Uint8Array(hex.length / 2);
  for (let i = 0; i < out.length; i++) {
    out[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
  }
  return out;
}

async function decodePngToPixels(pngBytes) {
  const blob = new Blob([pngBytes], { type: "image/png" });
  const bmp = await createImageBitmap(blob);
  const off = document.createElement("canvas");
  off.width = bmp.width;
  off.height = bmp.height;
  const ctx = off.getContext("2d");
  ctx.drawImage(bmp, 0, 0);
  const imgData = ctx.getImageData(0, 0, bmp.width, bmp.height);
  bmp.close();
  return imgData;
}

function median3(a, b, c) {
  return Math.max(Math.min(a, b), Math.min(Math.max(a, b), c));
}

function clamp01(v) {
  return v < 0 ? 0 : v > 1 ? 1 : v;
}

function renderUpscaledField(canvas, fieldImg, mode, pxRange, zoom, outlineWidth) {
  const fw = fieldImg.width;
  const fh = fieldImg.height;
  const outSize = 256;
  canvas.width = outSize;
  canvas.height = outSize;
  const ctx = canvas.getContext("2d");
  const out = ctx.createImageData(outSize, outSize);
  const dst = out.data;
  const src = fieldImg.data;
  const screenPxRange = pxRange * zoom * (outSize / (fw * zoom));
  const effRange = pxRange * (outSize / fw);
  const zoomScale = zoom / 8.0; // 8x fits full glyph; >8x zooms into center!

  for (let y = 0; y < outSize; y++) {
    const ny = ((y + 0.5) / outSize - 0.5) / zoomScale + 0.5;
    const fy = ny * fh - 0.5;
    const y0 = Math.max(0, Math.min(fh - 1, Math.floor(fy)));
    const y1 = Math.max(0, Math.min(fh - 1, y0 + 1));
    const ty = clamp01(fy - y0);

    for (let x = 0; x < outSize; x++) {
      const nx = ((x + 0.5) / outSize - 0.5) / zoomScale + 0.5;
      const fx = nx * fw - 0.5;
      const x0 = Math.max(0, Math.min(fw - 1, Math.floor(fx)));
      const x1 = Math.max(0, Math.min(fw - 1, x0 + 1));
      const tx = clamp01(fx - x0);

      const i00 = (y0 * fw + x0) * 4;
      const i10 = (y0 * fw + x1) * 4;
      const i01 = (y1 * fw + x0) * 4;
      const i11 = (y1 * fw + x1) * 4;

      const sampleCh = (c) => {
        const top = src[i00 + c] + (src[i10 + c] - src[i00 + c]) * tx;
        const bot = src[i01 + c] + (src[i11 + c] - src[i01 + c]) * tx;
        return (top + (bot - top) * ty) / 255.0;
      };

      let sd;
      if (mode === "sdf") {
        sd = sampleCh(0);
      } else {
        sd = median3(sampleCh(0), sampleCh(1), sampleCh(2));
      }
      const fillAlpha = clamp01(0.5 + (sd - 0.5) * effRange * zoomScale);

      // Background #070d1a, Fill #f8fafc, MTSDF Outline #38bdf8
      let r = 7, g = 13, b = 26;
      if (mode === "mtsdf" && outlineWidth > 0.001) {
        const trueSd = sampleCh(3);
        const outAlpha = clamp01(0.5 + (trueSd - (0.5 - outlineWidth)) * effRange * zoomScale);
        r = r * (1 - outAlpha) + 56 * outAlpha;
        g = g * (1 - outAlpha) + 189 * outAlpha;
        b = b * (1 - outAlpha) + 248 * outAlpha;
      }
      r = r * (1 - fillAlpha) + 248 * fillAlpha;
      g = g * (1 - fillAlpha) + 250 * fillAlpha;
      b = b * (1 - fillAlpha) + 252 * fillAlpha;

      const idx = (y * outSize + x) * 4;
      dst[idx] = Math.round(r);
      dst[idx + 1] = Math.round(g);
      dst[idx + 2] = Math.round(b);
      dst[idx + 3] = 255;
    }
  }
  ctx.putImageData(out, 0, 0);
}

function renderTexelsNearest(canvas, fieldImg) {
  const outSize = 256;
  canvas.width = outSize;
  canvas.height = outSize;
  const off = document.createElement("canvas");
  off.width = fieldImg.width;
  off.height = fieldImg.height;
  const octx = off.getContext("2d");
  // Drop alpha channel so RGBA MTSDF RGB texels display at full opacity
  const opaque = new ImageData(new Uint8ClampedArray(fieldImg.data), fieldImg.width, fieldImg.height);
  for (let i = 3; i < opaque.data.length; i += 4) opaque.data[i] = 255;
  octx.putImageData(opaque, 0, 0);

  const ctx = canvas.getContext("2d");
  ctx.imageSmoothingEnabled = false;
  ctx.clearRect(0, 0, outSize, outSize);
  ctx.drawImage(off, 0, 0, outSize, outSize);
}

function redrawPreviewOnly() {
  if (!state.lastFields) return;
  const pxRange = Number($("ctrl-pxrange").value);
  const zoom = Number($("ctrl-zoom").value);
  const outline = Number($("ctrl-outline").value);
  const size = Number($("ctrl-size").value);
  $("val-zoom").textContent = `${zoom}× (${size * zoom}px)`;
  $("val-outline").textContent = outline.toFixed(2);

  renderTexelsNearest($("cv-tex"), state.lastFields.mtsdf);
  renderUpscaledField($("cv-sdf"), state.lastFields.sdf, "sdf", pxRange, zoom, 0);
  renderUpscaledField($("cv-noec"), state.lastFields.noec, "msdf", pxRange, zoom, 0);
  renderUpscaledField($("cv-ec"), state.lastFields.mtsdf, "mtsdf", pxRange, zoom, outline);
}

async function runSingleLab() {
  const size = Number($("ctrl-size").value);
  const pxRange = Number($("ctrl-pxrange").value);
  const coloring = $("ctrl-coloring").value;
  const fillRule = $("ctrl-fillrule").value;
  $("val-size").textContent = `${size}×${size}`;
  $("val-pxrange").textContent = pxRange.toFixed(1);
  $("meta-tex").textContent = `${size}×${size} texels`;

  const srcPayload = {};
  let label = "";
  if (state.source.kind === "ttf") {
    const ch = Array.from(state.source.char || "A")[0];
    srcPayload.ttf_hex = state.ttfHex;
    srcPayload.codepoint = ch.codePointAt(0);
    label = `${state.ttfName} '${ch}' (U+${ch.codePointAt(0).toString(16).toUpperCase().padStart(4, "0")})`;
  } else if (state.source.kind === "svg_xml") {
    srcPayload.svg_xml = state.source.xml;
    label = state.source.label || "Custom SVG XML";
  } else {
    srcPayload.svg_path = state.source.path;
    srcPayload.mirror_y = 100;
    label = "Custom SVG Path";
  }

  $("single-status").textContent = `Computing ${label} in pure MoonBit...`;
  const t0 = performance.now();

  const common = {
    width: size,
    height: size,
    px_range: pxRange,
    padding_px: Math.max(2, Math.round(size / 8)),
    coloring,
    fill_rule: fillRule,
    ...srcPayload,
  };

  const rSdf = JSON.parse(run_job_json(JSON.stringify({ task: "single", mode: "sdf", include_png_hex: true, ...common })));
  if (!rSdf.ok) {
    $("single-status").textContent = `Error [${rSdf.errorCode}]: ${rSdf.message}`;
    return;
  }
  const rNoEc = JSON.parse(
    run_job_json(
      JSON.stringify({
        task: "single",
        mode: "msdf",
        error_correction: "disabled",
        include_png_hex: true,
        ...common,
      }),
    ),
  );
  const rMtsdf = JSON.parse(
    run_job_json(
      JSON.stringify({
        task: "single",
        mode: "mtsdf",
        error_correction: "edge_priority",
        include_png_hex: true,
        ...common,
      }),
    ),
  );
  const rCmp = JSON.parse(
    run_job_json(
      JSON.stringify({
        task: "compare",
        width: size,
        height: size,
        px_range: pxRange,
        padding_px: common.padding_px,
        upscale: Math.min(8, Math.max(4, Math.floor(256 / size))),
        fill_rule: fillRule,
        ...srcPayload,
      }),
    ),
  );
  const elapsed = performance.now() - t0;

  if (!rNoEc.ok || !rMtsdf.ok || !rCmp.ok) {
    const bad = !rNoEc.ok ? rNoEc : !rMtsdf.ok ? rMtsdf : rCmp;
    $("single-status").textContent = `Error [${bad.errorCode}]: ${bad.message}`;
    return;
  }

  const sdfBytes = hexToBytes(rSdf.pngHex);
  const noecBytes = hexToBytes(rNoEc.pngHex);
  const mtsdfBytes = hexToBytes(rMtsdf.pngHex);
  state.lastMtsdfBytes = mtsdfBytes;
  state.lastCompare = rCmp;

  const [sdfImg, noecImg, mtsdfImg] = await Promise.all([
    decodePngToPixels(sdfBytes),
    decodePngToPixels(noecBytes),
    decodePngToPixels(mtsdfBytes),
  ]);
  state.lastFields = { sdf: sdfImg, noec: noecImg, mtsdf: mtsdfImg };
  redrawPreviewOnly();

  $("meta-sdf").textContent = `IoU ${rCmp.sdf.iou.toFixed(4)} (${rCmp.sdf.errorPixels} err)`;
  $("meta-noec").textContent = `IoU ${rCmp.msdfNoEc.iou.toFixed(4)} (${rCmp.msdfNoEc.errorPixels} err)`;
  $("meta-ec").textContent = `IoU ${rCmp.msdf.iou.toFixed(4)} (${rCmp.msdf.errorPixels} err)`;
  const red =
    rCmp.sdf.errorPixels > 0
      ? `${((1 - rCmp.msdf.errorPixels / rCmp.sdf.errorPixels) * 100).toFixed(1)}% fewer errors vs SDF`
      : "Exact match";
  $("single-status").textContent =
    `${label} · Computed 4 passes + 8× metrics in ${elapsed.toFixed(1)} ms · ${red} · EC fixed ${rCmp.ecStats.correctedPixels} px · MTSDF PNG ${mtsdfBytes.length} B`;
}

async function runAtlasStudio() {
  const charsetMode = $("atlas-charset").value;
  let codepoints = [];
  if (charsetMode === "ascii") {
    for (let cp = 0x20; cp <= 0x7e; cp++) codepoints.push(cp);
  } else if (charsetMode === "ascii+accents") {
    for (let cp = 0x20; cp <= 0x7e; cp++) codepoints.push(cp);
    codepoints.push(0x00c2, 0x00c4, 0x00c7, 0x00c9, 0x00d1, 0x00dc);
  } else {
    const seen = new Set();
    for (const ch of Array.from($("atlas-custom").value || "MoonMSDF")) {
      const cp = ch.codePointAt(0);
      if (!seen.has(cp)) {
        seen.add(cp);
        codepoints.push(cp);
      }
    }
  }

  const glyphSize = Number($("atlas-glyph-size").value);
  const mode = $("atlas-mode").value;
  const pot = $("atlas-pot").checked;
  $("atlas-status").textContent = `Packing ${codepoints.length} glyphs (${glyphSize}×${glyphSize}, ${mode.toUpperCase()}) in MoonBit...`;

  // Let browser paint status update before synchronous compute
  await new Promise((r) => setTimeout(r, 20));
  const t0 = performance.now();
  const resp = JSON.parse(
    run_job_json(
      JSON.stringify({
        task: "atlas",
        ttf_hex: state.ttfHex,
        codepoints,
        glyph_size: glyphSize,
        mode,
        max_width: 2048,
        max_height: 2048,
        cell_padding: 2,
        power_of_two: pot,
        px_range: 4.0,
        include_png_hex: true,
      }),
    ),
  );
  const elapsed = performance.now() - t0;
  if (!resp.ok) {
    $("atlas-status").textContent = `Atlas error [${resp.errorCode}]: ${resp.message}`;
    return;
  }

  const pngBytes = hexToBytes(resp.pngHex);
  state.lastAtlasPngBytes = pngBytes;
  state.lastAtlasManifest = resp.manifest;
  $("btn-dl-atlas-png").disabled = false;
  $("btn-dl-atlas-json").disabled = false;

  const imgData = await decodePngToPixels(pngBytes);
  const w = imgData.width;
  const h = imgData.height;

  // RGB opaque panel
  const rgbData = new ImageData(new Uint8ClampedArray(imgData.data), w, h);
  const alphaData = new ImageData(w, h);
  for (let i = 0; i < imgData.data.length; i += 4) {
    const a = imgData.data[i + 3];
    rgbData.data[i + 3] = 255;
    alphaData.data[i] = a;
    alphaData.data[i + 1] = a;
    alphaData.data[i + 2] = a;
    alphaData.data[i + 3] = 255;
  }
  state.atlasRgbImage = rgbData;

  const cvRgb = $("cv-atlas-rgb");
  cvRgb.width = w;
  cvRgb.height = h;
  cvRgb.getContext("2d").putImageData(rgbData, 0, 0);

  const cvAlpha = $("cv-atlas-alpha");
  cvAlpha.width = w;
  cvAlpha.height = h;
  cvAlpha.getContext("2d").putImageData(alphaData, 0, 0);

  const placed = resp.manifest.glyphs.filter((g) => g.atlasBounds).length;
  $("atlas-dim").textContent = `${w}×${h} · ${placed} placed`;
  $("atlas-status").textContent =
    `Packed ${resp.manifest.glyphs.length} glyphs (${placed} non-empty) into ${w}×${h} ${mode.toUpperCase()} in ${elapsed.toFixed(1)} ms · PNG ${pngBytes.length.toLocaleString()} bytes`;
}

function setupAtlasHover() {
  const cv = $("cv-atlas-rgb");
  const inspectAt = (ev) => {
    if (!state.lastAtlasManifest || !state.atlasRgbImage) return;
    const rect = cv.getBoundingClientRect();
    const x = ((ev.clientX - rect.left) / rect.width) * cv.width;
    const y = ((ev.clientY - rect.top) / rect.height) * cv.height;
    const hit = state.lastAtlasManifest.glyphs.find(
      (g) =>
        g.atlasBounds &&
        x >= g.atlasBounds.x &&
        x <= g.atlasBounds.x + g.atlasBounds.width &&
        y >= g.atlasBounds.y &&
        y <= g.atlasBounds.y + g.atlasBounds.height,
    );
    const ctx = cv.getContext("2d");
    ctx.putImageData(state.atlasRgbImage, 0, 0);
    if (hit) {
      const ab = hit.atlasBounds;
      ctx.strokeStyle = "#34d399";
      ctx.lineWidth = 2;
      ctx.strokeRect(ab.x + 0.5, ab.y + 0.5, ab.width - 1, ab.height - 1);
      const ch = hit.codepoint !== undefined ? String.fromCodePoint(hit.codepoint) : hit.id;
      $("atlas-inspector").textContent = JSON.stringify({ char: ch, ...hit }, null, 2);
    }
  };
  cv.addEventListener("mousemove", inspectAt);
  cv.addEventListener("click", inspectAt);
}

function downloadBlob(blob, filename) {
  const url = URL.createObjectURL(blob);
  const a = document.createElement("a");
  a.href = url;
  a.download = filename;
  a.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

function buildPresetButtons() {
  const presets = [
    { label: "TTF 'A'", kind: "ttf", char: "A" },
    { label: "TTF '#'", kind: "ttf", char: "#" },
    { label: "TTF '&'", kind: "ttf", char: "&" },
    { label: "TTF 'É' (composite)", kind: "ttf", char: "É" },
    { label: "TTF 'g'", kind: "ttf", char: "g" },
    { label: "star.svg", kind: "svg_file", file: "star.svg" },
    { label: "lightning.svg", kind: "svg_file", file: "lightning.svg" },
    { label: "hollow_frame.svg", kind: "svg_file", file: "hollow_frame.svg" },
    { label: "shield_badge.svg", kind: "svg_file", file: "shield_badge.svg" },
    { label: "arrow_sharp.svg", kind: "svg_file", file: "arrow_sharp.svg" },
  ];
  const bar = $("preset-bar");
  presets.forEach((p, idx) => {
    const btn = document.createElement("button");
    btn.className = "preset-btn" + (idx === 2 ? " active" : "");
    btn.textContent = p.label;
    btn.addEventListener("click", () => {
      bar.querySelectorAll(".preset-btn").forEach((b) => b.classList.remove("active"));
      btn.classList.add("active");
      if (p.kind === "ttf") {
        $("glyph-char").value = p.char;
        state.source = { kind: "ttf", char: p.char };
      } else {
        const xml = state.svgs[p.file];
        $("svg-input").value = xml;
        state.source = { kind: "svg_xml", xml, label: p.file };
      }
      runSingleLab();
    });
    bar.appendChild(btn);
  });
}

async function init() {
  // Tabs
  document.querySelectorAll(".tab").forEach((t) => {
    t.addEventListener("click", () => {
      document.querySelectorAll(".tab").forEach((x) => {
        x.classList.remove("active");
        x.setAttribute("aria-selected", "false");
      });
      document.querySelectorAll(".panel").forEach((p) => p.classList.remove("active"));
      t.classList.add("active");
      t.setAttribute("aria-selected", "true");
      $(`tab-${t.dataset.tab}`).classList.add("active");
      if (t.dataset.tab === "atlas" && !state.lastAtlasManifest) {
        runAtlasStudio();
      }
    });
  });

  // Load built-in DejaVu Sans TTF & SVG presets
  const [ttfResp, presetsResp] = await Promise.all([
    fetch("./dejavu_sans_subset.ttf"),
    fetch("./presets.json"),
  ]);
  const ttfBuf = new Uint8Array(await ttfResp.arrayBuffer());
  state.ttfHex = bytesToHex(ttfBuf);
  state.svgs = (await presetsResp.json()).svgs;
  $("svg-input").value = state.svgs["star.svg"] || "";

  buildPresetButtons();
  setupAtlasHover();

  // Wire controls
  $("btn-run-glyph").addEventListener("click", () => {
    state.source = { kind: "ttf", char: $("glyph-char").value || "A" };
    runSingleLab();
  });
  $("btn-run-svg").addEventListener("click", () => {
    const raw = $("svg-input").value.trim();
    if (raw.startsWith("<")) {
      state.source = { kind: "svg_xml", xml: raw, label: "Custom SVG XML" };
    } else {
      state.source = { kind: "svg_path", path: raw };
    }
    runSingleLab();
  });
  $("file-upload").addEventListener("change", async (ev) => {
    const file = ev.target.files && ev.target.files[0];
    if (!file) return;
    if (file.name.toLowerCase().endsWith(".ttf")) {
      const buf = new Uint8Array(await file.arrayBuffer());
      state.ttfHex = bytesToHex(buf);
      state.ttfName = file.name;
      state.source = { kind: "ttf", char: $("glyph-char").value || "A" };
      runSingleLab();
    } else {
      const xml = await file.text();
      $("svg-input").value = xml;
      state.source = { kind: "svg_xml", xml, label: file.name };
      runSingleLab();
    }
  });

  for (const id of ["ctrl-size", "ctrl-pxrange", "ctrl-coloring", "ctrl-fillrule"]) {
    $(id).addEventListener("change", runSingleLab);
  }
  $("ctrl-pxrange").addEventListener("input", () => {
    $("val-pxrange").textContent = Number($("ctrl-pxrange").value).toFixed(1);
  });
  $("ctrl-zoom").addEventListener("input", redrawPreviewOnly);
  $("ctrl-outline").addEventListener("input", redrawPreviewOnly);

  $("btn-dl-png").addEventListener("click", () => {
    if (state.lastMtsdfBytes) {
      downloadBlob(new Blob([state.lastMtsdfBytes], { type: "image/png" }), "moonmsdf_mtsdf.png");
    }
  });
  $("btn-dl-json").addEventListener("click", () => {
    if (state.lastCompare) {
      downloadBlob(
        new Blob([JSON.stringify(state.lastCompare, null, 2) + "\n"], { type: "application/json" }),
        "moonmsdf_compare.json",
      );
    }
  });

  $("atlas-charset").addEventListener("change", () => {
    $("atlas-custom-wrap").style.display = $("atlas-charset").value === "custom" ? "flex" : "none";
  });
  $("btn-build-atlas").addEventListener("click", runAtlasStudio);
  $("btn-dl-atlas-png").addEventListener("click", () => {
    if (state.lastAtlasPngBytes) {
      downloadBlob(new Blob([state.lastAtlasPngBytes], { type: "image/png" }), "moonmsdf_atlas.png");
    }
  });
  $("btn-dl-atlas-json").addEventListener("click", () => {
    if (state.lastAtlasManifest) {
      downloadBlob(
        new Blob([JSON.stringify(state.lastAtlasManifest, null, 2) + "\n"], { type: "application/json" }),
        "moonmsdf_atlas.json",
      );
    }
  });

  await runSingleLab();
}

init().catch((err) => {
  $("single-status").textContent = `Initialization error: ${err && err.message ? err.message : String(err)}`;
});
