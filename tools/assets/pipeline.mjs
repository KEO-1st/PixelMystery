// Core of the PixelMystery artwork pipeline. No paid services, no npm packages.
//
// Flow (approval is always a manual, explicit step):
//   assets/incoming/<category>/  --user: approve-->  assets/approved/<category>/  --process-->  assets/processed/
//   -> assets/processed/roblox/ (4x nearest-neighbor upload copies + IMPORT.md)
//   -> assets/manifest.json + src/client/PixelWorldAssets.luau (central asset mapping)
//
// Only files in assets/approved/ are processed. Files in assets/incoming/ are reported
// by scan/validate but never changed or processed automatically.
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync, copyFileSync } from "node:fs";
import { dirname, join, posix, relative, sep } from "node:path";
import { decodePng, encodePng } from "./png.mjs";
import { createImage, hardAlpha, resizeNearest, scaleNearest, cropImage, prepareSprite, prepareSpriteArea, processAlpha, quantizeColors, blit, countColors, countSemiTransparent, countTransparent } from "./pixel.mjs";
import { CATEGORIES, FLOOR_ZONES, WALL_ZONES, PROP_RECTS, PROPS_ATLAS, ROBLOX_SCALE, SIDECAR_DEFAULTS, SOFT_SPRITE_CATEGORIES, SOFT_SPRITE_DEFAULTS, PALETTE_OPTIONS, REFERENCE_FOLDER, SHEETMAP_FOLDER, PREVIEW_FOLDER, zoneByLower, propByLower } from "./rules.mjs";

export const MANIFEST_VERSION = 1;

export function toPosix(p) {
  return p.split(sep).join("/");
}

export function assetsPath(root, ...parts) {
  return join(root, "assets", ...parts);
}

export function ensureFolders(root) {
  const dirs = ["incoming", "approved", "processed/tiles", "processed/props", "processed/characters", "processed/weapons", "processed/ui", "processed/roblox", REFERENCE_FOLDER, SHEETMAP_FOLDER, PREVIEW_FOLDER, `${PREVIEW_FOLDER}/.gitkeep`];
  for (const cat of Object.values(CATEGORIES)) dirs.push(`incoming/${cat.folder}`, `approved/${cat.folder}`);
  for (const d of dirs) mkdirSync(assetsPath(root, d), { recursive: true });
  for (const rel of [
    ["incoming"],
    ["approved"],
    ["processed/tiles"],
    ["processed/props"],
    ["processed/characters"],
    ["processed/weapons"],
    ["processed/ui"],
    [REFERENCE_FOLDER],
    [SHEETMAP_FOLDER],
    ...Object.values(CATEGORIES).flatMap((c) => [
      ["incoming", c.folder],
      ["approved", c.folder],
    ]),
  ]) {
    const keep = assetsPath(root, ...rel, ".gitkeep");
    if (!existsSync(keep)) writeFileSync(keep, "");
  }
  // Generated previews are not committed (only the empty folder).
  const prevIgnore = assetsPath(root, PREVIEW_FOLDER, ".gitignore");
  const prevContent = "# Generated previews. Rebuild with: node tools/asset-pipeline.mjs preview <sheetmap-id>\n*\n!.gitignore\n";
  if (!existsSync(prevIgnore) || readFileSync(prevIgnore, "utf8") !== prevContent) writeFileSync(prevIgnore, prevContent);
  const robign = assetsPath(root, "processed/roblox/.gitignore");
  const content = "# Generated upload copies. Rebuild with: node tools/asset-pipeline.mjs process\n*\n!.gitignore\n";
  if (!existsSync(robign) || readFileSync(robign, "utf8") !== content) writeFileSync(robign, content);
}

export function emptyManifest() {
  return { version: MANIFEST_VERSION, robloxScale: ROBLOX_SCALE, assets: {} };
}

export function loadManifest(root) {
  const file = assetsPath(root, "manifest.json");
  if (!existsSync(file)) return emptyManifest();
  try {
    const data = JSON.parse(readFileSync(file, "utf8"));
    return { ...emptyManifest(), ...data, assets: data.assets || {} };
  } catch (err) {
    throw new Error(`assets/manifest.json is not valid JSON: ${err.message}`);
  }
}

export function saveManifest(root, manifest) {
  manifest.version = MANIFEST_VERSION;
  manifest.robloxScale = ROBLOX_SCALE;
  manifest.updatedAt = new Date().toISOString();
  writeFileSync(assetsPath(root, "manifest.json"), JSON.stringify(manifest, null, 2) + "\n");
}

function sha256(buf) {
  return createHash("sha256").update(buf).digest("hex");
}

function listFiles(dir) {
  if (!existsSync(dir)) return [];
  const out = [];
  for (const name of readdirSync(dir)) {
    if (name.startsWith(".")) continue;
    const full = join(dir, name);
    if (statSync(full).isDirectory()) out.push(...listFiles(full));
    else out.push(full);
  }
  return out.sort();
}

function relAsset(root, full) {
  return toPosix(relative(assetsPath(root), full));
}

// ---- Naming and metadata -----------------------------------------------------

