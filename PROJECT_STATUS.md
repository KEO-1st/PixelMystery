# PixelMystery - Project Status

Last updated: 2026-12-23 (floating island lobby built)

## Current state

- **FLOATING ISLAND LOBBY BUILT IN THE EXISTING PLACE (2026-12-23)**: Phase 4/5 implemented in
  the same Roblox place/world (no new place, no teleportation). The island sits at
  (0, 300, -850), ~720 studs north of and 300 above the unchanged match map; gentle fog
  (140-650) separates the areas. `Workspace.PM_Island` (built by `tools/build-island.luau` from
  the shared `src/shared/IslandLayout.luau`: 29 walkable slabs, 11 stone steps, 23 perimeter
  blockers, 47 prop colliders, plaza LobbySpawn) provides collision; the client renderer
  `src/client/PixelIslandController.luau` draws 1,138 iso ground tiles, 194 prop billboards
  (all 64 linked sprites used: plaza/fountain/arches, pond with great sakura + bridges,
  plateau, dock with cranes/crates/rope fences, southern terrace, cliff faces/underside),
  5 procedural water planes, 3 scrolling waterfalls and 27 drifting clouds at 0.16 studs/px.
  Players join/spawn on the island, wait there in Intermission/PostRound and as spectators;
  rounds teleport them to the unchanged match map via the existing RoundService flow
  (`CharacterService.getLobbyCFrame` prefers PM_Island, old PM_Map lobby is the fallback; a
  server fall-rescue returns anyone who slips off the island to the lobby spawn). Match map,
  role rooms, roles/roulette/preparation/weapons/Q/combat/win conditions are unchanged.
  Tests: solo Play spawn/render verified by screenshots (plaza, pond, plateau, dock, south
  terrace, whole-island overview in `tools/captures/island-*.jpg`); keyboard walk test
  (real WASD via MCP) traversed the full island route 28/30 legs clean (2 harness artifacts;
  one real connector blocker bug found and fixed); coverage audit 0 interior holes; full
  3-client regression **PASS: 258 checks** with island-lobby assertions. Place saved to
  `PixelMystery.rbxl`. Known limits: island outline is rectilinear (concept is organic);
  boats/well/water tiles/waterfall sprites do not exist yet (procedural water/falls used,
  see `assets/MISSING_ASSETS.md`); `PreloadAsync` still reports Failure for the uploaded
  images in a fresh session although they render visibly as ImageLabels (see DEVLOG).
- **ISLAND ARTWORK UPLOADED + LINKED + DEPLOYED (2026-12-22; superseded by the island entry
  above)**: all 64 processed 4x copies were
  uploaded to Roblox (Studio Assistant `upload_image` via a local http server over
  `assets/processed/roblox/`; **64/64 succeeded, 0 failures**, IDs recorded in
  `assets/manifest.json`). Every asset is linked (`link`), so the generated
  `PixelWorldAssets.Sprites` map carries real `rbxassetid://` images for all 64 entries, and the
  mapping was deployed to Studio (`ALL_OK=true`, `PixelWorldAssets`). `validate` OK, quick-check
  68 pass. Targeted visual verification in a solo Play client: the deployed module read back
  64/64 expected IDs with 0 mismatches, and 16 sampled assets (heroes, tiles, terrain, small
  foliage/structures) rendered correctly as in-game `ImageLabel`s (screenshots
  `tools/captures/upload-check.jpg`, `upload-check2.jpg`). Note: `ContentProvider:PreloadAsync`
  reported `Failure` for all 64 in that same session even though the images visibly render —
  visual rendering is the evidence for our ImageLabel use. (Island world rendering was then
  built in the entry above.) No map/gameplay change and the
  place file was not saved or published.
