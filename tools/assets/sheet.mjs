// General sprite-sheet tools for the PixelMystery artwork pipeline.
//
// A "sheet map" is a small JSON file in assets/sheetmaps/<id>.json. It lists the crops of a
// multi-object sheet image (for example a concept-art environment sheet) and the target art
// size of every crop:
//
//   {
//     "id": "lobby_island",
//     "source": "reference/lobby_environment_sheet.png",   // relative to assets/
//     "alphaThreshold": 128,
//     "items": [
//       { "id": "foliage_sakura_great", "category": "foliage", "crop": [57, 35, 471, 464],
//         "target": [160, 160], "scale": 2, "hero": true, "fit": "contain", "notes": "..." }
//     ]
//   }
//
// The sheet map is a reusable spec. Nothing here approves or processes an asset:
//   - detectSheetItems()  finds crops from the alpha channel (draft map helper)
//   - previewSheetMap()   writes non-destructive previews to assets/previews/<id>/
//   - extractSheetItems() writes crops to assets/incoming/<category>/ (waiting for approval)
// Only assets/approved/ is processed, by the normal pipeline.
import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { decodePng, encodePng } from "./png.mjs";
import {
  createImage,
  cropImage,
  setPixel,
  blit,
  scaleNearest,
  countColors,
  countSemiTransparent,
  prepareSpriteArea,
  processAlpha,
  quantizeColors,
} from "./pixel.mjs";
import {
  CATEGORIES,
  SOFT_SPRITE_DEFAULTS,
  SOFT_SPRITE_CATEGORIES,
  PALETTE_OPTIONS,
  SHEETMAP_FOLDER,
  PREVIEW_FOLDER,
} from "./rules.mjs";

// Path inside assets/ (same layout as pipeline.mjs assetsPath).
function assetsPathSafe(root, ...parts) {
  return join(root, "assets", ...parts);
}

// ---- Alpha component detection ------------------------------------------------

// Finds separate objects on a transparent sheet. The mask (alpha >= threshold) is dilated by
// `dilate` pixels so soft shadow/glow pixels near an object join it. Returns crops sorted in
// reading order (rows top-to-bottom, then left-to-right): [{ crop: [x, y, w, h], area }].
export function detectSheetItems(img, options = {}) {
  const alphaThreshold = options.alphaThreshold ?? 128;
  const dilate = options.dilate ?? 2;
  const minArea = options.minArea ?? 64;
  const rowTolerance = options.rowTolerance ?? 24;
  const w = img.width;
  const h = img.height;
  const mask = new Uint8Array(w * h);
  const solid = new Uint8Array(w * h);
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      if (img.data[(y * w + x) * 4 + 3] >= alphaThreshold) solid[y * w + x] = 1;
    }
  }
  const r = Math.max(0, Math.floor(dilate));
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      if (!solid[y * w + x]) continue;
      for (let dy = -r; dy <= r; dy++) {
        const yy = y + dy;
        if (yy < 0 || yy >= h) continue;
        for (let dx = -r; dx <= r; dx++) {
          const xx = x + dx;
          if (xx < 0 || xx >= w) continue;
          mask[yy * w + xx] = 1;
        }
      }
    }
  }
  const labels = new Int32Array(w * h);
  const queue = new Int32Array(w * h);
  let nextLabel = 0;
  const boxes = [];
  for (let start = 0; start < w * h; start++) {
    if (!mask[start] || labels[start] !== 0) continue;
    nextLabel++;
    let head = 0;
    let tail = 0;
    queue[tail++] = start;
    labels[start] = nextLabel;
    let minX = w, minY = h, maxX = -1, maxY = -1;
    let area = 0;
    while (head < tail) {
      const p = queue[head++];
      const px = p % w;
      const py = (p - px) / w;
      if (solid[p]) {
        if (px < minX) minX = px;
        if (px > maxX) maxX = px;
        if (py < minY) minY = py;
        if (py > maxY) maxY = py;
        area++;
      }
      if (px > 0 && mask[p - 1] && labels[p - 1] === 0) { labels[p - 1] = nextLabel; queue[tail++] = p - 1; }
      if (px < w - 1 && mask[p + 1] && labels[p + 1] === 0) { labels[p + 1] = nextLabel; queue[tail++] = p + 1; }
      if (py > 0 && mask[p - w] && labels[p - w] === 0) { labels[p - w] = nextLabel; queue[tail++] = p - w; }
      if (py < h - 1 && mask[p + w] && labels[p + w] === 0) { labels[p + w] = nextLabel; queue[tail++] = p + w; }
    }
    if (area >= minArea && maxX >= minX && maxY >= minY) {
      boxes.push({ crop: [minX, minY, maxX - minX + 1, maxY - minY + 1], area, cy: (minY + maxY) / 2 });
    }
  }
  boxes.sort((a, b) => a.cy - b.cy || a.crop[0] - b.crop[0]);
  const rows = [];
  for (const box of boxes) {
    const row = rows.find((rw) => Math.abs(rw.cy - box.cy) <= rowTolerance);
    if (row) {
      row.items.push(box);
      row.cy = row.items.reduce((s, it) => s + it.cy, 0) / row.items.length;
    } else {
      rows.push({ cy: box.cy, items: [box] });
    }
  }
  rows.sort((a, b) => a.cy - b.cy);
  const out = [];
  for (const row of rows) {
    row.items.sort((a, b) => a.crop[0] - b.crop[0]);
    for (const it of row.items) out.push({ crop: it.crop, area: it.area, row: rows.indexOf(row) });
  }
  return out;
}