// Parses a filename inside a category folder. Returns { id, key, isSheet, problem }.
export function parseAssetName(category, baseName) {
  const name = baseName.replace(/\.png$/i, "");
  const lower = name.toLowerCase();
  if (category === "floors") {
    if (!lower.startsWith("floor_")) return { problem: "Floor files must be named floor_<zone>.png (for example floor_plaza.png)." };
    const zone = zoneByLower(FLOOR_ZONES, lower.slice("floor_".length));
    if (!zone) return { problem: `Unknown floor zone "${name.slice(6)}". Known zones: ${Object.keys(FLOOR_ZONES).join(", ")}.` };
    return { id: `floor_${name.slice(6).toLowerCase()}`, key: zone.key, isSheet: false };
  }
  if (category === "architecture") {
    if (!lower.startsWith("wall_")) return { problem: "Architecture files must be named wall_<zone>.png (for example wall_plaza.png)." };
    const zone = zoneByLower(WALL_ZONES, lower.slice("wall_".length));
    if (!zone) return { problem: `Unknown wall zone "${name.slice(5)}". Known zones: ${Object.keys(WALL_ZONES).join(", ")}.` };
    return { id: `wall_${name.slice(5).toLowerCase()}`, key: zone.key, isSheet: false };
  }
  if (category === "props") {
    if (lower === "props_sheet") return { id: "props_sheet", key: null, isSheet: true };
    if (!lower.startsWith("prop_")) return { problem: "Prop files must be named prop_<name>.png or props_sheet.png." };
    const prop = propByLower(lower.slice("prop_".length));
    if (!prop) return { problem: `Unknown prop "${name.slice(5)}". Known props: ${Object.keys(PROP_RECTS).join(", ")}.` };
    return { id: `prop_${prop.toLowerCase()}`, key: prop, isSheet: false };
  }
  const cat = CATEGORIES[category];
  if (!lower.startsWith(cat.prefix + "_")) {
    return { problem: `Files in ${category} must be named ${cat.prefix}_<name>.png (for example ${cat.prefix}_hero.png).` };
  }
  const key = name.slice(cat.prefix.length + 1);
  if (!/^[a-z0-9_]+$/i.test(key)) return { problem: `Invalid ${category} name "${key}". Use letters, numbers and underscores only.` };
  return { id: lower, key, isSheet: false };
}

function readSidecar(imageFull) {
  const jsonFull = imageFull.replace(/\.png$/i, ".json");
  if (!existsSync(jsonFull)) return { meta: {}, hasSidecar: false, problem: null };
  try {
    const meta = JSON.parse(readFileSync(jsonFull, "utf8"));
    if (!meta || typeof meta !== "object" || Array.isArray(meta)) {
      return { meta: {}, hasSidecar: true, problem: "Sidecar JSON must be an object." };
    }
    return { meta, hasSidecar: true, problem: null };
  } catch (err) {
    return { meta: {}, hasSidecar: true, problem: `Sidecar JSON is not valid JSON: ${err.message}` };
  }
}

// Returns { id, category, key, target, meta, ... } describing how to process one file.
export function describeAsset(category, imageFull, meta) {
  const baseName = imageFull.split(/[\\/]/).pop();
  const parsed = parseAssetName(category, baseName);
  if (parsed.problem) return { problem: parsed.problem };
  if (parsed.isSheet) return { sheet: true, id: parsed.id, category, meta };
  const cat = CATEGORIES[category];
  let target = null;
  if (category === "floors") target = zoneByLower(FLOOR_ZONES, parsed.key.toLowerCase()).pixelSize;
  else if (category === "architecture") target = zoneByLower(WALL_ZONES, parsed.key.toLowerCase()).pixelSize;
  else if (category === "props") target = PROP_RECTS[parsed.key].size;
  else target = cat.defaultPixelSize;
  if (Array.isArray(meta.pixelSize) && meta.pixelSize.length === 2) {
    if (!meta.pixelSize.every((n) => Number.isInteger(n) && n > 0)) {
      return { problem: "metadata pixelSize must be [width, height] with positive whole numbers." };
    }
    target = meta.pixelSize;
  }
  if (SOFT_SPRITE_CATEGORIES.includes(category)) {
    // New sprite categories: target size is always explicit (sidecar pixelSize or the sheet map).
    if (!Array.isArray(meta.pixelSize)) {
      return { problem: `No target pixel size. Add \"pixelSize\": [width, height] to ${baseName.replace(/\.png$/i, ".json")} (art pixels at 0.16 studs per pixel).` };
    }
    if (meta.paletteColors !== undefined && !(Number.isInteger(meta.paletteColors) && meta.paletteColors > 0)) {
      return { problem: "metadata paletteColors must be a positive whole number (32, 48 or 64 recommended)." };
    }
    if (meta.shadowMode !== undefined && !["gated", "smart", "keep", "hard"].includes(meta.shadowMode)) {
      return { problem: "metadata shadowMode must be \"gated\", \"smart\", \"keep\" or \"hard\"." };
    }
    if (meta.paletteMethod !== undefined && !["adaptive", "median"].includes(meta.paletteMethod)) {
      return { problem: "metadata paletteMethod must be \"adaptive\" or \"median\"." };
    }
    if (meta.sharpen !== undefined && !(Number.isFinite(meta.sharpen) && meta.sharpen >= 0)) {
      return { problem: "metadata sharpen must be a number >= 0 (0.9 is the approved soft-sprite value)." };
    }
    if (meta.sharpenThreshold !== undefined && !(Number.isFinite(meta.sharpenThreshold) && meta.sharpenThreshold >= 0)) {
      return { problem: "metadata sharpenThreshold must be a number >= 0." };
    }
    if (meta.fit !== undefined && !["contain", "fill"].includes(meta.fit)) {
      return { problem: "metadata fit must be \"contain\" or \"fill\"." };
    }
  }
  if (!target) return { problem: "No target pixel size is defined for this asset." };
  return {
    id: parsed.id,
    category,
    key: parsed.key,
    baseName,
    target: [target[0], target[1]],
    meta,
  };
}