- **ISLAND ARTWORK APPROVED + PROCESSED (2026-12-22)**: the user approved all 64 extracted
  lobby assets (including imperfect ones). All 64 were moved to `assets/approved/` and processed
  with the approved settings (targets as in the sheet map: 1.5x general, 2x for 18 heroes;
  area+unsharp 0.9, gated shadow, adaptive palette 48, 0.16 studs/px). Outputs:
  `assets/processed/{foliage,ground,terrain,structures}/*.png` (1x) plus 4x Roblox upload copies
  in git-ignored `assets/processed/roblox/` with `IMPORT.md`; `assets/manifest.json` has 64
  entries (source hashes verified, methods/shadow stats recorded) and the generated
  `PixelWorldAssets.Sprites` map lists all 64 with sizes and `image = nil`. Verified: every
  processed native matches its target size and <=48 colors, every 4x copy is exactly 4x, all
  palette/method fields correct, nothing linked. Final contact sheet:
  `assets/previews/lobby_island/processed-final-contact-48.png` (git-ignored). Sources stay in
  `assets/approved/` so any asset can be replaced/reprocessed later; originals hash-identical.
  NOT done: no upload to Roblox, no `link`, no Studio render with linked images, no map/gameplay
  change, Phase 4/5 not started. Waiting for the user's upload approval.
- **ISLAND ARTWORK IMPROVED CHAIN INTEGRATED (2026-12-22)**: the user approved the quality
  investigation direction and it is now integrated into the reusable pipeline. Defaults
  (`tools/assets/pixel.mjs`, `SOFT_SPRITE_DEFAULTS` in `tools/assets/rules.mjs`): area downscale
  + unsharp 0.9 (threshold 3) -> gated shadow (tint 0.55, bands 0/48/96/144/192, gap 1) ->
  adaptive CIELAB k-means palette **48**, at **0.16 studs/px**. `smart` shadow and median-cut
  palette remain per-asset fallbacks. Sheet map `lobby_island.json` stores approved targets:
  **1.5x Phase 1 targets for all 64 items, 2x for 18 hero items** (great/major sakura and other
  major trees, fountain, arch, bridge, notice board, crane, major cliff pieces, big rock, large
  dock structures; marked `scale`/`hero:true`, enforced by the quick check). Lab tooling now
  delegates to `pixel.mjs`. Tested: self-test **119 checks** pass (new unsharp/gated/adaptive
  unit + pipeline + sheet tests, old fallbacks kept); quick-check **68 checks** pass; `validate`
  OK. New previews generated to git-ignored `assets/previews/lobby_island/`
  (`contact-48-colors.png`, `compare-detail.png`, `contact-sheet.png`, 32/64 comparisons;
  all 64 items within palette limits). NOT done: no lobby asset extracted, approved, processed,
  uploaded or linked; originals hash-identical; no Studio/map/gameplay change. Waiting for the
  user to review the new previews. Phase 4/5 not started.
- **ISLAND ARTWORK QUALITY INVESTIGATION DONE (2026-12-22)**: the user rejected the Phase 1
  previews as lower quality than the sheet; nothing is approved or processed. Root causes found at
  the intended display size: target resolution (largest loss; 1x crops are 4x-9x larger than the
  target), old smart shadow (tinted 9696 dark anti-aliasing pixels as purple shadow), and thin
  features breaking at 1x. Palette reduction is minor (+0.19 delta-E); 64 colors is not visibly
  better than 48. Candidate chain: area downscale -> unsharp 0.9 -> gated shadow (only dark semi
  pixels away from opaque edges; five soft alpha levels) -> adaptive CIELAB k-means palette 48.
  Mean delta-E vs original: current 12.23; candidate 1x 9.75, 1.5x 8.57, 2x 8.00. Recommended:
  keep 0.16 studs/px, 1.5x targets for all 64 items (optional 2x for hero items), palette 48;
  world sizes grow 1.5x (great sakura 12.8 -> 19.2 studs). Lab tooling:
  `tools/assets/lab.mjs`, `tools/asset-quality-lab.mjs`; findings and image list in
  `assets/QUALITY_INVESTIGATION.md`; images in `assets/previews/lobby_island/lab/` (git-ignored).
  Pipeline defaults, sheet map, gameplay and originals are unchanged. Waiting for the user to
  choose sizes/palette and approve integration. Phase 4/5 not started. (Superseded by the
  integration entry above.)