// ---- Sheet map loading and validation -----------------------------------------

export function sheetMapPath(root, id) {
  return assetsPathSafe(root, SHEETMAP_FOLDER, `${id}.json`);
}

export function listSheetMaps(root) {
  const dir = assetsPathSafe(root, SHEETMAP_FOLDER);
  if (!existsSync(dir)) return [];
  const out = [];
  for (const name of readdirSync(dir)) {
    if (/\.json$/i.test(name)) out.push(name.replace(/\.json$/i, ""));
  }
  return out.sort();
}

// Validates a sheet map object against the rules. Returns { map, sourceFull, img, problems, warnings }.
export function loadSheetMap(root, id) {
  const file = sheetMapPath(root, id);
  const problems = [];
  const warnings = [];
  if (!existsSync(file)) return { problems: [`Sheet map not found: assets/${SHEETMAP_FOLDER}/${id}.json`], warnings, map: null, img: null };
  let map;
  try {
    map = JSON.parse(readFileSync(file, "utf8"));
  } catch (err) {
    return { problems: [`Sheet map is not valid JSON: ${err.message}`], warnings, map: null, img: null };
  }
  if (!map || typeof map !== "object" || Array.isArray(map)) return { problems: ["Sheet map must be a JSON object."], warnings, map: null, img: null };
  if (typeof map.source !== "string" || map.source.length === 0) problems.push("Sheet map needs a \"source\" path relative to assets/.");
  if (!Array.isArray(map.items) || map.items.length === 0) problems.push("Sheet map needs a non-empty \"items\" list.");
  const sourceFull = typeof map.source === "string" ? assetsPathSafe(root, map.source) : null;
  let img = null;
  if (sourceFull && !existsSync(sourceFull)) {
    problems.push(`Sheet source image not found: assets/${map.source}`);
  } else if (sourceFull) {
    try {
      img = decodePng(readFileSync(sourceFull));
    } catch (err) {
      problems.push(`Cannot read sheet source PNG: ${err.message}. Only PNG sheets are supported.`);
    }
  }
  const seen = new Set();
  for (const item of Array.isArray(map.items) ? map.items : []) {
    const label = item && item.id ? item.id : "(item without id)";
    if (!item || typeof item.id !== "string" || !/^[a-z0-9_]+$/i.test(item.id)) {
      problems.push(`${label}: item id must use letters, numbers and underscores only.`);
      continue;
    }
    if (seen.has(item.id.toLowerCase())) problems.push(`${label}: duplicate item id.`);
    seen.add(item.id.toLowerCase());
    const cat = CATEGORIES[item.category];
    if (!cat) {
      problems.push(`${label}: unknown category "${item.category}". Known categories: ${Object.keys(CATEGORIES).join(", ")}.`);
    } else if (!SOFT_SPRITE_CATEGORIES.includes(item.category)) {
      problems.push(`${label}: sheet items must use a sprite category (${SOFT_SPRITE_CATEGORIES.join(", ")}).`);
    } else {
      const prefix = cat.prefix + "_";
      if (!item.id.toLowerCase().startsWith(prefix)) {
        problems.push(`${label}: category ${item.category} needs the prefix "${prefix}" (for example ${prefix}${item.id.replace(/^[a-z]+_/i, "")}).`);
      }
    }
    const crop = item.crop;
    if (!Array.isArray(crop) || crop.length !== 4 || !crop.every((n) => Number.isInteger(n) && n >= 0) || crop[2] <= 0 || crop[3] <= 0) {
      problems.push(`${label}: crop must be [x, y, width, height] in source pixels with positive width and height.`);
    } else if (img && (crop[0] + crop[2] > img.width || crop[1] + crop[3] > img.height)) {
      problems.push(`${label}: crop ${crop.join(",")} is outside the sheet image ${img.width}x${img.height}.`);
    }
    const target = item.target;
    if (!Array.isArray(target) || target.length !== 2 || !target.every((n) => Number.isInteger(n) && n > 0)) {
      problems.push(`${label}: target must be [width, height] in art pixels with positive whole numbers.`);
    }
    if (item.fit !== undefined && !["contain", "fill"].includes(item.fit)) problems.push(`${label}: fit must be "contain" or "fill".`);
    if (item.shadowMode !== undefined && !["gated", "smart", "keep", "hard"].includes(item.shadowMode)) problems.push(`${label}: shadowMode must be "gated", "smart", "keep" or "hard".`);
    if (item.paletteMethod !== undefined && !["adaptive", "median"].includes(item.paletteMethod)) problems.push(`${label}: paletteMethod must be "adaptive" or "median".`);
    if (item.sharpen !== undefined && !(Number.isFinite(item.sharpen) && item.sharpen >= 0)) problems.push(`${label}: sharpen must be a number >= 0.`);
    if (item.sharpenThreshold !== undefined && !(Number.isFinite(item.sharpenThreshold) && item.sharpenThreshold >= 0)) problems.push(`${label}: sharpenThreshold must be a number >= 0.`);
    if (item.scale !== undefined && !(Number.isFinite(item.scale) && item.scale > 0)) problems.push(`${label}: scale must be a positive number (target size multiplier vs the Phase 1 target).`);
    if (item.hero !== undefined && typeof item.hero !== "boolean") problems.push(`${label}: hero must be true or false.`);
    if (item.paletteColors !== undefined && !(Number.isInteger(item.paletteColors) && item.paletteColors > 0)) problems.push(`${label}: paletteColors must be a positive whole number.`);
    if (item.paletteColors !== undefined && Number.isInteger(item.paletteColors) && !PALETTE_OPTIONS.includes(item.paletteColors)) {
      warnings.push(`${label}: paletteColors ${item.paletteColors} is not one of the preview options (${PALETTE_OPTIONS.join(", ")}).`);
    }
  }
  return { map, sourceFull, img, problems, warnings };
}

