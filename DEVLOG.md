# PixelMystery - Development Log

Newest entries are at the top. Each entry says what changed, what was tested, the result, and decisions.

---

## 2026-12-23 (floating island lobby, Phase 4/5) - explorable island in the existing place, gameplay preserved

**Type:** new island environment in the SAME place/world (no new place, no cross-place
teleport), client renderer + shared layout + Edit builder, lobby-spawn integration, tests and
screenshots. The match map/rooms and all gameplay systems are unchanged.

### Built

- `src/shared/IslandLayout.luau` (new, deployed to PM_Shared): single source of truth for the
  island at world origin (0, 300, -850) - tile zones (priority-ordered), collision slabs,
  steps, perimeter blockers, water/waterfall rects, ~110 explicit prop placements and seeded
  scatter (deterministic, shared by builder and renderer). Geography follows
  `assets/reference/lobby_concept.jpg`: central round plaza + fountain + arches + notice
  board + purple tree; north-west pond terrace with great sakura on a mound, weeping cherries,
  two bridges and a stream; raised north-east plateau with dirt field; southern terrace +
  stream + bridges; east wooden dock with cranes/crates/barrels/rope fences; cliff faces,
  hanging vines and a jagged underside ring.
- `tools/build-island.luau` (new Edit builder): creates `Workspace.PM_Island` from the layout -
  29 walkable slabs, 11 stone steps, 23 invisible perimeter/cliff blockers, 47 prop colliders,
  plaza LobbySpawn, gentle fog (140-650). Re-running replaces PM_Island; PM_Map untouched.
  The place was saved to `PixelMystery.rbxl`, and the builder is committed so the island can
  be rebuilt on any machine (deploy `src/` first, then run the builder in Edit).
- `src/client/PixelIslandController.luau` (new, wired in ClientMain): client-only renderer.
  1,138 isometric ground-tile parts (linked sprites, SurfaceGui, per-row Y painter order),
  194 prop billboards (AlwaysOnTop=false) using the uploaded `PixelWorldAssets.Sprites` IDs
  at 0.16 studs/px, 5 procedural water planes + 3 scrolling waterfalls + foam (no water
  sprites exist yet), 27 drifting procedural clouds and distant floating rocks. Missing
  sprites in the deployed map/module are skipped and counted (0 missing at runtime).
- `CharacterService.getLobbyCFrame` now prefers `PM_Island/LobbySpawn` (old PM_Map lobby is
  the fallback) and preserves spawn facing; a server fall-rescue in `setupCharacter` returns
  any island character that somehow falls below the island (near-island XZ only, arena-safe)
  to the lobby spawn. Round flow is otherwise untouched: Intermission/PostRound/spectators
  spawn on the island; RoleReveal teleports participants to the unchanged match arena.
- `tools/deploy.mjs`: manifest 22 -> 24 scripts (IslandLayout, PixelIslandController).
  `RunTest`: lobby assertions now measure distance to the active lobby spawn (island-aware).

### Tested (actual results)

- Solo Play: players spawn on the island plaza facing the fountain; client build attributes
  tiles=1138 props=194 waters=5 falls=3 clouds=27 missing=0; zero client script errors.
  Screenshots inspected: `island-plaza3.jpg`, `island-pond.jpg`, `island-plateau.jpg`,
  `island-plateauface2.jpg`, `island-dock.jpg`, `island-south2.jpg`, `island-overview.jpg`.
- Coverage audit (layout grid scan in Edit): **0 interior holes** in the walkable footprint.
- Walkability: a server bot using `Humanoid:MoveTo` got stuck twice (fountain collider rim;
  then at the pond terrace) - raycast probes showed no body-height obstacle at the second
  spot, i.e. a MoveTo pathfinding artifact. Re-tested with real keyboard input (MCP
  `user_keyboard_input`, WASD at the locked camera): full island route (plaza -> plateau
  steps -> pond terrace -> sakura mound bridge -> outlet bridge -> east path -> dock steps ->
  dock -> connector -> south terrace -> south bridge -> spawn) completed **28/30 legs clean**;
  the 2 failures are harness artifacts (plateau_down measured at the plateau edge before
  descending - the next leg proves the descent; south_west overshoot into a bush collider).
  One real bug found and fixed by this test: the dock-west blocker spanned the connector
  opening; the connector junction was widened (slab z to 50, blockers moved) and re-walked.
- Full regression `PM_Prototype` (3 clients): **PASS: 258 checks** with the island as lobby
  (first run failed 0-check timeout on one remaining hardcoded old-lobby assert at line 477;
  fixed all remaining `Z > 64` checks to island-aware `inLobby()` and re-ran green).
  `validate` OK; quick-check **PASS: 72** (2 new deployed files).
- PreloadAsync investigation (carried over): in fresh Play sessions the uploaded images again
  render visibly as ImageLabels/billboards everywhere on the island, while
  `ContentProvider:PreloadAsync` had reported Failure for all 64 back at link time. The
  sprites demonstrably load and render in our ImageLabel use; the preload status remains
  unexplained and is recorded here rather than hidden.

### Known limits / missing artwork (unchanged `assets/MISSING_ASSETS.md` list)

- Water tiles, waterfall strips, fountain water frames, boats (sailboat/rowboat), well,
  island underside sprite, cloud-sea tile, dirt-plain tile, plaza mosaic, sakura sapling,
  bamboo, lantern glow: still no sprites. Water/waterfalls/clouds are procedural effects in
  the island style; boats and the well are omitted (dock ends in mooring posts/rope fence).
  Adding any of these later only needs the normal pipeline (scan/approve/process/upload/link)
  plus pointing the layout entry at the new id - no geometry rebuild logic changes.
- Island outline is rectilinear (rect/cylinder slabs + cliff billboards soften the rim)
  rather than the concept's organic silhouette; the south bridge deck/steps render bright.
- Dead-player overview camera still points at the match arena (pre-existing behaviour).

### Open issues / next

- Optional polish: generate the missing water/boat/well artwork (`assets/MISSING_ASSETS.md`
  prompts), widen/soften slab colours, organic rim tiles. Gameplay next steps remain weapon
  skins / character art per PROJECT_STATUS.

---

## 2026-12-22 (lobby island artwork, upload + link + deploy) - all 64 4x copies uploaded, linked and visually verified

**Type:** Roblox upload + asset linking + Studio deploy of the mapping module + targeted visual
verification + docs. No map build/replacement, no gameplay change, no place save/publish.
Phase 4/5 not started.

### Changed

- Uploaded all 64 4x copies from `assets/processed/roblox/` to Roblox via the Studio Assistant
  `upload_image` tool. That tool accepts only http(s) URLs (local paths are rejected with
  "Only http/https URLs are supported"), so the folder was served by a temporary local Node http
  server on 127.0.0.1 and the `<id>@4x.png` URLs were uploaded in batches (1 test + 4 chunks;
  server stopped afterwards). **Result: 64/64 uploaded, 0 failures** — every returned
  `rbxassetid://` was recorded in `assets/manifest.json` and in `IMPORT.md`.
- Linked every asset with the pipeline `link` step: all 64 manifest entries are `linked`, and
  the generated `src/client/PixelWorldAssets.luau` `Sprites` map has a real image ID for every
  entry (verified programmatically against the upload results, 0 mismatches).
- Deployed only the mapping module to Studio: `node tools/deploy.mjs PixelWorldAssets` ->
  `ALL_OK=true` (8108 chars). The place file itself was not saved or published; the commit
  includes the generated Luau map and manifest, not the binary place.

### Tested

- Upload: 64/64 `rbxassetid://` returned (1-file test first, then chunks of 16/16/16/15; no
  failures to report). Link verification: manifest and Luau map match the upload results for
  all 64 ids.
- Targeted visual verification in a solo Play client (temporary check GUIs, discarded when Play
  stopped): the deployed `PixelWorldAssets` module read back `sprites=64 mismatches=0` against
  the expected ID table; 16 sampled assets rendered correctly as `ImageLabel`s covering heroes
  (great sakura, fountain, arch, crane), tiles (grass, stone, rim), terrain (cliff, floating
  cliff, pebbles) and small items (vine garland, pink flowers, bench, lantern, notice board,
  signpost) — screenshots `tools/captures/upload-check.jpg` and `upload-check2.jpg`, inspected.
  Honest caveat: `ContentProvider:PreloadAsync` reported `Enum.AssetFetchStatus.Failure` for all
  64 in that session, while the same IDs visibly rendered as ImageLabels moments later; the
  visual rendering is the evidence for our ImageLabel use, and the preload result is recorded
  here rather than hidden.
- `node tools/asset-pipeline.mjs validate`: OK. `node tools/quick-check.mjs`: **PASS: 68 checks**.
- NOT done: rendering island sprites in the world (game code does not use `Sprites` yet -
  Phase 4/5), saving/publishing the place, any map or gameplay change.

