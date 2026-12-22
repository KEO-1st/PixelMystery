// Pixel operations on RGBA images { width, height, data } (8-bit, 4 bytes per pixel).
// All scaling is nearest-neighbor (center sampling) so pixels stay hard and exact.

export function createImage(width, height, fill = [0, 0, 0, 0]) {
  const data = Buffer.alloc(width * height * 4);
  for (let i = 0; i < width * height; i++) {
    data[i * 4] = fill[0];
    data[i * 4 + 1] = fill[1];
    data[i * 4 + 2] = fill[2];
    data[i * 4 + 3] = fill[3];
  }
  return { width, height, data };
}

export function cloneImage(img) {
  return { width: img.width, height: img.height, data: Buffer.from(img.data) };
}

export function getPixel(img, x, y) {
  const o = (y * img.width + x) * 4;
  return [img.data[o], img.data[o + 1], img.data[o + 2], img.data[o + 3]];
}

export function setPixel(img, x, y, rgba) {
  if (x < 0 || y < 0 || x >= img.width || y >= img.height) return;
  const o = (y * img.width + x) * 4;
  img.data[o] = rgba[0];
  img.data[o + 1] = rgba[1];
  img.data[o + 2] = rgba[2];
  img.data[o + 3] = rgba[3];
}

// Harden the alpha channel: opaque or fully transparent, no semi-transparent pixels.
export function hardAlpha(img, threshold = 128) {
  const out = cloneImage(img);
  for (let i = 3; i < out.data.length; i += 4) {
    out.data[i] = out.data[i] >= threshold ? 255 : 0;
  }
  return out;
}

// Nearest-neighbor resize using center sampling. For an integer upscaled image this
// samples exactly the middle pixel of each block, so colors stay exact.
export function resizeNearest(img, width, height) {
  const out = createImage(width, height);
  for (let y = 0; y < height; y++) {
    const sy = Math.min(img.height - 1, Math.floor(((y + 0.5) * img.height) / height));
    for (let x = 0; x < width; x++) {
      const sx = Math.min(img.width - 1, Math.floor(((x + 0.5) * img.width) / width));
      const so = (sy * img.width + sx) * 4;
      const d = (y * width + x) * 4;
      out.data[d] = img.data[so];
      out.data[d + 1] = img.data[so + 1];
      out.data[d + 2] = img.data[so + 2];
      out.data[d + 3] = img.data[so + 3];
    }
  }
  return out;
}

// Nearest-neighbor integer upscale.
export function scaleNearest(img, factor) {
  return resizeNearest(img, img.width * factor, img.height * factor);
}

export function cropImage(img, x0, y0, width, height) {
  const out = createImage(width, height);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const sx = x0 + x;
      const sy = y0 + y;
      if (sx < 0 || sy < 0 || sx >= img.width || sy >= img.height) continue;
      const so = (sy * img.width + sx) * 4;
      const d = (y * width + x) * 4;
      out.data[d] = img.data[so];
      out.data[d + 1] = img.data[so + 1];
      out.data[d + 2] = img.data[so + 2];
      out.data[d + 3] = img.data[so + 3];
    }
  }
  return out;
}