// Decodes and checks one approved/incoming image. Returns { ok, img, info, problems, warnings }.
export function inspectImage(imageFull, desc) {
  const problems = [];
  const warnings = [];
  const info = {};
  let img = null;
  let buf = null;
  try {
    buf = readFileSync(imageFull);
    img = decodePng(buf);
  } catch (err) {
    return { ok: false, img: null, buf: null, info, problems: [`Cannot read PNG: ${err.message}`], warnings };
  }
  info.sourceSize = [img.width, img.height];
  info.sha256 = sha256(buf);
  info.colors = countColors(img);
  info.transparentPixels = countTransparent(img);
  info.semiTransparentPixels = countSemiTransparent(img);
  if (desc.target) {
    const [tw, th] = desc.target;
    if (img.width < tw || img.height < th) {
      problems.push(`Source ${img.width}x${img.height} is smaller than the target art size ${tw}x${th}.`);
    } else if (img.width % tw !== 0 || img.height % th !== 0) {
      warnings.push(`Source ${img.width}x${img.height} is not an integer multiple of ${tw}x${th}; the pipeline will crop and nearest-fit it. For crisp results export at ${tw * 4}x${th * 4} or ${tw * 8}x${th * 8} with nearest-neighbor.`);
    } else if (img.width / tw !== img.height / th) {
      warnings.push(`Source ${img.width}x${img.height} has a different aspect ratio than the target ${tw}x${th}; the pipeline will crop and nearest-fit it.`);
    }
    if (desc.category === "floors" || desc.category === "architecture") {
      if (img.width !== img.height) problems.push(`Tile source must be square (got ${img.width}x${img.height}).`);
      if (info.transparentPixels > 0) warnings.push("Tile image has transparent pixels; floor and wall tiles should be fully opaque unless you want holes.");
    }
    if (desc.category === "props") {
      if (info.transparentPixels === 0) warnings.push("Prop image has no transparent pixels. It will fill its whole sprite rectangle.");
      if (info.semiTransparentPixels > 0) warnings.push(`${info.semiTransparentPixels} semi-transparent pixels will be hardened (alpha ${desc.meta.alphaThreshold ?? SIDECAR_DEFAULTS.alphaThreshold}).`);
    }
    if (desc.category !== "props" && !SOFT_SPRITE_CATEGORIES.includes(desc.category) && info.semiTransparentPixels > 0) {
      warnings.push(`${info.semiTransparentPixels} semi-transparent pixels will be hardened (alpha ${desc.meta.alphaThreshold ?? SIDECAR_DEFAULTS.alphaThreshold}).`);
    }
    if (SOFT_SPRITE_CATEGORIES.includes(desc.category)) {
      if (desc.meta.downscale === undefined) {
        // default soft model is area downscale + smart shadow + palette, nothing to warn about
      }
      if (desc.meta.paletteColors !== undefined && !PALETTE_OPTIONS.includes(desc.meta.paletteColors)) {
        warnings.push(`paletteColors ${desc.meta.paletteColors} is not one of the preview options (${PALETTE_OPTIONS.join(", ")}).`);
      }
      if (img.width < tw * 2 || img.height < th * 2) {
        warnings.push(`Source ${img.width}x${img.height} is less than 2x the target ${tw}x${th}; details may be lost.`);
      }
      if (["smart", "gated"].includes(desc.meta.shadowMode || SOFT_SPRITE_DEFAULTS.shadowMode) && info.transparentPixels === 0) {
        warnings.push("Image has no transparent pixels, so there is no alpha to treat as shadow.");
      }
    } else if (info.colors > Math.max(64, tw * th)) {
      warnings.push(`Image has ${info.colors} colors for a ${tw}x${th} sprite; it may look noisy after downscaling. Prefer a limited palette with hard pixels.`);
    }
  }
  return { ok: problems.length === 0, img, buf, info, problems, warnings };
}

function validateSheetMeta(category, imageFull, meta, img) {
  const problems = [];
  const baseName = imageFull.split(/[\\/]/).pop().toLowerCase();
  if (baseName === "props_sheet.png") {
    const order = meta.order;
    const cell = meta.cell;
    if (!Array.isArray(order) || order.length === 0) problems.push("props_sheet.json needs an \"order\" list of prop names.");
    if (!Array.isArray(cell) || cell.length !== 2 || !cell.every((n) => Number.isInteger(n) && n > 0)) {
      problems.push("props_sheet.json needs a \"cell\" size [width, height] in source pixels.");
    }
    if (problems.length > 0) return problems;
    const cols = Number.isInteger(meta.cols) && meta.cols > 0 ? meta.cols : order.length;
    const rows = Number.isInteger(meta.rows) && meta.rows > 0 ? meta.rows : Math.ceil(order.length / cols);
    if (cols * rows < order.length) problems.push(`props_sheet grid ${cols}x${rows} is too small for ${order.length} sprites.`);
    if (img.width < cols * cell[0] || img.height < rows * cell[1]) {
      problems.push(`props_sheet image ${img.width}x${img.height} is smaller than the grid ${cols}x${rows} of ${cell[0]}x${cell[1]} cells.`);
    }
    const seen = new Set();
    for (const name of order) {
      const prop = propByLower(String(name).toLowerCase());
      if (!prop) problems.push(`props_sheet.json lists unknown prop "${name}". Known props: ${Object.keys(PROP_RECTS).join(", ")}.`);
      else if (seen.has(prop)) problems.push(`props_sheet.json lists "${prop}" more than once.`);
      else seen.add(prop);
    }
    return problems;
  }
  if (meta.sheet) {
    if (!Array.isArray(meta.sheet.cell) || meta.sheet.cell.length !== 2) problems.push("metadata sheet.cell must be [width, height] in source pixels.");
  }
  return problems;
}