// ---- Item conversion ----------------------------------------------------------

// Crops one item from the sheet image and converts it to the target art size using the approved
// soft sprite model: area downscale + unsharp, gated shadow alpha, adaptive CIELAB palette.
// Per-item and override fields (shadowMode, paletteMethod, sharpen, ...) still win over the
// defaults in rules.mjs. paletteColors = null keeps true color ("original" preview column).
export function convertSheetItem(sheetImg, item, overrides = {}) {
  const opts = { ...SOFT_SPRITE_DEFAULTS, ...item, ...overrides };
  const [cx, cy, cw, ch] = item.crop;
  const [tw, th] = item.target;
  const crop = cropImage(sheetImg, cx, cy, cw, ch);
  const fitted = prepareSpriteArea(crop, tw, th, {
    fit: opts.fit,
    align: opts.align,
    crop: false,
    sharpen: opts.sharpen,
    sharpenThreshold: opts.sharpenThreshold,
  });
  const alpha = processAlpha(fitted.image, {
    mode: opts.shadowMode,
    threshold: opts.alphaThreshold ?? 128,
    shadowMaxLuminance: opts.shadowMaxLuminance,
    shadowTint: opts.shadowTint,
    shadowColor: opts.shadowColor,
    shadowBands: opts.shadowBands,
    shadowGap: opts.shadowGap,
    opaqueCut: opts.opaqueCut,
  });
  const colors = overrides.paletteColors === null ? null : opts.paletteColors;
  const paletteTag = opts.paletteMethod === "adaptive" ? `adaptive${colors}` : `palette${colors}`;
  if (colors) {
    const q = quantizeColors(alpha.image, colors, { paletteMethod: opts.paletteMethod, paletteWeightGamma: opts.paletteWeightGamma });
    return {
      image: q.image,
      palette: q.palette,
      paletteColors: colors,
      paletteMethod: opts.paletteMethod,
      colorsBefore: q.colorsBefore,
      colorsAfter: q.colorsAfter,
      alphaStats: alpha.stats,
      method: `${fitted.method}+${opts.shadowMode}-shadow+${paletteTag}`,
    };
  }
  return {
    image: alpha.image,
    palette: null,
    paletteColors: null,
    paletteMethod: opts.paletteMethod,
    colorsBefore: countColors(alpha.image),
    colorsAfter: countColors(alpha.image),
    alphaStats: alpha.stats,
    method: `${fitted.method}+${opts.shadowMode}-shadow+truecolor`,
  };
}