### Open issues / next

- Waiting for the user: approve starting Phase 4 (isometric renderer/layout) and Phase 5 (island
  map), which will consume `PixelWorldAssets.Sprites`. Individual assets stay replaceable:
  replace the approved source, reprocess, re-upload that one file, `link` the new ID.

---

## 2026-12-22 (lobby island artwork, approval + processing) - all 64 extracted assets approved and processed

**Type:** asset approval + pipeline processing + docs. Original sheet/reference art untouched
(SHA-256 verified). No upload to Roblox, no `link`, no Studio deploy/Play, no map/gameplay change.
Phase 4/5 not started.

### Changed

- Approved all 64 extracted crops by the user (`approve` moved PNG + sidecar from
  `assets/incoming/<category>/` to `assets/approved/<category>/`): foliage 23, ground 18,
  terrain 10, structures 13. Extraction itself was verified pixel-identical to the sheet crops
  before approval.
- `node tools/asset-pipeline.mjs process` processed all 64 with the approved settings from the
  sidecars (sheet-map targets: 1.5x general, 2x for 18 heroes; area+unsharp 0.9, gated shadow,
  adaptive CIELAB palette 48, 0.16 studs/px). Outputs: 1x natives in
  `assets/processed/{foliage,ground,terrain,structures}/`, 4x Roblox upload copies + `IMPORT.md`
  in git-ignored `assets/processed/roblox/`, 64 entries in `assets/manifest.json` (source hash,
  method `area-sharp0.9-fit/fill+gated-shadow+adaptive48`, palette/sharpen/shadow stats), and
  the generated `src/client/PixelWorldAssets.luau` `Sprites` map (64 entries, image nil).
  The 64 generic "not an integer multiple" warnings are expected for soft painted sources
  (area-fit is intentional). Approved sources remain in `assets/approved/` for later
  replacement/reprocessing.
- Docs: `PROJECT_STATUS.md` (processed state, art not-yet-integrated note) and
  `assets/README.md` (lobby assets processed, upload pending approval).

### Tested

- Processing run: `Processed this run: 64`, no problems. Verification script over the manifest
  and outputs (0 problems): every entry's `pixelSize` matches the sheet-map target
  (18 heroes at 2x, 46 at 1.5x), native size == target, Roblox copy == exactly 4x, native
  colour count <= 48 and equals the manifest `colorsAfter`, method/palette/sharpen/shadow fields
  correct, source SHA-256 matches the approved file, nothing linked (`robloxAssetId` null).
  Final contact sheet of the processed natives:
  `assets/previews/lobby_island/processed-final-contact-48.png` (git-ignored), inspected.
- `node tools/asset-pipeline.mjs validate`: OK ("no problems found").
  `node tools/quick-check.mjs`: **PASS: 68 checks**.
- Originals unchanged: reference sheet and incoming original both
  `7FCABCBD...667DC7`, concept `E6577F20...ADA2`.
- NOT run: Roblox upload, `link`, Studio deploy/Play or render with linked images (per
  instructions; waiting for upload approval).

### Open issues / next

- Waiting for the user to approve uploading the 4x copies in `assets/processed/roblox/`
  (listed in `IMPORT.md`). Then: upload -> `link` each id -> deploy -> Studio verification ->
  Phase 4/5 still require explicit approval.

---

## 2026-12-22 (lobby island artwork, quality integration) - approved chain in the pipeline, 1.5x/2x targets, new previews

**Type:** reusable pipeline integration + sheet-map targets + tests + docs only. No lobby asset
was extracted, approved, processed, uploaded or linked. No Studio, map, gameplay or `src/` game
logic change. Original artwork untouched (SHA-256 verified before/after).

### Approved by the user

- Target sizes: **1.5x Phase 1 targets for all 64 items; 2x for hero items**.
- Palette: **adaptive 48 colors**. Pixel density stays **0.16 studs/px**.
- Chain: **area downscale + unsharp 0.9 -> gated shadow -> adaptive CIELAB palette**.

### Changed

- `tools/assets/pixel.mjs`: production `sharpenImage` / `resizeAreaSharp`;
  `prepareSpriteArea` applies the unsharp step (`area-sharp0.9-fit`/`-fill` method tags);
  `processAlphaGated` (only dark semi pixels with no opaque pixel within gap 1 are shadow;
  tint 0.55; bands 0/48/96/144/192) and `processAlpha` mode `gated`;
  `srgbToLab`, `buildPaletteAdaptive` (CIELAB k-means seeded from median cut, weightGamma 0.75)
  and `quantizeColorsLab`; `quantizeColors` accepts `{ paletteMethod }`. Old `smart` shadow and
  median-cut palette remain as per-asset fallbacks.
- `tools/assets/rules.mjs`: `SOFT_SPRITE_DEFAULTS` now area-sharp / sharpen 0.9 (threshold 3) /
  gated / adaptive 48; `LOBBY_ISLAND_HERO_IDS` (18 heroes) and scale constants.
- `tools/assets/sheet.mjs`: `convertSheetItem` uses the approved chain (method recorded);
  validation for `gated`, `paletteMethod`, `sharpen`, `scale`, `hero`; preview report/index record
  the conversion; `extract` sidecars carry the full approved chain.
- `tools/assets/pipeline.mjs`: soft-sprite processing applies sharpen + gated + adaptive by
  default; sidecar validation for the new fields; manifest records `paletteMethod`, `sharpen`,
  `sharpenThreshold` and shadow stats.
- `tools/assets/lab.mjs`: sharpen/gated/adaptive implementations now delegate to `pixel.mjs`
  (experiment downscalers and metrics unchanged). `tools/asset-quality-lab.mjs` divides sheet-map
  targets back to Phase 1 targets so the archived measurements stay reproducible.
- `assets/sheetmaps/lobby_island.json`: every target updated to `round(Phase1 * scale)`
  (crop boxes unchanged); 18 heroes at 2x: `foliage_sakura_great` 160x160, `foliage_sakura`
  108x116, `foliage_cherry_weeping` 80x96, `foliage_tree_purple` 88x104, `foliage_tree_green`
  64x88, `struct_fountain` 112x100, `struct_arch` 60x80, `struct_bridge` 96x64,
  `struct_notice_board` 60x56, `struct_crane` 60x80, `terrain_cliff_grass` 88x84,
  `terrain_cliff_corner`/`terrain_cliff_path` 88x72, `terrain_cliff_float_vines`/
  `terrain_cliff_float_dark` 100x72, `terrain_rock_big` 72x60, `ground_dock_set` 96x52,
  `ground_platform_wood` 64x44. All other 46 items at 1.5x (e.g. grass tile 72x36, bench 42x39).
- `tools/quick-check.mjs` (+6 checks, 62 -> 68): approved defaults and lobby 1.5x/2x targets
  (incl. spot sizes and source-crop headroom) are enforced.
- `tools/asset-pipeline.mjs` self-test (+17 checks, 102 -> 119): unsharp flat/edge/transparent,
  area+unsharp sizing, gated shadow tint/bands/edge-hardening/stats, adaptive palette limits,
  `convertSheetItem` chain, default pipeline processing, preview conversion record, extract
  sidecar and approved-crop processing with the new chain. Old smart/median checks kept.
- Docs: `AGENTS.md`, `README.md`, `TESTING.md`, `assets/README.md`,
  `assets/QUALITY_INVESTIGATION.md`, `PROJECT_STATUS.md` updated.

### Tested

- `node tools/asset-pipeline.mjs self-test`: **PASS: 119 checks** (temp folder).
- `node tools/quick-check.mjs`: **PASS: 68 checks**. `node tools/asset-pipeline.mjs validate`: OK.
- `node tools/asset-pipeline.mjs preview lobby_island --chosen 48`: regenerated
  `assets/previews/lobby_island/` (git-ignored): `contact-sheet.png`, `contact-48-colors.png`,
  `contact-32-colors.png`, `contact-64-colors.png`, `compare-detail.png`, `index.md`,
  `report.json`. Verified from the report: 64 items, 18 heroes + 46 at 1.5x, every item within
  its palette limit at 32/48/64, gated shadow pixels kept (2,716 total). Inspected
  `contact-48-colors.png` and `compare-detail.png`: heroes are large/crisp, thin vine/rope/lantern
  features survive.
- Originals unchanged: `assets/reference/lobby_environment_sheet.png` and
  `assets/incoming/lobby/lobby_environment_sheet.png.png` SHA-256
  `7FCABCBD...667DC7` and concept `E6577F20...ADA2` before and after (also asserted by the
  self-test for its synthetic sheet). `git status` shows no changes under
  `assets/incoming/`, `assets/approved/` or `assets/processed/`.