// ---- Scan / status -----------------------------------------------------------

export function scan(root, options = {}) {
  ensureFolders(root);
  const manifest = loadManifest(root);
  const report = { incoming: [], approved: [], problems: [], warnings: [] };

  for (const [category, cat] of Object.entries(CATEGORIES)) {
    for (const phase of ["incoming", "approved"]) {
      const dir = assetsPath(root, phase, cat.folder);
      for (const full of listFiles(dir)) {
        const rel = relAsset(root, full);
        if (!/\.png$/i.test(full)) {
          if (!/\.json$/i.test(full)) report.warnings.push(`${rel}: ignored (not a PNG image or sidecar JSON).`);
          continue;
        }
        const sidecar = readSidecar(full);
        if (sidecar.problem) report.problems.push(`${rel}: ${sidecar.problem}`);
        const desc = describeAsset(category, full, sidecar.meta);
        if (desc.problem) {
          report.problems.push(`${rel}: ${desc.problem}`);
          continue;
        }
        let entry;
        if (desc.sheet) {
          const img = (() => {
            try {
              return decodePng(readFileSync(full));
            } catch (err) {
              report.problems.push(`${rel}: Cannot read PNG: ${err.message}`);
              return null;
            }
          })();
          if (!img) continue;
          const sheetProblems = validateSheetMeta(category, full, desc.meta, img);
          for (const p of sheetProblems) report.problems.push(`${rel}: ${p}`);
          entry = { path: rel, category, sheet: true, sourceSize: [img.width, img.height], sha256: sha256(readFileSync(full)), problems: sheetProblems.length };
        } else {
          const check = inspectImage(full, desc);
          for (const p of check.problems) report.problems.push(`${rel}: ${p}`);
          for (const w of check.warnings) report.warnings.push(`${rel}: ${w}`);
          entry = {
            path: rel,
            id: desc.id,
            category,
            key: desc.key,
            target: desc.target,
            sourceSize: check.info.sourceSize,
            sha256: check.info.sha256,
            problems: check.problems.length,
          };
        }
        if (phase === "incoming") report.incoming.push(entry);
        else report.approved.push(entry);
      }
    }
  }
  if (options.saveManifest !== false) {
    manifest.pendingIncoming = report.incoming.map((e) => e.path);
    manifest.pendingApproved = report.approved.map((e) => e.path);
    saveManifest(root, manifest);
  }
  return { manifest, report };
}

// ---- Approval (manual step) --------------------------------------------------

// Moves named incoming files (and their sidecars) into assets/approved/<category>/.
export function approveFiles(root, names) {
  ensureFolders(root);
  const moved = [];
  const problems = [];
  const incomingDir = assetsPath(root, "incoming");
  const candidates = [];
  for (const cat of Object.values(CATEGORIES)) {
    for (const full of listFiles(join(incomingDir, cat.folder))) {
      if (/\.png$/i.test(full)) candidates.push({ full, category: cat.folder, name: full.split(/[\\/]/).pop() });
    }
  }
  for (const query of names) {
    const q = query.replace(/\\/g, "/").toLowerCase();
    const match = candidates.find((c) => {
      const rel = `incoming/${c.category}/${c.name}`.toLowerCase();
      return rel === q || c.name.toLowerCase() === q || q === c.name.toLowerCase().replace(/\.png$/, "");
    });
    if (!match) {
      problems.push(`Not found in assets/incoming: ${query}`);
      continue;
    }
    const destDir = assetsPath(root, "approved", match.category);
    mkdirSync(destDir, { recursive: true });
    const dest = join(destDir, match.name);
    // Move image and sidecar together.
    copyFileSync(match.full, dest);
    rmSync(match.full);
    const sidecarFrom = match.full.replace(/\.png$/i, ".json");
    const sidecarTo = dest.replace(/\.png$/i, ".json");
    if (existsSync(sidecarFrom)) {
      copyFileSync(sidecarFrom, sidecarTo);
      rmSync(sidecarFrom);
    }
    moved.push(`incoming/${match.category}/${match.name}`);
  }
  return { moved, problems };
}

// ---- Processing --------------------------------------------------------------

// Resets the link when the source image changed so the user re-uploads the new version.
function keepOrResetLink(entry, sha) {
  if (entry && entry.sourceSha256 === sha) {
    return entry.robloxAssetId || null;
  }
  return null;
}

function outputPaths(root, manifest, desc) {
  const cat = CATEGORIES[desc.category];
  const nativeRel = `${cat.processed}/${desc.id}.png`;
  const robloxRel = `processed/roblox/${desc.id}@${ROBLOX_SCALE}x.png`;
  return {
    nativeRel,
    robloxRel,
    nativeFull: assetsPath(root, nativeRel),
    robloxFull: assetsPath(root, robloxRel),
  };
}

