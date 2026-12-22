// Quality lab for soft painted sources (investigation only; writes previews, never touches
// project artwork). Adds experiment downscalers (dominant/medoid/hybrid) and quality metrics
// so conversions can be compared at the intended in-game display size. The approved production
// chain (area+unsharp, gated shadow, adaptive CIELAB palette) now lives in pixel.mjs; the
// functions below delegate to it so the lab and the pipeline can never drift apart.
import {
  createImage,
  cropImage,
  cropToContent,
  blit,
  resizeNearest,
  resizeArea,
  processAlpha,
  quantizeColors,
  countColors,
  sharpenImage as pixelSharpenImage,
  resizeAreaSharp as pixelResizeAreaSharp,
  processAlphaGated as pixelProcessAlphaGated,
  buildPaletteAdaptive as pixelBuildPaletteAdaptive,
  quantizeColorsLab as pixelQuantizeColorsLab,
  srgbToLab,
} from "./pixel.mjs";

// ---- Shared helpers ----------------------------------------------------------

// Runs a resize method on the source (optionally cropped to content) and fits the result
// onto a target canvas, exactly like prepareSpriteArea does for the pipeline.
function fitWith(img, targetWidth, targetHeight, resizeFn, options = {}) {
  const fit = options.fit === "fill" ? "fill" : "contain";
  const align = options.align || "bottom";
  if (fit === "fill") return resizeFn(img, targetWidth, targetHeight, options);
  let src = img;
  if (options.crop) {
    const cropped = cropToContent(img);
    if (cropped.width !== img.width || cropped.height !== img.height) src = cropped;
  }
  const scale = Math.min(targetWidth / src.width, targetHeight / src.height);
  const w = Math.max(1, Math.min(targetWidth, Math.round(src.width * scale)));
  const h = Math.max(1, Math.min(targetHeight, Math.round(src.height * scale)));
  const scaled = resizeFn(src, w, h, options);
  const out = createImage(targetWidth, targetHeight);
  const x = Math.floor((targetWidth - w) / 2);
  const y = align === "bottom" ? targetHeight - h : align === "top" ? 0 : Math.floor((targetHeight - h) / 2);
  blit(out, scaled, x, y);
  return out;
}

// Collects source pixels that overlap one output cell. Returns weighted entries.
function cellSamples(img, x, y, width, height) {
  const sx = img.width / width;
  const sy = img.height / height;
  const x0 = x * sx;
  const x1 = (x + 1) * sx;
  const y0 = y * sy;
  const y1 = (y + 1) * sy;
  const ix0 = Math.floor(x0);
  const ix1 = Math.min(img.width, Math.ceil(x1));
  const iy0 = Math.floor(y0);
  const iy1 = Math.min(img.height, Math.ceil(y1));
  const samples = [];
  let wsum = 0;
  for (let yy = iy0; yy < iy1; yy++) {
    const wy = Math.min(y1, yy + 1) - Math.max(y0, yy);
    if (wy <= 0) continue;
    for (let xx = ix0; xx < ix1; xx++) {
      const wx = Math.min(x1, xx + 1) - Math.max(x0, xx);
      if (wx <= 0) continue;
      const w = wx * wy;
      const o = (yy * img.width + xx) * 4;
      const a = img.data[o + 3] / 255;
      samples.push({ r: img.data[o], g: img.data[o + 1], b: img.data[o + 2], a, w, pa: a * w });
      wsum += w;
    }
  }
  return { samples, wsum };
}

function luminance(r, g, b) {
  return 0.299 * r + 0.587 * g + 0.114 * b;
}

// A pixel-identical cell (all visible samples in one coarse color bin) keeps its exact color.
function cellMean(samples) {
  let r = 0, g = 0, b = 0, pa = 0;
  for (const s of samples) {
    r += s.r * s.pa; g += s.g * s.pa; b += s.b * s.pa; pa += s.pa;
  }
  if (pa <= 0) return null;
  return [Math.round(r / pa), Math.round(g / pa), Math.round(b / pa)];
}

// ---- Alternative downscalers -------------------------------------------------

// Nearest-neighbor (center sample). Use fitWith(..., resizeNearest).
export function resizeNearestMethod(img, width, height) {
  return resizeNearest(img, width, height);
}