- NOT run: extract, approve, process, upload, link, Studio deploy/Play (per instructions).

### Open issues / next

- Waiting for the user to review the new previews in `assets/previews/lobby_island/`
  (`contact-48-colors.png` + `compare-detail.png`) and approve/be heard on any target or hero
  adjustments. Only then: `extract lobby_island` -> user `approve` -> `process` -> upload ->
  `link` -> Studio check. Phase 4/5 still not started.

---

## 2026-12-22 (lobby island artwork, quality investigation) - why the previews look soft, and a better conversion

**Type:** investigation + lab tooling + docs only. Pipeline defaults, sheet map, map, gameplay,
`src/` and originals are unchanged. No artwork was approved, extracted, processed, uploaded or
linked.

### Found

- The user rejected the Phase 1 previews as lower quality than the sheet. Investigation compared
  every converted item with the original at the **same display size** (not original enlarged
  against a smaller crop), with mean CIELAB delta-E and RGB RMSE over all 64 items.
- **Target size is the largest loss**: area downscale only = 9.17 delta-E / 22.0 RMSE. The crops
  are 4x-9x larger than the targets (great sakura 471 px -> 80 px). At 1x the art is soft and thin
  features break (vine garland almost gone, rope fence rope breaks, lantern arms vanish).
- **Old smart shadow is the second loss (+2.9 delta-E)**: it marked 9696 pixels as shadow, most of
  them dark anti-aliased edges. It tinted tree/cliff edges purple and snapped alpha to two levels.
- **Palette reduction is minor (+0.19 delta-E)**: adaptive k-means beats median cut (8.00 vs 8.13
  delta-E at 2x). 64 colors is not visibly better than 48 (8.00 -> 7.97); 32 is slightly flatter.
- **Downscale methods (1x)**: area = clean but blurry; nearest = noisy/jagged; dominant = sharp
  but speckled; medoid = soft; area + unsharp 0.9 = best balance (crisp edges, clean flats).
- **Candidate chain**: area downscale -> unsharp 0.9 (threshold 3) -> gated shadow (only dark semi
  pixels with no opaque pixel within 1 px; tint 0.55; bands 0/48/96/144/192) -> adaptive CIELAB
  k-means palette 48. Keeps real shadows (896 shadow px, 55/64 items) without purple edge fringes.
- **Resolution with candidate** (mean delta-E): 1x 9.75, 1.25x 8.87, 1.5x 8.57, 2x 8.00; current
  pipeline 12.23. Visual: 1.5x is clearly cleaner, 2x is best for fountain, notice board, crane,
  bench, arch and great sakura.
- **Recommendation**: keep 0.16 studs/px; use 1.5x targets for all 64 items (great sakura
  120x120, fountain 84x75, arch 45x60, notice board 45x42, grass tile 72x36); optional 2x for hero
  items; palette 48. World sizes grow 1.5x (great sakura 12.8 -> 19.2 studs; character is 5.1
  studs); the island layout is not built yet, so this can be used directly. Keeping the old world
  size would need 0.107 studs/px and is not recommended because pixels would be smaller than
  character pixels. Full numbers and tables: `assets/QUALITY_INVESTIGATION.md`.

### Changed

- `tools/assets/lab.mjs` (new): alternative downscalers, sharpen, gated shadow, adaptive palette,
  `convertLab`, source-referenced metrics, comparison renderers.
- `tools/asset-quality-lab.mjs` (new): read-only lab CLI (`stats`, `stats2`, `compare`, `closeups`,
  `methods`, `candidates`, `sheets`, `deliver`); writes only to git-ignored
  `assets/previews/lobby_island/lab/`.
- `assets/QUALITY_INVESTIGATION.md` (new): findings, measurement tables, recommendation and image
  list.
- `assets/README.md`, `PROJECT_STATUS.md`: link to the investigation and state that pipeline
  defaults are unchanged until the user decides.
- Deliverable previews (git-ignored): `main-*.png` (original vs current 1x vs improved 1.5x vs 2x),
  `compare-downscale-methods.png`, `compare-palette-2x.png`, `compare-shadow-gated.png`,
  `scale-impact.png`, `candidate-contact-1.5x.png`, `candidate-contact-2x.png`,
  `stats-candidates.json`.

### Tested

- `node tools/asset-quality-lab.mjs stats`, `stats2`, `sheets`, `deliver` ran successfully; all 64
  items processed in memory. Inspected the main comparisons, downscale methods, palette, shadow
  and scale images. Source sheet, sheet map and pipeline files are unchanged.
- `node tools/asset-pipeline.mjs self-test`: 102 checks pass (temp folder; pipeline untouched).
- NOT run: extract, approve, process, upload, link, Studio deploy/Play (nothing was approved).

### Open issues / next

- Waiting for the user to choose target sizes (1.5x / 2x / per-item) and palette (48 recommended),
  and to approve integrating the candidate chain into the pipeline. Then: update `sheet.mjs` /
  `pixel.mjs` / pipeline options, add tests, update `lobby_island.json` targets and palette, rerun
  previews, get asset approval, then extract/process/upload/link. Phase 4/5 still not started.

---

## 2026-12-22 (lobby island artwork, Phase 1) - pipeline extensions for the island sheet

**Type:** tooling + docs only. No map, gameplay, `src/` game logic, Milestone 4/5 or Phase 4/5
changes. No artwork was approved, processed, uploaded or linked.

### Changed

- `tools/assets/rules.mjs`: new categories `foliage` (`foliage_`), `ground` (`ground_`), `terrain`
  (`terrain_`), `structures` (`struct_`); `SOFT_SPRITE_CATEGORIES`, `PIXEL_STUDS = 0.16`,
  `PALETTE_OPTIONS = [32, 48, 64]`, `SOFT_SPRITE_DEFAULTS` (area downscale, smart shadow bands
  0/80/144/255, shadow tint, palette 48), `REFERENCE_FOLDER`, `SHEETMAP_FOLDER`, `PREVIEW_FOLDER`.
- `tools/assets/pixel.mjs`: `resizeArea` (premultiplied area-average downscale),
  `prepareSpriteArea` (`contain` / `fill`), `isShadowPixel`, `processAlpha` (`smart` / `keep` /
  `hard`), `buildPalette` (median cut), `quantizeColors`.
- `tools/assets/sheet.mjs` (new): `detectSheetItems` (alpha mask + dilation + connected areas, tight
  crops in reading order), `loadSheetMap` validation, `convertSheetItem`, `renderContactSheet`,
  `renderPaletteCompare`, `previewSheetMap`, `extractSheetItems`, `writeDraftSheetMap`.
- `tools/assets/pipeline.mjs`: soft sprite processing path in `processOne` (area fit -> smart alpha
  -> palette; records `paletteColors`, color and shadow stats in the manifest); `ensureFolders`
  adds the new folders (`reference/`, `sheetmaps/`, `previews/` with a `.gitignore`); generated
  Luau map adds `PixelWorldAssets.Sprites = { [id] = { image, category, width, height } }` with
  nil image until linked (old `Floors`/`Walls`/`PropsAtlas` entries unchanged). Old categories keep
  their nearest/hard-alpha behavior as fallback.
- `tools/asset-pipeline.mjs`: new commands `preview`, `extract`, `detect-sheet`; `validate` also
  checks sheet maps and new category folders; self-test 50 -> 102 checks.
- `tools/quick-check.mjs`: 58 -> 62 checks (new categories/folders, palette options, sheet maps
  valid, sheet sources decode).
- `assets/reference/`: copies of `lobby_concept.jpg` and `lobby_environment_sheet.png` (SHA-256
  equal to the originals in `assets/incoming/lobby/`; originals untouched).
- `assets/sheetmaps/lobby_island.json`: 64 named crops with category, crop box, target art size
  and notes. Auto-detection found 67 alpha areas; the 3 tiny pebble fragments merge into
  `terrain_pebbles`, leaving 64 usable items.
- `assets/MISSING_ASSETS.md`: missing-asset list with target sizes, usage and one Nano Banana
  prompt per asset (water tiles, waterfalls, fountain water frames, island underside, roots,
  cloud sea, boats, dock extras, dirt/kerb/mosaic/pond rim/well, extra foliage, glow, characters).
- `assets/README.md`, `README.md`, `AGENTS.md`, `TESTING.md`, `PROJECT_STATUS.md`: documented the
  soft sprite model, sheet maps, new commands and categories.

### Tested

- `node tools/asset-pipeline.mjs self-test`: **PASS: 102 checks** in a temp folder. New checks cover
  new-category names, missing `pixelSize`, smart/keep/hard alpha, shadow banding, 32/48/64
  quantization, area averaging, soft sprite processing (area-fit + smart shadow + palette32,
  target size, 4x copy, manifest, Luau `Sprites` entry, link), sheet map load/validation errors,
  `detect-sheet`, preview outputs (contact sheet, contact-32/48/64, detail compare, index, report),
  no change to the source sheet/manifest/approved files, `extract` to incoming only with sidecar,
  no overwrite, approve -> process of an extracted crop, and draft map writing.