// Bounding box of pixels with alpha >= threshold. Returns null when nothing is opaque.
export function contentBounds(img, threshold = 1) {
  let minX = img.width;
  let minY = img.height;
  let maxX = -1;
  let maxY = -1;
  for (let y = 0; y < img.height; y++) {
    for (let x = 0; x < img.width; x++) {
      if (img.data[(y * img.width + x) * 4 + 3] >= threshold) {
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
  }
  if (maxX < 0) return null;
  return { x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1 };
}

export function cropToContent(img, threshold = 1) {
  const b = contentBounds(img, threshold);
  if (!b) return img;
  return cropImage(img, b.x, b.y, b.width, b.height);
}

// Copies pixels with alpha over the destination (source alpha 0 is skipped).
export function blit(dst, src, x0, y0) {
  for (let y = 0; y < src.height; y++) {
    for (let x = 0; x < src.width; x++) {
      const so = (y * src.width + x) * 4;
      const a = src.data[so + 3];
      if (a === 0) continue;
      const dx = x0 + x;
      const dy = y0 + y;
      if (dx < 0 || dy < 0 || dx >= dst.width || dy >= dst.height) continue;
      const d = (dy * dst.width + dx) * 4;
      if (a === 255) {
        dst.data[d] = src.data[so];
        dst.data[d + 1] = src.data[so + 1];
        dst.data[d + 2] = src.data[so + 2];
        dst.data[d + 3] = 255;
      } else {
        const sa = a / 255;
        const da = dst.data[d + 3] / 255;
        const oa = sa + da * (1 - sa);
        for (let c = 0; c < 3; c++) {
          dst.data[d + c] = Math.round((src.data[so + c] * sa + dst.data[d + c] * da * (1 - sa)) / (oa || 1));
        }
        dst.data[d + 3] = Math.round(oa * 255);
      }
    }
  }
}

// True when width/height are the same integer multiple of targetWidth/targetHeight.
export function integerScale(imgWidth, imgHeight, targetWidth, targetHeight) {
  if (imgWidth % targetWidth !== 0 || imgHeight % targetHeight !== 0) return 0;
  const kx = imgWidth / targetWidth;
  const ky = imgHeight / targetHeight;
  return kx === ky && kx >= 1 ? kx : 0;
}

export function countColors(img) {
  const set = new Set();
  for (let i = 0; i < img.data.length; i += 4) {
    if (img.data[i + 3] === 0) continue;
    set.add((img.data[i] << 16) | (img.data[i + 1] << 8) | img.data[i + 2]);
  }
  return set.size;
}

export function countTransparent(img) {
  let n = 0;
  for (let i = 3; i < img.data.length; i += 4) if (img.data[i] === 0) n++;
  return n;
}

export function countSemiTransparent(img) {
  let n = 0;
  for (let i = 3; i < img.data.length; i += 4) {
    const a = img.data[i];
    if (a > 0 && a < 255) n++;
  }
  return n;
}

// Area-average downscale with premultiplied alpha. Best for soft painted sources
// (no single art-pixel grid). Fully transparent output pixels stay transparent.
export function resizeArea(img, width, height) {
  const out = createImage(width, height);
  const sx = img.width / width;
  const sy = img.height / height;
  for (let y = 0; y < height; y++) {
    const y0 = y * sy;
    const y1 = (y + 1) * sy;
    const iy0 = Math.floor(y0);
    const iy1 = Math.min(img.height, Math.ceil(y1));
    for (let x = 0; x < width; x++) {
      const x0 = x * sx;
      const x1 = (x + 1) * sx;
      const ix0 = Math.floor(x0);
      const ix1 = Math.min(img.width, Math.ceil(x1));
      let r = 0, g = 0, b = 0, a = 0, wsum = 0;
      for (let yy = iy0; yy < iy1; yy++) {
        const wy = Math.min(y1, yy + 1) - Math.max(y0, yy);
        if (wy <= 0) continue;
        for (let xx = ix0; xx < ix1; xx++) {
          const wx = Math.min(x1, xx + 1) - Math.max(x0, xx);
          if (wx <= 0) continue;
          const w = wx * wy;
          const o = (yy * img.width + xx) * 4;
          const pa = img.data[o + 3] / 255;
          r += img.data[o] * pa * w;
          g += img.data[o + 1] * pa * w;
          b += img.data[o + 2] * pa * w;
          a += pa * w;
          wsum += w;
        }
      }
      const d = (y * width + x) * 4;
      if (a > 0 && wsum > 0) {
        out.data[d] = Math.round(r / a);
        out.data[d + 1] = Math.round(g / a);
        out.data[d + 2] = Math.round(b / a);
        out.data[d + 3] = Math.max(1, Math.round((a / wsum) * 255));
      }
    }
  }
  return out;
}

// Area-fit (or area-fill) a source crop onto a target canvas.
//  fit "contain" (default): keep aspect, scale with area averaging, align on the canvas.
//  fit "fill": stretch exactly to the target size with area averaging.
export function prepareSpriteArea(img, targetWidth, targetHeight, options = {}) {
  const fit = options.fit === "fill" ? "fill" : "contain";
  const align = options.align || "bottom";
  if (fit === "fill") {
    return { image: resizeArea(img, targetWidth, targetHeight), method: "area-fill" };
  }
  let src = img;
  if (options.crop) {
    const cropped = cropToContent(img);
    if (cropped.width !== img.width || cropped.height !== img.height) src = cropped;
  }
  const scale = Math.min(targetWidth / src.width, targetHeight / src.height);
  const w = Math.max(1, Math.min(targetWidth, Math.round(src.width * scale)));
  const h = Math.max(1, Math.min(targetHeight, Math.round(src.height * scale)));
  const scaled = resizeArea(src, w, h);
  const out = createImage(targetWidth, targetHeight);
  const x = Math.floor((targetWidth - w) / 2);
  const y = align === "bottom" ? targetHeight - h : align === "top" ? 0 : Math.floor((targetHeight - h) / 2);
  blit(out, scaled, x, y);
  return { image: out, method: "area-fit" };
}

// ---- Smart shadow handling ----------------------------------------------------

// A pixel is treated as a soft shadow when it is semi-transparent and dark.
// Light semi-transparent pixels (glow, water highlight) are not shadows.
export function isShadowPixel(r, g, b, a, maxLuminance = 110) {
  if (a === 0 || a === 255) return false;
  const lum = 0.299 * r + 0.587 * g + 0.114 * b;
  return lum <= maxLuminance;
}

// Processes the alpha channel of a downscaled image.
//  mode "smart": shadow pixels keep a shadow shape: tinted toward shadowColor and snapped to a
//                small set of alpha bands; other semi-transparent pixels use the alpha threshold.
//  mode "keep":  all alpha values stay as they are (no hardening).
//  mode "hard":  old behavior, every pixel is transparent or opaque (alpha threshold).
// Returns { image, stats: { shadowPixels, bandedPixels, hardenedPixels, keptAlpha } }.
export function processAlpha(img, options = {}) {
  const mode = options.mode || "smart";
  const threshold = options.threshold ?? 128;
  const maxLum = options.shadowMaxLuminance ?? 110;
  const tint = options.shadowTint ?? 0.65;
  const shadowColor = options.shadowColor || [24, 20, 44];
  const bands = options.shadowBands || [0, 80, 144, 255];
  const out = cloneImage(img);
  const stats = { shadowPixels: 0, bandedPixels: 0, hardenedPixels: 0, keptAlpha: 0 };
  for (let i = 0; i < out.data.length; i += 4) {
    const a = out.data[i + 3];
    if (a === 0 || a === 255) continue;
    if (mode === "keep") {
      stats.keptAlpha++;
      continue;
    }
    if (mode === "smart" && isShadowPixel(out.data[i], out.data[i + 1], out.data[i + 2], a, maxLum)) {
      // Shadow pixel: tint color toward the shadow color and snap alpha to a band.
      for (let c = 0; c < 3; c++) out.data[i + c] = Math.round(out.data[i + c] * (1 - tint) + shadowColor[c] * tint);
      let band = bands[bands.length - 1];
      for (const bnd of bands) {
        if (a < bnd) { band = bnd; break; }
      }
      // Shadows never become fully opaque. A 255 band falls back to the previous band.
      const opaqueLimit = 200;
      if (band >= opaqueLimit) {
        const lower = bands.filter((bnd) => bnd < opaqueLimit);
        band = lower.length > 0 ? lower[lower.length - 1] : 0;
      }
      out.data[i + 3] = band;
      stats.shadowPixels++;
      stats.bandedPixels++;
    } else {
      out.data[i + 3] = a >= threshold ? 255 : 0;
      stats.hardenedPixels++;
    }
  }
  return { image: out, stats };
}

// ---- Palette reduction (median cut, deterministic, no dithering) --------------

// Builds an RGB palette of at most maxColors from all visible pixels.
// Returns array of [r, g, b].
export function buildPalette(img, maxColors) {
  const hist = new Map();
  for (let i = 0; i < img.data.length; i += 4) {
    if (img.data[i + 3] === 0) continue;
    const key = (img.data[i] << 16) | (img.data[i + 1] << 8) | img.data[i + 2];
    hist.set(key, (hist.get(key) || 0) + 1);
  }
  const entries = [];
  for (const [key, count] of hist) entries.push({ r: (key >> 16) & 255, g: (key >> 8) & 255, b: key & 255, count });
  if (entries.length === 0) return [];
  if (entries.length <= maxColors) return entries.map((e) => [e.r, e.g, e.b]);
  let boxes = [entries];
  while (boxes.length < maxColors) {
    // Pick the box with the largest channel range (weighted by pixel count).
    let best = -1;
    let bestScore = 0;
    let bestChannel = 0;
    for (let bi = 0; bi < boxes.length; bi++) {
      const box = boxes[bi];
      if (box.length < 2) continue;
      let rMin = 255, rMax = 0, gMin = 255, gMax = 0, bMin = 255, bMax = 0, total = 0;
      for (const e of box) {
        if (e.r < rMin) rMin = e.r;
        if (e.r > rMax) rMax = e.r;
        if (e.g < gMin) gMin = e.g;
        if (e.g > gMax) gMax = e.g;
        if (e.b < bMin) bMin = e.b;
        if (e.b > bMax) bMax = e.b;
        total += e.count;
      }
      const ranges = [rMax - rMin, gMax - gMin, bMax - bMin];
      let channel = 0;
      if (ranges[1] > ranges[channel]) channel = 1;
      if (ranges[2] > ranges[channel]) channel = 2;
      const score = ranges[channel] * Math.sqrt(total);
      if (score > bestScore) {
        bestScore = score;
        best = bi;
        bestChannel = channel;
      }
    }
    if (best < 0) break;
    const box = boxes[best];
    const ch = ["r", "g", "b"][bestChannel];
    box.sort((a, b) => a[ch] - b[ch] || a.r - b.r || a.g - b.g || a.b - b.b);
    const total = box.reduce((s, e) => s + e.count, 0);
    let acc = 0;
    let cut = 1;
    for (let i = 0; i < box.length - 1; i++) {
      acc += box[i].count;
      cut = i + 1;
      if (acc >= total / 2) break;
    }
    if (cut <= 0 || cut >= box.length) cut = Math.floor(box.length / 2) || 1;
    const left = box.slice(0, cut);
    const right = box.slice(cut);
    if (left.length === 0 || right.length === 0) break;
    boxes.splice(best, 1, left, right);
  }
  const palette = [];
  for (const box of boxes) {
    let r = 0, g = 0, b = 0, total = 0;
    for (const e of box) {
      r += e.r * e.count;
      g += e.g * e.count;
      b += e.b * e.count;
      total += e.count;
    }
    palette.push([Math.round(r / total), Math.round(g / total), Math.round(b / total)]);
  }
  // Deterministic order: by luminance, then RGB.
  palette.sort((a, b) => (0.299 * a[0] + 0.587 * a[1] + 0.114 * a[2]) - (0.299 * b[0] + 0.587 * b[1] + 0.114 * b[2]) || a[0] - b[0] || a[1] - b[1] || a[2] - b[2]);
  return palette;
}

// Maps every visible pixel to the nearest palette color. Alpha stays unchanged.
// Returns { image, palette, colorsBefore, colorsAfter }.
export function quantizeColors(img, maxColors, palette = null) {
  const pal = palette || buildPalette(img, maxColors);
  const out = cloneImage(img);
  const cache = new Map();
  const colorsBefore = countColors(img);
  if (pal.length === 0) return { image: out, palette: pal, colorsBefore, colorsAfter: 0 };
  for (let i = 0; i < out.data.length; i += 4) {
    if (out.data[i + 3] === 0) continue;
    const r = out.data[i], g = out.data[i + 1], b = out.data[i + 2];
    const key = (r << 16) | (g << 8) | b;
    let idx = cache.get(key);
    if (idx === undefined) {
      let bestD = Infinity;
      idx = 0;
      for (let p = 0; p < pal.length; p++) {
        const dr = r - pal[p][0], dg = g - pal[p][1], db = b - pal[p][2];
        const d = dr * dr * 3 + dg * dg * 4 + db * db * 2; // perceptual-ish weights
        if (d < bestD) { bestD = d; idx = p; }
      }
      cache.set(key, idx);
    }
    out.data[i] = pal[idx][0];
    out.data[i + 1] = pal[idx][1];
    out.data[i + 2] = pal[idx][2];
  }
  return { image: out, palette: pal, colorsBefore, colorsAfter: countColors(out) };
}

// Prepares a sprite at exact target art-pixel size.
//  - Integer-multiple source (recommended: Flow export at 4x/8x nearest-neighbor): exact
//    nearest-neighbor sampling, layout and padding are preserved.
//  - Other sizes: crop the transparent border, scale uniformly to fit, and align on the
//    target canvas (default bottom-center, so props stand on the ground).
export function prepareSprite(img, targetWidth, targetHeight, options = {}) {
  const crop = options.crop !== false;
  const align = options.align || "bottom";
  const exact = integerScale(img.width, img.height, targetWidth, targetHeight);
  if (exact) {
    return { image: resizeNearest(img, targetWidth, targetHeight), method: `block-sample ${exact}x` };
  }
  let src = img;
  let method = "nearest-fit";
  if (crop) {
    const cropped = cropToContent(img);
    if (cropped.width !== img.width || cropped.height !== img.height) {
      src = cropped;
      method = "crop+nearest-fit";
    }
  }
  const scale = Math.min(targetWidth / src.width, targetHeight / src.height);
  const w = Math.max(1, Math.min(targetWidth, Math.round(src.width * scale)));
  const h = Math.max(1, Math.min(targetHeight, Math.round(src.height * scale)));
  const scaled = resizeNearest(src, w, h);
  const out = createImage(targetWidth, targetHeight);
  const x = Math.floor((targetWidth - w) / 2);
  const y = align === "bottom" ? targetHeight - h : align === "top" ? 0 : Math.floor((targetHeight - h) / 2);
  blit(out, scaled, x, y);
  return { image: out, method };
}