// ---- Preview rendering --------------------------------------------------------

// Tiny 3x5 pixel font for contact-sheet index numbers and a few symbols.
const FONT = {
  "0": ["111", "101", "101", "101", "111"],
  "1": ["010", "110", "010", "010", "111"],
  "2": ["111", "001", "111", "100", "111"],
  "3": ["111", "001", "111", "001", "111"],
  "4": ["101", "101", "111", "001", "001"],
  "5": ["111", "100", "111", "001", "111"],
  "6": ["111", "100", "111", "101", "111"],
  "7": ["111", "001", "010", "010", "010"],
  "8": ["111", "101", "111", "101", "111"],
  "9": ["111", "101", "111", "001", "111"],
  "-": ["000", "000", "111", "000", "000"],
  "x": ["000", "101", "010", "101", "000"],
};

function drawText(img, text, x0, y0, scale, color) {
  let x = x0;
  for (const chr of String(text)) {
    const glyph = FONT[chr];
    if (glyph) {
      for (let gy = 0; gy < glyph.length; gy++) {
        for (let gx = 0; gx < glyph[gy].length; gx++) {
          if (glyph[gy][gx] === "1") {
            for (let sy = 0; sy < scale; sy++) {
              for (let sx = 0; sx < scale; sx++) setPixel(img, x + gx * scale + sx, y0 + gy * scale + sy, color);
            }
          }
        }
      }
    }
    x += 4 * scale;
  }
}

// Paints a checkerboard so transparency and shadow shapes are visible in previews.
export function makeChecker(width, height, cell = 8, c1 = [72, 76, 92, 255], c2 = [92, 96, 114, 255]) {
  const img = createImage(width, height);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      setPixel(img, x, y, (Math.floor(x / cell) + Math.floor(y / cell)) % 2 === 0 ? c1 : c2);
    }
  }
  return img;
}

// Contact sheet: every item on a checkerboard, scaled by `zoom` with nearest-neighbor,
// in the map order, with its index number. Returns { image, cells }.
export function renderContactSheet(rendered, options = {}) {
  const zoom = options.zoom ?? 2;
  const pad = options.pad ?? 14;
  const labelH = 14;
  const maxWidth = options.maxWidth ?? 1500;
  const bg = options.bg || [38, 40, 52, 255];
  const cells = rendered.map((r, index) => {
    const img = r.image;
    return { index, id: r.id, width: img.width * zoom, height: img.height * zoom, img, zoom };
  });
  const maxCellW = Math.max(40, ...cells.map((c) => c.width));
  const cols = Math.max(1, Math.min(cells.length, Math.floor((maxWidth - pad) / (maxCellW + pad))));
  const colW = maxCellW + pad;
  // Grid layout in reading order.
  const placements = cells.map((cell, i) => {
    const col = i % cols;
    const row = Math.floor(i / cols);
    return { ...cell, col, row };
  });
  const rowHeights = [];
  for (const p of placements) {
    const h = labelH + p.height + pad;
    rowHeights[p.row] = Math.max(rowHeights[p.row] || 0, h);
  }
  const width = pad + cols * colW;
  const height = pad + rowHeights.reduce((s, h) => s + h + pad, 0);
  const out = createImage(width, height, bg);
  let yCursor = pad;
  for (let row = 0; row < rowHeights.length; row++) {
    for (const p of placements.filter((it) => it.row === row)) {
      const cx = pad + p.col * colW + Math.floor((maxCellW - p.width) / 2);
      const cy = yCursor + labelH;
      // checkerboard tile under the sprite so transparency is visible.
      const checker = makeChecker(p.width, p.height, 8);
      blit(out, checker, cx, cy);
      const scaled = p.zoom === 1 ? p.img : scaleNearest(p.img, p.zoom);
      blit(out, scaled, cx, cy);
      drawText(out, String(p.index + 1), cx + 2, yCursor, 2, [255, 246, 210, 255]);
    }
    yCursor += rowHeights[row] + pad;
  }
  return { image: out, cells: placements, cols };
}

