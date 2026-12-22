// Minimal PNG decoder/encoder using only Node built-ins (node:zlib). No npm packages.
// decodePng(buffer) -> { width, height, data } where data is RGBA 8-bit (Buffer, 4 bytes per pixel).
// encodePng({ width, height, data }) -> Buffer (8-bit RGBA PNG, non-interlaced).
// Supports 8/16-bit and 1/2/4-bit gray/palette PNGs; interlaced PNGs are rejected with a clear error.
import { inflateSync, deflateSync } from "node:zlib";

const SIGNATURE = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);

let crcTable = null;
function crc32(buf) {
  if (!crcTable) {
    crcTable = new Int32Array(256);
    for (let n = 0; n < 256; n++) {
      let c = n;
      for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
      crcTable[n] = c;
    }
  }
  let crc = -1;
  for (let i = 0; i < buf.length; i++) crc = crcTable[(crc ^ buf[i]) & 0xff] ^ (crc >>> 8);
  return (crc ^ -1) >>> 0;
}

function chunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const body = Buffer.concat([Buffer.from(type, "ascii"), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body), 0);
  return Buffer.concat([len, body, crc]);
}

function readSamples(row, count, bitDepth) {
  if (bitDepth === 8) return Array.from(row.subarray(0, count));
  if (bitDepth === 16) {
    const out = [];
    for (let i = 0; i < count; i++) out.push((row[i * 2] << 8) | row[i * 2 + 1]);
    return out;
  }
  const perByte = 8 / bitDepth;
  const mask = (1 << bitDepth) - 1;
  const out = [];
  for (let i = 0; i < count; i++) {
    const byte = row[Math.floor(i / perByte)];
    const shift = 8 - bitDepth * ((i % perByte) + 1);
    out.push((byte >> shift) & mask);
  }
  return out;
}

function unfilter(raw, width, height, bpp, rowBytes) {
  const out = Buffer.alloc(height * rowBytes);
  let pos = 0;
  for (let y = 0; y < height; y++) {
    const filter = raw[pos++];
    const row = out.subarray(y * rowBytes, (y + 1) * rowBytes);
    const rawRow = raw.subarray(pos, pos + rowBytes);
    pos += rowBytes;
    const prev = y > 0 ? out.subarray((y - 1) * rowBytes, y * rowBytes) : null;
    for (let x = 0; x < rowBytes; x++) {
      const a = x >= bpp ? row[x - bpp] : 0;
      const b = prev ? prev[x] : 0;
      const c = prev && x >= bpp ? prev[x - bpp] : 0;
      let val = rawRow[x];
      switch (filter) {
        case 0:
          break;
        case 1:
          val = (val + a) & 255;
          break;
        case 2:
          val = (val + b) & 255;
          break;
        case 3:
          val = (val + ((a + b) >> 1)) & 255;
          break;
        case 4: {
          const p = a + b - c;
          const pa = Math.abs(p - a);
          const pb = Math.abs(p - b);
          const pc = Math.abs(p - c);
          const pr = pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
          val = (val + pr) & 255;
          break;
        }
        default:
          throw new Error(`PNG uses unsupported filter type ${filter}`);
      }
      row[x] = val;
    }
  }
  return out;
}