- **ISLAND ARTWORK PHASE 1 DONE (2026-12-22)**: pipeline extensions only; no map, gameplay or
  `src/` game code changed. Soft sprite model (area-average downscale with an explicit per-asset
  target size at 0.16 studs/px, smart shadow handling with banded shadow alpha, median-cut palette
  reduction to 32/48/64 colors). New categories `foliage/`, `ground/`, `terrain/`, `structures/`
  (processed to `processed/{foliage,ground,terrain,structures}/`, generated map entries under
  `PixelWorldAssets.Sprites` with nil image = placeholder). Sheet maps in `assets/sheetmaps/`,
  `preview` (non-destructive contact sheets + 32/48/64 color comparison), `extract` (crops to
  `incoming/` only), `detect-sheet` (alpha crop detection + draft map). Old categories, props atlas
  and placeholders unchanged. Reference copies in `assets/reference/` (originals untouched).
  `lobby_island` sheet map has 64 named items (67 alpha areas; 3 tiny pebble fragments merged).
  Tested: `self-test` 102 checks pass; `quick-check` 62 checks pass; `validate` OK; preview of
  `lobby_island` written to `assets/previews/lobby_island/` (contact sheet + 32/48/64 + detail
  compare). NOT done: no approval, processing, upload, linking or Studio check (nothing extracted
  yet). Waiting for user review of the previews and the palette choice. Phase 4/5 not started.

- **ARTWORK ASSET PIPELINE READY (2026-12-22)**: free, approval-gated pipeline under `assets/`
  (`incoming/` -> user approves -> `approved/` -> `processed/`), CLI `tools/asset-pipeline.mjs`,
  generated Roblox upload copies, manifest and central Luau map `src/client/PixelWorldAssets.luau`.
  Plaza/Lobby rendering now reads linked IDs from that map and keeps the code-generated
  placeholder for any asset without an ID. Self-test 50 checks passed in a temp folder; quick check
  58 checks passed. Studio: deployed (3 PixelWorld scripts OK, `ALL_OK=true`); solo `PM_PixelChar`
  Play showed the placeholder world still rendering (`floors=2 walls=12 props=21`, 21 prop
  billboards, 60 wall surfaces, 2 floor surfaces) and `scriptErrors=0`. No real artwork was
  generated or integrated; Studio render with linked external images was NOT run (no artwork
  uploaded yet). Submission guide: `assets/README.md`.

- **VERIFIED IN STUDIO (2026-12-22)**: pixel characters ON for all players in normal play, first
  pixel-art world pass (plaza + lobby, placeholder code-generated art), custom hotbar with the
  default Backpack disabled and number keys blocked. Deployed (`ALL_OK=true`, 21 scripts); solo live
  Play and 3-client `PM_Prototype` (258 checks) passed; no Luau compile/runtime errors or warnings
  from project scripts. Still unverified: another player's equipped weapon sprite on a remote
  client, isolated wall-occlusion capture, animation smoothness (see DEVLOG.md top entry).

- **Playable prototype**: one full round loop works with 2-3 players in Studio multiplayer tests.
- **Repository**: private GitHub repository `KEO-1st/PixelMystery`, branch `main`.
- **Last verified test run**: 2026-12-22 verification session: deploy `ALL_OK=true`; `PM_PixelChar`
  live solo (sprite, 4-direction walk/idle, Q knife sprite, hotbar, number key blocked, pixel world
  plaza + lobby, 0 script errors); `PM_Prototype` 258 checks passed (3 runs) with other players'
  pixel sprites seen on a client. Earlier passes: `PM_Overlay` PASS, live roulette/preparation/Q PASS.
  See DEVLOG.md.
