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