// Area average (pipeline baseline). Use fitWith(..., resizeArea).
export const resizeAreaMethod = resizeArea;

// Unsharp mask (delegates to pixel.mjs; lab default amount/threshold kept for old experiments).
export function sharpenImage(img, amount = 1.0, threshold = 0) {
  return pixelSharpenImage(img, amount, threshold);
}

export function resizeAreaSharp(img, width, height, options = {}) {
  return pixelResizeAreaSharp(img, width, height, {
    sharpen: options.sharpen ?? 1.0,
    sharpenThreshold: options.sharpenThreshold ?? 0,
  });
}

// Per-cell dominant color: finds the most common coarse color in each output cell and uses
// the weighted mean of that color group. This keeps flat painted areas as flat pixels and
// makes edges hard instead of gray. With outline=true, strong dark outline pixels win when
// they cover enough of the cell.
export function resizeDominant(img, width, height, options = {}) {
  const binShift = options.binShift ?? 3; // 5 bits per channel = 32 levels
  const outline = options.outline !== false;
  const outlineMin = options.outlineMin ?? 0.2;
  const outlineDrop = options.outlineDrop ?? 55;
  const out = createImage(width, height);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const { samples, wsum } = cellSamples(img, x, y, width, height);
      const d = (y * width + x) * 4;
      let pa = 0;
      const bins = new Map();
      let opaqueWeight = 0;
      for (const s of samples) {
        pa += s.pa;
        if (s.pa <= 0) continue;
        if (s.a >= 0.5) opaqueWeight += s.pa;
        const key = ((s.r >> binShift) << 10) | ((s.g >> binShift) << 5) | (s.b >> binShift);
        let b = bins.get(key);
        if (!b) { b = { r: 0, g: 0, b: 0, pa: 0, count: 0, lum: 0 }; bins.set(key, b); }
        b.r += s.r * s.pa; b.g += s.g * s.pa; b.b += s.b * s.pa; b.pa += s.pa; b.count++;
      }
      if (pa <= 0 || bins.size === 0) continue;
      let best = null;
      for (const b of bins.values()) if (!best || b.pa > best.pa) best = b;
      const dom = [best.r / best.pa, best.g / best.pa, best.b / best.pa];
      let chosen = dom;
      if (outline && opaqueWeight > 0) {
        const domLum = luminance(dom[0], dom[1], dom[2]);
        let dr = 0, dg = 0, db = 0, dp = 0;
        for (const s of samples) {
          if (s.a < 0.5 || s.pa <= 0) continue;
          if (luminance(s.r, s.g, s.b) < domLum - outlineDrop) {
            dr += s.r * s.pa; dg += s.g * s.pa; db += s.b * s.pa; dp += s.pa;
          }
        }
        if (dp / opaqueWeight >= outlineMin) chosen = [dr / dp, dg / dp, db / dp];
      }
      out.data[d] = Math.round(chosen[0]);
      out.data[d + 1] = Math.round(chosen[1]);
      out.data[d + 2] = Math.round(chosen[2]);
      out.data[d + 3] = Math.round(Math.min(1, pa / wsum) * 255);
    }
  }
  return out;
}

// Per-cell medoid: picks the real source pixel closest to the cell's alpha-weighted mean
// color. Keeps original paint colors and hard edges, with less noise than nearest-neighbor.
export function resizeMedoid(img, width, height, options = {}) {
  const minAlpha = options.minAlpha ?? 0.5;
  const out = createImage(width, height);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const { samples, wsum } = cellSamples(img, x, y, width, height);
      const d = (y * width + x) * 4;
      let pa = 0, r = 0, g = 0, b = 0;
      for (const s of samples) {
        pa += s.pa; r += s.r * s.pa; g += s.g * s.pa; b += s.b * s.pa;
      }
      if (pa <= 0) continue;
      const mr = r / pa, mg = g / pa, mb = b / pa;
      let chosen = [mr, mg, mb];
      let bestD = Infinity;
      for (const s of samples) {
        if (s.pa <= 0 || s.a < minAlpha) continue;
        const dr = s.r - mr, dg = s.g - mg, db = s.b - mb;
        const dist = dr * dr * 3 + dg * dg * 4 + db * db * 2;
        if (dist < bestD) { bestD = dist; chosen = [s.r, s.g, s.b]; }
      }
      out.data[d] = Math.round(chosen[0]);
      out.data[d + 1] = Math.round(chosen[1]);
      out.data[d + 2] = Math.round(chosen[2]);
      out.data[d + 3] = Math.round(Math.min(1, pa / wsum) * 255);
    }
  }
  return out;
}