// Detail comparison: rows = selected items, columns = [original, 32, 48, 64, ...].
// Each cell is scaled by `zoom` (nearest) for a clear side-by-side view.
export function renderPaletteCompare(rows, paletteColumns, options = {}) {
  const zoom = options.zoom ?? 4;
  const pad = options.pad ?? 12;
  const labelH = 14;
  const bg = options.bg || [38, 40, 52, 255];
  const maxItemW = Math.max(...rows.flatMap((r) => r.images.map((im) => im.width)));
  const maxItemH = Math.max(...rows.flatMap((r) => r.images.map((im) => im.height)));
  const cellW = maxItemW * zoom + pad;
  const cellH = maxItemH * zoom + labelH + pad;
  const cols = paletteColumns.length;
  const width = pad + cols * cellW;
  const height = pad + rows.length * cellH;
  const out = createImage(width, height, bg);
  // Column headers: -1 = original, others = palette size.
  paletteColumns.forEach((label, c) => {
    drawText(out, label === null ? "ORIG" : "x" + label, pad + c * cellW + 4, 2, 2, label === null ? [140, 230, 255, 255] : [255, 226, 140, 255]);
  });
  rows.forEach((row, r) => {
    const y0 = pad + 8 + r * cellH;
    row.images.forEach((img, c) => {
      const cx = pad + c * cellW + Math.floor((maxItemW * zoom - img.width * zoom) / 2);
      const cy = y0 + labelH;
      blit(out, makeChecker(img.width * zoom, img.height * zoom, 8), cx, cy);
      blit(out, scaleNearest(img, zoom), cx, cy);
    });
    drawText(out, `#${row.index + 1}`, pad + 4, y0, 2, [255, 246, 210, 255]);
  });
  return { image: out, width, height };
}

// Converts all sheet-map items at one palette size (null = true color). Returns rendered list.
export function renderSheetMapItems(sheetImg, map, paletteColors, overrides = {}) {
  return map.items.map((item, index) => {
    const conv = convertSheetItem(sheetImg, item, { ...overrides, paletteColors });
    return { index, id: item.id, category: item.category, item, ...conv };
  });
}

