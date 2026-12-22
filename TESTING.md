# PixelMystery - Testing Guide

Tests are split into tiers. Run the smallest tier that covers your change.
Do not repeat expensive multiplayer tests for unrelated changes.

## Quick reference

| Tier | Command | Time | Needs Studio | Use when |
|---|---|---|---|---|
| 1. Quick static check | `node tools/quick-check.mjs` | seconds | no | any change; run before every commit |
| 1b. Asset pipeline self-test | `node tools/asset-pipeline.mjs self-test` | seconds | no | artwork pipeline changes (temp folder only) |
| 2. Deploy check | `node tools/deploy.mjs [filter]` | ~10-20 s | yes, Edit mode | after editing any `src/` file |
| 3. Automated regression | `bash tools/run-regression.sh` | 3-5 min | yes | round flow, roles, combat, win rules, joins/leaves changed |
| 4. Visual overlay test | `bash tools/run-regression.sh --all` (+ watcher) | 2-4 min extra | yes | HUD, overlay, banner, camera changes |
| 5. Live input tests | manual, see below | 2-4 min | yes, live Play | real mouse aim, grip, mid-round join changed |
| 6. Live log check | `node tools/luau.mjs tools/log-check.luau Server` (and `Client`) | seconds | yes, during Play | after any live test |

Automated results go to `tools/mp-out.txt` and `tools/overlay-out.txt` (git-ignored; saved only locally).

## 1. Quick static check (no Studio)

```
node tools/quick-check.mjs
```

Checks (expected: `PASS: 68 quick checks passed`):

- every file in the `tools/deploy.mjs` manifest exists,
- every `src/**/*.luau` file is in the manifest,
- every test mode named in `tools/*.luau` exists in `RunTest.server.luau` `KNOWN_MODES`,
- asset pipeline: `assets/manifest.json` is valid, processed files listed in it exist,
  `PixelWorldAssets.luau` is generated, and `tools/assets/rules.mjs` `PROP_RECTS` matches
  `PixelWorldArt.PROP_RECTS`,
- new asset categories (`foliage`, `ground`, `terrain`, `structures`) and their folders exist,
  palette options are 32/48/64, the approved soft-sprite defaults (area+unsharp 0.9, gated
  shadow, adaptive palette 48 at 0.16 studs/px) are in `rules.mjs`, the `lobby_island` targets
  use 1.5x (2x for the 18 hero items), and every sheet map in `assets/sheetmaps/` is valid and
  its source image exists and decodes,
- no obvious secret keys in tracked files,
- prints whether the git tree is clean.

## 1b. Asset pipeline (no Studio)

Full workflow and naming rules: `assets/README.md`. Common commands:

```
node tools/asset-pipeline.mjs scan       # detect new images in assets/incoming/ and validate
node tools/asset-pipeline.mjs approve <file...>   # your explicit approval: move to assets/approved/
node tools/asset-pipeline.mjs process    # approved -> processed/, manifest, props atlas, Luau map
node tools/asset-pipeline.mjs link <id> rbxassetid://<ID>   # record an uploaded Roblox image
node tools/asset-pipeline.mjs validate   # checks + prop layout drift check + sheet maps
node tools/asset-pipeline.mjs status     # incoming, approved, processed, linked assets
node tools/asset-pipeline.mjs preview lobby_island   # contact sheets + 32/48/64 color comparisons (no approval)
node tools/asset-pipeline.mjs extract lobby_island [item...]  # crops -> assets/incoming/ (waits for approval)
node tools/asset-pipeline.mjs detect-sheet <png> [map-id]     # find crops from sheet alpha, draft sheet map
node tools/asset-pipeline.mjs self-test  # end-to-end test in a temp folder (never touches artwork)
```

Expected self-test: `PASS: 119 asset pipeline self-test checks passed`. Files in
`assets/incoming/` are never processed until the user approves them. `preview` and `detect-sheet`
never change the sheet, manifest or approved files; `extract` writes only to `assets/incoming/`.
The self-test covers the approved soft-sprite chain (unsharp, gated shadow, adaptive CIELAB
palette) in the pipeline and in `convertSheetItem`, plus the old smart/median behaviour as
per-asset fallbacks.

If you add a new script under `src/`, add it to the manifest or this check fails.

## 2. Deploy to Studio

