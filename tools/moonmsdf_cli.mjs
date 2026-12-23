#!/usr/bin/env node
/**
 * Thin file-I/O CLI host for MoonMSDF.
 *
 * All geometry, SVG/TTF parsing, edge coloring, SDF/PSDF/MSDF/MTSDF generation,
 * bilinear error correction, atlas packing, and PNG encoding execute inside
 * the compiled MoonBit `dingyu824/moonmsdf/exchange` module (`run_job_json`).
 */

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, "..");

async function loadExchange() {
  const candidates = [
    path.join(REPO_ROOT, "_build", "js", "release", "build", "exchange", "exchange.js"),
    path.join(REPO_ROOT, "_build", "js", "debug", "build", "exchange", "exchange.js"),
  ];
  for (const p of candidates) {
    if (fs.existsSync(p)) {
      return await import(pathToFileURL(p).href);
    }
  }
  console.error(
    "Error: compiled MoonBit JS module not found. Run `moon build --target js --release` first.",
  );
  process.exit(2);
}

function parseFlags(args) {
  const flags = {};
  for (let i = 0; i < args.length; i++) {
    const a = args[i];
    if (a.startsWith("--")) {
      const key = a.slice(2);
      const next = args[i + 1];
      if (next !== undefined && !next.startsWith("--")) {
        flags[key] = next;
        i++;
      } else {
        flags[key] = true;
      }
    }
  }
  return flags;
}

function writeFileChecked(outPath, data, force) {
  const resolved = path.resolve(outPath);
  fs.mkdirSync(path.dirname(resolved), { recursive: true });
  const flag = force ? "w" : "wx";
  try {
    fs.writeFileSync(resolved, data, { flag });
  } catch (err) {
    if (err && err.code === "EEXIST") {
      console.error(`Error: output file already exists (pass --force to overwrite): ${resolved}`);
      process.exit(3);
    }
    throw err;
  }
}

function printUsage() {
  console.log(`MoonMSDF CLI (thin Node host for dingyu824/moonmsdf)

Usage:
  node tools/moonmsdf_cli.mjs single --svg <in.svg> --out <out.png> [--mode msdf|mtsdf|sdf|psdf] [--size 32] [--px-range 4] [--padding 4] [--force]
  node tools/moonmsdf_cli.mjs ttf-glyph --ttf <font.ttf> --char <ch> --out <out.png> [--mode msdf|mtsdf|sdf] [--size 32] [--px-range 4] [--padding 4] [--force]
  node tools/moonmsdf_cli.mjs ttf-atlas --ttf <font.ttf> --charset <ascii|string> --out-png <atlas.png> --out-json <atlas.json> [--mode mtsdf|msdf] [--glyph-size 32] [--max-size 1024] [--force]
  node tools/moonmsdf_cli.mjs compare (--svg <in.svg> | --ttf <font.ttf> --char <ch>) [--size 32] [--upscale 8] [--out-json <out.json>] [--force]
  node tools/moonmsdf_cli.mjs job --in <job.json> [--out-json <resp.json>] [--out-png <out.png>] [--force]
`);
}