// Edge-aware hybrid: near-flat cells use the smooth area mean (clean flats); cells that
// contain a real edge use the dominant color group (hard pixel edge); cells with enough
// dark outline pixels use the outline color. Aim: clean flats + crisp shapes.
export function resizeHybrid(img, width, height, options = {}) {
  const binShift = options.binShift ?? 3;
  const outlineMin = options.outlineMin ?? 0.22;
  const outlineDrop = options.outlineDrop ?? 50;
  const edgeThreshold = options.edgeThreshold ?? 22;
  const out = createImage(width, height);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const { samples, wsum } = cellSamples(img, x, y, width, height);
      const d = (y * width + x) * 4;
      let pa = 0, mr = 0, mg = 0, mb = 0;
      for (const s of samples) { pa += s.pa; mr += s.r * s.pa; mg += s.g * s.pa; mb += s.b * s.pa; }
      if (pa <= 0 || wsum <= 0) continue;
      mr /= pa; mg /= pa; mb /= pa;
      let varSum = 0, opaqueWeight = 0;
      const bins = new Map();
      for (const s of samples) {
        if (s.pa <= 0) continue;
        if (s.a >= 0.5) opaqueWeight += s.pa;
        const dr = s.r - mr, dg = s.g - mg, db = s.b - mb;
        varSum += (dr * dr + dg * dg + db * db) * s.pa;
        const key = ((s.r >> binShift) << 10) | ((s.g >> binShift) << 5) | (s.b >> binShift);
        let b = bins.get(key);
        if (!b) { b = { r: 0, g: 0, b: 0, pa: 0 }; bins.set(key, b); }
        b.r += s.r * s.pa; b.g += s.g * s.pa; b.b += s.b * s.pa; b.pa += s.pa;
      }
      const spread = Math.sqrt(varSum / pa / 3);
      let chosen = [mr, mg, mb];
      if (spread > edgeThreshold && bins.size > 1) {
        let best = null;
        for (const b of bins.values()) if (!best || b.pa > best.pa) best = b;
        chosen = [best.r / best.pa, best.g / best.pa, best.b / best.pa];
      }
      if (opaqueWeight > 0) {
        const meanLum = luminance(mr, mg, mb);
        let dr = 0, dg = 0, db = 0, dp = 0;
        for (const s of samples) {
          if (s.a < 0.5 || s.pa <= 0) continue;
          if (luminance(s.r, s.g, s.b) < meanLum - outlineDrop) {
            dr += s.r * s.pa; dg += s.g * s.pa; db += s.b * s.pa; dp += s.pa;
          }
        }
        if (dp / opaqueWeight >= outlineMin) chosen = [dr / dp, dg / dp, db / dp];
      }
      out.data[d] = Math.round(chosen[0]);
      out.data[d + 1] = Math.round(chosen[1]);
      out.data[d + 2] = Math.round(chosen[2]);
      out.data[d + 3] = Math.round(Math.min(1, pa / wsum) * 255);
    }
  }
  return out;
}

// Gated smart shadow: production implementation in pixel.mjs (approved default).
export const processAlphaGated = pixelProcessAlphaGated;

// ---- Better adaptive palette quantization ------------------------------------
// Production implementation (CIELAB k-means) lives in pixel.mjs; lab aliases it below.

function labDist(a, b) {
  const dl = a[0] - b[0], da = a[1] - b[1], db = a[2] - b[2];
  return dl * dl + da * da + db * db;
}

// Adaptive palette delegates to pixel.mjs (CIELAB k-means seeded from median cut).
export function buildPaletteAdaptive(img, maxColors, options = {}) {
  return pixelBuildPaletteAdaptive(img, maxColors, options);
}