- **Art**: placeholder (code-generated pixel tiles/props and one character). No approved artwork
  integrated yet; the pipeline is ready for the first floor, architecture and prop images.
  **Sounds**: none.
  **New animations**: only the 4-frame walk cycle; no attack/death animations yet.

## Completed and verified features

Gameplay (server-authoritative):

- [x] Intermission -> RoleReveal (5 s private roulette) -> Preparation (10 s) -> Round (120 s) ->
      PostRound round loop (`RoundService`). The round timer starts only after Preparation.
- [x] Role roulette: client-side slot-machine animation (`RoleRoulette.luau`) cycling Innocent,
      Sheriff and MURDERER, slowing down and stopping on the real role. Server assigns roles; each
      personal snapshot carries only the receiver's own role. Handles join/leave/round cancel.
- [x] Preparation: players know their role and can move; no weapons exist yet.
- [x] Join/leave during the new phases: a joining player waits in the lobby as a spectator and plays
      the next round; leaving during RoleReveal/Preparation cancels the round safely to Intermission.
- [x] Lobby with no weapons; arena spawn points; characters respawn each round.
- [x] Random role assignment: 1 Killer, 1 Sheriff (with >= 2 players), rest Innocents (`RoleService`).
- [x] Killer weapon: Knife (cooldown 0.7 s, range 7, 100 damage, frontal arc, walls block).
- [x] Sheriff weapon: Gun (cooldown 1.0 s, range 250, 100 damage, 3 bullets, raycast).
- [x] Innocents cannot attack (server ignores their requests).
- [x] Weapon equip/unequip role concealment for Killer and Sheriff: weapons are **owned but start
      hidden (unequipped)** when the combat phase starts; Q equips/unequips. Hidden weapon is removed
      from the character/backpack, `PM_WeaponEquipped=false` and `PM_Weapon=nil` (weapon name not
      replicated), hidden weapon cannot attack, real role never changes. Server-authoritative
      (owned/equipped state in `WeaponService`, `Equip` remote validated in `CombatService`,
      0.3 s cooldown against spam). Weapon state resets each round, on death, on leave and on role
      change. A promoted Sheriff gets a hidden Gun and equips it with Q. HUD shows phase/countdown,
      role, Q hint and equipped/hidden state.
- [x] Server-side grip weld so slow clients and clientless test bots keep the weapon in hand.
- [x] Death: weapons removed, toast to all, body removed after fade, overview camera for dead players.
- [x] Win conditions: Killer eliminated -> Innocents win; all others eliminated -> Killer wins;
      round timer runs out -> Innocents win.
- [x] Killer leaves mid-round -> Innocents win immediately.
- [x] Sheriff leaves mid-round -> random living Innocent is promoted to Sheriff, gets the Gun,
      round continues; the new Sheriff can win the round.
- [x] Mid-round joiners spawn in the lobby as spectators (no role, no weapons, HUD shows they are not
      in the round) and play the next round.
- [x] Character movement: WalkSpeed 18, no jump, top-down scriptable camera.

Client:

- [x] Top-down camera follows the player; overview camera when dead.
- [x] HUD: role card, round number and timer, alive count, role hint, ammo, toasts,
      "YOU WERE ELIMINATED" death overlay, KILLER WINS / INNOCENTS WIN result banner.
- [x] Mouse click and touch input -> aim point -> `Attack` remote (Killer/Sheriff only, alive, in Round).
- [x] Aim point matches the real mouse position (GUI inset subtracted).
- [x] Placeholder attack effects: knife slash, gun tracer, hit flash.

2.5D pixel-art characters, world and hotbar (ON in normal play, verified 2026-12-22):

- [x] Pixel characters for ALL players ON in normal play (opt-out attribute `false`), scale
      0.16 studs/pixel, boots aligned to the floor, default nametag/health bar hidden. Solo and
      multiplayer client checks: own billboard 6.4x6.4 with Pixelated EditableImage, 22/22 default
      parts hidden; other players' billboards present and enabled on a client; 4-direction walk/idle
      from real keyboard input; Q shows/hides the Knife sprite at the facing hand anchor.