// Writes the full preview set for a sheet map into assets/previews/<mapId>/.
// Nothing is approved or processed. Returns { dir, files, report }.
export function previewSheetMap(root, id, options = {}) {
  const loaded = loadSheetMap(root, id);
  if (loaded.problems.length > 0 || !loaded.img || !loaded.map) {
    return { ok: false, problems: loaded.problems, warnings: loaded.warnings, files: [], report: null };
  }
  const { map, img } = loaded;
  const palettes = Array.isArray(options.palettes) && options.palettes.length > 0 ? options.palettes : PALETTE_OPTIONS;
  const relDir = `${PREVIEW_FOLDER}/${id}`;
  const dir = assetsPathSafe(root, relDir);
  mkdirSync(dir, { recursive: true });
  const files = [];

  // The palette chosen in the map (or the default) is the "final candidate" for the contact sheet.
  const chosen = options.chosenPalette ?? map.paletteColors ?? SOFT_SPRITE_DEFAULTS.paletteColors;

  const trueColor = renderSheetMapItems(img, map, null);
  const baseSheet = renderContactSheet(trueColor, { zoom: options.zoom ?? 2 });
  const baseFile = `${relDir}/contact-sheet.png`;
  writeFileSync(assetsPathSafe(root, baseFile), encodePng(baseSheet.image));
  files.push(baseFile);

  const report = {
    sheetMap: id,
    source: map.source,
    sourceSize: [img.width, img.height],
    chosenPalette: chosen,
    conversion: {
      pixelStuds: 0.16,
      downscale: SOFT_SPRITE_DEFAULTS.downscale,
      sharpen: SOFT_SPRITE_DEFAULTS.sharpen,
      sharpenThreshold: SOFT_SPRITE_DEFAULTS.sharpenThreshold,
      shadowMode: SOFT_SPRITE_DEFAULTS.shadowMode,
      shadowBands: SOFT_SPRITE_DEFAULTS.shadowBands,
      paletteMethod: SOFT_SPRITE_DEFAULTS.paletteMethod,
      paletteColors: chosen,
    },
    previews: [relDir],
    items: trueColor.map((r) => {
      const item = r.item;
      const out = {
        n: r.index + 1,
        id: r.id,
        category: r.category,
        crop: item.crop,
        sourceSize: [item.crop[2], item.crop[3]],
        target: item.target,
        scale: item.scale ?? null,
        hero: item.hero === true,
        fit: item.fit || SOFT_SPRITE_DEFAULTS.fit,
        notes: item.notes || "",
        sourceColors: countColors(cropImage(img, ...item.crop)),
        sourceSemiTransparent: countSemiTransparent(cropImage(img, ...item.crop)),
        shadowPixels: r.alphaStats.shadowPixels,
        bandedPixels: r.alphaStats.bandedPixels,
        hardenedPixels: r.alphaStats.hardenedPixels,
        palettes: {},
      };
      for (const p of palettes) {
        const conv = convertSheetItem(img, item, { paletteColors: p });
        out.palettes[p] = { colors: conv.colorsAfter, shadowPixels: conv.alphaStats.shadowPixels, bandedPixels: conv.alphaStats.bandedPixels };
      }
      return out;
    }),
  };

  for (const p of palettes) {
    const rendered = renderSheetMapItems(img, map, p);
    const sheet = renderContactSheet(rendered, { zoom: options.zoom ?? 2 });
    const file = `${relDir}/contact-${p}-colors.png`;
    writeFileSync(assetsPathSafe(root, file), encodePng(sheet.image));
    files.push(file);
  }

  // Detail comparison for representative items (largest and most complex by default).
  const detailCount = options.detailCount ?? 8;
  let detailItems = [];
  if (Array.isArray(options.detailItems) && options.detailItems.length > 0) {
    detailItems = options.detailItems.map((x) => String(x).toLowerCase());
  } else {
    detailItems = [...report.items].sort((a, b) => b.sourceColors - a.sourceColors).slice(0, detailCount).map((it) => it.id);
  }
  const columns = [null, ...palettes];
  const detailRows = [];
  for (const itemId of detailItems) {
    const entry = map.items.find((it) => it.id.toLowerCase() === itemId);
    if (!entry) continue;
    const index = report.items.findIndex((it) => it.id.toLowerCase() === itemId);
    const images = columns.map((c) => convertSheetItem(img, entry, { paletteColors: c }).image);
    detailRows.push({ index, id: entry.id, images });
  }
  if (detailRows.length > 0) {
    const compare = renderPaletteCompare(detailRows, columns, { zoom: options.detailZoom ?? 4 });
    const file = `${relDir}/compare-detail.png`;
    writeFileSync(assetsPathSafe(root, file), encodePng(compare.image));
    files.push(file);
  }

  // Text index (useful for review and for choosing assets).
  const md = [];
  md.push(`# Preview index: ${map.title || id}`);
  md.push("");
  md.push(`Source: assets/${map.source} (${img.width}x${img.height})`);
  md.push(`Chosen palette: ${chosen} colors (${SOFT_SPRITE_DEFAULTS.paletteMethod}). Preview options: ${palettes.join(", ")}.`);
  md.push(`Conversion: area downscale + unsharp ${SOFT_SPRITE_DEFAULTS.sharpen} -> ${SOFT_SPRITE_DEFAULTS.shadowMode} shadow -> ${SOFT_SPRITE_DEFAULTS.paletteMethod} palette ${chosen}; 0.16 studs per art pixel.`);
  md.push("");
  md.push("| # | Asset id | Category | Crop [x,y,w,h] | Target | Source colors | " + palettes.map((p) => p + " colors").join(" | ") + " | Shadow px kept | Notes |");
  md.push("|---|---|---|---|---|---|" + palettes.map(() => "---").join("|") + "|---|---|");
  for (const it of report.items) {
    md.push(`| ${it.n} | ${it.id} | ${it.category} | ${it.crop.join(",")} | ${it.target.join("x")} | ${it.sourceColors} | ${palettes.map((p) => it.palettes[p].colors).join(" | ")} | ${it.shadowPixels} | ${it.notes || ""} |`);
  }
  md.push("");
  const idxFile = `${relDir}/index.md`;
  writeFileSync(assetsPathSafe(root, idxFile), md.join("\n") + "\n");
  files.push(idxFile);

  const reportFile = `${relDir}/report.json`;
  writeFileSync(assetsPathSafe(root, reportFile), JSON.stringify(report, null, 2) + "\n");
  files.push(reportFile);

  return { ok: true, problems: [], warnings: loaded.warnings, files, report, baseSheet, detailRows };
}