function processOne(root, manifest, category, imageFull, desc, output) {
  const problems = [];
  const outputWarnings = [];
  const baseName = imageFull.split(/[\\/]/).pop();
  const check = inspectImage(imageFull, desc);
  if (!check.ok) return { problems: check.problems, warnings: check.warnings };
  outputWarnings.push(...check.warnings);
  const img = check.img;
  const threshold = Number.isFinite(desc.meta.alphaThreshold) ? desc.meta.alphaThreshold : SIDECAR_DEFAULTS.alphaThreshold;
  const [tw, th] = desc.target;
  let result;
  let softInfo = null;
  if (SOFT_SPRITE_CATEGORIES.includes(desc.category)) {
    // Approved soft sprite model: area downscale + unsharp -> gated shadow -> adaptive palette.
    // Per-asset sidecar fields (shadowMode "smart", paletteMethod "median", sharpen 0, ...)
    // still override the defaults in rules.mjs.
    const opts = { ...SOFT_SPRITE_DEFAULTS, ...desc.meta };
    const fitted = prepareSpriteArea(img, tw, th, {
      fit: opts.fit,
      align: opts.align,
      crop: opts.fit !== "fill" && desc.meta.crop === true,
      sharpen: opts.sharpen,
      sharpenThreshold: opts.sharpenThreshold,
    });
    const alpha = processAlpha(fitted.image, {
      mode: opts.shadowMode,
      threshold,
      shadowMaxLuminance: opts.shadowMaxLuminance,
      shadowTint: opts.shadowTint,
      shadowColor: opts.shadowColor,
      shadowBands: opts.shadowBands,
      shadowGap: opts.shadowGap,
      opaqueCut: opts.opaqueCut,
    });
    let finalImage = alpha.image;
    let colorsAfter = countColors(finalImage);
    let paletteColors = null;
    if (opts.paletteColors) {
      const q = quantizeColors(finalImage, opts.paletteColors, { paletteMethod: opts.paletteMethod, paletteWeightGamma: opts.paletteWeightGamma });
      finalImage = q.image;
      colorsAfter = q.colorsAfter;
      paletteColors = opts.paletteColors;
    }
    const paletteTag = paletteColors ? (opts.paletteMethod === "adaptive" ? `+adaptive${paletteColors}` : `+palette${paletteColors}`) : "";
    result = { image: finalImage, method: `${fitted.method}+${opts.shadowMode}-shadow${paletteTag}` };
    softInfo = {
      paletteColors,
      paletteMethod: opts.paletteMethod,
      colorsAfter,
      sharpen: opts.sharpen ?? null,
      sharpenThreshold: opts.sharpenThreshold ?? null,
      shadowMode: opts.shadowMode,
      shadowPixels: alpha.stats.shadowPixels,
      bandedPixels: alpha.stats.bandedPixels,
      hardenedPixels: alpha.stats.hardenedPixels,
      keptAlpha: alpha.stats.keptAlpha,
    };
  } else if (desc.category === "floors" || desc.category === "architecture") {
    // Tiles: hard alpha (stays opaque) + exact nearest-neighbor to the tile art size.
    result = { image: resizeNearest(hardAlpha(img, threshold), tw, th), method: "nearest" };
  } else {
    result = prepareSprite(hardAlpha(img, threshold), tw, th, { crop: desc.meta.crop !== false, align: desc.meta.align || "bottom" });
  }
  const native = result.image;
  if (native.width !== tw || native.height !== th) {
    return { problems: [`Internal: output is ${native.width}x${native.height}, expected ${tw}x${th}.`], warnings: outputWarnings };
  }
  const paths = outputPaths(root, manifest, desc);
  mkdirSync(dirname(paths.nativeFull), { recursive: true });
  mkdirSync(dirname(paths.robloxFull), { recursive: true });
  writeFileSync(paths.nativeFull, encodePng(native));
  const roblox = scaleNearest(native, ROBLOX_SCALE);
  writeFileSync(paths.robloxFull, encodePng(roblox));

  const prev = manifest.assets[desc.id];
  const linked = keepOrResetLink(prev, check.info.sha256);

  // A sheet source produces several prop entries; the sheet file itself is recorded as a source.
  if (output.extra) Object.assign(output.extra, { sheet: relAsset(root, imageFull) });

  const entry = {
    id: desc.id,
    category: desc.category,
    key: desc.key,
    source: relAsset(root, imageFull),
    sidecar: existsSync(imageFull.replace(/\.png$/i, ".json")) ? relAsset(root, imageFull.replace(/\.png$/i, ".json")) : null,
    sourceSha256: check.info.sha256,
    sourceSize: check.info.sourceSize,
    pixelSize: [tw, th],
    method: result.method,
    seamless: desc.meta.seamless ?? CATEGORIES[desc.category].seamless,
    processed: {
      native: paths.nativeRel,
      nativeSize: [native.width, native.height],
      roblox: paths.robloxRel,
      robloxSize: [roblox.width, roblox.height],
    },
    robloxAssetId: linked,
    status: linked ? "linked" : "processed",
  };
  if (softInfo) Object.assign(entry, softInfo);
  if (output.extra) Object.assign(entry, output.extra);
  manifest.assets[desc.id] = entry;
  return { problems, warnings: outputWarnings, entry };
}