Prerequisite: Roblox Studio is open on `PixelMystery.rbxl` (Edit mode) and a persistent
`StudioMCP.exe` proxy is listening on `127.0.0.1:13469` (see "Studio MCP reliability notes").

```
node tools/deploy.mjs                 # all 22 scripts
node tools/deploy.mjs WeaponService   # one script (substring of local or Studio path)
```

Expected: `Cleanup: removed N`, `OK  game....` for each file, and `ALL_OK=true` at the end.
Exit code 0 means all scripts exist and have the expected length.

Save the place after verified changes: `node tools/studio.mjs save_place '{}'`
Expected: `Saved to the local place file`.

Other helpers:

- `node tools/studio.mjs --list` - list Studio MCP tools.
- `node tools/studio.mjs get_studio_state '{}'` - shows focused DataModel (`Edit`, `Client`, `Server`).
- `node tools/luau.mjs <file.luau> [Edit|Server|Client] [timeoutSec]` - run a Luau file in Studio.

## 3. Automated regression test (`PM_Prototype`)

This is the main regression suite: 3 simulated clients, all roles and rules, run through the server.

```
bash tools/run-regression.sh
```

or directly:

```
node tools/luau.mjs tools/run-multiplayer-test.luau Edit 440 > tools/mp-out.txt 2>&1
tail -c 1200 tools/mp-out.txt
```

Expected: **`PASS: 258 checks passed`** (the number grows if checks are added; never remove checks to
make it pass). Takes 4-6 minutes; the harness has a 380 s timeout.

What it covers, in order:

- Intermission: 3 players in lobby, no roles, no weapons.
- Intermission: equip requests are ignored.
- R1 round sequence + Killer route: RoleReveal phase lasts about 5 s, each player snapshot carries
  only their own role (no other role fields, no weapon data), no weapons/attributes yet, equip and
  attack requests ignored; Preparation countdown starts at about 10 s, decreases, players can move,
  weapons stay locked and equip requests are ignored; Round timer starts only after preparation;
  weapons are owned but start hidden (no Tool, `PM_WeaponEquipped=false`, `PM_Weapon=nil`); Killer
  equips the Knife with Q, hides it (Tool removed, attribute false, weapon name cleared, role
  unchanged), hidden Killer cannot attack, re-equip restores combat, equip spam/invalid payloads
  ignored, Innocent cannot equip or attack, knife kill, dead player cannot equip or attack, knife
  cooldown, Killer kills Sheriff -> KILLER WINS banner hold, return to lobby, roles and weapon state
  cleared in PostRound, old body removed.
- R2 Innocents route: weapons owned but hidden again at round start, Sheriff equips the Gun with Q,
  holsters it (Tool removed, attribute false, weapon name cleared, role unchanged), holstered Sheriff
  cannot shoot (ammo unchanged), re-equip restores shooting, miss shot uses a bullet, gun cooldown,
  Innocent ignored, Sheriff shoots Killer -> INNOCENTS WIN, return to lobby.
- R3 timeout: round timer runs out -> Innocents win, reason "Time ran out", weapon state cleared.
- R4 visual round: focused client is the Innocent, dies first (round continues), then Sheriff kills
  Killer -> Innocents win; result hold for the watcher.
- R5 Sheriff leaves mid-round: living Innocent promoted to Sheriff with full-ammo hidden Gun, equips
  it with Q, round continues, promoted Sheriff shoots Killer -> Innocents win.
- R6 Killer leaves mid-round (2 players): Innocents win, reason counts the Killer as eliminated.
- R7 join during Preparation: a player is added mid-Phase (`StudioTestService:AddPlayers`, takes
  about 15 s to connect), waits in the lobby as a spectator with no role/weapon, snapshots have no
  role, the round continues, solo Killer owns the hidden Knife at round start, spectator stays
  without role/weapon in Round and PostRound.
- R8 leave during Preparation: two players get roles, no weapons are distributed, the Killer is
  kicked during Preparation -> the round is cancelled safely back to Intermission with no result,
  roles cleared, remaining player back in the lobby without weapons.
- Server log has no script errors (plugin noise ignored).

Optional watcher for screenshots during R1 (`killer_result`) and R4 (`dead`, `result`):

```
bash tools/capture-watch.sh 190        # run in a second terminal, in parallel
```