- `node tools/asset-pipeline.mjs preview lobby_island`: wrote 7 files to
  `assets/previews/lobby_island/` (git-ignored). Inspected the contact sheet and the detail
  comparison: all 64 items are cut cleanly, shadows stay soft (banded alpha), 32/48/64 outputs
  contain at most 32/48/64 RGB colors.
- `node tools/asset-pipeline.mjs validate`: OK. `node tools/quick-check.mjs`: **PASS: 62 checks**.
- NOT run: Studio deploy, live Play, or any check with processed/linked artwork (nothing was
  extracted, approved or processed; the generated Luau map only gained an empty `Sprites` table).
- NOT changed: map, gameplay, `PixelWorldArt`/`PixelWorldController`, placeholders.

### Decisions

- Pixel density stays 0.16 studs per art pixel; target sizes are explicit per asset (for example
  big sakura 80x80, fountain 56x50, isometric grass tile 48x24, arch 30x40, character reference
  24x32), never an automatic fixed divisor.
- Soft shadows are kept for all four sprite categories (`shadowMode: smart`): dark
  semi-transparent pixels become tinted pixels with banded alpha; light semi-transparent pixels
  are thresholded. `hard` and `keep` remain available per asset.
- Palette is not final. Previews use 32, 48 and 64 colors; 48 is the candidate default.
- Approval flow is unchanged: `extract` only writes `assets/incoming/`; the user must still run
  `approve` (or move files) before `process`.
- Floating lobby island and playable maps are separate environments. Separate lobby/match Roblox
  places with teleportation are planned later, not implemented. Existing map and role rooms stay.

### Open issues / next

- User reviews `assets/previews/lobby_island/contact-sheet.png` and `compare-detail.png` and picks
  a palette (32/48/64). Then: `extract lobby_island`, `approve`, `process`, upload 4x copies,
  `link`, deploy, verify in Studio.
- Phase 4 (isometric renderer/layout module) and Phase 5 (island map) wait for explicit approval.

---

## 2026-12-22 (artwork pipeline session) - free, approval-gated asset pipeline

**Type:** tooling + central asset mapping. No gameplay, map or Milestone 4 changes. No final
artwork was generated by the agent.

### Changed

- New folder structure under `assets/`: `incoming/{floors,architecture,props,characters,weapons,ui}`,
  `approved/...`, `processed/{tiles,props,characters,weapons,ui,roblox}`. `.gitkeep` files keep
  empty folders; `processed/roblox/` upload copies are git-ignored (generated).
- New `tools/assets/png.mjs`: zero-dependency PNG decoder/encoder using Node `zlib` (RGB, RGBA,
  gray, gray-alpha, palette; non-interlaced; clear error for interlaced).
- New `tools/assets/pixel.mjs`: nearest-neighbor resize/scale, block sampling, hard alpha,
  crop-to-content, sprite fitting, color/alpha counting, blit.
- New `tools/assets/rules.mjs`: central rules (categories, target art sizes, Plaza/Lobby zones,
  `PROP_RECTS` mirroring `PixelWorldArt.PROP_RECTS`, 160x56 atlas, 4x Roblox scale).
- New `tools/assets/pipeline.mjs`: scan, approve (moves incoming -> approved, the only approval
  path), process approved only, validation, props atlas build (only when all six props exist),
  4x nearest-neighbor Roblox copies, `IMPORT.md`, manifest, `link`/`unlink`, generated Luau map.
- New `tools/asset-pipeline.mjs`: CLI (`init`, `scan`, `approve`, `process`, `validate`, `link`,
  `unlink`, `status`, `self-test`) and the temp-folder end-to-end self-test.
- New `src/client/PixelWorldAssets.luau` (generated): central mapping zone -> Roblox image ID,
  tile size and props atlas scale. Currently all IDs are nil (placeholders in use).
- `src/client/PixelWorldArt.luau`: requires `PixelWorldAssets`, copies linked IDs into
  `ExternalFloorTiles`/`ExternalWallTiles` (now `{ image, tilePx }`) and `ExternalPropsAtlas` +
  `ExternalPropsAtlasScale`. nil = code-generated placeholder (fallback unchanged).
- `src/client/PixelWorldController.luau`: uses the new external tile entries and scales
  `ImageRectOffset/ImageRectSize` by the atlas scale (uploaded atlas is 4x, rects stay 1x art px).
- `tools/deploy.mjs`: manifest 21 -> 22 scripts (`PixelWorldAssets`).
- `tools/quick-check.mjs`: added asset checks (manifest valid, processed files exist, generated map
  present, rules `PROP_RECTS` match `PixelWorldArt.PROP_RECTS`).
- New `assets/README.md`: exact submission guide (names, required files, export advice, optional
  sidecar metadata, props sheet option, step-by-step commands, fallback rules).
- Docs updated: `README.md`, `AGENTS.md`, `TESTING.md`, `PROJECT_STATUS.md`.

### Tested

- `node tools/asset-pipeline.mjs init`: created folders, initial `manifest.json`, `IMPORT.md`,
  `PixelWorldAssets.luau` (22 scripts in manifest).
- `node tools/asset-pipeline.mjs self-test`: **PASS: 50 asset pipeline self-test checks passed** in a
  temp folder with synthetic images: scan detects incoming; incoming never processed; unknown prop
  reported; approved floor/wall/prop/sheet processed; 16x16 tiles via exact nearest sampling;
  4x copies keep hard 4-pixel blocks; props 24x32 with transparency preserved and alpha hardened
  to 0/255; sheet cells cropped to Fountain 40x36 and Bench 40x22; atlas 160x56 built only when
  all props exist, sprites at expected offsets, 4x copy 640x224; manifest/IMPORT.md/Luau map;
  link/unknown/bad IDs; linked floor in map, unlinked zone stays nil; changed source resets the
  link; unlink returns to placeholder; prop layout matches the game file.
- `node tools/quick-check.mjs`: **PASS: 58 quick checks passed**.
- Studio check (existing Studio window + persistent MCP proxy, still open): `node tools/deploy.mjs
  PixelWorld` -> 3 scripts `OK`, `ALL_OK=true` (full manifest now 22 scripts). Restarted solo
  `PM_PixelChar` Play: `pixel-world-read.luau` (Client) showed `zones=Plaza,Lobby floors=2 walls=12
  props=21 replacedProps=5`, 21 prop billboards `alwaysOnTop=false`, 2 floor surfaces and 60 wall
  surfaces with Pixelated EditableImage content -> the new `PixelWorldAssets` module loads and the
  placeholder fallback still renders. Client log: `rawErrors=0 scriptErrors=0 -> NO_SCRIPT_ERRORS`.
- NOT run: live Play with real linked artwork. No real artwork exists yet, so the external image
  path (linked IDs, tiled external surface, 4x atlas rects) has not been seen in Studio.

### Decisions

- Approval is a folder move from `incoming/` to `approved/` (by `approve <file...>` or Explorer).
  The pipeline never approves or links anything by itself.
- 1x art-pixel PNGs are the repository source of truth; Roblox upload copies are 4x
  nearest-neighbor. The game applies the same 4x factor to atlas rects from the generated map.
- Recommended source export: 4x/8x nearest-neighbor (integer multiple of the art size). The
  pipeline samples exact block centers and preserves the layout; other sizes get crop + nearest-fit
  with a warning. Tiles must be square and seamless; props need a transparent background.
- Floors/walls link independently per zone. The props atlas is used only when all six props are
  approved (otherwise the placeholder props stay).
- File names and rules live in `tools/assets/rules.mjs`; the quick check fails if its `PROP_RECTS`
  and `PixelWorldArt.PROP_RECTS` drift apart.

### Open issues / next

- User generates and approves the first Plaza/Lobby floor, wall and prop images, then follows
  `assets/README.md`. After upload + link: deploy and verify in Studio, then check the external
  tile/atlas path visually.
- characters/weapons/ui folders are prepared and validated but not integrated into the game yet.
- Milestones 4 and 5 are still not started.

---

## 2026-12-22 (verification session) - Milestones 1-3 deployed and verified in Studio

**Status: VERIFIED IN STUDIO (solo live Play + 3-client automated run). No code fixes were needed.**
Milestones 4 and 5 were not started.

### Studio MCP blocker: cause and fix

- At session start no Roblox Studio process was running and `list_roblox_studios` returned
  `{"studios":[]}`.