function processPropsSheet(root, manifest, imageFull, desc, audit) {
  const meta = desc.meta;
  const check = (() => {
    try {
      const buf = readFileSync(imageFull);
      return { img: decodePng(buf), buf };
    } catch (err) {
      return { error: err.message };
    }
  })();
  if (check.error) {
    audit.problems.push(`${relAsset(root, imageFull)}: Cannot read PNG: ${check.error}`);
    return;
  }
  const img = check.img;
  const sheetProblems = validateSheetMeta("props", imageFull, meta, img);
  if (sheetProblems.length > 0) {
    for (const p of sheetProblems) audit.problems.push(`${relAsset(root, imageFull)}: ${p}`);
    return;
  }
  const order = meta.order;
  const cell = meta.cell;
  const cols = Number.isInteger(meta.cols) && meta.cols > 0 ? meta.cols : order.length;
  const threshold = Number.isFinite(meta.alphaThreshold) ? meta.alphaThreshold : SIDECAR_DEFAULTS.alphaThreshold;
  const cropCells = meta.crop !== false;
  const align = meta.align || "bottom";
  // Reuse inspectImage-style info for warnings.
  for (const w of inspectSheetWarnings(img, threshold)) audit.warnings.push(`${relAsset(root, imageFull)}: ${w}`);
  const sheetHash = sha256(check.buf);
  order.forEach((name, index) => {
    const prop = propByLower(String(name).toLowerCase());
    if (!prop) return;
    const col = index % cols;
    const row = Math.floor(index / cols);
    const cellImg = cropImage(img, col * cell[0], row * cell[1], cell[0], cell[1]);
    const [tw, th] = PROP_RECTS[prop].size;
    const prepared = prepareSprite(hardAlpha(cellImg, threshold), tw, th, { crop: cropCells, align });
    const descProp = { id: `prop_${prop.toLowerCase()}`, category: "props", key: prop, target: [tw, th], meta };
    const paths = outputPaths(root, manifest, descProp);
    mkdirSync(dirname(paths.nativeFull), { recursive: true });
    mkdirSync(dirname(paths.robloxFull), { recursive: true });
    writeFileSync(paths.nativeFull, encodePng(prepared.image));
    const roblox = scaleNearest(prepared.image, ROBLOX_SCALE);
    writeFileSync(paths.robloxFull, encodePng(roblox));
    const prev = manifest.assets[descProp.id];
    const linked = prev && prev.sourceSha256 === sheetHash ? prev.robloxAssetId || null : null;
    manifest.assets[descProp.id] = {
      id: descProp.id,
      category: "props",
      key: prop,
      source: relAsset(root, imageFull),
      sidecar: relAsset(root, imageFull.replace(/\.png$/i, ".json")),
      sourceSha256: sheetHash,
      sourceSize: [img.width, img.height],
      sheet: { cols, rows: meta.rows || Math.ceil(order.length / cols), cell, index },
      pixelSize: [tw, th],
      method: prepared.method,
      seamless: false,
      processed: {
        native: paths.nativeRel,
        nativeSize: [tw, th],
        roblox: paths.robloxRel,
        robloxSize: [roblox.width, roblox.height],
      },
      robloxAssetId: linked,
      status: linked ? "linked" : "processed",
    };
    audit.processed.push(descProp.id);
  });
}

function inspectSheetWarnings(img, threshold) {
  const warnings = [];
  const semi = countSemiTransparent(img);
  if (semi > 0) warnings.push(`${semi} semi-transparent pixels will be hardened (alpha ${threshold}).`);
  return warnings;
}

// Builds the props atlas from processed prop sprites if all PROP_RECTS are present.
export function buildPropsAtlas(root, manifest, audit) {
  const missing = [];
  const props = {};
  for (const [name, rect] of Object.entries(PROP_RECTS)) {
    const id = `prop_${name.toLowerCase()}`;
    const entry = manifest.assets[id];
    const nativeFull = entry ? assetsPath(root, entry.processed.native) : null;
    if (!entry || !nativeFull || !existsSync(nativeFull)) {
      missing.push(name);
      continue;
    }
    props[name] = { entry, rect, full: nativeFull };
  }
  const atlasId = PROPS_ATLAS.id;
  if (missing.length > 0) {
    // Remove stale atlas output if the set is no longer complete.
    if (manifest.assets[atlasId]) delete manifest.assets[atlasId];
    for (const stale of [`processed/props/${atlasId}.png`, `processed/roblox/${atlasId}@${ROBLOX_SCALE}x.png`]) {
      const full = assetsPath(root, stale);
      if (existsSync(full)) rmSync(full);
    }
    return { ready: false, missing };
  }
  const atlas = createImage(PROPS_ATLAS.width, PROPS_ATLAS.height);
  let hashInput = "";
  for (const [name, item] of Object.entries(props)) {
    const img = decodePng(readFileSync(item.full));
    if (img.width !== item.rect.size[0] || img.height !== item.rect.size[1]) {
      audit.problems.push(`Prop ${name}: processed size ${img.width}x${img.height} does not match the sprite rectangle ${item.rect.size[0]}x${item.rect.size[1]}.`);
      return { ready: false, missing: [] };
    }
    blit(atlas, img, item.rect.offset[0], item.rect.offset[1]);
    hashInput += item.entry.sourceSha256;
  }
  const nativeRel = `processed/props/${atlasId}.png`;
  const robloxRel = `processed/roblox/${atlasId}@${ROBLOX_SCALE}x.png`;
  writeFileSync(assetsPath(root, nativeRel), encodePng(atlas));
  const roblox = scaleNearest(atlas, ROBLOX_SCALE);
  writeFileSync(assetsPath(root, robloxRel), encodePng(roblox));
  const hash = sha256(hashInput);
  const prev = manifest.assets[atlasId];
  const linked = prev && prev.sourceSha256 === hash ? prev.robloxAssetId || null : null;
  manifest.assets[atlasId] = {
    id: atlasId,
    category: "props",
    key: "PropsAtlas",
    source: "processed/props/props_atlas.png",
    sourceSha256: hash,
    pixelSize: [PROPS_ATLAS.width, PROPS_ATLAS.height],
    seamless: false,
    layout: PROP_RECTS,
    processed: {
      native: nativeRel,
      nativeSize: [PROPS_ATLAS.width, PROPS_ATLAS.height],
      roblox: robloxRel,
      robloxSize: [roblox.width, roblox.height],
    },
    robloxAssetId: linked,
    status: linked ? "linked" : "processed",
  };
  return { ready: true, missing: [] };
}