Screenshots are written to `tools/captures/` through `tools/capture.mjs`. Reference results:
`death-overlay.jpg`, `innocents-banner.jpg`, `killer-banner.jpg`, `innocents-live.jpg`.

## 4. Visual overlay test (`PM_Overlay`)

```
node tools/luau.mjs tools/run-multiplayer-overlay.luau Edit 230 > tools/overlay-out.txt 2>&1
tail -c 1200 tools/overlay-out.txt
```

Expected: `PASS: overlay test | focused=<Player> | killer=<Player> | sheriff=<Player> | death overlay and Innocents win banner were shown`.
Harness details: intermission 25 s (time for the watcher focus signal), then the real 5 s RoleReveal
and 10 s Preparation phases before combat, holds the `dead` stage 30 s and the `result` stage 28 s,
180 s internal timeout. The test equips the hidden Knife and Gun with equip requests before the
attacks. Watcher screenshots need the Client view focused; if Studio focuses the Server view the
dead/result screenshots fail while the test itself still runs.

Run the watcher in parallel: `bash tools/capture-watch.sh 190`.
It polls the focused DataModel, sends the focus signal when the `need_focus` stage appears, saves
screenshots with `tools/capture.mjs`, and reads the HUD with `tools/client-read.luau`.

## 5. Live input and join tests (manual, live Play session)

These exercise the real client: actual mouse input, camera aim, weapon grip and the mid-round join.
They are the most flaky tests because Studio MCP calls can drop and `execute_luau` only acts on the
focused DataModel. Always check `get_studio_state` and poll for the real condition instead of sleeping
a fixed time.

### 5a. Live gun test (`PM_LiveGun`: real player = Sheriff, one bot = Killer)

1. Edit mode: `node tools/luau.mjs tools/run-play-gun.luau Edit 300` (starts a Play session; wait for
   `ROUND 1` in the HUD, intermission 6 s).
2. Create the bot in the **Server** DataModel (focus Server first if needed):
   `node tools/luau.mjs tools/live-create-bot.luau Server 25`
   The bot is created with UserId 0, name `Player`, in the lobby. Only one bot per session.
3. Teleport the bot near the player and find it on screen:
   `node tools/luau.mjs tools/live-teleport.luau Server 25` then `node tools/luau.mjs tools/probe-client.luau Client 25`.
4. Real mouse click with the **Client** DataModel:
   `node tools/studio.mjs user_mouse_input '{"datamodel_type":"Client","actions":[{"action":"moveTo","x":276,"y":289},{"action":"wait","wait_time_ms":150},{"action":"mouseButtonClick","mouse_button":"left"},{"action":"wait","wait_time_ms":500}]}'`
5. Check results: `node tools/luau.mjs tools/client-read.luau Client 25` (HUD text, ammo, state) and
   `node tools/luau.mjs tools/inspect-server.luau Server 25`.
6. `bash tools/live-click.sh <name>` automates steps 3-4-5 with a screenshot.

Expected: a miss click gives a `GunShot` event, ammo goes 3 -> 2, nobody dies. A hit click on the bot
gives a `GunShot` hit, toast "Player was eliminated.", INNOCENTS WIN banner.

### 5b. Live join test (`PM_LiveJoin`: round 1 solo as Killer, bot joins mid-round as Sheriff)

1. `node tools/luau.mjs tools/run-play-join.luau Edit 300`
2. `bash tools/live-join-check.sh` (waits for ROUND 1, creates the bot mid-round, watches round 2).

Expected: the bot waits in the lobby (about `(0, 3.1, 76)`), no tools, no role, HUD alive count stays
`1 / 2` for the rest of round 1. In round 2 the bot is in the arena as Sheriff with the Gun and HUD
shows `2 / 2`.

### 5c. Solo visual test (`PM_Visual`)

`node tools/luau.mjs tools/run-play-visual.luau Edit 300` starts a solo round as Killer (MinPlayers 1,
3 s intermission) to inspect the arena, HUD and first-person view quickly.

Live Q check (solo Killer): in the new round weapons start hidden. Wait for `ROUND n` in the HUD,
read the Client HUD (`node tools/luau.mjs tools/client-roulette-read.luau Client 25`), send Q with
`user_keyboard_input` (`key_code: "Q"`, `datamodel_type: "Client"`), then read again. Expected: at
round start `tools=none`, `attrEquipped=false`, `attrWeapon=nil`, HUD shows
`Knife hidden. Q equips it.` / `PRESS Q TO EQUIP YOUR KNIFE`; the first Q equips the Knife
(`tools=Knife`, `attrEquipped=true`, `attrWeapon=Knife`, `Q TO HIDE` hints); a second Q after the
0.3 s cooldown hides it again. The Server DataModel is not focused during Play, so `execute_luau`
on Server can wait up to 30 s; use the Client HUD or wait for a fresh round when timing the test.

