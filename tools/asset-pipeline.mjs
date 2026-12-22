// PixelMystery artwork pipeline CLI (free, no npm packages, no paid services).
//
// Usage:
//   node tools/asset-pipeline.mjs init
//   node tools/asset-pipeline.mjs scan                 detect new images in incoming/ and approved/, validate
//   node tools/asset-pipeline.mjs approve <file...>    move files from incoming/ to approved/ (explicit approval)
//   node tools/asset-pipeline.mjs process              process approved/ -> processed/ + manifest + Luau map
//   node tools/asset-pipeline.mjs validate             check rules, manifest, outputs and the Luau map
//   node tools/asset-pipeline.mjs link <id> <rbxassetid://...>   record an uploaded Roblox image ID
//   node tools/asset-pipeline.mjs unlink <id>          remove a Roblox ID (fall back to placeholder)
//   node tools/asset-pipeline.mjs status               show the pipeline state
//   node tools/asset-pipeline.mjs preview <map-id>     cut a sheet map into non-destructive previews (contact sheet, palettes)
//   node tools/asset-pipeline.mjs extract <map-id> [item...]   cut sheet items into assets/incoming/ (waits for approval)
//   node tools/asset-pipeline.mjs detect-sheet <png> [map-id]  find crops from the alpha channel and write a draft sheet map
//   node tools/asset-pipeline.mjs self-test            run an end-to-end test in a temp folder
import { existsSync, readFileSync, mkdtempSync, mkdirSync, writeFileSync, rmSync, readdirSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { encodePng, decodePng } from "./assets/png.mjs";
import { createImage, setPixel, getPixel } from "./assets/pixel.mjs";
import { CATEGORIES, FLOOR_ZONES, WALL_ZONES, PROP_RECTS, PROPS_ATLAS, ROBLOX_SCALE, PALETTE_OPTIONS, SOFT_SPRITE_DEFAULTS, SHEETMAP_FOLDER } from "./assets/rules.mjs";
import { createHash } from "node:crypto";
import {
  detectSheetItems,
  loadSheetMap,
  previewSheetMap,
  extractSheetItems,
  writeDraftSheetMap,
  listSheetMaps,
  convertSheetItem,
} from "./assets/sheet.mjs";
import { createImage as createImageSheet, setPixel as setPixelSheet, prepareSpriteArea, processAlpha, processAlphaGated, quantizeColors, quantizeColorsLab, buildPaletteAdaptive, sharpenImage, resizeAreaSharp } from "./assets/pixel.mjs";
import {
  ensureFolders,
  scan,
  approveFiles,
  processApproved,
  processIfChanged,
  linkAsset,
  clearLink,
  describeStatus,
  loadManifest,
  saveManifest,
  assetsPath,
  generateLuauMap,
  writeRobloxImport,
  parseAssetName,
} from "./assets/pipeline.mjs";

const root = process.cwd();

function printList(title, items, emptyText) {
  console.log(`\n${title}: ${items.length}`);
  if (items.length === 0) console.log(`  ${emptyText}`);
  for (const item of items) console.log(`  - ${item}`);
}

function printReport(report) {
  printList("Incoming (waiting for your approval)", report.incoming.map((e) => e.path), "none");
  printList("Approved (ready to process)", report.approved.map((e) => e.path), "none");
  if (report.problems.length > 0) printList("Problems", report.problems, "none");
  if (report.warnings.length > 0) printList("Warnings", report.warnings, "none");
  if (report.problems.length === 0) console.log("\nValidation: no problems found.");
}

function cmdInit() {
  ensureFolders(root);
  const manifest = loadManifest(root);
  saveManifest(root, manifest);
  writeRobloxImport(root, manifest);
  generateLuauMap(root, manifest);
  console.log("Asset folders are ready under assets/. Placeholder fallback stays active until you link IDs.");
}

function cmdScan() {
  const { report } = scan(root);
  printReport(report);
  const manifest = loadManifest(root);
  console.log(`\nProcessed assets in manifest: ${Object.keys(manifest.assets).length}`);
}

function cmdApprove(args) {
  if (args.length === 0) {
    console.error("Usage: node tools/asset-pipeline.mjs approve <file...>   (file names or incoming/<category>/<file>)");
    process.exit(1);
  }
  const { moved, problems } = approveFiles(root, args);
  printList("Approved (moved to assets/approved/)", moved, "none");
  if (problems.length > 0) {
    printList("Problems", problems, "none");
    process.exit(1);
  }
  scan(root);
  console.log("\nNext: node tools/asset-pipeline.mjs process");
}

function cmdProcess() {
  ensureFolders(root);
  const { audit, manifest, report } = processApproved(root);
  printList("Processed this run", audit.processed, "none");
  if (audit.skipped.length > 0) printList("Skipped (fix the problems below)", audit.skipped, "none");
  if (audit.problems.length > 0) printList("Problems", audit.problems, "none");
  if (audit.warnings.length > 0) printList("Warnings", audit.warnings, "none");
  const missingProps = manifest.missingProps || [];
  if (missingProps.length > 0) {
    console.log(`\nProps atlas: not built yet. Missing approved props: ${missingProps.join(", ")}.`);
  } else {
    console.log("\nProps atlas: built (all props approved).");
  }
  const pending = (manifest.pendingIncoming || []).length;
  if (pending > 0) console.log(`\n${pending} file(s) in assets/incoming/ are NOT processed. Approve them first.`);
  console.log(`\nProcessed assets: ${Object.keys(manifest.assets).length}. Next: upload files from assets/processed/roblox/ and run link.`);
  console.log(`Manifest: assets/manifest.json | Import list: assets/processed/roblox/IMPORT.md | Map: src/client/PixelWorldAssets.luau`);
  if (audit.problems.length > 0) process.exit(1);
}

function cmdValidate() {
  const { manifest, report } = scan(root);
  printReport(report);
  const problems = [];
  for (const entry of Object.values(manifest.assets)) {
    if (!entry.processed) {
      problems.push(`${entry.id}: manifest entry has no processed output.`);
      continue;
    }
    if (!existsSync(assetsPath(root, entry.processed.native))) problems.push(`${entry.id}: missing processed file ${entry.processed.native}`);
    if (!existsSync(assetsPath(root, entry.processed.roblox))) problems.push(`${entry.id}: missing Roblox upload copy ${entry.processed.roblox}`);
    if (entry.robloxAssetId && !/^rbxassetid:\/\/\d+$/.test(entry.robloxAssetId)) problems.push(`${entry.id}: invalid Roblox asset ID "${entry.robloxAssetId}"`);
    if (entry.pixelSize && entry.processed.nativeSize && (entry.pixelSize[0] !== entry.processed.nativeSize[0] || entry.pixelSize[1] !== entry.processed.nativeSize[1])) {
      problems.push(`${entry.id}: processed size ${entry.processed.nativeSize.join("x")} does not match the target ${entry.pixelSize.join("x")}.`);
    }
  }
  // Prop layout drift check against the game file.
  const artPath = join(root, "src/client/PixelWorldArt.luau");
  if (existsSync(artPath)) {
    const source = readFileSync(artPath, "utf8");
    for (const [name, rect] of Object.entries(PROP_RECTS)) {
      const re = new RegExp(`${name}\\s*=\\s*\\{\\s*offset\\s*=\\s*Vector2\\.new\\(\\s*(\\d+)\\s*,\\s*(\\d+)\\s*\\),\\s*size\\s*=\\s*Vector2\\.new\\(\\s*(\\d+)\\s*,\\s*(\\d+)\\s*\\)`);
      const m = source.match(re);
      if (!m) problems.push(`PROP_RECTS mismatch: ${name} is not found in PixelWorldArt.PROP_RECTS.`);
      else if (+m[1] !== rect.offset[0] || +m[2] !== rect.offset[1] || +m[3] !== rect.size[0] || +m[4] !== rect.size[1]) {
        problems.push(`PROP_RECTS mismatch for ${name}: pipeline ${rect.offset.join(",")} size ${rect.size.join("x")} vs PixelWorldArt ${m[1]},${m[2]} size ${m[3]}x${m[4]}.`);
      }
    }
  } else {
    problems.push("src/client/PixelWorldArt.luau not found.");
  }
  // Sheet maps: every map must load, validate and point to an existing source image.
  for (const mapId of listSheetMaps(root)) {
    const loaded = loadSheetMap(root, mapId);
    for (const p of loaded.problems) problems.push(`sheetmaps/${mapId}.json: ${p}`);
  }
  for (const cat of ["foliage", "ground", "terrain", "structures"]) {
    if (!CATEGORIES[cat]) problems.push(`rules: new category "${cat}" is missing from CATEGORIES.`);
    else if (!existsSync(assetsPath(root, "incoming", CATEGORIES[cat].folder)) || !existsSync(assetsPath(root, "approved", CATEGORIES[cat].folder))) {
      problems.push(`rules: folders for category "${cat}" are missing. Run init.`);
    }
  }
  const mapPath = join(root, "src/client/PixelWorldAssets.luau");
  if (!existsSync(mapPath)) problems.push("src/client/PixelWorldAssets.luau is missing. Run process or init.");
  else if (!readFileSync(mapPath, "utf8").includes("GENERATED FILE")) problems.push("src/client/PixelWorldAssets.luau has no generated-file header.");
  if (problems.length > 0) {
    printList("Pipeline problems", problems, "none");
    process.exit(1);
  }
  console.log("\nPipeline validation: OK");
}

function cmdLink(args) {
  if (args.length !== 2) {
    console.error("Usage: node tools/asset-pipeline.mjs link <asset-id> rbxassetid://<ID>");
    process.exit(1);
  }
  const res = linkAsset(root, args[0], args[1]);
  console.log(res.message);
  if (!res.ok) process.exit(1);
}

function cmdUnlink(args) {
  if (args.length !== 1) {
    console.error("Usage: node tools/asset-pipeline.mjs unlink <asset-id>");
    process.exit(1);
  }
  const res = clearLink(root, args[0]);
  console.log(res.message);
  if (!res.ok) process.exit(1);
}

function cmdStatus() {
  const { manifest, report } = describeStatus(root);
  printReport(report);
  console.log("\nAssets in manifest:");
  const entries = Object.values(manifest.assets).sort((a, b) => a.id.localeCompare(b.id));
  if (entries.length === 0) console.log("  (none processed yet - placeholders are in use)");
  for (const e of entries) {
    console.log(`  - ${e.id} [${e.category}] ${e.pixelSize.join("x")} art px -> ${e.processed?.roblox || "no output"} | ${e.robloxAssetId || "not linked (placeholder)"}`);
  }
  const missing = manifest.missingProps || [];
  if (missing.length > 0) console.log(`\nProps atlas waiting for: ${missing.join(", ")}`);
  const mapPath = join(root, "src/client/PixelWorldAssets.luau");
  console.log(`\nLuau map: ${existsSync(mapPath) ? "present" : "MISSING (run init or process)"}`);
}

function cmdPreview(args) {
  const id = args[0];
  if (!id) {
    console.error("Usage: node tools/asset-pipeline.mjs preview <sheetmap-id> [--palettes 32,48,64] [--detail id,id] [--zoom 2] [--detail-zoom 4]");
    process.exit(1);
  }
  const opts = {};
  for (let i = 1; i < args.length; i++) {
    if (args[i] === "--palettes") opts.palettes = args[++i].split(",").map(Number).filter((n) => n > 0);
    else if (args[i] === "--detail") opts.detailItems = args[++i].split(",");
    else if (args[i] === "--zoom") opts.zoom = Number(args[++i]);
    else if (args[i] === "--detail-zoom") opts.detailZoom = Number(args[++i]);
    else if (args[i] === "--chosen") opts.chosenPalette = Number(args[++i]);
  }
  ensureFolders(root);
  const res = previewSheetMap(root, id, opts);
  if (res.warnings.length > 0) printList("Warnings", res.warnings, "none");
  if (!res.ok) {
    printList("Problems", res.problems, "none");
    process.exit(1);
  }
  console.log(`\nPreview written for sheet map \"${id}\" (${res.report.items.length} items). Nothing was approved or processed.`);
  for (const f of res.files) console.log(`  - assets/${f}`);
  console.log("\nOpen assets/previews/" + id + "/contact-sheet.png and compare-detail.png.");
}

function cmdExtract(args) {
  const id = args[0];
  if (!id) {
    console.error("Usage: node tools/asset-pipeline.mjs extract <sheetmap-id> [item-id...] [--overwrite]");
    process.exit(1);
  }
  const overwrite = args.includes("--overwrite");
  const ids = args.slice(1).filter((a) => !a.startsWith("--"));
  ensureFolders(root);
  const res = extractSheetItems(root, id, ids, { overwrite });
  printList("Crops written to assets/incoming/ (waiting for your approval)", res.written, "none");
  if (res.problems.length > 0) printList("Problems", res.problems, "none");
  console.log("\nNothing was approved or processed. Next: review the files, then run approve and process.");
  if (res.problems.length > 0) process.exit(1);
}

function cmdDetectSheet(args) {
  const png = args[0];
  if (!png) {
    console.error("Usage: node tools/asset-pipeline.mjs detect-sheet <assets-relative-png> [draft-map-id] [--dilate 2] [--alpha 128] [--min-area 64]");
    process.exit(1);
  }
  const opts = { dilate: 2, alphaThreshold: 128, minArea: 64 };
  let mapId = null;
  for (let i = 1; i < args.length; i++) {
    if (args[i] === "--dilate") opts.dilate = Number(args[++i]);
    else if (args[i] === "--alpha") opts.alphaThreshold = Number(args[++i]);
    else if (args[i] === "--min-area") opts.minArea = Number(args[++i]);
    else if (!args[i].startsWith("--")) mapId = args[i];
  }
  const full = assetsPath(root, png);
  if (!existsSync(full)) {
    console.error(`Image not found under assets/: ${png}`);
    process.exit(1);
  }
  let img;
  try {
    img = decodePng(readFileSync(full));
  } catch (err) {
    console.error(`Cannot read PNG: ${err.message}`);
    process.exit(1);
  }
  const items = detectSheetItems(img, opts);
  console.log(`Detected ${items.length} object(s) in ${png} (${img.width}x${img.height}):`);
  items.forEach((it, i) => console.log(`  ${String(i + 1).padStart(2)}. crop [${it.crop.join(", ")}]  area ${it.area}`));
  if (mapId) {
    const { file } = writeDraftSheetMap(root, mapId, png, items, { alphaThreshold: opts.alphaThreshold, dilate: opts.dilate });
    console.log(`\nDraft sheet map written: ${file.replace(/\\/g, "/")}`);
    console.log("Rename ids, pick categories and target sizes, then run preview again.");
  } else {
    console.log("\nAdd a draft-map-id to write assets/sheetmaps/<id>.json with these crops.");
  }
}

// ---- Self-test (temp folder only; never touches project assets) ---------------

function makeSyntheticImage(width, height, colors, transparent = false) {
  const img = createImage(width, height, transparent ? [0, 0, 0, 0] : [...colors[0], 255]);
  return img;
}

function fillRect(img, x0, y0, w, h, rgba) {
  for (let y = y0; y < y0 + h; y++) for (let x = x0; x < x0 + w; x++) setPixel(img, x, y, rgba);
}

function cmdSelfTest() {
  const dir = mkdtempSync(join(tmpdir(), "pm-assets-test-"));
  let passed = 0;
  const failures = [];
  const check = (ok, msg) => {
    if (ok) {
      passed++;
      console.log("  ok   - " + msg);
    } else {
      failures.push(msg);
      console.log("  FAIL - " + msg);
    }
  };
  try {
    console.log("Self-test in temp folder:", dir);
    ensureFolders(dir);

    // 1. Incoming file must NOT be processed automatically.
    const incDir = assetsPath(dir, "incoming", "floors");
    const incImg = makeSyntheticImage(64, 64, [[200, 100, 50]]);
    writeFileSync(join(incDir, "floor_lobby.png"), encodePng(incImg));

    // 2. Approved floor tile: 128x128 = 8x of 16x16 art px, crisp 2-color pattern.
    const approvedFloors = assetsPath(dir, "approved", "floors");
    const floor = createImage(128, 128);
    for (let by = 0; by < 16; by++) {
      for (let bx = 0; bx < 16; bx++) {
        const col = (bx + by) % 2 === 0 ? [240, 224, 188, 255] : [196, 160, 120, 255];
        fillRect(floor, bx * 8, by * 8, 8, 8, col);
      }
    }
    writeFileSync(join(approvedFloors, "floor_plaza.png"), encodePng(floor));

    // 3. Approved wall tile: 64x64 = 4x of 16x16.
    const wall = createImage(64, 64, [120, 90, 140, 255]);
    fillRect(wall, 0, 0, 16, 8, [250, 240, 220, 255]);
    writeFileSync(join(approvedFloors.replace("floors", "architecture"), "wall_plaza.png"), encodePng(wall));

    // 4. Approved prop with transparent border (4x of 24x32) and semi-transparent edge.
    const approvedProps = assetsPath(dir, "approved", "props");
    const plant = createImage(96, 128, [0, 0, 0, 0]);
    fillRect(plant, 8, 12, 80, 108, [86, 156, 104, 255]);
    fillRect(plant, 8, 12, 80, 8, [86, 156, 104, 100]); // semi-transparent top
    writeFileSync(join(approvedProps, "prop_plant.png"), encodePng(plant));

    // 5. Unknown prop name -> validation problem.
    writeFileSync(join(approvedProps, "prop_unknown.png"), encodePng(createImage(8, 8, [1, 2, 3, 255])));

    // 6. Sheet with two props in a 2x1 grid of 64x64 cells (source 128x64, 4x of 16x16 cells).
    const sheet = createImage(128, 64, [0, 0, 0, 0]);
    fillRect(sheet, 4, 4, 56, 56, [200, 120, 90, 255]);
    fillRect(sheet, 68, 4, 56, 56, [244, 200, 110, 255]);
    writeFileSync(join(approvedProps, "props_sheet.png"), encodePng(sheet));
    writeFileSync(
      join(approvedProps, "props_sheet.json"),
      JSON.stringify({ cols: 2, rows: 1, cell: [64, 64], order: ["Fountain", "Bench"] }),
    );

    const scan1 = scan(dir);
    check(scan1.report.incoming.some((e) => e.path === "incoming/floors/floor_lobby.png"), "scan detects new incoming image");
    check(scan1.report.problems.some((p) => p.includes("prop_unknown")), "scan reports unknown prop name");
    check(scan1.report.approved.length >= 4, "scan lists approved images");
    const before = loadManifest(dir).assets;
    check(!before.floor_lobby, "incoming image is not in the manifest");

    const proc = processApproved(dir);
    const manifest = loadManifest(dir);
    check(proc.audit.processed.includes("floor_plaza"), "floor_plaza processed");
    check(proc.audit.processed.includes("wall_plaza"), "wall_plaza processed");
    check(proc.audit.processed.includes("prop_plant"), "prop_plant processed");
    check(proc.audit.processed.includes("prop_fountain"), "props_sheet produced prop_fountain");
    check(proc.audit.processed.includes("prop_bench"), "props_sheet produced prop_bench");
    check(!manifest.assets.floor_lobby, "incoming floor_lobby is still not processed");
    check(manifest.missingProps.includes("Column") && manifest.missingProps.includes("Lantern"), "props atlas reports missing props");
    check(!manifest.assets.props_atlas, "props atlas not built while props are missing");

    // Floor outputs.
    const floorNative = decodePng(readFileSync(assetsPath(dir, "processed/tiles/floor_plaza.png")));
    check(floorNative.width === 16 && floorNative.height === 16, "floor native is 16x16 art pixels (nearest downscale)");
    check(getPixel(floorNative, 0, 0).join(",") === "240,224,188,255", "floor native pixel 0,0 keeps exact source color");
    check(getPixel(floorNative, 1, 0).join(",") === "196,160,120,255", "floor native pixel 1,0 keeps exact source color");
    const floorRoblox = decodePng(readFileSync(assetsPath(dir, `processed/roblox/floor_plaza@${ROBLOX_SCALE}x.png`)));
    check(floorRoblox.width === 64 && floorRoblox.height === 64, "floor Roblox copy is 4x nearest-neighbor (64x64)");
    check(getPixel(floorRoblox, 3, 0).join(",") === "240,224,188,255" && getPixel(floorRoblox, 4, 0).join(",") === "196,160,120,255" && getPixel(floorRoblox, 7, 0).join(",") === "196,160,120,255", "4x copy keeps hard 4-pixel blocks (no blur)");

    // Wall outputs.
    const wallNative = decodePng(readFileSync(assetsPath(dir, "processed/tiles/wall_plaza.png")));
    check(wallNative.width === 16 && wallNative.height === 16, "wall native is 16x16");

    // Prop outputs: transparency preserved, semi-transparent hardened, source 4x layout kept.
    const plantNative = decodePng(readFileSync(assetsPath(dir, "processed/props/prop_plant.png")));
    check(plantNative.width === 24 && plantNative.height === 32, "prop_plant native is 24x32");
    check(getPixel(plantNative, 0, 0)[3] === 0, "prop transparency preserved (corner alpha 0)");
    const alphas = new Set();
    for (let i = 3; i < plantNative.data.length; i += 4) alphas.add(plantNative.data[i]);
    check(alphas.size === 2 && alphas.has(0) && alphas.has(255), "prop alpha hardened to 0 or 255");
    const plantRoblox = decodePng(readFileSync(assetsPath(dir, `processed/roblox/prop_plant@${ROBLOX_SCALE}x.png`)));
    check(plantRoblox.width === 96 && plantRoblox.height === 128, "prop Roblox copy is 4x (96x128)");

    // Sheet cropping: Fountain rect 40x36 at (0,0), Bench 40x22 at (94,0) in the atlas once complete.
    const sheetSrc = decodePng(readFileSync(assetsPath(dir, "approved/props/props_sheet.png")));
    const fountainNative = decodePng(readFileSync(assetsPath(dir, "processed/props/prop_fountain.png")));
    check(sheetSrc.width === 128 && fountainNative.width === 40 && fountainNative.height === 36, "sheet cell cropped/fitted to Fountain 40x36");
    const benchNative = decodePng(readFileSync(assetsPath(dir, "processed/props/prop_bench.png")));
    check(benchNative.width === 40 && benchNative.height === 22, "sheet cell cropped/fitted to Bench 40x22");

    // Central mapping before linking: all nil images (placeholder fallback).
    const map1 = readFileSync(join(dir, "src/client/PixelWorldAssets.luau"), "utf8");
    check(map1.includes("FloorTiles") && map1.includes("image = nil"), "Luau map generated with nil images (placeholder fallback)");
    check(map1.includes("PropsAtlas") && map1.includes("scale = 4"), "Luau map has props atlas entry with scale 4");

    // Link a floor + atlas; linking unknown id or bad ID must fail.
    check(linkAsset(dir, "floor_plaza", "rbxassetid://111222333").ok, "link floor_plaza succeeds");
    check(!linkAsset(dir, "floor_plaza", "https://example.com/x").ok, "invalid Roblox ID rejected");
    check(!linkAsset(dir, "does_not_exist", "rbxassetid://1").ok, "unknown asset id rejected");
    const map2 = readFileSync(join(dir, "src/client/PixelWorldAssets.luau"), "utf8");
    check(/Plaza = \{ image = "rbxassetid:\/\/111222333", tilePx = 16 \}/.test(map2), "Luau map contains linked floor_plaza ID");
    check(/Lobby = \{ image = nil, tilePx = 16 \}/.test(map2), "unlinked Lobby floor still uses placeholder");
    check(loadManifest(dir).assets.floor_plaza.status === "linked", "manifest records linked status");
    const importMd = readFileSync(assetsPath(dir, "processed/roblox/IMPORT.md"), "utf8");
    check(importMd.includes("floor_plaza@4x.png") && importMd.includes("rbxassetid://111222333"), "IMPORT.md lists upload file and link command");
    check(existsSync(assetsPath(dir, `processed/roblox/floor_plaza@${ROBLOX_SCALE}x.png`)), "Roblox upload copy exists in processed/roblox/");

    // Complete the prop set via approve() from incoming to test approval and the atlas.
    for (const name of Object.keys(PROP_RECTS)) {
      if (["Plant", "Fountain", "Bench"].includes(name)) continue;
      const [w, h] = PROP_RECTS[name].size;
      const img = createImage(w * 2, h * 2, [0, 0, 0, 0]);
      fillRect(img, 2, 2, w * 2 - 4, h * 2 - 4, [180, 140, 100, 255]);
      writeFileSync(join(assetsPath(dir, "incoming", "props"), `prop_${name.toLowerCase()}.png`), encodePng(img));
    }
    const ap = approveFiles(dir, ["prop_column.png", "prop_lantern.png", "prop_banner.png"]);
    check(ap.moved.length === 3 && ap.problems.length === 0, "approve moves selected incoming files to approved");
    const proc2 = processApproved(dir);
    const manifest2 = loadManifest(dir);
    check(!!manifest2.assets.props_atlas && (manifest2.missingProps || []).length === 0, "props atlas built when all props are approved");
    const atlas = decodePng(readFileSync(assetsPath(dir, "processed/props/props_atlas.png")));
    check(atlas.width === PROPS_ATLAS.width && atlas.height === PROPS_ATLAS.height, "props atlas is 160x56 art pixels");
    const fountainAt = getPixel(atlas, 4, 4);
    const benchAt = getPixel(atlas, 94 + 12, 10);
    check(fountainAt[0] === 200 && fountainAt[3] === 255, "atlas places Fountain at (0,0)");
    check(benchAt[0] === 244 && benchAt[3] === 255, "atlas places Bench at (94,0)");
    const atlasRoblox = decodePng(readFileSync(assetsPath(dir, `processed/roblox/props_atlas@${ROBLOX_SCALE}x.png`)));
    check(atlasRoblox.width === 640 && atlasRoblox.height === 224, "props atlas Roblox copy is 640x224 (4x)");
    check(linkAsset(dir, "props_atlas", "rbxassetid://444555666").ok, "link props_atlas succeeds");
    const map3 = readFileSync(join(dir, "src/client/PixelWorldAssets.luau"), "utf8");
    check(/PropsAtlas = \{\s*image = "rbxassetid:\/\/444555666",\s*scale = 4/.test(map3), "Luau map contains linked props atlas");

    // Changed source resets the link so a new image must be re-uploaded.
    const changed = createImage(64, 64, [10, 20, 30, 255]);
    writeFileSync(join(approvedFloors, "floor_plaza.png"), encodePng(changed));
    check(processIfChanged(dir), "changed approved source is detected");
    processApproved(dir);
    const manifest3 = loadManifest(dir);
    check(manifest3.assets.floor_plaza.robloxAssetId === null && manifest3.assets.floor_plaza.status === "processed", "changed source resets the old Roblox link to the placeholder");

    // Unlink falls back to placeholder.
    check(clearLink(dir, "props_atlas").ok, "unlink props_atlas succeeds");
    const map4 = readFileSync(join(dir, "src/client/PixelWorldAssets.luau"), "utf8");
    check(/PropsAtlas = \{\s*image = nil/.test(map4), "unlinked atlas falls back to nil (placeholder)");

    // parseAssetName checks.
    check(parseAssetName("floors", "floor_lobby.png").key === "Lobby", "parse floor_lobby -> Lobby");
    check(!!parseAssetName("floors", "floor_attic.png").problem, "unknown zone is reported");
    check(parseAssetName("props", "prop_lantern.png").key === "Lantern", "parse prop_lantern -> Lantern");
    check(!!parseAssetName("props", "lamp.png").problem, "bad prop filename is reported");

    // ---- Phase 1: new categories, soft sprite processing, sheets and previews ----
    check(parseAssetName("foliage", "foliage_sakura_great.png").id === "foliage_sakura_great", "parse foliage_sakura_great -> new foliage category");
    check(parseAssetName("ground", "ground_tile_grass.png").id === "ground_tile_grass", "parse ground_tile_grass -> new ground category");
    check(parseAssetName("terrain", "terrain_cliff_big.png").id === "terrain_cliff_big", "parse terrain_cliff_big -> new terrain category");
    check(parseAssetName("structures", "struct_fountain.png").id === "struct_fountain", "parse struct_fountain -> new structures category");
    check(!!parseAssetName("structures", "foliage_bad.png").problem, "wrong prefix for structures is reported");
    check(!!parseAssetName("foliage", "foliage_bad-name.png").problem, "bad characters in new category name are reported");

    // Missing pixelSize for a soft sprite category -> problem.
    const incFoliage = assetsPath(dir, "incoming", "foliage");
    writeFileSync(join(incFoliage, "foliage_no_size.png"), encodePng(createImage(48, 48, [30, 120, 60, 255])));
    const scanSoft = scan(dir);
    check(scanSoft.report.problems.some((p) => p.includes("foliage_no_size") && p.includes("pixelSize")), "new category without pixelSize is reported");

    // Plain pixel checks for the soft model.
    const tiny = createImage(4, 4, [0, 0, 0, 0]);
    fillRect(tiny, 0, 0, 2, 4, [200, 100, 50, 255]);
    fillRect(tiny, 2, 0, 1, 4, [20, 20, 30, 120]); // dark semi-transparent shadow column
    fillRect(tiny, 3, 0, 1, 4, [245, 240, 230, 100]); // light semi-transparent glow column
    const smart = processAlpha(tiny, { mode: "smart" });
    check(smart.stats.shadowPixels === 4 && smart.stats.hardenedPixels === 4, "smart alpha detects dark semi-transparent pixels as shadow and light ones as normal");
    const shadowPx = getPixel(smart.image, 2, 0);
    const glowPx = getPixel(smart.image, 3, 0);
    check(shadowPx[3] === 144 && shadowPx[0] < 30, "smart shadow keeps a banded alpha and tinted dark color");
    check(glowPx[3] === 0, "light semi-transparent pixel is thresholded to 0 with hard alpha threshold 128");
    const hard = processAlpha(tiny, { mode: "hard" });
    check(getPixel(hard.image, 2, 0)[3] === 0 && getPixel(hard.image, 3, 0)[3] === 0, "hard alpha mode removes all semi-transparent pixels");
    const keep = processAlpha(tiny, { mode: "keep" });
    check(getPixel(keep.image, 2, 0)[3] === 120 && getPixel(keep.image, 3, 0)[3] === 100, "keep alpha mode leaves alpha values unchanged");
    const many = createImage(16, 16, [0, 0, 0, 255]);
    for (let i = 0; i < 16; i++) for (let j = 0; j < 16; j++) setPixel(many, i, j, [i * 16, j * 16, (i + j) * 8, 255]);
    const q32 = quantizeColors(many, 32);
    const q48 = quantizeColors(many, 48);
    const q64 = quantizeColors(many, 64);
    check(q32.colorsAfter <= 32 && q48.colorsAfter <= 48 && q64.colorsAfter <= 64, "quantizeColors limits the palette to 32, 48 and 64 colors");
    check(q32.colorsBefore === 256 && q32.colorsAfter >= 2, "quantizeColors reports colors before and after");
    check(getPixel(q32.image, 0, 0)[3] === 255, "quantizeColors keeps alpha");

    // Approved chain units: unsharp, gated shadow, adaptive CIELAB palette.
    const flat = createImage(4, 4, [100, 110, 120, 255]);
    const flatSharp = sharpenImage(flat, 0.9, 3);
    check(getPixel(flatSharp, 1, 1).join(",") === "100,110,120,255", "unsharp leaves a flat area unchanged (threshold 3)");
    const edge = createImage(5, 1, [0, 0, 0, 0]);
    fillRect(edge, 0, 0, 2, 1, [80, 80, 80, 255]);
    fillRect(edge, 2, 0, 3, 1, [160, 160, 160, 255]);
    setPixel(edge, 4, 0, [200, 40, 90, 0]);
    const edgeSharp = sharpenImage(edge, 0.9, 3);
    check(getPixel(edgeSharp, 1, 0)[0] === 71 && getPixel(edgeSharp, 2, 0)[0] === 169, "unsharp strengthens a real edge (80 -> 71 dark side, 160 -> 169 bright side)");
    check(getPixel(edgeSharp, 4, 0).join(",") === "200,40,90,0", "unsharp skips fully transparent pixels");
    const sharpFit = prepareSpriteArea(edge, 5, 1, { fit: "fill", sharpen: 0.9, sharpenThreshold: 3 });
    check(sharpFit.method === "area-sharp0.9-fill" && getPixel(sharpFit.image, 2, 0)[0] === 169, "prepareSpriteArea records the area+unsharp method and size");
    const sharpDown = resizeAreaSharp(edge, 1, 1, { sharpen: 0.9, sharpenThreshold: 3 });
    check(sharpDown.width === 1 && Math.abs(getPixel(sharpDown, 0, 0)[0] - 120) <= 1, "resizeAreaSharp still averages on a 1px target (unsharp has no effect there)");

    const gatedImg = createImage(7, 3, [0, 0, 0, 0]);
    setPixel(gatedImg, 0, 1, [210, 210, 210, 255]); // opaque edge
    setPixel(gatedImg, 1, 1, [20, 20, 20, 120]); // dark semi NEXT to opaque (AA edge)
    setPixel(gatedImg, 4, 1, [20, 20, 20, 100]); // dark semi far from opaque (cast shadow)
    setPixel(gatedImg, 5, 1, [30, 30, 30, 180]); // dark semi far, stronger alpha (below the 200 opaque cut)
    setPixel(gatedImg, 6, 1, [240, 240, 240, 100]); // light semi far (glow, not shadow)
    const gated = processAlphaGated(gatedImg, {});
    check(gated.stats.shadowPixels === 2 && gated.stats.hardenedPixels === 2, "gated shadow counts only far dark semi pixels as shadow (2), the rest are hardened (2)");
    const gatedFar = getPixel(gated.image, 4, 1);
    check(gatedFar[3] === 96 && gatedFar[0] === 22 && gatedFar[2] === 33, "gated shadow tints toward the shadow colour and snaps alpha to the nearest soft band (100 -> 96)");
    check(getPixel(gated.image, 5, 1)[3] === 192, "gated shadow maps alpha 180 to band 192 (never opaque)");
    check(getPixel(gated.image, 1, 1).join(",") === "20,20,20,0", "dark semi pixel next to opaque art is hardened like an edge (no purple tint, alpha 120 -> 0)");
    check(getPixel(gated.image, 6, 1)[3] === 0, "light semi pixel far from opaque art is not a shadow and is thresholded to 0");
    const gatedViaMode = processAlpha(gatedImg, { mode: "gated" });
    check(getPixel(gatedViaMode.image, 4, 1).join(",") === gatedFar.join(","), "processAlpha mode gated uses the gated shadow implementation");

    const ad48 = quantizeColorsLab(many, 48);
    check(ad48.colorsAfter <= 48 && ad48.colorsBefore === 256 && buildPaletteAdaptive(many, 48).length <= 48, "adaptive CIELAB palette limits 256 colours to at most 48");
    const adViaOption = quantizeColors(many, 32, { paletteMethod: "adaptive" });
    check(adViaOption.colorsAfter <= 32, "quantizeColors with paletteMethod adaptive limits the palette to 32");
    const twoColors = createImage(8, 8, [10, 200, 30, 255]);
    fillRect(twoColors, 4, 0, 4, 8, [220, 40, 90, 255]);
    check(quantizeColorsLab(twoColors, 48).colorsAfter === 2, "adaptive palette keeps exact colours when the image already has fewer than the limit");

    // Area downscale averages instead of picking single pixels.
    const half = createImage(8, 8, [0, 0, 0, 0]);
    fillRect(half, 0, 0, 1, 1, [0, 0, 0, 255]);
    fillRect(half, 1, 0, 1, 1, [200, 200, 200, 255]);
    const avg = prepareSpriteArea(half, 1, 1, { fit: "fill" }).image;
    check(avg.width === 1 && Math.abs(getPixel(avg, 0, 0)[0] - 100) <= 1, "area downscale averages neighbor pixels (0 and 200 -> about 100)");

    // Soft sprite via normal pipeline: sidecar JSON with pixelSize + palette only, so the
    // approved defaults apply (area+unsharp, gated shadow, adaptive palette).
    const softSrc = createImage(160, 160, [0, 0, 0, 0]);
    for (let y = 10; y < 110; y++) for (let x = 20; x < 140; x++) setPixel(softSrc, x, y, [(x * 2) % 256, (y * 2) % 256, 120, 255]);
    fillRect(softSrc, 20, 110, 120, 30, [18, 16, 30, 110]); // soft ground shadow
    const softApproved = assetsPath(dir, "approved", "structures");
    writeFileSync(join(softApproved, "struct_test_statue.png"), encodePng(softSrc));
    writeFileSync(join(softApproved, "struct_test_statue.json"), JSON.stringify({ pixelSize: [32, 40], fit: "contain", paletteColors: 32 }));
    const softRes = processApproved(dir);
    const softManifest = loadManifest(dir);
    const statue = softManifest.assets.struct_test_statue;
    check(!!statue && softRes.audit.processed.includes("struct_test_statue"), "new structures asset is processed by the pipeline");
    check(!!statue && statue.pixelSize[0] === 32 && statue.pixelSize[1] === 40 && statue.processed.nativeSize[0] === 32 && statue.processed.nativeSize[1] === 40, "soft sprite output has the requested target size 32x40");
    check(!!statue && statue.method.includes("area-sharp") && statue.method.includes("gated-shadow") && statue.method.includes("adaptive32") && statue.paletteMethod === "adaptive" && statue.sharpen === 0.9, "soft sprite method records area+unsharp + gated shadow + adaptive palette (approved defaults)");
    const statueNative = decodePng(readFileSync(assetsPath(dir, statue.processed.native)));
    const statueColors = new Set();
    for (let i = 0; i < statueNative.data.length; i += 4) if (statueNative.data[i + 3] > 0) statueColors.add((statueNative.data[i] << 16) | (statueNative.data[i + 1] << 8) | statueNative.data[i + 2]);
    check(statueColors.size <= 32, "processed soft sprite uses at most 32 RGB colors");
    const softAlphas = new Set();
    let shadowKept = 0;
    for (let i = 3; i < statueNative.data.length; i += 4) { softAlphas.add(statueNative.data[i]); if (statueNative.data[i] > 0 && statueNative.data[i] < 255) shadowKept++; }
    check(shadowKept > 0 && [48, 96, 144, 192].some((b) => softAlphas.has(b)) && !softAlphas.has(80), "processed soft sprite keeps gated shadow pixels with soft banded alpha (old smart band 80 is gone)");
    check(getPixel(statueNative, 0, 39)[3] === 0 || getPixel(statueNative, 0, 0)[3] === 0, "processed soft sprite keeps transparent background");
    const statueRoblox = decodePng(readFileSync(assetsPath(dir, statue.processed.roblox)));
    check(statueRoblox.width === 32 * ROBLOX_SCALE && statueRoblox.height === 40 * ROBLOX_SCALE, "soft sprite Roblox copy is 4x (128x160)");
    check(linkAsset(dir, "struct_test_statue", "rbxassetid://777888999").ok, "link struct_test_statue succeeds");
    const mapSoft = readFileSync(join(dir, "src/client/PixelWorldAssets.luau"), "utf8");
    check(/Sprites = \{/.test(mapSoft) && /struct_test_statue = \{ image = "rbxassetid:\/\/777888999", category = "structures", width = 32, height = 40 \}/.test(mapSoft), "Luau map lists linked soft sprite with size and category");
    check(loadManifest(dir).assets.floor_lobby === undefined, "incoming/approved isolation still holds after soft sprite processing");

    // Sheet map, detection, previews and approval-gated extraction.
    const refDir = assetsPath(dir, "reference");
    mkdirSync(refDir, { recursive: true });
    const softSheetSrc2 = createImage(260, 140, [0, 0, 0, 0]);
    fillRect(softSheetSrc2, 10, 10, 90, 110, [220, 90, 60, 255]);
    fillRect(softSheetSrc2, 150, 20, 100, 90, [70, 140, 220, 255]);
    const sheetFile = join(refDir, "test_sheet.png");
    writeFileSync(sheetFile, encodePng(softSheetSrc2));
    const sheetHashBefore = createHash("sha256").update(readFileSync(sheetFile)).digest("hex");
    const detected = detectSheetItems(softSheetSrc2, { alphaThreshold: 128, dilate: 2, minArea: 64 });
    check(detected.length === 2, "detect-sheet finds 2 objects on a transparent sheet");
    check(detected[0].crop.join(",") === "10,10,90,110" && detected[1].crop.join(",") === "150,20,100,90", "detect-sheet returns tight crop boxes in reading order");
    const sheetMapsDir = assetsPath(dir, SHEETMAP_FOLDER);
    mkdirSync(sheetMapsDir, { recursive: true });
    const testMap = {
      id: "test_island",
      title: "Test island sheet",
      source: "reference/test_sheet.png",
      paletteColors: 32,
      items: [
        { id: "foliage_test_bush", category: "foliage", crop: [10, 10, 90, 110], target: [24, 24], fit: "contain", notes: "first" },
        { id: "struct_test_box", category: "structures", crop: [150, 20, 100, 90], target: [24, 24], fit: "fill", notes: "second" },
        { id: "ground_test_tile", category: "ground", crop: [10, 10, 90, 110], target: [16, 16], fit: "fill" },
      ],
    };
    writeFileSync(join(sheetMapsDir, "test_island.json"), JSON.stringify(testMap, null, 2));
    const loadedMap = loadSheetMap(dir, "test_island");
    check(loadedMap.problems.length === 0 && listSheetMaps(dir).includes("test_island"), "sheet map loads and validates");
    const badMap = JSON.parse(JSON.stringify(testMap));
    badMap.items[0].category = "props";
    badMap.items[1].id = "bad_name";
    badMap.items[2].crop = [250, 130, 50, 50];
    writeFileSync(join(sheetMapsDir, "bad_map.json"), JSON.stringify(badMap));
    const loadedBad = loadSheetMap(dir, "bad_map");
    check(loadedBad.problems.some((p) => p.includes("sprite category")), "sheet map rejects a non-sprite category");
    check(loadedBad.problems.some((p) => p.includes("prefix")), "sheet map rejects an id with the wrong category prefix");
    check(loadedBad.problems.some((p) => p.includes("outside the sheet")), "sheet map rejects a crop outside the image");
    const approvedBefore = readdirSync(assetsPath(dir, "approved", "foliage"));
    const manifestBeforePreview = JSON.stringify(loadManifest(dir).assets);
    const prev = previewSheetMap(dir, "test_island", { palettes: [32, 48, 64], detailItems: ["foliage_test_bush", "struct_test_box"], detailZoom: 4 });
    check(prev.ok && prev.report.items.length === 3, "preview runs for all sheet map items");
    check(prev.files.includes("previews/test_island/contact-sheet.png") && existsSync(assetsPath(dir, "previews/test_island/contact-sheet.png")), "preview writes a contact sheet");
    check([32, 48, 64].every((p) => existsSync(assetsPath(dir, `previews/test_island/contact-${p}-colors.png`))), "preview writes contact sheets for 32, 48 and 64 colors");
    check(existsSync(assetsPath(dir, "previews/test_island/compare-detail.png")), "preview writes a palette detail comparison image");
    check(existsSync(assetsPath(dir, "previews/test_island/index.md")) && existsSync(assetsPath(dir, "previews/test_island/report.json")), "preview writes the index and report");
    const sheetConv = convertSheetItem(softSheetSrc2, testMap.items[1], { paletteColors: 48 });
    check(sheetConv.image.width === 24 && sheetConv.image.height === 24 && sheetConv.method.includes("area-sharp") && sheetConv.method.includes("gated-shadow") && sheetConv.method.includes("adaptive48") && sheetConv.colorsAfter <= 48, "convertSheetItem uses area+unsharp + gated shadow + adaptive palette at the item target size");
    const report = prev.report.items;
    check(report[0].palettes[32].colors <= 32 && report[0].notes === "first" && report[0].sourceSize.join("x") === "90x110", "preview report lists crop, notes and reduced color counts");
    check(prev.report.conversion && prev.report.conversion.paletteMethod === "adaptive" && prev.report.conversion.shadowMode === "gated" && prev.report.conversion.sharpen === 0.9, "preview report records the approved conversion chain");
    const sheetHashAfter = createHash("sha256").update(readFileSync(sheetFile)).digest("hex");
    check(sheetHashBefore === sheetHashAfter, "preview does not modify the source sheet image");
    check(JSON.stringify(loadManifest(dir).assets) === manifestBeforePreview, "preview does not change the manifest");
    check(JSON.stringify(readdirSync(assetsPath(dir, "approved", "foliage"))) === JSON.stringify(approvedBefore), "preview does not approve or move files");
    const ex = extractSheetItems(dir, "test_island", ["foliage_test_bush", "struct_test_box"]);
    check(ex.ok && ex.written.length === 2, "extract writes the selected sheet items");
    check(existsSync(assetsPath(dir, "incoming/foliage/foliage_test_bush.png")) && existsSync(assetsPath(dir, "incoming/foliage/foliage_test_bush.json")), "extract writes the crop and sidecar into incoming/ (not approved/)");
    check(!existsSync(assetsPath(dir, "approved/foliage/foliage_test_bush.png")), "extract never writes into approved/");
    const bushSidecar = JSON.parse(readFileSync(assetsPath(dir, "incoming/foliage/foliage_test_bush.json"), "utf8"));
    check(bushSidecar.pixelSize[0] === 24 && bushSidecar.paletteColors === 32 && bushSidecar.shadowMode === "gated" && bushSidecar.paletteMethod === "adaptive" && bushSidecar.downscale === "area-sharp" && bushSidecar.sharpen === 0.9 && bushSidecar.sheet === "sheetmaps/test_island.json", "extract sidecar carries pixelSize, approved conversion chain and sheet reference");
    const bushCrop = decodePng(readFileSync(assetsPath(dir, "incoming/foliage/foliage_test_bush.png")));
    check(bushCrop.width === 90 && bushCrop.height === 110 && getPixel(bushCrop, 0, 0).join(",") === "220,90,60,255", "extract keeps the source-resolution crop");
    const exDup = extractSheetItems(dir, "test_island", ["foliage_test_bush"]);
    check(!exDup.ok && exDup.problems.some((p) => p.includes("already exists")), "extract does not overwrite incoming files by default");
    check(loadManifest(dir).assets.foliage_test_bush === undefined, "extracted crops are not processed until approved");
    const apBush = approveFiles(dir, ["foliage_test_bush.png"]);
    check(apBush.moved.length === 1, "approve moves the extracted crop to approved/");
    const procBush = processApproved(dir);
    const bushEntry = loadManifest(dir).assets.foliage_test_bush;
    check(procBush.audit.processed.includes("foliage_test_bush") && bushEntry.pixelSize.join("x") === "24x24" && bushEntry.paletteColors === 32, "approved sheet crop is processed to its target size with palette 32");
    check(bushEntry.paletteMethod === "adaptive" && bushEntry.method.includes("area-sharp") && bushEntry.method.includes("gated-shadow") && bushEntry.method.includes("adaptive32"), "approved sheet crop is processed with the approved conversion chain");
    const mapBush = readFileSync(join(dir, "src/client/PixelWorldAssets.luau"), "utf8");
    check(/foliage_test_bush = \{ image = nil, category = "foliage", width = 24, height = 24 \}/.test(mapBush), "Luau map lists unlinked soft sprite with nil image (placeholder fallback)");
    const draft = writeDraftSheetMap(dir, "draft_map", "reference/test_sheet.png", detected);
    check(existsSync(draft.file) && draft.map.items.length === 2 && draft.map.items[0].crop.join(",") === "10,10,90,110", "draft sheet map is written from detected crops");
  } catch (err) {
    failures.push("Exception: " + (err && err.stack ? err.stack : err));
    console.log("  FAIL - Exception:", err);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
  console.log(failures.length === 0 ? `\nPASS: ${passed} asset pipeline self-test checks passed` : `\nFAIL: ${failures.length} of ${passed + failures.length} self-test checks failed`);
  process.exit(failures.length === 0 ? 0 : 1);
}

// ---- Main --------------------------------------------------------------------

const [command, ...args] = process.argv.slice(2);
switch (command) {
  case "init":
    cmdInit();
    break;
  case "scan":
    cmdScan();
    break;
  case "approve":
    cmdApprove(args);
    break;
  case "process":
    cmdProcess();
    break;
  case "validate":
    cmdValidate();
    break;
  case "link":
    cmdLink(args);
    break;
  case "unlink":
    cmdUnlink(args);
    break;
  case "status":
    cmdStatus();
    break;
  case "preview":
    cmdPreview(args);
    break;
  case "extract":
    cmdExtract(args);
    break;
  case "detect-sheet":
    cmdDetectSheet(args);
    break;
  case "self-test":
    cmdSelfTest();
    break;
  default:
    console.log("PixelMystery asset pipeline");
    console.log("");
    console.log("Commands:");
    console.log("  init                               create asset folders, manifest and Luau map");
    console.log("  scan                               detect new images in incoming/ and approved/, validate");
    console.log("  approve <file...>                  move chosen incoming files to approved/ (your approval)");
    console.log("  process                            process assets/approved/ into processed/ + manifest + Luau map");
    console.log("  validate                           check rules, manifest, outputs and Luau map");
    console.log("  link <id> rbxassetid://<ID>        record an uploaded Roblox image ID for an asset");
    console.log("  unlink <id>                        remove a linked ID (placeholder is used again)");
    console.log("  status                             show incoming, approved, processed assets and links");
    console.log("  preview <map-id>                   cut a sheet map into previews (contact sheet + 32/48/64 color comparison)");
    console.log("  extract <map-id> [item...]        cut sheet items into assets/incoming/ (waits for your approval)");
    console.log("  detect-sheet <png> [map-id]        find crops on a sheet from its alpha channel, write a draft sheet map");
    console.log("  self-test                          run the pipeline end-to-end in a temp folder");
    console.log("");
    console.log("Read assets/README.md for naming rules and step-by-step instructions.");
    if (command) process.exit(1);
}