// Maps every visible pixel to the nearest palette color using CIELAB distance (pixel.mjs).
export function quantizeColorsLab(img, maxColors, options = {}) {
  return pixelQuantizeColorsLab(img, maxColors, options);
}

// ---- Conversion pipeline for experiments -------------------------------------

// methods:
//   area        - area-average (pipeline baseline)
//   nearest     - nearest-neighbor center sample
//   dominant    - per-cell dominant color (optional dark outline preference)
//   medoid      - per-cell real source pixel closest to the cell mean
//   sharp       - area-average + unsharp mask
// options: { fit, crop, align, shadowMode, shadow*, paletteColors, palette: "median"|"adaptive",
//            paletteOptions, downscaleOptions }
export function convertLab(sheetImg, item, overrides = {}) {
  const [cx, cy, cw, ch] = item.crop;
  const [tw, th] = item.target;
  const method = overrides.method || "area";
  const fitOpts = { fit: overrides.fit ?? item.fit ?? "contain", align: overrides.align || "bottom", crop: false, ...(overrides.downscaleOptions || {}) };
  const crop = cropImage(sheetImg, cx, cy, cw, ch);
  const fn = {
    area: resizeArea,
    nearest: resizeNearestMethod,
    dominant: resizeDominant,
    hybrid: resizeHybrid,
    medoid: resizeMedoid,
    sharp: resizeAreaSharp,
  }[method];
  if (!fn) throw new Error(`Unknown lab method: ${method}`);
  const fitted = fitWith(crop, tw, th, fn, fitOpts);
  const alphaOpts = {
    threshold: overrides.alphaThreshold ?? 128,
    shadowMaxLuminance: overrides.shadowMaxLuminance,
    shadowTint: overrides.shadowTint,
    shadowColor: overrides.shadowColor,
    shadowBands: overrides.shadowBands,
    shadowGap: overrides.shadowGap,
    opaqueCut: overrides.opaqueCut,
  };
  const alpha = (overrides.shadowMode ?? "smart") === "gated"
    ? processAlphaGated(fitted, alphaOpts)
    : processAlpha(fitted, { mode: overrides.shadowMode ?? "smart", ...alphaOpts });
  const paletteColors = overrides.paletteColors === undefined ? 48 : overrides.paletteColors;
  if (!paletteColors) {
    return { image: alpha.image, palette: null, paletteColors: null, colorsBefore: countColors(alpha.image), colorsAfter: countColors(alpha.image), alphaStats: alpha.stats, method: `${method}+${overrides.shadowMode ?? "smart"}-shadow+truecolor` };
  }
  const q = (overrides.palette || "median") === "adaptive"
    ? quantizeColorsLab(alpha.image, paletteColors, overrides.paletteOptions || {})
    : quantizeColors(alpha.image, paletteColors);
  return {
    image: q.image,
    palette: q.palette,
    paletteColors,
    colorsBefore: q.colorsBefore,
    colorsAfter: q.colorsAfter,
    alphaStats: alpha.stats,
    method: `${method}+${overrides.shadowMode ?? "smart"}-shadow+${overrides.palette || "median"}${paletteColors}`,
  };
}

// ---- Quality metrics (measured at the source's display size) ------------------