async function main() {
  const argv = process.argv.slice(2);
  if (argv.length === 0 || argv[0] === "-h" || argv[0] === "--help") {
    printUsage();
    process.exit(0);
  }
  const cmd = argv[0];
  const flags = parseFlags(argv.slice(1));
  const force = Boolean(flags.force);
  const { run_job_json } = await loadExchange();

  let jobObj = null;
  let outPng = flags.out || flags["out-png"] || null;
  let outJson = flags["out-json"] || null;

  if (cmd === "single") {
    if (!flags.svg || !outPng) {
      console.error("Error: `single` requires --svg <in.svg> and --out <out.png>");
      process.exit(1);
    }
    const svgXml = fs.readFileSync(path.resolve(flags.svg), "utf8");
    const size = Number(flags.size || 32);
    jobObj = {
      task: "single",
      svg_xml: svgXml,
      mode: flags.mode || "msdf",
      width: size,
      height: size,
      px_range: Number(flags["px-range"] || 4),
      padding_px: Number(flags.padding || 4),
      coloring: flags.coloring || "simple",
      error_correction: flags["error-correction"] || "edge_priority",
      include_png_hex: true,
      evaluate_scale: flags["eval-scale"] ? Number(flags["eval-scale"]) : 0,
    };
  } else if (cmd === "ttf-glyph") {
    if (!flags.ttf || !flags.char || !outPng) {
      console.error("Error: `ttf-glyph` requires --ttf <font.ttf> --char <ch> --out <out.png>");
      process.exit(1);
    }
    const ttfHex = fs.readFileSync(path.resolve(flags.ttf)).toString("hex");
    const cp = Array.from(String(flags.char))[0].codePointAt(0);
    const size = Number(flags.size || 32);
    jobObj = {
      task: "single",
      ttf_hex: ttfHex,
      codepoint: cp,
      mode: flags.mode || "msdf",
      width: size,
      height: size,
      px_range: Number(flags["px-range"] || 4),
      padding_px: Number(flags.padding || 4),
      include_png_hex: true,
    };
  } else if (cmd === "ttf-atlas") {
    if (!flags.ttf || !outPng || !outJson) {
      console.error("Error: `ttf-atlas` requires --ttf <font.ttf> --out-png <atlas.png> --out-json <atlas.json>");
      process.exit(1);
    }
    const ttfHex = fs.readFileSync(path.resolve(flags.ttf)).toString("hex");
    const charset = flags.charset || "ascii";
    let codepoints = [];
    if (charset === "ascii") {
      for (let cp = 0x20; cp <= 0x7e; cp++) codepoints.push(cp);
    } else if (charset === "ascii+accents") {
      for (let cp = 0x20; cp <= 0x7e; cp++) codepoints.push(cp);
      codepoints.push(0x00c2, 0x00c4, 0x00c7, 0x00c9, 0x00d1, 0x00dc);
    } else {
      codepoints = Array.from(String(charset)).map((c) => c.codePointAt(0));
    }
    const maxSize = Number(flags["max-size"] || 1024);
    jobObj = {
      task: "atlas",
      ttf_hex: ttfHex,
      codepoints,
      glyph_size: Number(flags["glyph-size"] || 32),
      mode: flags.mode || "mtsdf",
      max_width: maxSize,
      max_height: maxSize,
      cell_padding: Number(flags["cell-padding"] || 2),
      px_range: Number(flags["px-range"] || 4),
      include_png_hex: true,
    };
  } else if (cmd === "compare") {
    const size = Number(flags.size || 32);
    jobObj = {
      task: "compare",
      width: size,
      height: size,
      px_range: Number(flags["px-range"] || 4),
      padding_px: Number(flags.padding || 4),
      upscale: Number(flags.upscale || 8),
    };
    if (flags.svg) {
      jobObj.svg_xml = fs.readFileSync(path.resolve(flags.svg), "utf8");
    } else if (flags.ttf && flags.char) {
      jobObj.ttf_hex = fs.readFileSync(path.resolve(flags.ttf)).toString("hex");
      jobObj.codepoint = Array.from(String(flags.char))[0].codePointAt(0);
    } else {
      console.error("Error: `compare` requires --svg <in.svg> or (--ttf <font.ttf> --char <ch>)");
      process.exit(1);
    }
  } else if (cmd === "job") {
    if (!flags.in) {
      console.error("Error: `job` requires --in <job.json>");
      process.exit(1);
    }
    const rawText = fs.readFileSync(path.resolve(flags.in), "utf8");
    const respText = run_job_json(rawText);
    const resp = JSON.parse(respText);
    if (!resp.ok) {
      console.error(`MoonMSDF job failed [${resp.errorCode}]: ${resp.message}`);
      process.exit(1);
    }
    if (outPng && resp.pngHex) {
      writeFileChecked(outPng, Buffer.from(resp.pngHex, "hex"), force);
      delete resp.pngHex;
    }
    const formatted = JSON.stringify(resp, null, 2) + "\n";
    if (outJson) {
      writeFileChecked(outJson, formatted, force);
    } else {
      process.stdout.write(formatted);
    }
    process.exit(0);
  } else {
    console.error(`Error: unknown command '${cmd}'`);
    printUsage();
    process.exit(1);
  }

  const respText = run_job_json(JSON.stringify(jobObj));
  const resp = JSON.parse(respText);
  if (!resp.ok) {
    console.error(`MoonMSDF ${cmd} failed [${resp.errorCode}]: ${resp.message}`);
    process.exit(1);
  }

  if (outPng && resp.pngHex) {
    writeFileChecked(outPng, Buffer.from(resp.pngHex, "hex"), force);
  }
  if (cmd === "ttf-atlas" && outJson && resp.manifest) {
    writeFileChecked(outJson, JSON.stringify(resp.manifest, null, 2) + "\n", force);
    console.log(
      `Wrote ${resp.manifest.atlas.width}x${resp.manifest.atlas.height} ${resp.manifest.atlas.type.toUpperCase()} atlas (${resp.manifest.glyphs.length} glyphs) to ${outPng}`,
    );
  } else {
    delete resp.pngHex;
    const formatted = JSON.stringify(resp, null, 2) + "\n";
    if (outJson) {
      writeFileChecked(outJson, formatted, force);
    } else {
      process.stdout.write(formatted);
    }
  }
}

main().catch((err) => {
  console.error(err && err.message ? err.message : String(err));
  process.exit(1);
});