- [x] Pixel-art world first pass: plaza + lobby floors/walls/prop billboards from `PixelWorldArt`
      (placeholder code-generated tiles, not final art) + external art hooks. Live check: zones
      Plaza,Lobby; 2 floor surfaces, 60 wall surfaces, 21 prop billboards, 5 placeholder props
      replaced; both billboards `AlwaysOnTop=false`.
- [x] Custom hotbar: default Backpack CoreGui disabled (`backpackCoreGui=false`), `ManualActivationOnly`
      on Tools (verified `manualOnly=true` on the equipped Knife; number key 1 does not equip or hide
      it), minimal 3-slot hotbar with `setSlot` API, KNIFE HIDDEN/READY states.
- [ ] (UNVERIFIED) Another player's equipped weapon sprite on a remote client (same code path as the
      local player, verified there; remote equip windows were too short to catch).

2.5D pixel-art character prototype (earlier pass):

- [x] Rendering approach: the real character stays as an invisible gameplay proxy; the client draws an
      original 24x32 pixel-art character with a `BillboardGui` + `Pixelated` `ImageLabel` whose
      atlas is a runtime `EditableImage` built from code-generated art in `PixelArtData.luau`.
- [x] Directional movement: 4 facings from `Humanoid.MoveDirection` relative to the camera, 2-frame
      idle and 4-frame walk cycle; walk animates even when blocked by a wall.
- [x] Separate weapon sprites (Knife, Gun) on their own atlas, placed at per-facing hand anchors and
      shown/hidden from `PM_Weapon` / `PM_WeaponEquipped` without redrawing the character.
- [x] Skins as palette-only overrides (`Default`, `Moonlight`); same frames and hand anchors
      (verified: identical rects, only palette bytes differ).

Artwork asset pipeline (2026-12-22, tested in a temp folder only):

- [x] Folder structure: `assets/incoming/`, `assets/approved/`, `assets/processed/{tiles,props,characters,weapons,ui,roblox}/`.
- [x] `node tools/asset-pipeline.mjs scan` detects new images in incoming/approved, validates names,
      zones, prop names, dimensions, aspect, transparency and palette size; approved-only flow.
- [x] `approve <file...>` is the explicit user approval step (moves images + sidecars to approved/).
      Incoming files are never processed or integrated automatically (verified in self-test).
- [x] `process` converts approved images to genuine 1x pixel-art resolution with nearest-neighbor
      sampling (exact block sampling for integer-multiple exports; crop + nearest-fit otherwise),
      hardens alpha, preserves transparency, crops props from a grid sheet, builds the 160x56
      props atlas only when all six props exist, writes 4x nearest-neighbor Roblox upload copies
      and `processed/roblox/IMPORT.md`.
- [x] `assets/manifest.json` describes each asset (source hash, sizes, method, outputs, Roblox ID,
      status). Changing a source resets its link so the new image must be uploaded and linked.
- [x] `link <id> rbxassetid://<ID>` / `unlink <id>` regenerate the central mapping
      `src/client/PixelWorldAssets.luau`; `PixelWorldArt.luau` copies it into the existing
      `ExternalFloorTiles`/`ExternalWallTiles`/`ExternalPropsAtlas` hooks. Missing IDs keep the
      placeholder. `PixelWorldController.luau` applies the 4x atlas scale to `ImageRectOffset/Size`.
- [x] Self-test (`node tools/asset-pipeline.mjs self-test`, temp folder only): **119 checks passed**
      (incoming not auto-processed, nearest scaling, hard alpha, transparency, sheet crop, atlas
      placement, manifest, IMPORT.md, Luau map before/after link/unlink, changed-source reset,
      approved soft-sprite chain: unsharp, gated shadow, adaptive CIELAB palette in the pipeline
      and `convertSheetItem`, with smart/median kept as fallbacks).