// Errors are measured against the source crop. Each converted art pixel is expanded back
// to the source size (nearest), so the result shows what the player sees at the intended
// display size compared with the original artwork.
export function measureAgainstSource(crop, converted, options = {}) {
  const up = resizeNearest(converted, crop.width, crop.height);
  let sumLab = 0, sumLabSq = 0, sumRgb = 0, n = 0;
  let alphaErr = 0, alphaN = 0;
  for (let i = 0; i < crop.data.length; i += 4) {
    const sa = crop.data[i + 3] / 255;
    const ca = up.data[i + 3] / 255;
    alphaErr += Math.abs(sa - ca);
    alphaN++;
    const w = Math.min(sa, ca);
    if (w <= 0.05) continue;
    const labA = srgbToLab(crop.data[i], crop.data[i + 1], crop.data[i + 2]);
    const labB = srgbToLab(up.data[i], up.data[i + 1], up.data[i + 2]);
    const d = Math.sqrt(labDist(labA, labB));
    sumLab += d * w; sumLabSq += d * d * w;
    const dr = crop.data[i] - up.data[i], dg = crop.data[i + 1] - up.data[i + 1], db = crop.data[i + 2] - up.data[i + 2];
    sumRgb += (dr * dr + dg * dg + db * db) * w;
    n += w;
  }
  if (n === 0) return { deltaE: 0, deltaE95: 0, rmse: 0, alphaError: alphaN ? alphaErr / alphaN : 0, pixels: 0 };
  const meanLab = sumLab / n;
  const varLab = Math.max(0, sumLabSq / n - meanLab * meanLab);
  return {
    deltaE: meanLab,
    deltaE95: meanLab + 1.645 * Math.sqrt(varLab),
    rmse: Math.sqrt(sumRgb / (3 * n)),
    alphaError: alphaN ? alphaErr / alphaN : 0,
    pixels: n,
  };
}

// ---- Rendering ---------------------------------------------------------------

// High-quality smooth thumbnail of the original crop at the same on-screen size as the
// converted art (displayWidth x displayHeight screen pixels).
export function renderOriginalAtDisplay(sheetImg, item, displayWidth, displayHeight) {
  const [cx, cy, cw, ch] = item.crop;
  const crop = cropImage(sheetImg, cx, cy, cw, ch);
  // The crop has the same aspect as the target canvas or is centered like "contain".
  const scale = Math.min(displayWidth / crop.width, displayHeight / crop.height);
  const w = Math.max(1, Math.round(crop.width * scale));
  const h = Math.max(1, Math.round(crop.height * scale));
  const scaled = resizeArea(crop, w, h);
  const out = createImage(displayWidth, displayHeight);
  blit(out, scaled, Math.floor((displayWidth - w) / 2), displayHeight - h);
  return out;
}

// Renders a comparison grid. rows: [{ index, id, cells: [{ label, image, note }] }].
// Every cell image is shown at its own pixel size (already at display size).
export function renderLabCompare(rows, options = {}) {
  const pad = options.pad ?? 12;
  const labelH = options.labelH ?? 14;
  const titleH = 12;
  const bg = options.bg || [32, 34, 46, 255];
  const headerH = options.headerH ?? 18;
  const cols = Math.max(...rows.map((r) => r.cells.length));
  const colWidths = [];
  for (let c = 0; c < cols; c++) {
    colWidths[c] = Math.max(40, ...rows.map((r) => (r.cells[c] ? r.cells[c].image.width : 0)));
  }
  const rowHeights = rows.map((r) => titleH + labelH + Math.max(...r.cells.map((cell) => cell.image.height), 0) + pad);
  const width = pad + colWidths.reduce((s, w) => s + w + pad, 0);
  const height = pad + (options.headers ? headerH : 0) + rowHeights.reduce((s, h) => s + h, 0);
  const out = createImage(width, height, bg);
  // Headers (draw simple labels with the tiny font from sheet.mjs is not exported; use bars
  // and labels drawn by the caller's text renderer callback when available).
  const drawLabel = options.drawLabel;
  if (options.headers && drawLabel) {
    let x = pad;
    options.headers.forEach((label, c) => {
      drawLabel(out, label, x + 2, 3, 2, c === 0 ? [140, 230, 255, 255] : c === 1 ? [255, 180, 120, 255] : [160, 240, 170, 255]);
      x += colWidths[c] + pad;
    });
  }
  let y = pad + (options.headers ? headerH : 0);
  rows.forEach((row, r) => {
    if (drawLabel) drawLabel(out, `#${row.index + 1} ${row.id}`, pad, y, 2, [255, 246, 210, 255]);
    y += titleH;
    let x = pad;
    row.cells.forEach((cell, c) => {
      if (drawLabel && cell.label) drawLabel(out, cell.label, x + 2, y, 2, [210, 216, 230, 255]);
      const cy = y + labelH;
      const cx = x + Math.floor((colWidths[c] - cell.image.width) / 2);
      // Checkerboard tile under the sprite so shadows/transparency are readable.
      const cw = cell.image.width, ch = cell.image.height;
      for (let py = 0; py < ch; py++) {
        for (let px = 0; px < cw; px++) {
          const on = (Math.floor(px / 8) + Math.floor(py / 8)) % 2 === 0;
          const o = ((cy + py) * width + (cx + px)) * 4;
          if (cx + px < 0 || cy + py < 0 || cx + px >= width || cy + py >= height) continue;
          out.data[o] = on ? 64 : 82; out.data[o + 1] = on ? 68 : 86; out.data[o + 2] = on ? 84 : 102; out.data[o + 3] = 255;
        }
      }
      blit(out, cell.image, cx, cy);
      x += colWidths[c] + pad;
    });
    y += rowHeights[r];
  });
  return out;
}