export function decodePng(buf) {
  if (!Buffer.isBuffer(buf)) buf = Buffer.from(buf);
  if (buf.length < 8 || !buf.subarray(0, 8).equals(SIGNATURE)) {
    throw new Error("Not a PNG file (bad signature). Export the image as PNG.");
  }
  let pos = 8;
  let ihdr = null;
  let plte = null;
  let trns = null;
  const idat = [];
  while (pos + 8 <= buf.length) {
    const len = buf.readUInt32BE(pos);
    const type = buf.toString("ascii", pos + 4, pos + 8);
    const data = buf.subarray(pos + 8, pos + 8 + len);
    pos += 12 + len;
    if (type === "IHDR") {
      ihdr = {
        width: data.readUInt32BE(0),
        height: data.readUInt32BE(4),
        bitDepth: data[8],
        colorType: data[9],
        compression: data[10],
        filter: data[11],
        interlace: data[12],
      };
    } else if (type === "PLTE") plte = data;
    else if (type === "tRNS") trns = data;
    else if (type === "IDAT") idat.push(data);
    else if (type === "IEND") break;
  }
  if (!ihdr) throw new Error("PNG has no IHDR chunk.");
  if (ihdr.width <= 0 || ihdr.height <= 0) throw new Error("PNG has zero size.");
  if (ihdr.interlace !== 0) throw new Error("Interlaced PNG is not supported. Export a non-interlaced PNG.");
  if (ihdr.compression !== 0 || ihdr.filter !== 0) throw new Error("PNG uses an unsupported compression or filter method.");
  const channels = { 0: 1, 2: 3, 3: 1, 4: 2, 6: 4 }[ihdr.colorType];
  if (!channels) throw new Error(`PNG uses unsupported color type ${ihdr.colorType}.`);
  const bd = ihdr.bitDepth;
  if (![1, 2, 4, 8, 16].includes(bd)) throw new Error(`PNG uses unsupported bit depth ${bd}.`);
  if (ihdr.colorType === 3 && !plte) throw new Error("Palette PNG has no PLTE chunk.");
  if (idat.length === 0) throw new Error("PNG has no IDAT chunk.");
  if (bd < 8 && ihdr.colorType !== 0 && ihdr.colorType !== 3) {
    throw new Error(`PNG bit depth ${bd} is only supported for gray and palette images.`);
  }

  const { width, height } = ihdr;
  const rowBytes = Math.ceil((width * channels * bd) / 8);
  const bpp = Math.max(1, Math.ceil((channels * bd) / 8));
  const raw = inflateSync(Buffer.concat(idat));
  if (raw.length < height * (rowBytes + 1)) throw new Error("PNG image data is truncated.");
  const pixels = unfilter(raw, width, height, bpp, rowBytes);
  const out = Buffer.alloc(width * height * 4);
  const max = (1 << bd) - 1;
  const to8 = (v) => (bd === 16 ? v >> 8 : bd === 8 ? v : Math.round((v * 255) / max));
  const rawTo8 = (v) => (bd === 16 ? v >> 8 : bd === 8 ? v : Math.round((v * 255) / max));

  // tRNS color key for gray (0) and RGB (2).
  let keyGray = null;
  let keyRgb = null;
  if (trns && ihdr.colorType === 0 && trns.length >= 2) keyGray = trns.readUInt16BE(0);
  if (trns && ihdr.colorType === 2 && trns.length >= 6) keyRgb = [trns.readUInt16BE(0), trns.readUInt16BE(2), trns.readUInt16BE(4)];

  for (let y = 0; y < height; y++) {
    const row = pixels.subarray(y * rowBytes, (y + 1) * rowBytes);
    const samples = readSamples(row, width * channels, bd);
    for (let x = 0; x < width; x++) {
      const o = (y * width + x) * 4;
      const s = x * channels;
      if (ihdr.colorType === 3) {
        const idx = samples[s];
        if (idx * 3 + 2 >= plte.length) throw new Error("Palette PNG index is out of range.");
        out[o] = plte[idx * 3];
        out[o + 1] = plte[idx * 3 + 1];
        out[o + 2] = plte[idx * 3 + 2];
        out[o + 3] = trns && idx < trns.length ? trns[idx] : 255;
      } else if (ihdr.colorType === 0) {
        const rawV = samples[s];
        const g = to8(rawV);
        out[o] = g;
        out[o + 1] = g;
        out[o + 2] = g;
        out[o + 3] = keyGray !== null && rawV === keyGray ? 0 : 255;
      } else if (ihdr.colorType === 2) {
        const r = samples[s];
        const g = samples[s + 1];
        const b = samples[s + 2];
        out[o] = to8(r);
        out[o + 1] = to8(g);
        out[o + 2] = to8(b);
        out[o + 3] = keyRgb && r === keyRgb[0] && g === keyRgb[1] && b === keyRgb[2] ? 0 : 255;
      } else if (ihdr.colorType === 4) {
        const g = to8(samples[s]);
        out[o] = g;
        out[o + 1] = g;
        out[o + 2] = g;
        out[o + 3] = rawTo8(samples[s + 1]);
      } else {
        out[o] = to8(samples[s]);
        out[o + 1] = to8(samples[s + 1]);
        out[o + 2] = to8(samples[s + 2]);
        out[o + 3] = to8(samples[s + 3]);
      }
    }
  }
  return { width, height, data: out };
}

export function encodePng(img) {
  const { width, height, data } = img;
  const stride = width * 4;
  const raw = Buffer.alloc((stride + 1) * height);
  for (let y = 0; y < height; y++) {
    raw[y * (stride + 1)] = 0; // filter: none
    data.copy(raw, y * (stride + 1) + 1, y * stride, (y + 1) * stride);
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 6; // color type RGBA
  ihdr[10] = 0;
  ihdr[11] = 0;
  ihdr[12] = 0;
  return Buffer.concat([SIGNATURE, chunk("IHDR", ihdr), chunk("IDAT", deflateSync(raw, { level: 9 })), chunk("IEND", Buffer.alloc(0))]);
}
