// Quality investigation CLI for the lobby island sheet (read-only for artwork). Archived
// investigation tooling: the approved chain (area+unsharp, gated shadow, adaptive palette 48,
// 1.5x/2x targets) now lives in the pipeline (tools/assets/pixel.mjs). Canonical user previews
// come from `node tools/asset-pipeline.mjs preview lobby_island`; this lab only reproduces
// the original Phase 1-relative measurements recorded in assets/QUALITY_INVESTIGATION.md.
// Usage:
//   node tools/asset-quality-lab.mjs stats
//   node tools/asset-quality-lab.mjs compare
// Writes images to assets/previews/lobby_island/lab/ (git-ignored). Never approves, extracts,
// processes or uploads anything.
import { mkdirSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { encodePng } from "./assets/png.mjs";
import { loadSheetMap, renderContactSheet } from "./assets/sheet.mjs";
import { cropImage, resizeNearest, countColors, createImage, blit } from "./assets/pixel.mjs";

const labPixel = { createImage, blit };
import {
  convertLab,
  measureAgainstSource,
  renderOriginalAtDisplay,
  renderLabCompare,
  drawText,
} from "./assets/lab.mjs";

const root = process.cwd();
const MAP_ID = "lobby_island";
const OUT_REL = `assets/previews/${MAP_ID}/lab`;
const OUT_DIR = join(root, OUT_REL);

function loadAll() {
  const loaded = loadSheetMap(root, MAP_ID);
  if (loaded.problems.length > 0 || !loaded.img) {
    console.error("Cannot load sheet map:", loaded.problems);
    process.exit(1);
  }
  // Archived investigation: its variants are expressed relative to the Phase 1 targets.
  // The sheet map now stores the approved targets (Phase 1 target * scale, 1.5x or 2x for
  // heroes), so divide the scale back out to reproduce the original measurements.
  loaded.map.items = loaded.map.items.map((item) =>
    item.scale ? { ...item, approvedTarget: item.target, target: [Math.round(item.target[0] / item.scale), Math.round(item.target[1] / item.scale)] } : item);
  return loaded;
}

function aggregate(rows, key) {
  const buckets = new Map();
  for (const row of rows) {
    const grp = row.category;
    const b = buckets.get(grp) || { n: 0, deltaE: 0, rmse: 0, pixels: 0, alpha: 0 };
    const m = row.metrics[key];
    b.n++; b.deltaE += m.deltaE; b.rmse += m.rmse; b.alpha += m.alphaError; b.pixels += m.pixels;
    buckets.set(grp, b);
  }
  return buckets;
}

function printTable(title, rows, variants) {
  console.log(`\n=== ${title} (mean error vs original at intended display size; lower is better) ===`);
  const overall = {};
  for (const v of variants) overall[v] = { deltaE: 0, rmse: 0, alpha: 0, n: 0 };
  for (const row of rows) {
    for (const v of variants) {
      const m = row.metrics[v];
      overall[v].deltaE += m.deltaE; overall[v].rmse += m.rmse; overall[v].alpha += m.alphaError; overall[v].n++;
    }
  }
  console.log("ALL 64 ITEMS".padEnd(34), variants.map((v) => v.padStart(12)).join(" "));
  console.log("mean Lab delta-E".padEnd(34), variants.map((v) => (overall[v].deltaE / overall[v].n).toFixed(2).padStart(12)).join(" "));
  console.log("mean RGB RMSE".padEnd(34), variants.map((v) => (overall[v].rmse / overall[v].n).toFixed(1).padStart(12)).join(" "));
  console.log("mean alpha error".padEnd(34), variants.map((v) => (overall[v].alpha / overall[v].n).toFixed(3).padStart(12)).join(" "));
  const cats = [...new Set(rows.map((r) => r.category))];
  for (const cat of cats) {
    const sub = rows.filter((r) => r.category === cat);
    const line = (label, pick) => {
      const vals = variants.map((v) => {
        const s = sub.reduce((acc, r) => acc + pick(r.metrics[v]), 0) / sub.length;
        return s.toFixed(2).padStart(12);
      });
      console.log(`  ${label.padEnd(18)}${cat.padEnd(12)}`, vals.join(" "));
    };
    line("delta-E", (m) => m.deltaE);
    line("RMSE", (m) => m.rmse);
  }
}

function cmdStats() {
  const { img, map } = loadAll();
  mkdirSync(OUT_DIR, { recursive: true });
  const variants = [
    "areaKeep", "areaSmart", "median48", "hard48",
    "nearestSm", "medianSmartAd48", "domMed48", "domMedAd48", "domOutAd48", "medoidAd48", "sharpAd48",
  ];
  const rows = [];
  for (let i = 0; i < map.items.length; i++) {
    const item = map.items[i];
    const [cx, cy, cw, ch] = item.crop;
    const crop = cropImage(img, cx, cy, cw, ch);
    const metrics = {};
    const conv = (opts) => convertLab(img, item, opts);
    // Stage attribution variants (all at current target size, fit, not cropped).
    metrics.areaKeep = measureAgainstSource(crop, conv({ method: "area", shadowMode: "keep", paletteColors: null }).image);
    metrics.areaSmart = measureAgainstSource(crop, conv({ method: "area", shadowMode: "smart", paletteColors: null }).image);
    metrics.median48 = measureAgainstSource(crop, conv({ method: "area", shadowMode: "smart", paletteColors: 48, palette: "median" }).image);
    metrics.hard48 = measureAgainstSource(crop, conv({ method: "area", shadowMode: "hard", paletteColors: 48, palette: "median" }).image);
    // Downscale experiments (all smart shadow + palette 48).
    metrics.nearestSm = measureAgainstSource(crop, conv({ method: "nearest", paletteColors: 48, palette: "median" }).image);
    metrics.domMed48 = measureAgainstSource(crop, conv({ method: "dominant", paletteColors: 48, palette: "median", downscaleOptions: { outline: false } }).image);
    metrics.medianSmartAd48 = measureAgainstSource(crop, conv({ method: "area", paletteColors: 48, palette: "adaptive" }).image);
    metrics.domMedAd48 = measureAgainstSource(crop, conv({ method: "dominant", paletteColors: 48, palette: "adaptive", downscaleOptions: { outline: false } }).image);
    metrics.domOutAd48 = measureAgainstSource(crop, conv({ method: "dominant", paletteColors: 48, palette: "adaptive", downscaleOptions: { outline: true } }).image);
    metrics.medoidAd48 = measureAgainstSource(crop, conv({ method: "medoid", paletteColors: 48, palette: "adaptive" }).image);
    metrics.sharpAd48 = measureAgainstSource(crop, conv({ method: "sharp", paletteColors: 48, palette: "adaptive", downscaleOptions: { sharpen: 1.0 } }).image);
    rows.push({ index: i, id: item.id, category: item.category, target: item.target, source: [cw, ch], colors: countColors(crop), metrics });
  }
  printTable("Stage and method comparison at CURRENT target sizes", rows, variants);

  // Palette tests at the best-looking structure-preserving method (dominant + adaptive).
  console.log("\n=== Palette size test (dominant downscale + smart shadow + adaptive k-means palette) ===");
  const palVariants = [16, 24, 32, 48, 64, 96, 0];
  const palRows = [];
  for (let i = 0; i < map.items.length; i++) {
    const item = map.items[i];
    const [cx, cy, cw, ch] = item.crop;
    const crop = cropImage(img, cx, cy, cw, ch);
    const metrics = {};
    for (const p of palVariants) {
      const out = convertLab(img, item, { method: "dominant", palette: "adaptive", paletteColors: p });
      if (p > 0) metrics[`p${p}`] = measureAgainstSource(crop, out.image);
      else metrics.pTrue = measureAgainstSource(crop, out.image);
    }
    // median cut for reference at 32/48/64
    for (const p of [32, 48, 64]) {
      const out = convertLab(img, item, { method: "dominant", palette: "median", paletteColors: p });
      metrics[`m${p}`] = measureAgainstSource(crop, out.image);
    }
    palRows.push({ index: i, id: item.id, category: item.category, metrics });
  }
  const pv = palVariants.map((p) => (p === 0 ? "pTrue" : `p${p}`)).concat(["m32", "m48", "m64"]);
  console.log("variant".padEnd(8), pv.map((v) => v.padStart(8)).join(" "));
  console.log("mean dE", " ".repeat(1), pv.map((v) => (palRows.reduce((s, r) => s + r.metrics[v].deltaE, 0) / palRows.length).toFixed(2).padStart(8)).join(" "));
  console.log("mean RMSE", "  ", pv.map((v) => (palRows.reduce((s, r) => s + r.metrics[v].rmse, 0) / palRows.length).toFixed(1).padStart(8)).join(" "));

  // Resolution test at dominant + adaptive palette 48.
  console.log("\n=== Target resolution test (dominant downscale + adaptive palette 48) ===");
  const scales = [1, 1.25, 1.5, 2];
  const resByCategory = {};
  for (let i = 0; i < map.items.length; i++) {
    const item = map.items[i];
    const [cx, cy, cw, ch] = item.crop;
    const crop = cropImage(img, cx, cy, cw, ch);
    for (const s of scales) {
      const target = [Math.round(item.target[0] * s), Math.round(item.target[1] * s)];
      const out = convertLab(img, { ...item, target }, { method: "dominant", palette: "adaptive", paletteColors: 48 });
      const m = measureAgainstSource(crop, out.image);
      const key = `${item.category}`;
      resByCategory[key] = resByCategory[key] || {};
      resByCategory[key][s] = resByCategory[key][s] || { deltaE: 0, rmse: 0, n: 0, up: 0, down: 0 };
      const b = resByCategory[key][s];
      b.deltaE += m.deltaE; b.rmse += m.rmse; b.n++;
      // detail ratio: source pixels per art pixel in the longest axis
      b.up += out.alphaStats.keptAlpha || 0;
    }
  }
  console.log("category".padEnd(14), scales.map((s) => `${s}x dE`.padStart(12)).join(" "));
  for (const [cat, data] of Object.entries(resByCategory)) {
    console.log(cat.padEnd(14), scales.map((s) => (data[s].deltaE / data[s].n).toFixed(2).padStart(12)).join(" "));
  }
  const all = scales.map((s) => Object.values(resByCategory).reduce((acc, d) => acc + d[s].deltaE, 0) / Object.values(resByCategory).reduce((acc, d) => acc + d[s].n, 0));
  console.log("all".padEnd(14), all.map((v) => v.toFixed(2).padStart(12)).join(" "));

  writeFileSync(join(OUT_DIR, "stats.json"), JSON.stringify({ rows, resByCategory }, null, 2));
  console.log("\nstats.json written.");
}

// Selected showcase items: the detailed / important objects plus one of each category.
const SHOWCASE = [
  "foliage_sakura_great", "foliage_sakura", "foliage_tree_purple", "foliage_tree_green",
  "foliage_cherry_weeping", "foliage_stump", "foliage_bush_cluster", "foliage_fern",
  "ground_tile_grass", "ground_tile_stone_c", "ground_dock_set", "ground_rim_corner_a",
  "terrain_cliff_grass", "terrain_cliff_float_vines", "terrain_rock_big",
  "struct_fountain", "struct_arch", "struct_bridge", "struct_notice_board", "struct_crane",
  "struct_bench", "struct_lantern_double", "struct_rope_fence", "struct_signpost",
];

function findItem(map, id) {
  return map.items.find((it) => it.id === id);
}

function displayCell(img, item, conv, display, background = null) {
  // Convert at target size, then expand to display size with nearest (the in-game look).
  const up = resizeNearest(conv.image, conv.image.width * display, conv.image.height * display);
  return up;
}

function cmdCompare() {
  const { img, map } = loadAll();
  mkdirSync(OUT_DIR, { recursive: true });

  // 1) Downscale method comparison at CURRENT target sizes, small palette = 48, display 3x.
  {
    const display = 3;
    const cols = [
      { key: "orig", label: "ORIGINAL" },
      { key: "area", label: "AREA+MED48" },
      { key: "nearest", label: "NEAREST+MED48" },
      { key: "dominant", label: "DOMINANT+AD48" },
      { key: "medoid", label: "MEDOID+AD48" },
      { key: "sharp", label: "AREA+SHARP+AD48" },
    ];
    const rows = [];
    for (const id of SHOWCASE) {
      const item = findItem(map, id);
      if (!item) continue;
      const index = map.items.indexOf(item);
      const [tw, th] = item.target;
      const cells = [];
      cells.push({ label: "orig", image: renderOriginalAtDisplay(img, item, tw * display, th * display) });
      const defs = [
        ["area", { method: "area", palette: "median" }],
        ["nearest", { method: "nearest", palette: "median" }],
        ["dominant", { method: "dominant", palette: "adaptive" }],
        ["medoid", { method: "medoid", palette: "adaptive" }],
        ["sharp", { method: "sharp", palette: "adaptive", downscaleOptions: { sharpen: 1.0 } }],
      ];
      for (const [key, opts] of defs) {
        const c = convertLab(img, item, { ...opts, paletteColors: 48 });
        cells.push({ label: key.toUpperCase(), image: displayCell(img, item, c, display) });
      }
      rows.push({ index, id, cells });
    }
    const out = renderLabCompare(rows, { headers: ["ORIGINAL AT DISPLAY SIZE", "AREA (CURRENT)", "NEAREST", "DOMINANT+ADAPTIVE", "MEDOID+ADAPTIVE", "AREA+SHARP+ADAPTIVE"], drawLabel: drawText, headerH: 20, labelH: 12, pad: 10 });
    writeFileSync(join(OUT_DIR, "compare-downscale-methods.png"), encodePng(out));
    console.log("wrote compare-downscale-methods.png", out.width + "x" + out.height);
  }

  // 2) Resolution + improved method comparison (the main decision image).
  // Columns: original at display size, current pipeline at 1x, improved 1x, improved 1.5x, improved 2x.
  // All columns have the same on-screen size (the 1.5x/2x targets use a smaller studs/px so the
  // object keeps its intended world size). Display = 2 screen px per 1x art pixel.
  {
    const baseDisplay = 2;
    const cols = [
      { key: "orig", label: "ORIGINAL" },
      { key: "current", label: "CURRENT 1x" },
      { key: "new1", label: "NEW DOM+AD48 1x" },
      { key: "new15", label: "NEW 1.5x" },
      { key: "new2", label: "NEW 2x" },
    ];
    const rows = [];
    for (const id of SHOWCASE) {
      const item = findItem(map, id);
      if (!item) continue;
      const index = map.items.indexOf(item);
      const [tw, th] = item.target;
      const cells = [];
      cells.push({ label: "orig", image: renderOriginalAtDisplay(img, item, tw * baseDisplay, th * baseDisplay) });
      const cur = convertLab(img, item, { method: "area", palette: "median", paletteColors: 48 });
      cells.push({ label: "current", image: displayCell(img, item, cur, baseDisplay) });
      for (const s of [1, 1.5, 2]) {
        const target = [Math.round(tw * s), Math.round(th * s)];
        const c = convertLab(img, { ...item, target }, { method: "dominant", palette: "adaptive", paletteColors: 48 });
        // Scale so every column shows the object at the same physical size.
        const up = resizeNearest(c.image, Math.round(target[0] * baseDisplay / s), Math.round(target[1] * baseDisplay / s));
        cells.push({ label: `new${s}x`, image: up });
      }
      rows.push({ index, id, cells });
    }
    const out = renderLabCompare(rows, { headers: ["ORIGINAL (SMOOTH)", "CURRENT pipeline 48c", "DOMINANT + ADAPTIVE 48c 1x", "SAME at 1.5x target", "SAME at 2x target"], drawLabel: drawText, headerH: 20, labelH: 12, pad: 10 });
    writeFileSync(join(OUT_DIR, "compare-resolution-approaches.png"), encodePng(out));
    console.log("wrote compare-resolution-approaches.png", out.width + "x" + out.height);
  }

  // 3) Palette size comparison on the improved method at 1.5x target for the most detailed items.
  {
    const ids = ["foliage_sakura_great", "foliage_sakura", "struct_fountain", "struct_notice_board", "struct_crane", "terrain_cliff_float_vines", "foliage_tree_purple", "foliage_bush_cluster", "terrain_rock_big", "struct_arch", "ground_tile_stone_c", "struct_bench"];
    const scale = 1.5;
    const display = 2;
    const palCols = [null, 32, 48, 64, 96];
    const rows = [];
    for (const id of ids) {
      const item = findItem(map, id);
      if (!item) continue;
      const index = map.items.indexOf(item);
      const [tw, th] = item.target;
      const target = [Math.round(tw * scale), Math.round(th * scale)];
      const cells = [];
      cells.push({ label: "orig", image: renderOriginalAtDisplay(img, item, Math.round(tw * display), Math.round(th * display)) });
      for (const p of palCols) {
        const c = convertLab(img, { ...item, target }, { method: "dominant", palette: "adaptive", paletteColors: p });
        const up = resizeNearest(c.image, Math.round(target[0] * display / scale), Math.round(target[1] * display / scale));
        cells.push({ label: p === null ? "true" : `${p}c`, image: up });
      }
      rows.push({ index, id, cells });
    }
    const out = renderLabCompare(rows, { headers: ["ORIGINAL", "DOM TRUE COLOR", "ADAPTIVE 32", "ADAPTIVE 48", "ADAPTIVE 64", "ADAPTIVE 96"], drawLabel: drawText, headerH: 20, labelH: 12, pad: 10 });
    writeFileSync(join(OUT_DIR, "compare-palette-adaptive.png"), encodePng(out));
    console.log("wrote compare-palette-adaptive.png", out.width + "x" + out.height);
  }

  // 4) Shadow handling comparison on a few detailed items.
  {
    const ids = ["foliage_sakura_great", "foliage_sakura", "struct_fountain", "terrain_cliff_grass", "foliage_tree_green", "struct_arch"];
    const display = 3;
    const rows = [];
    for (const id of ids) {
      const item = findItem(map, id);
      if (!item) continue;
      const index = map.items.indexOf(item);
      const [tw, th] = item.target;
      const cells = [];
      cells.push({ label: "orig", image: renderOriginalAtDisplay(img, item, tw * display, th * display) });
      for (const mode of ["keep", "smart", "hard"]) {
        const c = convertLab(img, item, { method: "dominant", palette: "adaptive", paletteColors: 48, shadowMode: mode });
        cells.push({ label: mode, image: resizeNearest(c.image, tw * display, th * display) });
      }
      rows.push({ index, id, cells });
    }
    const out = renderLabCompare(rows, { headers: ["ORIGINAL", "KEEP ALPHA", "SMART SHADOW", "HARD ALPHA"], drawLabel: drawText, headerH: 20, labelH: 12, pad: 10 });
    writeFileSync(join(OUT_DIR, "compare-shadow-modes.png"), encodePng(out));
    console.log("wrote compare-shadow-modes.png", out.width + "x" + out.height);
  }
}

// 5) Per-item close-ups at large, integer pixel zoom (display base 6 for 1x, 4 for 1.5x, 3 for 2x).
function cmdCloseups() {
  const { img, map } = loadAll();
  mkdirSync(OUT_DIR, { recursive: true });
  const ids = process.argv.slice(3).length > 0 ? process.argv.slice(3) : ["foliage_sakura_great", "struct_fountain", "struct_notice_board", "struct_arch", "foliage_sakura"];
  const base = 6;
  for (const id of ids) {
    const item = findItem(map, id);
    if (!item) { console.log("unknown item", id); continue; }
    const index = map.items.indexOf(item);
    const [tw, th] = item.target;
    const cells = [];
    cells.push({ label: "orig", image: renderOriginalAtDisplay(img, item, tw * base, th * base) });
    const cur = convertLab(img, item, { method: "area", palette: "median", paletteColors: 48 });
    cells.push({ label: "current", image: resizeNearest(cur.image, tw * base, th * base) });
    for (const s of [1, 1.5, 2]) {
      const target = [Math.round(tw * s), Math.round(th * s)];
      const c = convertLab(img, { ...item, target }, { method: "dominant", palette: "adaptive", paletteColors: 48 });
      const zoom = Math.round((base / s) * 100) / 100;
      // integer zoom needed: use base 6 -> 1x=6, 1.5x=4, 2x=3
      const z = s === 1 ? 6 : s === 1.5 ? 4 : 3;
      cells.push({ label: `new${s}x`, image: resizeNearest(c.image, target[0] * z, target[1] * z) });
    }
    // Same physical canvas size for every column: crop/pad cells to tw*base x th*base (centered).
    const cw = tw * base, ch = th * base;
    const aligned = cells.map((cell) => {
      const im = cell.image;
      if (im.width === cw && im.height === ch) return cell;
      const { createImage, blit } = labPixel;
      const out = createImage(cw, ch);
      blit(out, im, Math.floor((cw - im.width) / 2), ch - im.height);
      return { ...cell, image: out };
    });
    const out = renderLabCompare([{ index, id, cells: aligned }], {
      headers: ["ORIGINAL (SMOOTH)", "CURRENT AREA+MED48 1x", "DOMINANT+AD48 1x", "DOMINANT+AD48 1.5x", "DOMINANT+AD48 2x"],
      drawLabel: drawText, headerH: 20, labelH: 12, pad: 10,
    });
    const file = join(OUT_DIR, `closeup-${id}.png`);
    writeFileSync(file, encodePng(out));
    console.log(`wrote closeup-${id}.png ${out.width}x${out.height}`);
  }
}

// 6) Method close-ups at 1.5x target size (same physical size as 1x, so pixel size is finer).
function cmdMethods() {
  const { img, map } = loadAll();
  mkdirSync(OUT_DIR, { recursive: true });
  const ids = process.argv.slice(3).length > 0 ? process.argv.slice(3) : ["foliage_sakura_great", "struct_fountain", "struct_notice_board", "struct_arch", "foliage_sakura", "terrain_cliff_grass"];
  const base = 6;
  for (const id of ids) {
    const item = findItem(map, id);
    if (!item) { console.log("unknown item", id); continue; }
    const index = map.items.indexOf(item);
    const [tw, th] = item.target;
    const cw = tw * base, ch = th * base;
    const padCell = (im) => {
      if (im.width === cw && im.height === ch) return im;
      const out = createImage(cw, ch);
      blit(out, im, Math.floor((cw - im.width) / 2), ch - im.height);
      return out;
    };
    const cells = [];
    cells.push({ label: "orig", image: renderOriginalAtDisplay(img, item, cw, ch) });
    const cur = convertLab(img, item, { method: "area", palette: "median", paletteColors: 48 });
    cells.push({ label: "current", image: resizeNearest(cur.image, cw, ch) });
    const variants = [
      ["area15", { method: "area", palette: "adaptive", shadowMode: "smart" }],
      ["hybrid15", { method: "hybrid", palette: "adaptive", shadowMode: "gated" }],
      ["dom15", { method: "dominant", palette: "adaptive", shadowMode: "smart" }],
      ["sharp15", { method: "sharp", palette: "adaptive", shadowMode: "smart", downscaleOptions: { sharpen: 1.0 } }],
    ];
    for (const [label, opts] of variants) {
      const target = [Math.round(tw * 1.5), Math.round(th * 1.5)];
      const c = convertLab(img, { ...item, target }, { ...opts, paletteColors: 48 });
      cells.push({ label, image: padCell(resizeNearest(c.image, target[0] * 4, target[1] * 4)) });
    }
    const out = renderLabCompare([{ index, id, cells }], {
      headers: ["ORIGINAL", "CURRENT 1x", "AREA 1.5x", "HYBRID+GATED 1.5x", "DOMINANT 1.5x", "SHARP 1.5x"],
      drawLabel: drawText, headerH: 20, labelH: 12, pad: 10,
    });
    writeFileSync(join(OUT_DIR, `methods-${id}.png`), encodePng(out));
    console.log(`wrote methods-${id}.png ${out.width}x${out.height}`);
  }
}

// 7) Candidate comparison: current 1x vs sharp+gated at 1.5x and 2x vs dominant+gated at 2x.
function cmdCandidates() {
  const { img, map } = loadAll();
  mkdirSync(OUT_DIR, { recursive: true });
  const ids = process.argv.slice(3).length > 0 ? process.argv.slice(3) : ["foliage_sakura_great", "struct_fountain", "struct_notice_board", "struct_arch", "foliage_sakura", "terrain_cliff_grass"];
  const base = 6;
  for (const id of ids) {
    const item = findItem(map, id);
    if (!item) { console.log("unknown item", id); continue; }
    const index = map.items.indexOf(item);
    const [tw, th] = item.target;
    const cw = tw * base, ch = th * base;
    const padCell = (im) => {
      if (im.width === cw && im.height === ch) return im;
      const out = createImage(cw, ch);
      blit(out, im, Math.floor((cw - im.width) / 2), ch - im.height);
      return out;
    };
    const cells = [];
    cells.push({ label: "orig", image: renderOriginalAtDisplay(img, item, cw, ch) });
    const cur = convertLab(img, item, { method: "area", palette: "median", paletteColors: 48 });
    cells.push({ label: "current", image: resizeNearest(cur.image, cw, ch) });
    const specs = [
      ["sharp15", 1.5, { method: "sharp", palette: "adaptive", shadowMode: "gated", downscaleOptions: { sharpen: 0.9, sharpenThreshold: 3 } }],
      ["sharp20", 2, { method: "sharp", palette: "adaptive", shadowMode: "gated", downscaleOptions: { sharpen: 0.9, sharpenThreshold: 3 } }],
      ["hyblend20", 2, { method: "hybrid", palette: "adaptive", shadowMode: "gated", downscaleOptions: { edgeThreshold: 28, outlineMin: 0.28 } }],
    ];
    for (const [label, s, opts] of specs) {
      const target = [Math.round(tw * s), Math.round(th * s)];
      const c = convertLab(img, { ...item, target }, { ...opts, paletteColors: 48 });
      const z = s === 1.5 ? 4 : 3;
      cells.push({ label, image: padCell(resizeNearest(c.image, target[0] * z, target[1] * z)) });
    }
    const out = renderLabCompare([{ index, id, cells }], {
      headers: ["ORIGINAL", "CURRENT 1x", "SHARP+GATED 1.5x", "SHARP+GATED 2x", "HYBRID+GATED 2x"],
      drawLabel: drawText, headerH: 20, labelH: 12, pad: 10,
    });
    writeFileSync(join(OUT_DIR, `candidate-${id}.png`), encodePng(out));
    console.log(`wrote candidate-${id}.png ${out.width}x${out.height}`);
  }
}

// Focused stats for the candidate approach: sharpen + gated shadow + adaptive palette.
function cmdStats2() {
  const { img, map } = loadAll();
  mkdirSync(OUT_DIR, { recursive: true });
  const sharpOpts = { method: "sharp", shadowMode: "gated", downscaleOptions: { sharpen: 0.9, sharpenThreshold: 3 } };
  const stageVariants = ["areaKeep", "areaSharp", "areaSharpGated", "current", "sharpGatedAd48"];
  const resScales = [1, 1.25, 1.5, 2];
  const palSizes = [32, 48, 64, 96];
  const rows = [];
  for (let i = 0; i < map.items.length; i++) {
    const item = map.items[i];
    const [cx, cy, cw, ch] = item.crop;
    const crop = cropImage(img, cx, cy, cw, ch);
    const m = {};
    m.areaKeep = measureAgainstSource(crop, convertLab(img, item, { method: "area", shadowMode: "keep", paletteColors: null }).image);
    m.areaSharp = measureAgainstSource(crop, convertLab(img, item, { ...sharpOpts, shadowMode: "keep", paletteColors: null }).image);
    m.areaSharpGated = measureAgainstSource(crop, convertLab(img, item, { ...sharpOpts, paletteColors: null }).image);
    m.current = measureAgainstSource(crop, convertLab(img, item, { method: "area", shadowMode: "smart", palette: "median", paletteColors: 48 }).image);
    m.sharpGatedAd48 = measureAgainstSource(crop, convertLab(img, item, { ...sharpOpts, palette: "adaptive", paletteColors: 48 }).image);
    const res = {};
    for (const s of resScales) {
      const target = [Math.round(item.target[0] * s), Math.round(item.target[1] * s)];
      res[s] = measureAgainstSource(crop, convertLab(img, { ...item, target }, { ...sharpOpts, palette: "adaptive", paletteColors: 48 }).image);
    }
    const pal = {};
    for (const s of [1.5, 2]) {
      const target = [Math.round(item.target[0] * s), Math.round(item.target[1] * s)];
      pal[s] = {};
      pal[s].true = measureAgainstSource(crop, convertLab(img, { ...item, target }, { ...sharpOpts, paletteColors: null }).image);
      for (const p of palSizes) pal[s][`ad${p}`] = measureAgainstSource(crop, convertLab(img, { ...item, target }, { ...sharpOpts, palette: "adaptive", paletteColors: p }).image);
      for (const p of [32, 48, 64]) pal[s][`med${p}`] = measureAgainstSource(crop, convertLab(img, { ...item, target }, { ...sharpOpts, palette: "median", paletteColors: p }).image);
    }
    rows.push({ index: i, id: item.id, category: item.category, target: item.target, m, res, pal });
  }
  const mean = (arr, pick) => arr.reduce((a, r) => a + pick(r), 0) / arr.length;
  const byCat = (cat) => rows.filter((r) => r.category === cat);
  console.log("\n=== Stage attribution (current target, mean Lab delta-E vs original) ===");
  for (const v of stageVariants) console.log(v.padEnd(18), mean(rows, (r) => r.m[v].deltaE).toFixed(2).padStart(7), " RMSE", mean(rows, (r) => r.m[v].rmse).toFixed(1).padStart(5));
  console.log("\n=== Resolution of sharpen + gated shadow + adaptive 48 (mean Lab delta-E) ===");
  console.log("category".padEnd(14), resScales.map((s) => `${s}x`.padStart(9)).join(" "));
  for (const cat of [...new Set(rows.map((r) => r.category))]) {
    console.log(cat.padEnd(14), resScales.map((s) => mean(byCat(cat), (r) => r.res[s].deltaE).toFixed(2).padStart(9)).join(" "));
  }
  console.log("ALL".padEnd(14), resScales.map((s) => mean(rows, (r) => r.res[s].deltaE).toFixed(2).padStart(9)).join(" "));
  for (const s of [1.5, 2]) {
    console.log(`\n=== Palette test at ${s}x target (sharpen + gated, mean Lab delta-E / RGB RMSE) ===`);
    const keys = ["true", "ad32", "ad48", "ad64", "ad96", "med32", "med48", "med64"];
    console.log(keys.map((k) => k.padStart(8)).join(" "));
    console.log(keys.map((k) => mean(rows, (r) => r.pal[s][k].deltaE).toFixed(2).padStart(8)).join(" "));
    console.log(keys.map((k) => mean(rows, (r) => r.pal[s][k].rmse).toFixed(1).padStart(8)).join(" "));
  }
  // Items where resolution helps most (top 10 by delta-E drop 1x -> 2x) and least.
  const gain = rows.map((r) => ({ id: r.id, drop: r.res[1].deltaE - r.res[2].deltaE, d1: r.res[1].deltaE, d15: r.res[1.5].deltaE, d2: r.res[2].deltaE })).sort((a, b) => b.drop - a.drop);
  console.log("\n=== Per-item delta-E at 1x / 1.5x / 2x (largest gain first; last 5 = smallest gain) ===");
  for (const g of [...gain.slice(0, 8), ...gain.slice(-5)]) console.log(g.id.padEnd(30), `1x ${g.d1.toFixed(2).padStart(6)}  1.5x ${g.d15.toFixed(2).padStart(6)}  2x ${g.d2.toFixed(2).padStart(6)}  drop ${g.drop.toFixed(2)}`);
  writeFileSync(join(OUT_DIR, "stats-candidates.json"), JSON.stringify(rows, null, 2));
}

// Contact sheets of the candidate at 1.5x and 2x plus shadow pixel statistics.
function cmdSheets() {
  const { img, map } = loadAll();
  mkdirSync(OUT_DIR, { recursive: true });
  const sharpOpts = { method: "sharp", shadowMode: "gated", downscaleOptions: { sharpen: 0.9, sharpenThreshold: 3 } };
  console.log("=== Shadow handling: pixels treated as shadow (old smart vs new gated) ===");
  let totSmart = 0, totGated = 0, itemsWithShadow = 0;
  for (const item of map.items) {
    const cOld = convertLab(img, item, { method: "area", shadowMode: "smart", paletteColors: null });
    const cNew = convertLab(img, item, { method: "area", shadowMode: "gated", paletteColors: null });
    totSmart += cOld.alphaStats.shadowPixels;
    totGated += cNew.alphaStats.shadowPixels;
    if (cNew.alphaStats.shadowPixels > 0) itemsWithShadow++;
    if (["foliage_sakura_great", "foliage_sakura", "struct_fountain", "terrain_cliff_grass", "struct_arch", "foliage_tree_green", "struct_notice_board"].includes(item.id)) {
      console.log(item.id.padEnd(24), "old smart shadow px", String(cOld.alphaStats.shadowPixels).padStart(5), " new gated shadow px", String(cNew.alphaStats.shadowPixels).padStart(5), " hardened", String(cNew.alphaStats.hardenedPixels).padStart(5));
    }
  }
  console.log("ALL ITEMS old smart shadow px:", totSmart, " new gated shadow px:", totGated, " items with kept shadow:", itemsWithShadow, "/", map.items.length);
  for (const s of [1.5, 2]) {
    const rendered = map.items.map((item, index) => {
      const target = [Math.round(item.target[0] * s), Math.round(item.target[1] * s)];
      const c = convertLab(img, { ...item, target }, { ...sharpOpts, palette: "adaptive", paletteColors: 48 });
      return { index, id: item.id, category: item.category, image: c.image };
    });
    const sheet = renderContactSheet(rendered, { zoom: 2, maxWidth: 1500 });
    const name = `candidate-contact-${s}x.png`;
    writeFileSync(join(OUT_DIR, name), encodePng(sheet.image));
    console.log("wrote", name, sheet.image.width + "x" + sheet.image.height);
  }
}

// ---- Final deliverable images ------------------------------------------------

const CANDIDATE = { method: "sharp", shadowMode: "gated", downscaleOptions: { sharpen: 0.9, sharpenThreshold: 3 } };

function padCellTo(im, cw, ch) {
  if (im.width === cw && im.height === ch) return im;
  const out = createImage(cw, ch);
  blit(out, im, Math.floor((cw - im.width) / 2), ch - im.height);
  return out;
}

// Main comparison: original (smooth, same on-screen size), current pipeline at 1x,
// improved at 1.5x and 2x targets. Every column shows the object at the same physical
// size (6 screen px per 1x art pixel; 4 per 1.5x art pixel; 3 per 2x art pixel).
function renderMainGroup(ids, fileName, map, img, base = 6) {
  const rows = [];
  for (const id of ids) {
    const item = findItem(map, id);
    if (!item) continue;
    const index = map.items.indexOf(item);
    const [tw, th] = item.target;
    const cw = tw * base, ch = th * base;
    const cells = [];
    cells.push({ label: "orig", image: renderOriginalAtDisplay(img, item, cw, ch) });
    const cur = convertLab(img, item, { method: "area", palette: "median", paletteColors: 48 });
    cells.push({ label: "current", image: resizeNearest(cur.image, cw, ch) });
    for (const s of [1.5, 2]) {
      const target = [Math.round(tw * s), Math.round(th * s)];
      const c = convertLab(img, { ...item, target }, { ...CANDIDATE, palette: "adaptive", paletteColors: 48 });
      const z = s === 1.5 ? 4 : 3;
      cells.push({ label: `new${s}`, image: padCellTo(resizeNearest(c.image, target[0] * z, target[1] * z), cw, ch) });
    }
    rows.push({ index, id, cells });
  }
  const out = renderLabCompare(rows, {
    headers: ["ORIGINAL", "CURRENT 1x", "IMPROVED 1.5x", "IMPROVED 2x"],
    drawLabel: drawText, headerH: 20, labelH: 12, pad: 10,
  });
  writeFileSync(join(OUT_DIR, fileName), encodePng(out));
  console.log(`wrote ${fileName} ${out.width}x${out.height}`);
}

// 1) Downscale method comparison at current target size (8 items, 1x, display 4x).
function renderDownscaleMethods(map, img) {
  const ids = ["foliage_sakura_great", "foliage_sakura", "struct_fountain", "struct_notice_board", "struct_arch", "terrain_cliff_grass", "foliage_bush_cluster", "ground_dock_set"];
  const display = 4;
  const rows = [];
  for (const id of ids) {
    const item = findItem(map, id);
    if (!item) continue;
    const index = map.items.indexOf(item);
    const [tw, th] = item.target;
    const cw = tw * display, ch = th * display;
    const cells = [];
    cells.push({ label: "orig", image: renderOriginalAtDisplay(img, item, cw, ch) });
    const defs = [
      ["area+med48", { method: "area", palette: "median" }],
      ["nearest+med48", { method: "nearest", palette: "median" }],
      ["dominant+ad48", { method: "dominant", palette: "adaptive" }],
      ["medoid+ad48", { method: "medoid", palette: "adaptive" }],
      ["sharp+ad48", { method: "sharp", palette: "adaptive", downscaleOptions: { sharpen: 0.9, sharpenThreshold: 3 } }],
    ];
    for (const [key, opts] of defs) {
      const c = convertLab(img, item, { ...opts, paletteColors: 48 });
      cells.push({ label: key, image: padCellTo(resizeNearest(c.image, cw, ch), cw, ch) });
    }
    rows.push({ index, id, cells });
  }
  const out = renderLabCompare(rows, {
    headers: ["ORIGINAL", "AREA+MED48", "NEAREST+MED48", "DOMINANT+AD48", "MEDOID+AD48", "SHARP+AD48"],
    drawLabel: drawText, headerH: 20, labelH: 12, pad: 10,
  });
  writeFileSync(join(OUT_DIR, "compare-downscale-methods.png"), encodePng(out));
  console.log(`wrote compare-downscale-methods.png ${out.width}x${out.height}`);
}

// 2) Palette comparison on the improved method at 2x target.
function renderPalette(map, img) {
  const ids = ["foliage_sakura", "struct_fountain", "struct_notice_board", "struct_crane", "foliage_tree_purple", "foliage_bush_cluster"];
  const base = 4;
  const rows = [];
  for (const id of ids) {
    const item = findItem(map, id);
    if (!item) continue;
    const index = map.items.indexOf(item);
    const [tw, th] = item.target;
    const cw = tw * base, ch = th * base;
    const target = [tw * 2, th * 2];
    const cells = [];
    cells.push({ label: "orig", image: renderOriginalAtDisplay(img, item, cw, ch) });
    for (const p of [null, 32, 48, 64, 96]) {
      const c = convertLab(img, { ...item, target }, { ...CANDIDATE, palette: "adaptive", paletteColors: p });
      cells.push({ label: p === null ? "true" : `${p}c`, image: padCellTo(resizeNearest(c.image, target[0] * 2, target[1] * 2), cw, ch) });
    }
    rows.push({ index, id, cells });
  }
  const out = renderLabCompare(rows, {
    headers: ["ORIGINAL", "TRUE COLOR", "ADAPTIVE 32", "ADAPTIVE 48", "ADAPTIVE 64", "ADAPTIVE 96"],
    drawLabel: drawText, headerH: 20, labelH: 12, pad: 10,
  });
  writeFileSync(join(OUT_DIR, "compare-palette-2x.png"), encodePng(out));
  console.log(`wrote compare-palette-2x.png ${out.width}x${out.height}`);
}

// 3) Shadow handling: old smart vs new gated at 2x target.
function renderShadow(map, img) {
  const ids = ["foliage_sakura_great", "struct_fountain", "foliage_bush_cluster", "struct_arch"];
  const base = 4;
  const rows = [];
  for (const id of ids) {
    const item = findItem(map, id);
    if (!item) continue;
    const index = map.items.indexOf(item);
    const [tw, th] = item.target;
    const cw = tw * base, ch = th * base;
    const target = [tw * 2, th * 2];
    const cells = [];
    cells.push({ label: "orig", image: renderOriginalAtDisplay(img, item, cw, ch) });
    for (const [label, opts] of [
      ["old smart", { method: "sharp", shadowMode: "smart", downscaleOptions: { sharpen: 0.9, sharpenThreshold: 3 } }],
      ["new gated", { ...CANDIDATE }],
      ["hard edge", { method: "sharp", shadowMode: "hard", downscaleOptions: { sharpen: 0.9, sharpenThreshold: 3 } }],
    ]) {
      const c = convertLab(img, { ...item, target }, { ...opts, palette: "adaptive", paletteColors: 48 });
      cells.push({ label, image: padCellTo(resizeNearest(c.image, target[0] * 2, target[1] * 2), cw, ch) });
    }
    rows.push({ index, id, cells });
  }
  const out = renderLabCompare(rows, {
    headers: ["ORIGINAL", "OLD SMART SHADOW", "NEW GATED SHADOW", "HARD ALPHA"],
    drawLabel: drawText, headerH: 20, labelH: 12, pad: 10,
  });
  writeFileSync(join(OUT_DIR, "compare-shadow-gated.png"), encodePng(out));
  console.log(`wrote compare-shadow-gated.png ${out.width}x${out.height}`);
}

// 4) Scale diagram: character (5.1 studs, 32 art px) next to real sprites at 1x/1.5x/2x
// target sizes with the SAME pixel density (0.16 studs per art pixel).
function drawCharacter(img, x0, groundY, scale, color) {
  // 32x40 schematic character, feet at groundY. Simple silhouette, clearly a size reference.
  const parts = [
    [12, 0, 8, 8],   // head
    [11, 8, 10, 15], // torso
    [8, 9, 3, 13],   // left arm
    [21, 9, 3, 13],  // right arm
    [11, 23, 4, 9],  // left leg
    [17, 23, 4, 9],  // right leg
  ];
  for (const [px, py, pw, ph] of parts) {
    for (let y = 0; y < ph; y++) for (let x = 0; x < pw; x++) {
      const dx = x0 + (px + x) * scale, dy = groundY - (32 - (py + y)) * scale;
      for (let sy = 0; sy < scale; sy++) for (let sx = 0; sx < scale; sx++) {
        const o = ((dy + sy) * img.width + dx + sx) * 4;
        if (dx + sx < 0 || dy + sy < 0 || dx + sx >= img.width || dy + sy >= img.height) continue;
        img.data[o] = color[0]; img.data[o + 1] = color[1]; img.data[o + 2] = color[2]; img.data[o + 3] = 255;
      }
    }
  }
}

function renderScaleImpact(map, img) {
  const display = 2; // 2 screen px per art pixel
  const panels = [
    { label: "CURRENT 1x", s: 1 },
    { label: "IMPROVED 1.5x", s: 1.5 },
    { label: "IMPROVED 2x", s: 2 },
  ];
  const items = ["foliage_sakura_great", "struct_arch", "struct_notice_board"].map((id) => findItem(map, id)).filter(Boolean);
  const panelGap = 18, pad = 12, topPad = 24, groundH = 34;
  const panelWidths = panels.map((p) => {
    let w = Math.ceil(32 * display * 1) + 12;
    for (const item of items) w += Math.round(item.target[0] * p.s) * display + 12;
    return w;
  });
  const width = pad * 2 + panelWidths.reduce((s, w) => s + w, 0) + panelGap * (panels.length - 1) + 4;
  const maxH = Math.round(items[0].target[1] * 2 * display);
  const height = topPad + maxH + 40 + groundH;
  const out = createImage(width, height, [32, 34, 46, 255]);
  const groundY = topPad + maxH;
  let x = pad;
  panels.forEach((p, pi) => {
    drawText(out, p.label, x + 2, 4, 2, [160, 240, 170, 255]);
    drawText(out, "CHAR", x + 2, groundY + 8, 2, [140, 230, 255, 255]);
    drawText(out, "5.1S", x + 2, groundY + 20, 2, [140, 230, 255, 255]);
    drawCharacter(out, x, groundY, display, [120, 190, 240]);
    let cx = x + 32 * display + 12;
    for (const item of items) {
      const target = [Math.round(item.target[0] * p.s), Math.round(item.target[1] * p.s)];
      const c = convertLab(img, { ...item, target }, { ...CANDIDATE, palette: "adaptive", paletteColors: 48 });
      const art = resizeNearest(c.image, target[0] * display, target[1] * display);
      blit(out, art, cx, groundY - art.height);
      const studs = ((target[1] * 0.16)).toFixed(1);
      drawText(out, `${target[1]}PX`, cx, groundY + 8, 2, [235, 235, 235, 255]);
      drawText(out, `${studs} STUDS`.replace(" STUDS", "S"), cx, groundY + 20, 1, [200, 205, 215, 255]);
      cx += art.width + 12;
    }
    // ground line
    for (let gx = x - 4; gx < x + panelWidths[pi] - 4; gx++) {
      for (let t = 0; t < 2; t++) {
        const o = ((groundY + t) * width + gx) * 4;
        if (gx < 0 || gx >= width) continue;
        out.data[o] = 230; out.data[o + 1] = 220; out.data[o + 2] = 190; out.data[o + 3] = 255;
      }
    }
    x += panelWidths[pi] + panelGap;
  });
  writeFileSync(join(OUT_DIR, "scale-impact.png"), encodePng(out));
  console.log(`wrote scale-impact.png ${out.width}x${out.height}`);
}

function cmdDeliver() {
  const { img, map } = loadAll();
  mkdirSync(OUT_DIR, { recursive: true });
  renderMainGroup(["foliage_sakura_great"], "main-trees-great-sakura.png", map, img);
  renderMainGroup(["foliage_sakura", "foliage_cherry_weeping"], "main-trees-1.png", map, img);
  renderMainGroup(["foliage_tree_purple", "foliage_tree_green", "foliage_stump"], "main-trees-2.png", map, img);
  renderMainGroup(["struct_fountain", "struct_arch", "struct_bridge", "struct_notice_board", "struct_crane", "struct_bench"], "main-structures.png", map, img);
  renderMainGroup(["terrain_cliff_grass", "terrain_cliff_float_vines", "terrain_rock_big", "ground_tile_grass", "ground_tile_stone_c", "ground_dock_set"], "main-terrain-ground.png", map, img);
  renderMainGroup(["foliage_bush_cluster", "foliage_flowers_pink", "foliage_vine_arch", "struct_lantern_double", "struct_rope_fence", "struct_signpost", "foliage_planter_box"], "main-small-items.png", map, img);
  renderDownscaleMethods(map, img);
  renderPalette(map, img);
  renderShadow(map, img);
  renderScaleImpact(map, img);
}

const command = process.argv[2] || "stats";
if (command === "stats") cmdStats();
else if (command === "compare") cmdCompare();
else if (command === "closeups") cmdCloseups();
else if (command === "methods") cmdMethods();
else if (command === "candidates") cmdCandidates();
else if (command === "stats2") cmdStats2();
else if (command === "sheets") cmdSheets();
else if (command === "deliver") cmdDeliver();
else {
  console.log("Usage: node tools/asset-quality-lab.mjs stats|compare");
  process.exit(1);
}