- [x] Phase 1 island extensions: new categories `foliage`, `ground`, `terrain`, `structures`;
      soft sprite model (now area+unsharp, gated shadow, adaptive palette 48; smart/keep/hard and
      median remain fallbacks); approved lobby targets 1.5x (2x for 18 heroes) in the sheet map;
      sheet maps + `preview` / `extract` / `detect-sheet`; sheet map `lobby_island` (64 items);
      `PixelWorldAssets.Sprites` generated entries (nil until linked); reference copies and
      `assets/MISSING_ASSETS.md` with prompts. Quick check 68 pass; validate OK. No asset was
      approved, processed, uploaded or linked; no map/gameplay change; not checked in Studio
      (nothing in `src/` game logic changed; only the generated map module gained an empty Sprites
      table).
- [x] Studio check of the placeholder fallback with the new map module (deployed, solo
      `PM_PixelChar`: Plaza/Lobby placeholder world rendered, 0 script errors).
- [ ] NOT tested in Studio: rendering with real linked external images; needs approved artwork
      uploaded to Roblox first.

Testing and tooling:

- [x] Automated 3-client test `PM_Prototype`: **258 checks passed** (`tools/mp-out.txt` from the last run).
      Covers RoleReveal duration (~5 s) and private per-player role snapshots, Preparation countdown
      (~10 s) and movement, weapons locked until Preparation ends, hidden weapon start, Killer/Sheriff
      manual Q equip, hidden weapon cannot attack, re-equip restores combat, Innocents cannot equip,
      replicated visibility state (weapon name cleared while hidden), dead players, round reset,
      equip spam/invalid payloads, join during Preparation (R7), leave during Preparation (R8), plus
      all earlier win/ammo/cooldown/combat checks (R1-R6).
- [x] Live solo sequence test (`PM_Visual`, Client DataModel): RoleReveal ~4.85 s with HUD `???`,
      roulette visible 4.55 s, reel labels INNOCENT/MURDERER/SHERIFF, final item MURDERER (Killer);
      Preparation 10.05 s countdown 0:10 -> 0:01 with no Tools and no attributes; Round start timer
      2:00 with no Tool and `PM_WeaponEquipped=false`. First Q equipped the Knife, second Q hid it.
      Client log: `scriptErrors=0 -> NO_SCRIPT_ERRORS`.
- [x] Live real mouse input tested for the Killer (knife click kill) and the Sheriff
      (gun miss click, gun hit click), with screenshots captured.
- [x] Live mid-round join tested with a server-created bot (spectator in round 2, Sheriff in round 3).
- [x] Death overlay and result banners captured and checked (`tools/captures/`).
- [x] Pixel live tests (`PM_PixelChar`, 2026-12-22): BillboardGui 6.4x6.4 with EditableImage content,
      22/22 default parts hidden, W/A/S/D move and switch direction (up/left/down/right) with walk
      frames, Q shows/hides the Knife sprite at the facing hand anchor, number key 1 does nothing,
      hotbar KNIFE HIDDEN/READY; client and server log `scriptErrors=0`. Screenshots
      `tools/captures/pixel-char-idle.jpg`, `pixel-char-knife.jpg`,
      `pixel-multiplayer-intermission.jpg` inspected (two pixel characters visible together in the
      multiplayer lobby). Pixel world: Plaza + Lobby floors, 60 wall surfaces, 21 props.
      `PixelArtData` atlas check: 96x256 character, 32x16 weapon, 4 dirs x 2 anims, 2 idle + 4 walk
      frames, skin rects identical, palette bytes differ.
- [x] Studio MCP access restored: a persistent `StudioMCP.exe` proxy on 127.0.0.1:13469 is needed
      because `mcp.bat` exits after each tool call and Studio's 5 s poll misses it (see TESTING.md).
- [x] Zero script errors in the tested client and server logs (Studio plugin noise ignored).
- [x] Git repository, `.gitignore`, `.gitattributes`, quick check, regression runner, git sync helper.