// Processes every PNG in assets/approved/. Never looks at assets/incoming/.
export function processApproved(root) {
  ensureFolders(root);
  const manifest = loadManifest(root);
  const audit = { processed: [], skipped: [], problems: [], warnings: [] };
  for (const [category, cat] of Object.entries(CATEGORIES)) {
    const dir = assetsPath(root, "approved", cat.folder);
    for (const full of listFiles(dir)) {
      if (!/\.png$/i.test(full)) continue;
      const rel = relAsset(root, full);
      const sidecar = readSidecar(full);
      if (sidecar.problem) {
        audit.problems.push(`${rel}: ${sidecar.problem}`);
        continue;
      }
      const desc = describeAsset(category, full, sidecar.meta);
      if (desc.problem) {
        audit.problems.push(`${rel}: ${desc.problem}`);
        audit.skipped.push(rel);
        continue;
      }
      if (desc.sheet) {
        processPropsSheet(root, manifest, full, desc, audit);
        continue;
      }
      const result = processOne(root, manifest, category, full, desc, {});
      for (const p of result.problems) audit.problems.push(`${rel}: ${p}`);
      for (const w of result.warnings) audit.warnings.push(`${rel}: ${w}`);
      if (result.entry) audit.processed.push(result.entry.id);
      else audit.skipped.push(rel);
    }
  }
  // Remove manifest entries whose source file is no longer in approved/.
  for (const [id, entry] of Object.entries(manifest.assets)) {
    if (id === PROPS_ATLAS.id) continue;
    if (entry.sheet) continue;
    const sourceFull = assetsPath(root, entry.source);
    if (!existsSync(sourceFull)) {
      delete manifest.assets[id];
      for (const p of [entry.processed?.native, entry.processed?.roblox]) {
        if (p && existsSync(assetsPath(root, p))) rmSync(assetsPath(root, p));
      }
      audit.warnings.push(`Asset ${id} was removed because its approved source file is gone.`);
    }
  }
  const atlas = buildPropsAtlas(root, manifest, audit);
  if (atlas.ready) audit.processed.push(PROPS_ATLAS.id);
  const missingProps = atlas.missing;
  // Refresh incoming/approved lists.
  const { report } = scan(root, { saveManifest: false });
  manifest.pendingIncoming = report.incoming.map((e) => e.path);
  manifest.pendingApproved = report.approved.map((e) => e.path);
  manifest.missingProps = missingProps;
  for (const p of report.problems) if (!audit.problems.includes(p)) audit.problems.push(p);
  for (const w of report.warnings) if (!audit.warnings.includes(w)) audit.warnings.push(w);
  saveManifest(root, manifest);
  writeRobloxImport(root, manifest);
  generateLuauMap(root, manifest);
  return { manifest, report, audit, atlas };
}

// Processes only if the approved file's hash changed or the output is missing.
export function processIfChanged(root) {
  const manifest = loadManifest(root);
  let needs = false;
  for (const [category, cat] of Object.entries(CATEGORIES)) {
    for (const full of listFiles(assetsPath(root, "approved", cat.folder))) {
      if (!/\.png$/i.test(full)) continue;
      const buf = readFileSync(full);
      const hash = sha256(buf);
      const base = full.split(/[\\/]/).pop().toLowerCase();
      if (base === "props_sheet.png") {
        const expected = Object.values(PROP_RECTS).length;
        const done = Object.keys(manifest.assets).filter((id) => id.startsWith("prop_") && manifest.assets[id].source.endsWith("props_sheet.png")).length;
        if (done < expected) needs = true;
        continue;
      }
      const sidecar = readSidecar(full);
      const desc = describeAsset(category, full, sidecar.meta);
      if (desc.problem || desc.sheet) continue;
      const entry = manifest.assets[desc.id];
      if (!entry || entry.sourceSha256 !== hash) needs = true;
      else if (!existsSync(assetsPath(root, entry.processed.native)) || !existsSync(assetsPath(root, entry.processed.roblox))) needs = true;
    }
  }
  const atlasEntry = manifest.assets[PROPS_ATLAS.id];
  if (atlasEntry && !existsSync(assetsPath(root, atlasEntry.processed.roblox))) needs = true;
  return needs;
}

// ---- Roblox import and central mapping ---------------------------------------

function currentAssets(manifest) {
  return Object.values(manifest.assets).sort((a, b) => a.id.localeCompare(b.id));
}

export function writeRobloxImport(root, manifest) {
  const dir = assetsPath(root, "processed/roblox");
  mkdirSync(dir, { recursive: true });
  const keep = new Set([".gitignore"]);
  const lines = [];
  lines.push("# Roblox import list");
  lines.push("");
  lines.push("Generated by `node tools/asset-pipeline.mjs process`. Do not edit.");
  lines.push("");
  lines.push(`All images in this folder are ${ROBLOX_SCALE}x nearest-neighbor copies of the 1x art files.`);
  lines.push("Upload each PNG to Roblox (Creator Dashboard > Development Items > Images, or drag into Studio),");
  lines.push("then record its ID with the link command. The game reads only the linked IDs below.");
  lines.push("");
  lines.push("| Upload file | Size (px) | Asset ID | Linked ID | Upload command after upload |");
  lines.push("|---|---|---|---|---|");
  for (const entry of currentAssets(manifest)) {
    const file = `${entry.id}@${ROBLOX_SCALE}x.png`;
    const src = assetsPath(root, entry.processed.roblox);
    const dest = join(dir, file);
    if (existsSync(src) && src !== dest) copyFileSync(src, dest);
    if (existsSync(dest)) keep.add(file);
    const linkedText = entry.robloxAssetId || "(not linked - placeholder shown)";
    lines.push(`| ${file} | ${entry.processed.robloxSize[0]}x${entry.processed.robloxSize[1]} | ${entry.status === "linked" ? "uploaded" : "pending"} | ${linkedText} | \`node tools/asset-pipeline.mjs link ${entry.id} rbxassetid://<ID>\` |`);
  }
  keep.add("IMPORT.md");
  // Remove upload copies that are no longer part of the manifest.
  for (const name of readdirSync(dir)) {
    if (!keep.has(name)) rmSync(join(dir, name), { recursive: true, force: true });
  }
  lines.push("");
  lines.push("Props atlas: the game uses the external atlas only when ALL prop sprites are approved");
  lines.push("and processed. Until then, props use the placeholder sprites.");
  writeFileSync(join(dir, "IMPORT.md"), lines.join("\n") + "\n");
}