- Studio logs (`%LOCALAPPDATA%\Roblox\logs`) showed
  `[DFLog::WebSocketTraceError] ws: N url: http://localhost:13469/studio error: HttpError: ConnectFail`
  every ~5 s. Studio is the client; the local MCP proxy `StudioMCP.exe` must listen on
  `127.0.0.1:13469`.
- `%LOCALAPPDATA%\Roblox\mcp.bat` starts `StudioMCP.exe` only for the short length of each tool call,
  so Studio's ~5 s poll missed it. That is why the earlier three Studio windows were never listed.
- Fix (no config or infrastructure change): start ONE persistent `StudioMCP.exe`
  (`%LOCALAPPDATA%\Roblox\Versions\version-f4c79f07a7ec40d0\StudioMCP.exe`) in the background, then
  launch ONE Studio window on `PixelMystery.rbxl`. `netstat` showed 13469 LISTENING and Studio
  connected in ~25 s (Edit mode). Keep the proxy running while Studio is open.

### Deployed

- `node tools/deploy.mjs`: Studio ID found; 21 scripts deployed; `ALL_OK=true`, every length matched.

### Verified in Studio

- Solo Play (`PM_PixelChar`):
  - `pixel-character-read.luau`: `gui=PM_PixelCharacter enabled=true size=6.4x6.4`, `skin=Default`,
    `sprite=ImageLabel ... size=(24,32) pixelated=Enum.ResamplerMode.Pixelated`,
    `spriteContent=...EditableImage`, `defaultParts=22 hidden=22 visible=[]`.
  - Movement with real keyboard input: W -> `direction=up anim=walk frame=4`, A -> `left`,
    S -> `down`, D -> `right`; release -> `anim=idle` and keeps the last facing.
  - Weapon: `One` while hidden -> unchanged; Q -> `weaponSprite=Knife weaponLabel=visible=true
    size=(10,14)` `attrWeapon=Knife attrEquipped=true`, hand anchor `pos=(0.425,0.425)` (right),
    `(0.350,0.425)` (left), `(0.575,0.425)` (down/up); `One` while equipped -> unchanged; Q again ->
    hidden. While equipped: `Char:Knife manualOnly=true`.
  - Hotbar: `backpackCoreGui=false hotbarGui=true`; `hotbarWeapon=KNIFE`, `hotbarEquipped=false`
    (HIDDEN) before Q, `true` (READY) after Q, EMPTY in PostRound. The screenshot shows the 3-slot bar
    with the Q badge.
  - Pixel world (`pixel-world-read.luau`): `zones=Plaza,Lobby floors=2 walls=12 props=21
    replacedProps=5`; `floorSurfaces=2 wallSurfaces=60`; floor sample `canvas=(300,125)
    pixelated=Enum.ResamplerMode.Pixelated ... EditableImage`; wall sample `canvas=(63,56) ...
    Pixelated ... EditableImage`; 21 prop billboards, `alwaysOnTop=false`.
  - Occlusion settings: character billboard and prop billboards both `AlwaysOnTop=false
    LightInfluence=0`.
  - Logs: Client `rawErrors=0 scriptErrors=0 -> NO_SCRIPT_ERRORS`; Server `rawErrors=0
    scriptErrors=0 -> NO_SCRIPT_ERRORS`. Studio `get_console_output` showed only the known `ContentId`
    noise and the test print; the Studio log has no warnings/errors from project scripts.
  - Screenshots inspected: `pixel-char-idle.jpg` (chibi on the styled plaza, no 3D avatar),
    `pixel-char-knife.jpg` (Knife in hand, READY hotbar, "Knife equipped. Q hides it.").
- Multiplayer (3 simulated clients, `PM_Prototype`):
  - `PASS: 258 checks passed` on all three runs this session (combat rules, hidden/equipped weapon,
    Q equip, knife kill, gun shot, role flow, join/leave, server log no script errors).
  - Client view (Player1): `otherPlayers=2 [Player2: dir=down anim=idle frame=1 weapon=none
    enabled=true; Player3: dir=down anim=idle frame=1 weapon=none enabled=true]`; own billboard also
    present; hotbar active, `backpackCoreGui=false`, `hotbarWeapon=none` in intermission.
  - Screenshot `pixel-multiplayer-intermission.jpg` shows two pixel characters together in the styled
    lobby.

### Not verified yet

- Another player's EQUIPPED weapon sprite on a remote client: the equip windows in `PM_Prototype` are
  1-3 s and the Client view was not in focus during them. The remote path uses the same
  `updateWeaponSprite` function verified for the local player; remote billboards and replicated
  attributes were observed (`weapon=none` while hidden).
- Wall occlusion was verified by billboard settings (`AlwaysOnTop=false`) and by screenshots, not by
  an isolated behind-a-wall capture.
- Animation smoothness (frame changes were observed, not motion).
- MCP focus caveat: `execute_luau` works only on the focused view. During playtests the Server view
  sometimes stayed focused for 30-50 s before Client, and Client calls failed with `Target is not
  reachable` while the clients loaded; retry after focus switches.

### Next

- Real artwork for world tiles/props, then extend `ZONES`; optional targeted check of the remote
  equipped weapon sprite. MCP access needs the persistent `StudioMCP.exe` (see TESTING.md).

---

## 2026-12-22 (later session) - Milestones 1-3 code: characters for all players, pixel world pass, custom hotbar

**Status: CODE WRITTEN, NOT VERIFIED IN STUDIO at the time; verified in the next session above.** Studio MCP returned `No Studio instance found`
(three Roblox Studio processes were open on the place but not reachable by the MCP launcher), so no
deploy, live Play, or multiplayer test ran. Only `node tools/quick-check.mjs` ran: `PASS: 51 quick
checks passed` (manifest + secret scan). Treat the list below as implemented-but-unverified.

### Milestone 1 - pixel characters in normal play (all players)

- `src/client/PixelCharacterController.luau` rewritten: per-character records for EVERY player
  (`Players:GetPlayers`/`PlayerAdded`/`CharacterAdded`/`CharacterRemoving`/`PlayerRemoving`), one
  RenderStepped pass that faces each sprite from that character's `Humanoid.MoveDirection` relative
  to the local camera, 2-frame idle + 4-frame walk, walk keeps playing when blocked. Own and other
  players' default parts/accessories/Tools are hidden locally; local nametag/health bar off. Weapon
  sprite reads `PM_Weapon`/`PM_WeaponEquipped` per character (works for other players). Died hides
  the billboard; character removal cleans up.
- Layer is ON by default (`PM_PixelCharacterPrototype` is now only an opt-out when set to `false`).
- `PixelArtData.luau`: `PIXEL_STUDS` 0.2 -> 0.16 (character about 5.1 studs tall),
  `STAGE_OFFSET_STUDS = (0, -0.45, 0)` so boots sit on the floor. Billboard `AlwaysOnTop = false`
  (depth/occlusion kept).
- `RunTest.server.luau`: `PM_PixelChar` comment updated (fast solo setup; still sets the flag true).
- `tools/pixel-character-read.luau`: now also prints `otherPlayers=[...]` billboard state and
  `backpackCoreGui` / `hotbarGui` / `hotbarWeapon` / `hotbarEquipped`.

### Milestone 2 - pixel-art world first pass (plaza + lobby)

- New `src/client/PixelWorldArt.luau`: code-generated placeholder pixel art at the same pixel
  density as characters (0.16 studs/px): flagstone floor with a mosaic compass medallion (plaza),
  marble checker floor (lobby), brick/plaster wall textures with cap and base trim, stone wall cap,
  and a prop sprite sheet (`PROP_RECTS`): Fountain, Column, Plant, Lantern, Bench, Banner.
  External-art hooks: `ExternalFloorTiles`, `ExternalWallTiles`, `ExternalPropsAtlas` (nil now).
- New `src/client/PixelWorldController.luau`: client-only visual pass over the existing map parts
  (no collision/map change): SurfaceGui + Pixelated ImageLabel + EditableImage on floor tops, wall
  front/back/side faces and wall tops (textures cached per kind+size); 2.5D BillboardGui prop
  sprites with `AlwaysOnTop = false`. Plaza cylinders and the pedestal are hidden locally and
  replaced by Column/Fountain sprites; plants, benches and lanterns added. Lobby gets floor, walls
  and a few plants/lanterns. Other rooms are untouched placeholder blocks.
