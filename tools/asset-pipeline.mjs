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
//   node tools/asset-pipeline.mjs self-test            run an end-to-end test in a temp folder
import { existsSync, readFileSync, mkdtempSync, mkdirSync, writeFileSync, rmSync, readdirSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { encodePng, decodePng } from "./assets/png.mjs";
import { createImage, setPixel, getPixel } from "./assets/pixel.mjs";
import { CATEGORIES, FLOOR_ZONES, WALL_ZONES, PROP_RECTS, PROPS_ATLAS, ROBLOX_SCALE } from "./assets/rules.mjs";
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
    console.log("  self-test                          run the pipeline end-to-end in a temp folder");
    console.log("");
    console.log("Read assets/README.md for naming rules and step-by-step instructions.");
    if (command) process.exit(1);
}
