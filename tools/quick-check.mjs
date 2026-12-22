// Quick static checks: fast, no Roblox Studio needed.
// Usage: node tools/quick-check.mjs
// Checks:
//  1. Every file in the deploy manifest exists.
//  2. Every src/**/*.luau file is listed in the deploy manifest.
//  3. The test runner files reference only test modes known to RunTest.
//  4. No obvious secrets are tracked by git.
import { readFileSync, existsSync, readdirSync, statSync } from "node:fs";
import { execSync } from "node:child_process";
import { join, relative } from "node:path";
import { PROP_RECTS, CATEGORIES, SOFT_SPRITE_CATEGORIES, PALETTE_OPTIONS, SOFT_SPRITE_DEFAULTS, PIXEL_STUDS, LOBBY_ISLAND_HERO_IDS, LOBBY_ISLAND_DEFAULT_SCALE, LOBBY_ISLAND_HERO_SCALE } from "./assets/rules.mjs";
import { loadSheetMap, listSheetMaps } from "./assets/sheet.mjs";

const root = process.cwd();
let passed = 0;
const failures = [];
const check = (ok, message) => {
  if (ok) {
    passed++;
    console.log("ok   - " + message);
  } else {
    failures.push(message);
    console.log("FAIL - " + message);
  }
};

// ---- 1 & 2: deploy manifest coverage ----
const deploySource = readFileSync(join(root, "tools/deploy.mjs"), "utf8");
const manifestLocal = [...deploySource.matchAll(/local:\s*"([^"]+)"/g)].map((m) => m[1]);
check(manifestLocal.length > 0, "deploy manifest has entries (" + manifestLocal.length + ")");
for (const local of manifestLocal) {
  check(existsSync(join(root, local)), "manifest file exists: " + local);
}

const walk = (dir) =>
  readdirSync(dir).flatMap((name) => {
    const full = join(dir, name);
    return statSync(full).isDirectory() ? walk(full) : [relative(root, full).replace(/\\/g, "/")];
  });
const srcFiles = walk(join(root, "src")).filter((f) => f.endsWith(".luau"));
for (const file of srcFiles) {
  check(manifestLocal.includes(file), "src file is deployed: " + file);
}

// ---- 3: test mode names ----
const runTest = readFileSync(join(root, "src/tests/RunTest.server.luau"), "utf8");
const knownBlock = runTest.match(/KNOWN_MODES\s*=\s*\{([\s\S]*?)\}/);
const knownModes = knownBlock ? [...knownBlock[1].matchAll(/(PM_[A-Za-z]+)\s*=/g)].map((m) => m[1]) : [];
check(knownModes.length > 0, "RunTest lists known test modes (" + knownModes.join(", ") + ")");
const toolFiles = walk(join(root, "tools")).filter((f) => f.endsWith(".luau"));
for (const file of toolFiles) {
  const text = readFileSync(join(root, file), "utf8");
  for (const match of text.matchAll(/"test"\s*=\s*"(PM_[A-Za-z]+)"|test\s*=\s*"(PM_[A-Za-z]+)"/g)) {
    const mode = match[1] || match[2];
    check(knownModes.includes(mode), file + " uses a known test mode: " + mode);
  }
}

// ---- 4: secret scan of tracked files ----
const SECRET_RE = /(gho_[A-Za-z0-9]{20,}|ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY-----)/;
let tracked = [];
try {
  tracked = execSync("git ls-files", { cwd: root, encoding: "utf8" })
    .split(/\r?\n/)
    .filter((f) => f && !/\.(jpg|jpeg|png|rbxl|rbxlx)$/i.test(f));
} catch {
  // Not a git repo: skip the scan source list.
}
if (tracked.length > 0) {
  for (const file of tracked) {
    const full = join(root, file);
    if (!existsSync(full)) continue;
    const text = readFileSync(full, "utf8");
    if (SECRET_RE.test(text)) {
      check(false, "possible secret in tracked file: " + file);
    }
  }
  check(true, "secret scan found no keys in " + tracked.length + " tracked text files");
}