// Writes the central Luau mapping module. nil image = use the placeholder in PixelWorldArt.
export function generateLuauMap(root, manifest) {
  const luau = [];
  luau.push("-- GENERATED FILE - do not edit by hand.");
  luau.push("-- Source: assets/manifest.json via `node tools/asset-pipeline.mjs process` or `link`.");
  luau.push("-- Central asset mapping for the 2.5D pixel world. nil image = code-generated placeholder.");
  luau.push("-- Record a Roblox upload ID with: node tools/asset-pipeline.mjs link <asset-id> rbxassetid://<ID>");
  luau.push("");
  luau.push("local PixelWorldAssets = {}");
  luau.push("");
  luau.push(`PixelWorldAssets.RobloxScale = ${ROBLOX_SCALE}`);
  luau.push("");

  const idFor = (id) => manifest.assets[id]?.robloxAssetId || null;
  const luauStr = (value) => (value ? JSON.stringify(value) : "nil");

  const writeTiles = (field, zones, prefix) => {
    luau.push(`PixelWorldAssets.${field} = {`);
    for (const [lower, zone] of Object.entries(zones)) {
      const id = `${prefix}_${lower}`;
      const entry = manifest.assets[id];
      const image = entry?.robloxAssetId ? entry.robloxAssetId : null;
      const tilePx = entry?.pixelSize?.[0] || zone.tilePx || 16;
      luau.push(`\t${zone.key} = { image = ${luauStr(image)}, tilePx = ${tilePx} },`);
    }
    luau.push("}");
    luau.push("");
  };

  writeTiles("FloorTiles", FLOOR_ZONES, "floor");
  writeTiles("WallTiles", WALL_ZONES, "wall");

  const atlas = manifest.assets[PROPS_ATLAS.id];
  const atlasImage = atlas?.robloxAssetId || null;
  luau.push("PixelWorldAssets.PropsAtlas = {");
  luau.push(`\timage = ${luauStr(atlasImage)},`);
  luau.push(`\tscale = ${ROBLOX_SCALE},`);
  luau.push(`\twidth = ${PROPS_ATLAS.width},`);
  luau.push(`\theight = ${PROPS_ATLAS.height},`);
  luau.push("}");
  luau.push("");

  // Soft sprite assets (foliage, ground, terrain, structures). nil image = placeholder/not linked.
  luau.push("-- Sprite assets cut from sheets. Key = asset id, image = nil until linked. Sizes are art px.");
  luau.push("PixelWorldAssets.Sprites = {");
  const spriteEntries = currentAssets(manifest).filter((e) => SOFT_SPRITE_CATEGORIES.includes(e.category) && e.id !== PROPS_ATLAS.id);
  for (const entry of spriteEntries) {
    const idKey = /^[A-Za-z_][A-Za-z0-9_]*$/.test(entry.id) ? entry.id : `["${entry.id}"]`;
    const sizes = entry.pixelSize || entry.processed?.nativeSize || [0, 0];
    luau.push(`\t${idKey} = { image = ${luauStr(entry.robloxAssetId || null)}, category = "${entry.category}", width = ${sizes[0]}, height = ${sizes[1]} },`);
  }
  luau.push("}");
  luau.push("");
  luau.push("return PixelWorldAssets");
  luau.push("");

  const out = join(root, "src/client/PixelWorldAssets.luau");
  mkdirSync(dirname(out), { recursive: true });
  writeFileSync(out, luau.join("\n"));
}

// Records a Roblox image ID for an asset. Returns { ok, message }.
export function linkAsset(root, id, assetId) {
  const manifest = loadManifest(root);
  const entry = manifest.assets[id];
  if (!entry) return { ok: false, message: `Unknown asset id "${id}". Run status to list processed assets.` };
  if (!/^rbxassetid:\/\/\d+$/.test(assetId)) {
    return { ok: false, message: `Invalid Roblox asset ID "${assetId}". Use the form rbxassetid://1234567890.` };
  }
  if (!entry.processed || !existsSync(assetsPath(root, entry.processed.native))) {
    return { ok: false, message: `Asset "${id}" has no processed image yet. Approve and run process first.` };
  }
  entry.robloxAssetId = assetId;
  entry.status = "linked";
  saveManifest(root, manifest);
  writeRobloxImport(root, manifest);
  generateLuauMap(root, manifest);
  return { ok: true, message: `Linked ${id} -> ${assetId}. PixelWorldAssets.luau regenerated.` };
}

export function clearLink(root, id) {
  const manifest = loadManifest(root);
  const entry = manifest.assets[id];
  if (!entry) return { ok: false, message: `Unknown asset id "${id}".` };
  entry.robloxAssetId = null;
  entry.status = "processed";
  saveManifest(root, manifest);
  writeRobloxImport(root, manifest);
  generateLuauMap(root, manifest);
  return { ok: true, message: `Unlinked ${id}. The placeholder is used again.` };
}

export function describeStatus(root) {
  ensureFolders(root);
  const { manifest, report } = scan(root, { saveManifest: false });
  return { manifest, report };
}