Live round-sequence check (solo Play, `PM_Visual`): run
`node tools/luau.mjs tools/live-round-sequence-check.luau Client 180` in the Client DataModel while
Play is running. It waits for `ROLE REVEAL`, samples the `RoleRoulette` UI (visible time, reel
labels, final item, HUD text), then samples `PREPARATION` (countdown, role hint, status hint, no
Tools) and the first `ROUND` snapshot (full 2:00 timer, hidden weapon, Q hint). Expected report:
`revealStart roleLabel=???`, reveal duration about 5 s, reel labels `INNOCENT,MURDERER,SHERIFF`, final
item = the player's role, preparation duration about 10 s with `tools=0`, then `ROUND 1` with
`tools=0 attrE=false attrW=nil`. `tools/client-roulette-read.luau` is a one-shot version.

### 5d. Grip check

`node tools/luau.mjs tools/live-knife-check.luau Server 25` during a round prints the bot's Knife and
its hand `RightGrip` weld. Expected: `RightGrip` Weld exists with Part0=RightHand, Part1=Handle, and the
Knife stays in the hand for the whole round.

### 5e. Pixel-art characters + world + hotbar (on in normal play)

The pixel character layer and the hotbar are ON in normal play. `PM_PixelChar` is now only a fast
solo setup (1 s reveal, 3 s preparation, 300 s round; solo player is the Killer). For a multiplayer
check, run `PM_Prototype` with the client view focused and use `pixel-character-read.luau`: it now
also prints `otherPlayers=[...]` billboard state, `backpackCoreGui=false`, and `hotbarGui/hotbarWeapon`.

Pixel world check: during any Play session run `node tools/luau.mjs tools/pixel-world-read.luau Client 25`.
Expected (if EditableImage works): `zones=Plaza,Lobby`, `floorSurfaces>=2`, `wallSurfaces>=...`,
`propBillboards=...`, `sampleProp=... alwaysOnTop=false`, `pixelated=Enum.ResamplerMode.Pixelated`.

1. Start Play: `node tools/luau.mjs tools/run-play-pixelchar.luau Edit 400` (background; stop it later
   with `node tools/studio.mjs start_stop_play '{"is_start":false}'`).
2. Read the sprite: `node tools/luau.mjs tools/pixel-character-read.luau Client 25`.
   Expected: `gui=PM_PixelCharacter enabled=true size=6.4x6.4`, `skin=Default`, `direction=down`,
   `anim=idle`, `sprite=ImageLabel offset=... size=(24,32) pixelated=Enum.ResamplerMode.Pixelated`,
   `spriteContent=Content{SourceType=Object, Object=EditableImage}`, `defaultParts=22 hidden=22`.
3. Take a screenshot: `node tools/capture.mjs pixel-char-idle Client` and inspect it (the sprite is a
   pixel chibi, the default 3D avatar is not visible).
4. Movement and facing: hold a key and read while it is held (for example send
   `user_keyboard_input` with only `keyDown` W, read, then send `keyUp` W). Expected: W ->
   `direction=up anim=walk`, A -> `left`, S -> `down`, D -> `right`; the `frame` value cycles 1..4
   and `sprite` offset changes row/column. After release the state returns to `anim=idle` and keeps
   the last facing.
5. Weapon sprite: press Q with `user_keyboard_input` (`keyPress` Q, Client). Expected after the
   first Q (round state): `weaponSprite=Knife`, `weaponLabel=visible=true size=(10,14)`, attributes
   `PM_Weapon=Knife`, `PM_WeaponEquipped=true`; a second Q sets `weaponSprite=none`,
   `weaponLabel=visible=false`. Weapon label position follows the facing hand anchor
   (`pos=(0.575,0.425)` for down/up, `(0.425,0.425)` for right, `(0.350,0.425)` for left).