// ---- 4b: asset pipeline checks ----
try {
  const manifestPath = join(root, "assets/manifest.json");
  check(existsSync(manifestPath), "asset manifest exists");
  if (existsSync(manifestPath)) {
    let manifest = null;
    try {
      manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
    } catch {
      manifest = null;
    }
    check(!!manifest && typeof manifest.assets === "object", "asset manifest is valid JSON");
    if (manifest && manifest.assets) {
      const missing = [];
      for (const entry of Object.values(manifest.assets)) {
        if (!entry.processed) continue;
        for (const key of ["native", "roblox"]) {
          if (!existsSync(join(root, "assets", entry.processed[key]))) missing.push(entry.id + ":" + key);
        }
      }
      check(missing.length === 0, "processed asset files listed in the manifest exist" + (missing.length ? " (missing: " + missing.join(", ") + ")" : ""));
    }
  }
  const mapPath = join(root, "src/client/PixelWorldAssets.luau");
  check(existsSync(mapPath) && readFileSync(mapPath, "utf8").includes("GENERATED FILE"), "central asset map PixelWorldAssets.luau is generated and present");
  const artSource = readFileSync(join(root, "src/client/PixelWorldArt.luau"), "utf8");
  const drift = [];
  for (const [name, rect] of Object.entries(PROP_RECTS)) {
    const m = artSource.match(new RegExp(`${name}\\s*=\\s*\\{\\s*offset\\s*=\\s*Vector2\\.new\\(\\s*(\\d+)\\s*,\\s*(\\d+)\\s*\\),\\s*size\\s*=\\s*Vector2\\.new\\(\\s*(\\d+)\\s*,\\s*(\\d+)\\s*\\)`));
    if (!m || +m[1] !== rect.offset[0] || +m[2] !== rect.offset[1] || +m[3] !== rect.size[0] || +m[4] !== rect.size[1]) drift.push(name);
  }
  check(drift.length === 0, "asset rules PROP_RECTS match PixelWorldArt.PROP_RECTS" + (drift.length ? " (mismatch: " + drift.join(", ") + ")" : ""));
  // New soft sprite categories and their folders.
  const cats = ["foliage", "ground", "terrain", "structures"];
  const missingCats = cats.filter((c) => !CATEGORIES[c] || !SOFT_SPRITE_CATEGORIES.includes(c) || !existsSync(join(root, "assets", "incoming", CATEGORIES[c].folder)) || !existsSync(join(root, "assets", "approved", CATEGORIES[c].folder)));
  check(missingCats.length === 0, "new asset categories (foliage, ground, terrain, structures) and their folders exist" + (missingCats.length ? " (missing: " + missingCats.join(", ") + ")" : ""));
  check(PALETTE_OPTIONS.join(",") === "32,48,64", "palette conversion options are 32, 48 and 64 colors");
  // Approved soft-sprite conversion defaults (quality investigation, 2026-12-22):
  // area + unsharp -> gated shadow -> adaptive CIELAB palette 48 at 0.16 studs/px.
  check(SOFT_SPRITE_DEFAULTS.downscale === "area-sharp" && SOFT_SPRITE_DEFAULTS.sharpen === 0.9 && SOFT_SPRITE_DEFAULTS.sharpenThreshold === 3, "soft sprite defaults use area downscale + sharpen 0.9 (threshold 3)");
  check(SOFT_SPRITE_DEFAULTS.shadowMode === "gated" && SOFT_SPRITE_DEFAULTS.shadowTint === 0.55 && SOFT_SPRITE_DEFAULTS.shadowBands.join(",") === "0,48,96,144,192" && SOFT_SPRITE_DEFAULTS.shadowGap === 1, "soft sprite defaults use gated shadows (tint 0.55, bands 0/48/96/144/192, gap 1)");
  check(SOFT_SPRITE_DEFAULTS.paletteMethod === "adaptive" && SOFT_SPRITE_DEFAULTS.paletteColors === 48 && PIXEL_STUDS === 0.16, "soft sprite defaults use the adaptive palette with 48 colors at 0.16 studs/px");
  // Lobby island targets: 1.5x for every item, 2x for the hero items in rules.mjs.
  try {
    const lobbyLoaded = loadSheetMap(root, "lobby_island");
    const items = lobbyLoaded.map ? lobbyLoaded.map.items : [];
    const heroSet = new Set(LOBBY_ISLAND_HERO_IDS);
    const scaleBad = items.filter((it) => {
      const expected = heroSet.has(it.id) ? LOBBY_ISLAND_HERO_SCALE : LOBBY_ISLAND_DEFAULT_SCALE;
      return it.scale !== expected || (heroSet.has(it.id) && it.hero !== true) || (!heroSet.has(it.id) && it.hero === true);
    }).map((it) => it.id);
    check(items.length === 64 && scaleBad.length === 0, "lobby_island targets use 1.5x (2x for " + LOBBY_ISLAND_HERO_IDS.length + " hero items)" + (scaleBad.length ? " (bad: " + scaleBad.join(", ") + ")" : ""));
    const spot = { foliage_sakura_great: "160x160", foliage_sakura: "108x116", struct_fountain: "112x100", struct_arch: "60x80", struct_notice_board: "60x56", struct_crane: "60x80", ground_tile_grass: "72x36", ground_dock_set: "96x52", terrain_cliff_grass: "88x84" };
    const spotBad = Object.entries(spot).filter(([id, size]) => {
      const it = items.find((x) => x.id === id);
      return !it || it.target.join("x") !== size || it.crop[2] <= it.target[0] || it.crop[3] <= it.target[1];
    }).map(([id]) => id);
    check(spotBad.length === 0, "lobby_island hero/spot target sizes match the approved 1.5x/2x rule and stay below the source crops" + (spotBad.length ? " (bad: " + spotBad.join(", ") + ")" : ""));
    check(lobbyLoaded.map && lobbyLoaded.map.paletteColors === 48, "lobby_island sheet map uses palette 48");
  } catch (err) {
    check(false, "lobby_island target-size checks ran: " + err.message);
  }
  // Sheet maps (concept sheet crops) must be valid.
  const sheetMaps = listSheetMaps(root);
  const badMaps = [];
  for (const id of sheetMaps) {
    const loaded = loadSheetMap(root, id);
    if (loaded.problems.length > 0) badMaps.push(id + ": " + loaded.problems[0]);
  }
  check(sheetMaps.length > 0 && badMaps.length === 0, "sheet maps are valid (" + sheetMaps.join(", ") + ")" + (badMaps.length ? " (problems: " + badMaps.join("; ") + ")" : ""));
  const sheetLinks = [];
  for (const id of sheetMaps) {
    const loaded = loadSheetMap(root, id);
    if (loaded.img) sheetLinks.push(id);
  }
  check(sheetMaps.length > 0 && sheetLinks.length === sheetMaps.length, "sheet map source images exist and decode");
} catch (err) {
  check(false, "asset pipeline checks ran: " + err.message);
}

// ---- 5: git state (information only) ----
try {
  const dirty = execSync("git status --porcelain", { cwd: root, encoding: "utf8" }).trim();
  console.log(dirty ? "info - git working tree has uncommitted changes" : "info - git working tree is clean");
} catch {
  console.log("info - git status not available");
}

console.log(failures.length === 0 ? `PASS: ${passed} quick checks passed` : `FAIL: ${failures.length} of ${passed + failures.length} quick checks failed`);
process.exit(failures.length === 0 ? 0 : 1);