- New `tools/pixel-world-read.luau` for live inspection.
- Honest note: the code-generated tiles/sprites are a rendering proof and placeholder, NOT final
  art. Real pixel art from Google Flow / Nano Banana is still needed (see README "2.5D pixel-art
  world" and the header of `PixelWorldArt.luau` for the required tiles/prop sheet layout).

### Milestone 3 - custom hotbar

- New `src/client/HotbarController.luau`: disables the Backpack CoreGui
  (`StarterGui:SetCoreGuiEnabled(..., false)`), draws a minimal 3-slot hotbar at the bottom
  (slot 1 = weapon slot: name, READY/HIDDEN, Gun ammo; Q badge) and exposes
  `HotbarController.setSlot(index, data)` as the inventory foundation. Attributes
  `PM_HotbarWeapon`/`PM_HotbarEquipped` for tests.
- `src/server/WeaponService.luau`: Knife and Gun Tools set `ManualActivationOnly = true` (number
  keys 1-9 cannot equip tools; server/script equip still works). Q stays the only control;
  weapon ownership, equip state, cooldown and combat rules are unchanged.
- `src/client/ClientMain.client.luau` wires `HotbarController` and `PixelWorldController`.
- `tools/deploy.mjs`: manifest 18 -> 21 scripts (HotbarController, PixelWorldArt,
  PixelWorldController).

### Tested

- `node tools/quick-check.mjs`: PASS: 51 quick checks passed.
- Nothing else. No Studio deploy, no Play session, no multiplayer run, no screenshots. The visual
  result, the multi-player sprite layer, weapon sprite on other players, occlusion, hotbar hiding
  and number-key blocking are all UNVERIFIED.

### Open issues / next (handoff)

- Open Roblox Studio on `PixelMystery.rbxl` with the Studio MCP server reachable, then:
  `node tools/deploy.mjs` -> `ALL_OK=true`; run `PM_PixelChar` and read with
  `pixel-character-read.luau` + `pixel-world-read.luau` + `capture.mjs` screenshots; run
  `PM_Prototype` to check other players' sprites and number-key blocking; then `PM_Overlay` if HUD
  changed. Fix any Luau/runtime errors found (code was not compiled in Studio yet).
- World pass is only plaza + lobby and uses placeholder art. Next: request real artwork.
- Three Roblox Studio processes were started by the launch attempts and are still open; the MCP
  launcher did not see them.

---

## 2026-12-22 - 2.5D pixel-art character system: architecture and first prototype (one character)

**Type:** technical prototype (client presentation only). Server/gameplay unchanged; prototype OFF
in normal play.

### Investigated first

- Camera (`CameraController`): scriptable top-down camera, fixed offset `(0, 34, 18)` from the root,
  so screen right is camera `RightVector` (+X) and screen up is camera `LookVector` projected on the
  ground (-Z). No camera change was needed for sprites.
- Movement/character (`CharacterService`): default Roblox character via `LoadCharacter`,
  `WalkSpeed 18`, no jump; `Humanoid.MoveDirection` is reliable for facing/animation, including when
  blocked by a wall.
- Input/tools (`InputController`, `WeaponService`, `CombatService`): Q/attack/Tools live on the real
  character and root; nothing depends on how the character looks.

### Decisions (architecture)

- **Keep the real character as an invisible gameplay proxy.** Movement, collision, health, hit
  detection, camera and Tools stay on the Roblox character. The visual layer is client-only and can
  be removed/turned off without changing rules.
- **Render 2D pixel art with a BillboardGui + `Pixelated` ImageLabel.** The atlas is an
  `EditableImage` made at runtime (`AssetService:CreateEditableImage` + `WritePixelsBuffer`,
  `ImageLabel.ImageContent = Content.fromObject(...)`). This keeps art original and $0 (no uploads).
  The billboard is sized in world studs (40x40 art pixel stage x 0.2 studs) and parented to the root.
- **Original code-generated art (`PixelArtData.luau`).** One 24x32 chibi character (blue hair, red
  scarf, cream coat, blue pants) with 4 facings (down/up/left/right; right mirrors left) and 8 tracks
  in a 96x256 atlas: idle 2 frames, walk 4 frames. Automatic dark pixel outline. Weapon atlas 32x16:
  Knife 10x14 and Gun 18x12, separate from the character.
- **Direction/animation:** `Humanoid.MoveDirection` -> camera-relative screen direction; walk while
  moving (4-frame cycle, 0.12 s per frame), idle otherwise (2 frames, 0.7 s). Idle keeps last facing.
- **Weapon attachment:** separate `ImageLabel` at per-facing hand anchors (`HAND_ANCHORS - grip`).
  Visibility follows the replicated character attributes `PM_Weapon` / `PM_WeaponEquipped` (set by
  the server on the character Model), so Q equip/hide never redraws the character. The default 3D
  Tools are hidden locally.
- **Skins:** palette-only overrides in `PixelArtData.Skins` (`Default`, `Moonlight`); all skins share
  the frames and anchors.
- **Gated prototype:** turns on only when the server sets
  `ReplicatedStorage.PM_PixelCharacterPrototype = true` (RunTest mode `PM_PixelChar`). Normal play is
  unchanged. No server gameplay code changed for this part.

### Changed

- New `src/client/PixelArtData.luau`: pixel art generator, atlases, palette/skins, hand anchors,
  weapon sprite metadata, tuning values.
- New `src/client/PixelCharacterController.luau`: billboard, EditableImage setup, hiding default
  parts/Tools locally, movement/facing/animation state machine, weapon sprite placement from
  attributes, skin selection from `ReplicatedStorage.PM_PixelCharacterSkin` (default `Default`).
- `src/client/ClientMain.client.luau`: calls `PixelCharacterController.init()`.
- `src/tests/RunTest.server.luau`: added test mode `PM_PixelChar` (sets the flag; solo Killer, short
  reveal/prep, 300 s round). No existing test changed.
- `tools/deploy.mjs`: manifest now 19 scripts.
- New tools: `tools/run-play-pixelchar.luau`, `tools/pixel-character-read.luau`.
- Reference captures: `tools/captures/pixel-char-idle.jpg`, `tools/captures/pixel-char-weapon.jpg`.
- Docs updated: `README.md`, `AGENTS.md`, `PROJECT_STATUS.md`, `TESTING.md`.
- `PixelMystery.rbxl`: saved after the prototype verified.

### Tested (live solo Play, Client DataModel via Studio MCP)

- `node tools/quick-check.mjs`: `PASS: 45 quick checks passed`.
- `node tools/deploy.mjs`: all 19 scripts `OK`, `ALL_OK=true`.
- `PM_PixelChar` live: `PM_PixelCharacter` billboard size 8x8 with `ImageLabel` content
  `EditableImage`, `ResampleMode=Pixelated`, 22/22 default character parts hidden; idle frame cycle
  observed (frame 1/2); holding W/A/S/D moved the character and set `direction` up/left/down/right
  with `anim=walk` and changing frames (offsets (24,0)/(72,0)/... , row per facing); after release
  `anim=idle` with the last direction kept.
- Live Q in Round (weapons start hidden): first Q -> `weaponSprite=Knife`, `weaponLabel.visible=true`,
  rect (10,14), attributes `PM_Weapon=Knife`, `PM_WeaponEquipped=true`; second Q -> hidden again.
  Weapon label position followed each facing (down/up 0.575,0.425; right 0.425,0.425; left
  0.350,0.425). Knife sprite visually checked in the `up` facing screenshot (crop inspected).
- Client log during `PM_PixelChar`: `rawErrors=2 scriptErrors=0 -> NO_SCRIPT_ERRORS`.
- Normal mode check (`PM_Visual`, flag off): `PM_PixelCharacter billboard: NOT FOUND` and
  `scriptErrors=0 -> NO_SCRIPT_ERRORS`; the default game is unaffected.
- Art data check in Edit DataModel: character atlas 96x256 (4x8 cells), weapon atlas 32x16, 4 dirs x 2
  anims, 2 idle + 4 walk frames; `Default` vs `Moonlight` atlases have identical rects and 20,574
  palette bytes different.

### Open issues / next (handoff)

- Only one character and placeholder code-generated art. Final art direction, attack/death/hit
  animations and the Gun sprite placement in every facing are not done/verified.
- Multi-client visual verification of the sprite layer (all clients see sprites, depth/occlusion
  with walls, performance) is not done; only solo live Play was tested.
- The prototype is intentionally behind `ReplicatedStorage.PM_PixelCharacterPrototype`; normal play
  still uses the default character until the visual layer is finished and enabled.
- Recommended next task: extend the prototype (final original character frames, attack/death
  animations, Gun anchor check, GameTest coverage with 3 clients), then the map/lobby art pass.

---

## 2026-12-22 - Round sequence: private role roulette, 10 s preparation, hidden weapon start

**Type:** gameplay flow + client presentation. Server-authoritative roles unchanged.

### Changed

- `src/shared/Config.luau`: added `Config.RoleRevealTime = 5` and `Config.PreparationTime = 10`.
- `src/shared/Types.luau`: added `Types.State.RoleReveal` and `Types.State.Preparation`,
  `Types.RouletteOrder = { "Innocent", "Sheriff", "Killer" }`.
- `src/server/RoundService.luau`: new flow Intermission -> RoleReveal -> Preparation -> Round ->
  PostRound. Roles are assigned and players spawn in the arena for RoleReveal. No weapons exist
  until Preparation ends; the Round timer starts only when the combat phase starts.
  - `buildSnapshot` now returns the player's own role during RoleReveal/Preparation/Round; weapon, ammo
    and equipped data only exist in Round. `RoundService.getSnapshotFor(player)` read helper added
    (used by tests).
  - `getLastPhaseDurations()` records the measured RoleReveal/Preparation durations.
  - `startCombatPhase()` gives Killer Knife and Sheriff Gun (ownership only, hidden).
  - Leaving during RoleReveal/Preparation cancels the round safely (`roundCancelRequested`); joining
    during them is a spectator for the current round. Mid-round leave rules (Killer -> Innocents
    win; Sheriff -> Innocent promoted) are unchanged, except a promoted Innocent gets the Gun hidden
    and equips it with Q.
  - `finishRound`/`checkWin` work in any active-round phase.
- `src/server/WeaponService.luau`: `giveWeapon` now grants ownership only (no Tool, `equipped=false`,
  attributes hidden). `setCharacterEquipped`/`setCharacterHidden`. While hidden, `PM_Weapon` is cleared
  and `PM_WeaponEquipped=false`, so the weapon name (and role) is not replicated to other clients.
- `src/client/RoleRoulette.luau` (new): private slot-machine roulette. Builds a vertical reel of
  Innocent / Sheriff / MURDERER labels (MURDERER is the Killer role display label), scrolls with
  quadratic ease-out over `RoleRevealTime`, stops on the player's real role, flashes, then hides.
  Presentation only; supports `cancel()` (round cancelled/left) and `finishNow()` (server moved on).
- `src/client/HudController.luau`: HUD supports ROLE REVEAL and PREPARATION phases, phase countdown,
  `???` / `Picking your role...` during the spin, role hints during preparation, weapon-locked bottom
  hint, role banner shown after the roulette stops; hidden weapon hints in Round.
- `tools/deploy.mjs`: added `RoleRoulette` to the manifest (17 scripts).
- New live tools: `tools/client-roulette-read.luau`, `tools/live-round-sequence-check.luau`.
- `src/tests/RunTest.server.luau`: new/extended checks (see Tested). `PM_Overlay`/R4 equip the hidden
  weapons before attacking. Harness timeout 380 s; `tools/run-regression.sh` luau timeout 440 s.
- Docs updated: `README.md`, `AGENTS.md`, `PROJECT_STATUS.md`, `TESTING.md`.
- `PixelMystery.rbxl`: saved after the tests.

### Tested

- `node tools/quick-check.mjs`: `PASS: 40 quick checks passed`.
- `node tools/deploy.mjs`: all 17 scripts `OK`, `ALL_OK=true`.
- Live solo Play (`PM_Visual`, MCP `execute_luau` on Client + `user_keyboard_input`): RoleReveal started
  with `roleLabel=???`; phase lasted 4.85 s; `RoleRoulette` visible 4.55 s, reel moved Y 0 -> -1397,
  labels seen INNOCENT/MURDERER/SHERIFF, final item MURDERER (Killer). Preparation lasted 10.05 s with
  countdown 0:10 -> 0:01, role known (`KILLER`), `tools=0`, no weapon attributes. Round start showed
  `ROUND 3` with timer `2:00`, `Knife hidden. Q equips it.` / `PRESS Q TO EQUIP YOUR KNIFE`,
  `tools=none`, `attrEquipped=false`, `attrWeapon=nil`. First real Q press equipped the Knife
  (`tools=Knife`, `attrEquipped=true`, `attrWeapon=Knife`, Q TO HIDE hints); second Q press hid it
  again. Client log `rawErrors=2 scriptErrors=0 -> NO_SCRIPT_ERRORS`. PASS.
- `PM_Prototype` (3 clients, 3:40 total): **`PASS: 258 checks passed`** (`tools/mp-out.txt`).
  New checks cover: RoleReveal duration and private per-player role snapshots (own role only, no
  other role fields, no weapon data), RoleReveal equip/attack ignored, Preparation countdown/movement
  and locked weapons, Round timer starting after preparation, hidden weapon start for Killer and
  Sheriff (`PM_Weapon=nil`), manual Q equip, hidden attack blocked, re-equip restores combat, R7 join
  during Preparation via `StudioTestService:AddPlayers(1)` (spectator, no role/weapon, joins next),
  R8 leave during Preparation (round cancelled safely, no result, roles cleared, lobby restored);
  all earlier R1-R6 combat/win/leave checks still pass.
- `PM_Overlay` (3 clients): `PASS: overlay test | focused=Player3 | killer=Player1 | sheriff=Player2 |
  death overlay and Innocents win banner were shown`. The parallel watcher could not save screenshots
  because Studio focused the Server view (`screen_capture` only captures Client views); the test
  itself passed. No new client HUD errors were seen in the live solo check.

### Decisions

- Roulette is client-side presentation only. The server assigns roles and sends each player a personal
  snapshot; the roulette uses that role as the reel's final item. No other player's role is sent.
- Weapons are distributed (ownership only) at the start of the combat phase, after Preparation ends,
  and start hidden. Players must press Q to equip. Hiding never changes the role.
- Leaving during RoleReveal/Preparation cancels the round to Intermission (no winner) instead of
  awarding a win before combat; mid-round leaves keep the old rules.
- Hidden weapons no longer replicate `PM_Weapon`; only equipped weapons publish the weapon name.
- Kept existing combat, ammo, cooldown, validation and win conditions unchanged.

### Open issues / next

- Live Sheriff Q key and real two-account testing remain manual / not done.
- Part 2 (2.5D pixel-art character architecture and first prototype) starts after this milestone.
- Placeholder art only.

---

## 2026-12-22 - Weapon equip/unequip (role concealment) for Killer and Sheriff

**Type:** gameplay feature. Server-authoritative weapon equip/hide with Q control, HUD hint and tests.

### Changed

- `src/shared/Config.luau`: added `Config.EquipCooldown = 0.3` (seconds between equip toggles).
- `src/shared/Types.luau`: added `Types.RoleWeapon` (Killer -> Knife, Sheriff -> Gun, Innocents none).
- `src/server/WeaponService.luau`: now owns weapon gameplay state (`owned`, `equipped`, `ammo`,
  `lastToggle`). Public API added: `weaponForRole`, `equipWeapon`, `unequipWeapon`, `toggleEquip`,
  `isEquipped`. `hasWeapon` now means ownership (even while hidden). `giveWeapon` resets state, builds and
  equips the Tool (grip weld kept). Hiding destroys the Tool from character and backpack; re-equipping
  rebuilds it and keeps ammo. Replicated character attributes `PM_Weapon` and `PM_WeaponEquipped`
  describe visual state to all clients. Gameplay logic stays separate from the placeholder Tool model
  (`buildWeapon` wraps `buildKnife`/`buildGun`) for future pixel-art weapon sprites.
- `src/server/CombatService.luau`: knife and gun attacks now require `WeaponService.isEquipped`.
  Added `onEquipRequest(player, payload)` and a `Remotes.Equip` handler. The equip remote takes no
  arguments; extra or invalid payloads, wrong state (not Round), dead players, non-Killer/Sheriff roles
  and players without the matching owned weapon are ignored. Sends a fresh state snapshot on success.
- `src/server/Remotes.luau`, `tools/setup-instances.luau`: added the `Equip` RemoteEvent (re-running
  setup-instances added it to the place).
- `src/server/RoundService.luau`: state snapshot now includes `weapon` and `equipped` for the player.
- `src/client/InputController.luau`: Q key sends `Remotes.Equip:FireServer()` only when in Round, alive,
  and Killer or Sheriff. Mouse/touch attack input is unchanged.
- `src/client/HudController.luau`: role hint shows equipped/hidden state and the Q control; bottom hint
  shows `Q TO HIDE` / `Q TO HOLSTER` or `PRESS Q TO EQUIP YOUR KNIFE/GUN`; panel widened to 540 px.
- `src/tests/RunTest.server.luau`: added automated checks (see Tested). First run failed the existing
  knife-cooldown check because the new dead-player block added a 0.2 s wait before it (the 0.7 s cooldown
  expired early); removed that unnecessary wait and the test passed. No existing check was removed.
- Docs updated: `README.md`, `AGENTS.md`, `PROJECT_STATUS.md`, `TESTING.md`.
- `PixelMystery.rbxl`: saved after the tests (deployed scripts + `Equip` remote).

### Tested

- `node tools/quick-check.mjs`: `PASS: 38 quick checks passed`.
- `node tools/deploy.mjs`: all 15 scripts `OK`, `ALL_OK=true`.
- `PM_Prototype` (3 clients): **`PASS: 164 checks passed`** (`tools/mp-out.txt`). New checks cover:
  Killer hides/equips Knife, hidden Killer cannot attack, re-equip restores combat, equip spam and
  invalid payloads ignored, Innocent cannot equip, dead player cannot equip or attack, replicated
  Tool/attribute visibility state, state reset in PostRound and between rounds (R1/R2/R3), Sheriff
  holsters/equips Gun and cannot shoot while holstered, promoted Sheriff (R5) gets an equipped Gun;
  all earlier win-condition, ammo, cooldown and combat checks still pass.
- `PM_Overlay`: `PASS: overlay test | focused=Player3 | killer=Player1 | sheriff=Player2 | death overlay
  and Innocents win banner were shown`.
- Live solo `PM_Visual` Q key test with MCP `user_keyboard_input` on the Client: in `ROUND 18` as
  Killer, first Q made the Knife disappear from the client-replicated character
  (`knife=false`, `PM_WeaponEquipped=false`) and showed `Knife hidden. Q equips it.` /
  `PRESS Q TO EQUIP YOUR KNIFE`; second Q after the cooldown restored the Knife
  (`knife=true`, `PM_WeaponEquipped=true`) and the `Q TO HIDE` hints. PASS.
- Live logs after the Q test: Client `scriptErrors=0 -> NO_SCRIPT_ERRORS`; Server
  `scriptErrors=0 -> NO_SCRIPT_ERRORS` (Studio plugin noise ignored).

### Decisions

- Weapons are still auto-equipped at round start; Q toggles from there. This keeps earlier combat
  behaviour and tests intact and gives the Killer/Sheriff the choice to hide immediately.
- Hidden weapon = Tool destroyed from character and backpack + attribute false. The player still owns
  the weapon (`hasWeapon` true) but `isEquipped` is false. Hiding never changes the role.
- Server validates every equip request: Round state, alive, real role from `RoleService`, owned weapon,
  no payload, 0.3 s cooldown. Clients only send a toggle request.
- Visual layer for other players uses replicated character attributes and Tool replication, without
  coupling gameplay to the placeholder Knife/Gun model.

### Open issues / next

- Placeholder art only; weapon sprites/skins are not built yet.
- Live Q test was solo Killer (`PM_Visual`); live Sheriff Q and two-account testing are still manual
  / not done.
- Real two-account Roblox login/join flow is still not verified.

---

## 2026-12-22 - GitHub repository, documentation, reliable saving and test workflow

**Type:** workflow / repository setup. No gameplay changes.

### Changed

- Initialized Git and created the private GitHub repository `KEO-1st/PixelMystery` (branch `main`).
- Pushed the working project: `src/` (15 Luau files), `tools/`, the saved place `PixelMystery.rbxl`
  and reference captures in `tools/captures/`.
- Added `.gitignore` (Studio `.lock` files, generated `tools/*-out.txt` and `*.log`, `.env`/key files,
  editor and OS noise) and `.gitattributes` (LF for `.luau`, `.sh`, `.mjs`, `.md`; binary for `.rbxl`, images).
- Added `README.md`, `AGENTS.md`, `PROJECT_STATUS.md`, `DEVLOG.md`, `TESTING.md`.
- Added `tools/quick-check.mjs` (static checks without Studio): manifest coverage, test-mode names,
  secret scan, git state. Result: `PASS: 38 quick checks passed`.
- Added `tools/git-sync.sh`: runs quick checks, commits, pushes, compares local and remote `main` HEAD.
- Added `tools/run-regression.sh`: wraps the 3-client `PM_Prototype` test (and `PM_Overlay` with `--all`).
- Improved `tools/mcp-client.mjs`: retries transient MCP failures with jittered backoff; new
  `waitFor`, `getFocusedDataModel`, `waitForFocus`; `executeLuau` waits for the requested DataModel
  focus in Play and retries when the call reports a DataModel problem.
- No existing test was removed or weakened. Existing prototype test files are unchanged.

### Tested

- `node --check tools/mcp-client.mjs` and `node --check tools/quick-check.mjs`: syntax OK.
- `node tools/quick-check.mjs`: `PASS: 38 quick checks passed`.
- Git: commit pushed; `git ls-remote origin main` matched local HEAD at commit `6d3d685` (verified).
- The improved `mcp-client.mjs` was NOT exercised against a live Studio session in this task
  (Studio was not used). It keeps the old function signatures and adds helpers only. Verify on the next
  Studio session.

### Decisions

- Local `src/` stays the source of truth; the Studio place is a backup/deploy target.
- `PixelMystery.rbxl` is committed as a binary backup. `.lock` files are never committed.
- Weapon equip/unequip role concealment is a design requirement but is NOT implemented in the code.
  Documentation states this clearly.

### Open issues / next

- Verify `mcp-client.mjs` helpers in a live Studio session the next time Studio is opened.
- Next feature task: weapon concealment (unequip/equip) for Killer and Sheriff without changing roles.
- Real two-account login/join flow still not verified.

---

## 2026-12-21/22 - Gameplay verification pass and bug fixes (prototype verified)

**Type:** testing and bug fixes. No new features, no map changes.

### Tested

- Automated 3-client test `PM_Prototype`: **PASS: 116 checks passed** (`tools/mp-out.txt`).
- Visual overlay test `PM_Overlay`: PASS - death overlay and Innocents win banner shown.
- Real mouse knife click by the Killer: KILLER WINS, screenshot `killer-banner.jpg`.
- Real mouse gun clicks by the Sheriff: miss click (ammo 3 -> 2, nobody hurt), hit click (bot killed,
  INNOCENTS WIN), screenshot `innocents-live.jpg`.
- Mid-round join with a server-created bot: spectator in round 2, Sheriff with Gun in round 3.
- Sheriff leaves mid-round: living Innocent promoted to Sheriff with Gun, round continues, wins.
- Killer leaves mid-round (2 players): Innocents win.
- Client and Server `LogService`: `rawErrors=2 scriptErrors=0 -> NO_SCRIPT_ERRORS` (plugin noise ignored).
- Death overlay (`death-overlay.jpg`) and result banners (`innocents-banner.jpg`, `killer-banner.jpg`) captured.

### Fixed

1. `RoundService.onPlayerRemoving`: added `checkWin()` after the Sheriff-leave promotion attempt, so the
   round cannot hang when no Innocent is left to promote.
2. `WeaponService.ensureGrip`: server-side `RightGrip` Weld when missing, so a clientless bot or slow
   client keeps the weapon in hand (bot previously dropped the Knife about 2.2 s after round start).
3. `CameraController.getAimPoint`: subtract `GuiService:GetGuiInset()` before `ScreenPointToRay`.
   `GetMouseLocation()` includes the 58 px top bar, so clicks aimed about 6 studs short.

### Decisions

- Test hooks stay only in `src/tests/RunTest.server.luau`. The visual watcher uses a string `"PM_FOCUS"`
  on the Attack remote; `CombatService` ignores non-Vector3 aims.
- Live tests use polling for conditions (stage attribute, HUD text) instead of fixed sleeps where possible.

### Open issues

- Placeholder art, no sounds, no new animations.
- Real two-account Roblox login/join not verified.
- Weapon concealment (equip/unequip) not implemented.

---

## Earlier - Prototype build (session before this log)

**Type:** initial build.

- Built the vertical slice: server modules (Remotes, CharacterService, RoleService, WeaponService,
  CombatService, RoundService, ServerMain), client modules (ClientMain, CameraController,
  HudController, InputController, EffectsController), shared Config and Types.
- Built placeholder map with `tools/build-map.luau` and instance setup with `tools/setup-instances.luau`.
- Added Studio MCP tool helpers (`mcp-client.mjs`, `studio.mjs`, `luau.mjs`, `deploy.mjs`, `capture.mjs`).
- Built test harness `src/tests/RunTest.server.luau` with `PM_Prototype` and solo visual mode.
- First verification: 3-client multiplayer test passed (83 checks before the later pass expanded it to 116);
  solo captures `solo-lobby.jpg`, `round-view.jpg`, `mp-probe.jpg`.

### Decisions recorded from the original design discussion

- 2.5D pixel-art with locked top-down scriptable camera (not a 3D character game).
- Visual direction follows the Alabaster Dawn-style reference in perspective and visual language,
  with original artwork and maps.
- Anime/pixel-art characters, modular character skins, independent weapon skins.
- Killer/Sheriff must be able to equip and unequip weapons to hide their roles; real roles never change.
- Playable game first; cosmetics and monetization later; development stays $0.
- Server-authoritative roles, weapons, damage and win conditions.
- CameraType.Scriptable top-down; no jump; WalkSpeed 18; CharacterAutoLoads=false (server spawns characters).
- Default times: Intermission 15 s, Round 120 s, PostRound 6 s, MinPlayers 2, DeathFade 1.5 s.