6. Logs: `node tools/luau.mjs tools/log-check.luau Client 25` -> `scriptErrors=0 -> NO_SCRIPT_ERRORS`.
7. Hotbar check: read with `pixel-character-read.luau` -> `backpackCoreGui=false hotbarGui=true`,
   `hotbarWeapon=none` before the round and `hotbarWeapon=Knife` (HIDDEN, then READY after Q) in the
   round. Pressing number key 1 must NOT equip or hide the weapon: the Tool stays in the Backpack
   (`ManualActivationOnly = true`) and only Q toggles it.

Static art data check (Edit DataModel): require `StarterPlayerScripts.PM_Client.PixelArtData` and
compare `buildCharacterAtlas("Default")` with `buildCharacterAtlas("Moonlight")`: same rects, different
palette bytes; `buildWeaponAtlas()` is 32x16.

### 5f. Log check

During or right after Play:
`node tools/luau.mjs tools/log-check.luau Server 25` and `node tools/luau.mjs tools/log-check.luau Client 25`.
Expected: `rawErrors=N scriptErrors=0 -> NO_SCRIPT_ERRORS`. Studio plugin noise
(`Failed to load plugin ... Assistant_...`, `Assistant plugin version`, `ContentId`) is ignored on purpose.

## Test harness details

`src/tests/RunTest.server.luau` reads `StudioTestService:GetTestArgs()`. It does nothing in normal play.
Known modes: `PM_Prototype`, `PM_Visual`, `PM_LiveGun`, `PM_LiveJoin`, `PM_Overlay`, `PM_PixelChar`.

- Each mode overrides `Config` values at start (intermission, round time, MinPlayers) for speed.
- Role patches replace `RoleService.assign` **inside the test only**.
- `PM_FOCUS` string on the `Attack` remote tells the harness which client the watcher captures.
- Stages are published as the `PM_Stage` attribute on `workspace` (`need_focus`, `dead`, `result`,
  `killer_result`); the watcher reacts to them.
- Failures call `StudioTestService:EndTest("FAIL: ...")` with a log tail.

## Studio MCP reliability notes

- If `list_roblox_studios` returns `{"studios":[]}` while Studio is open, check that
  `netstat -ano | grep 13469` shows LISTENING. Studio polls `http://localhost:13469/studio` every ~5 s;
  its log shows `WebSocketTraceError ... ConnectFail` when no proxy is listening. `mcp.bat` starts
  `StudioMCP.exe` only for the length of one tool call, so keep one proxy running in the background
  while Studio is open:
  `"$LOCALAPPDATA/Roblox/Versions/<version>/StudioMCP.exe"` (find `<version>` with `ls`). Then start
  ONE Studio window on the place and wait for it to connect.
- Use `tools/studio.mjs`, `tools/luau.mjs`, `tools/deploy.mjs`; they go through `tools/mcp-client.mjs`,
  which retries connection drops with jittered backoff.
- `execute_luau` only acts on the **focused DataModel**. `tools/luau.mjs` waits up to 30 s for the
  requested DataModel focus and retries when the result reports a DataModel problem. For raw calls use
  `waitForFocus("Server")` / `getFocusedDataModel()` from `tools/mcp-client.mjs`.
- Prefer `waitFor(condition, { timeoutMs, intervalMs, label })` from `tools/mcp-client.mjs` or shell
  polling loops (`capture-watch.sh`, `live-join-check.sh`) over fixed `sleep`.
- During multiplayer Play the focused view can stay on Server for 30-50 s before it moves to Client.
  Client calls then fail with `Target is not reachable` while clients load; retry after
  `get_studio_state` reports `Focused DataModel in the viewport: Client`.
- `pixel-character-read.luau` can return `PM_PixelCharacter billboard: NOT FOUND` for a moment during
  a respawn (character exists, billboard not attached yet). Wait a second and retry.
- If Studio shows the wrong DataModel, click the Server/Client/Edit view in Studio or retry.
- Known noise errors to ignore: `Failed to load plugin ... Assistant_...`, `Assistant plugin version`, `ContentId`.

## Adding a new test

- Add server-side checks to `PM_Prototype` inside `runTest()` in `src/tests/RunTest.server.luau`
  using `check(condition, "message")` and `waitFor(...)`. Keep the existing checks.
- Add a new test mode only if it needs its own setup; add the name to `KNOWN_MODES`, then run
  `node tools/quick-check.mjs`.
- After deploying, run the smallest tier that covers the change.