## NOT implemented (do not claim otherwise)

- [ ] Modular character skins and independent weapon skins. Weapon visibility uses replicated
      character attributes (`PM_Weapon`, `PM_WeaponEquipped`) so pixel-art sprite layers can replace
      the placeholder Tools later, but those sprites do not exist yet.
- [ ] Final pixel-art characters, tiles, map art and the Alabaster Dawn-style visual pass. Only one
      code-generated prototype character exists; the Gun sprite on a remote player, attack/death
      animations and rooms other than plaza + lobby are not done. The floating island lobby is
      built and rendered from the 64 linked sprites (see Current state); boats, well, water-tile
      sprites and a few concept details still need new artwork (`assets/MISSING_ASSETS.md`), and
      the match-map rooms other than plaza/lobby still use placeholder blocks.
- [ ] Sounds and new animations.
- [ ] Cosmetics, shop, crates, monetization (intentionally deferred).
- [ ] Joining cross-server, or a lobby for more than 3 players tested at scale.

## Known limitations and unverified areas

- **Real two-account login/join flow is NOT fully verified.** Studio tests used simulated clients and
  a server-created bot (`CreateLocalPlayer`). A real two-PC or two-account Roblox test has not been done.
- Test bots have no client, so their client-side camera/HUD/input are not exercised. They cannot be
  created more than once per session.
- Live gun/knife/join tests need manual steps and are flaky because the Studio MCP connection can drop
  and `execute_luau` works only on the focused DataModel.
- The map is a placeholder arena built by `tools/build-map.luau`.
- Pixel characters were verified in solo live Play and on a client in the 3-client test (other
  players' sprites visible). Not yet verified: another player's equipped weapon sprite on a remote
  client, isolated wall-occlusion capture, animation smoothness, Gun sprite placement. The billboard
  size is world-scaled in a simple way (not zoom-aware).
- `PixelMystery.rbxl` is a binary backup; changes in Studio are not saved to git until committed.
  Studio "Team Test" and local place notes have no version history.
- Ammo is server-side only and resets each round.
- If the Sheriff leaves and no living Innocent exists, the win check still runs, but no promotion happens.

## Known bugs

- None open from the last verification pass.
- Fixed in the last pass: (1) round could hang when the Sheriff left with nobody to promote,
  (2) clientless bot dropped its knife after about 2 s, (3) real mouse clicks aimed about 6 studs short
  because of the GUI inset.

## Prioritized next tasks (suggested)

1. **Submit and integrate the first real artwork** (user generates/approves in Google Flow): drop
   `floor_plaza.png`, `floor_lobby.png`, `wall_plaza.png`, `wall_lobby.png` and the six
   `prop_<name>.png` sprites into `assets/incoming/<category>/`, then follow `assets/README.md`
   (`scan` -> `approve` -> `process` -> upload 4x copies -> `link` -> deploy). Then verify in Studio
   (`pixel-world-read.luau`, screenshots) and extend the zone table to the other rooms.
2. **Character art + animations**: final original character frames, attack/death animations, Gun anchor
   check for every facing; optional targeted check of a remote player's equipped weapon sprite and
   an isolated wall-occlusion capture.
3. **Results presentation** (Milestone 5) and **gameplay** (Milestone 4: coins, dropped gun, movement
   penalty) after artwork/visual pass.
5. **Weapon skins** as independent cosmetic layers (read `PM_Weapon`/`PM_WeaponEquipped`).
6. **Real two-account join test** (Studio Team Test with two logged-in accounts, or published private
   test place) to verify the real Roblox login/join flow and the player list.

## How to continue (quick reference)

- Read `AGENTS.md`, `README.md`, `TESTING.md`, newest `DEVLOG.md`.
- Run `git status`, `git pull`, `node tools/quick-check.mjs`.
- Deploy and test per `TESTING.md`; finish with `bash tools/git-sync.sh "type: message"` and update this file.