// ---- Approval-gated extraction ------------------------------------------------

// Cuts selected items (default: all) from the sheet into assets/incoming/<category>/ as PNG
// crops plus sidecar JSON (pixelSize, conversion options). The files then wait for the normal
// approval step (approve command or manual move to assets/approved/). Never writes approved/.
export function extractSheetItems(root, id, ids = [], options = {}) {
  const loaded = loadSheetMap(root, id);
  const problems = [...loaded.problems];
  const written = [];
  if (problems.length > 0 || !loaded.img || !loaded.map) return { ok: false, problems, written };
  const { map, img } = loaded;
  const wanted = ids.length > 0 ? ids.map((x) => String(x).toLowerCase()) : null;
  const items = map.items.filter((it) => !wanted || wanted.includes(it.id.toLowerCase()) || wanted.includes(String(it.id.split("_").slice(1)).toLowerCase()));
  if (items.length === 0) return { ok: false, problems: ["No matching items in the sheet map."], written };
  for (const item of items) {
    const [cx, cy, cw, ch] = item.crop;
    const crop = cropImage(img, cx, cy, cw, ch);
    const relDir = `incoming/${CATEGORIES[item.category].folder}`;
    const pngRel = `${relDir}/${item.id}.png`;
    const jsonRel = `${relDir}/${item.id}.json`;
    const pngFull = assetsPathSafe(root, pngRel);
    if (existsSync(pngFull) && !options.overwrite) {
      problems.push(`${pngRel}: already exists in incoming. Use --overwrite to replace it.`);
      continue;
    }
    mkdirSync(dirname(pngFull), { recursive: true });
    writeFileSync(pngFull, encodePng(crop));
    const sidecar = {
      pixelSize: item.target,
      downscale: SOFT_SPRITE_DEFAULTS.downscale,
      sharpen: item.sharpen ?? SOFT_SPRITE_DEFAULTS.sharpen,
      sharpenThreshold: item.sharpenThreshold ?? SOFT_SPRITE_DEFAULTS.sharpenThreshold,
      fit: item.fit || SOFT_SPRITE_DEFAULTS.fit,
      align: item.align || SOFT_SPRITE_DEFAULTS.align,
      shadowMode: item.shadowMode || SOFT_SPRITE_DEFAULTS.shadowMode,
      paletteMethod: item.paletteMethod || SOFT_SPRITE_DEFAULTS.paletteMethod,
      sheet: `sheetmaps/${id}.json`,
      crop: item.crop,
      source: map.source,
      notes: item.notes || "",
    };
    if (item.scale !== undefined) sidecar.scale = item.scale;
    if (item.hero !== undefined) sidecar.hero = item.hero;
    if (item.paletteColors !== undefined) sidecar.paletteColors = item.paletteColors;
    else if (map.paletteColors !== undefined) sidecar.paletteColors = map.paletteColors;
    else sidecar.paletteColors = SOFT_SPRITE_DEFAULTS.paletteColors;
    if (item.shadowMaxLuminance !== undefined) sidecar.shadowMaxLuminance = item.shadowMaxLuminance;
    writeFileSync(assetsPathSafe(root, jsonRel), JSON.stringify(sidecar, null, 2) + "\n");
    written.push(pngRel);
  }
  return { ok: problems.length === 0, problems, written };
}

// Writes a draft sheet map from auto-detected crops (helper for new sheets).
export function writeDraftSheetMap(root, id, sourceRel, crops, options = {}) {
  const items = crops.map((entry, i) => ({
    id: `item_${String(i + 1).padStart(2, "0")}`,
    category: options.category || "structures",
    crop: entry.crop,
    target: options.target || [48, 48],
    notes: "draft: rename id, pick category and target size",
  }));
  const map = { id, title: `Draft sheet map ${id}`, source: sourceRel, alphaThreshold: options.alphaThreshold ?? 128, dilate: options.dilate ?? 2, items };
  const file = sheetMapPath(root, id);
  mkdirSync(dirname(file), { recursive: true });
  writeFileSync(file, JSON.stringify(map, null, 2) + "\n");
  return { file, map };
}