// Small 3x5 font (same style as sheet.mjs) for labels in lab images.
const FONT = {
  "0": ["111", "101", "101", "101", "111"], "1": ["010", "110", "010", "010", "111"],
  "2": ["111", "001", "111", "100", "111"], "3": ["111", "001", "111", "001", "111"],
  "4": ["101", "101", "111", "001", "001"], "5": ["111", "100", "111", "001", "111"],
  "6": ["111", "100", "111", "101", "111"], "7": ["111", "001", "010", "010", "010"],
  "8": ["111", "101", "111", "101", "111"], "9": ["111", "101", "111", "001", "111"],
  "-": ["000", "000", "111", "000", "000"], "x": ["000", "101", "010", "101", "000"],
  ".": ["000", "000", "000", "000", "010"], ":": ["000", "010", "000", "010", "000"],
  "/": ["001", "001", "010", "100", "100"], "(": ["010", "100", "100", "100", "010"],
  ")": ["010", "001", "001", "001", "010"], "+": ["000", "010", "111", "010", "000"],
  "_": ["000", "000", "000", "000", "111"], "=": ["000", "111", "000", "111", "000"],
  " ": ["000", "000", "000", "000", "000"],
  A: ["010", "101", "111", "101", "101"], B: ["110", "101", "110", "101", "110"],
  C: ["011", "100", "100", "100", "011"], D: ["110", "101", "101", "101", "110"],
  E: ["111", "100", "110", "100", "111"], F: ["111", "100", "110", "100", "100"],
  G: ["011", "100", "101", "101", "011"], H: ["101", "101", "111", "101", "101"],
  I: ["111", "010", "010", "010", "111"], J: ["001", "001", "001", "101", "010"],
  K: ["101", "101", "110", "101", "101"], L: ["100", "100", "100", "100", "111"],
  M: ["101", "111", "111", "101", "101"], N: ["101", "111", "111", "111", "101"],
  O: ["010", "101", "101", "101", "010"], P: ["110", "101", "110", "100", "100"],
  Q: ["010", "101", "101", "111", "011"], R: ["110", "101", "110", "101", "101"],
  S: ["011", "100", "010", "001", "110"], T: ["111", "010", "010", "010", "010"],
  U: ["101", "101", "101", "101", "111"], V: ["101", "101", "101", "101", "010"],
  W: ["101", "101", "111", "111", "101"], X: ["101", "101", "010", "101", "101"],
  Y: ["101", "101", "010", "010", "010"], Z: ["111", "001", "010", "100", "111"],
};

export function drawText(img, text, x0, y0, scale, color) {
  let x = x0;
  for (const chr of String(text)) {
    const glyph = FONT[chr] || FONT[chr.toUpperCase()];
    if (glyph) {
      for (let gy = 0; gy < glyph.length; gy++) {
        for (let gx = 0; gx < glyph[gy].length; gx++) {
          if (glyph[gy][gx] === "1") {
            for (let sy = 0; sy < scale; sy++) {
              for (let sx = 0; sx < scale; sx++) {
                const px = x + gx * scale + sx, py = y0 + gy * scale + sy;
                if (px < 0 || py < 0 || px >= img.width || py >= img.height) continue;
                const o = (py * img.width + px) * 4;
                img.data[o] = color[0]; img.data[o + 1] = color[1]; img.data[o + 2] = color[2]; img.data[o + 3] = 255;
              }
            }
          }
        }
      }
    }
    x += 4 * scale;
  }
}
