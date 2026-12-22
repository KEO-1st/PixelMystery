# AGENTS.md - instructions for AI agents working on PixelMystery

Read this file first. Then follow the start-of-task checklist.

## 1. Start-of-task checklist (do this every session)

1. Read `AGENTS.md`, `README.md` and `PROJECT_STATUS.md`.
2. Read the newest entries in `DEVLOG.md` (top of the file).
3. Run `git status` and `git log --oneline -5`. Pull if the remote is ahead: `git pull --rebase`.
4. Read the source files you plan to change **before** changing them.
5. Check that the task does not conflict with the design decisions below.
6. Make the change, run the right tests (see `TESTING.md`), update the docs, push.

## 2. Never lose or overwrite work

- Local `src/` is the **source of truth**. `PixelMystery.rbxl` is a saved place backup.
- Never overwrite working code without understanding it. Read it first.
- Never run `git push --force`, `git reset --hard`, or delete files you did not create unless the user asks.
- Never remove existing tests just to make testing faster.
- Never leave completed work only inside Roblox Studio or only in an uncommitted folder.
- Commit and push after each completed feature or meaningful milestone.
- Use `bash tools/git-sync.sh "type: short message"` (runs quick checks, commits, pushes, verifies remote).
  If it reports a push failure, say so clearly. Do not claim work is saved to GitHub unless the push succeeded.

## 3. Project rules and design decisions

- PixelMystery is a **2.5D pixel-art Roblox game, NOT a 3D character game**.
- Visual direction: **Alabaster Dawn-style** reference in perspective and overall visual language,
  but all artwork and maps must be **original**.
- Characters: anime/pixel-art characters. Skins: modular character skins and independent weapon skins.
- Roles: **Killer**, **Sheriff**, **Innocents** social-deduction gameplay.
- Killer and Sheriff **can equip and unequip their weapons to conceal their roles** (Q key).
  Weapons **start hidden (unequipped)** when the combat phase begins. Hiding a weapon must **not**
  change the real role. Current code: implemented in `WeaponService.luau` (server owns
  `owned`/`equipped` state, `Equip` remote validated in `CombatService.onEquipRequest`). Combat checks
  `WeaponService.isEquipped`, not `hasWeapon`. Hidden weapons are destroyed as Tools and marked by the
  `PM_WeaponEquipped` character attribute (`false`, and `PM_Weapon` is cleared so the weapon name is
  not replicated) for all clients.
- Round flow: Intermission -> **RoleReveal** (`Config.RoleRevealTime`, 5 s private client roulette,
  roles already assigned on the server) -> **Preparation** (`Config.PreparationTime`, 10 s movement
  without weapons) -> Round (weapons distributed hidden, round timer starts) -> PostRound. The
  roulette is presentation only; each snapshot contains only the receiver's own role. Leaving during
  RoleReveal/Preparation cancels the round safely; joining then makes the player a spectator.
- A working playable game comes first. Cosmetics and monetization come later.
- Development must stay **$0**. No paid APIs, no paid tooling, no subscriptions.
- Server-authoritative gameplay: the server alone decides roles, weapons, damage, cooldowns and wins.
  Clients only send input (an aim point) and draw UI/effects.
- Do not add new gameplay features or change the map unless the user asks.
- Do not put real credentials, tokens or private config in the repository. `.gitignore` covers common cases.
  Do not commit `.env`, keys or passwords.

## 4. Architecture conventions

- Shared constants live in `src/shared/Types.luau`; tuning numbers in `src/shared/Config.luau`.
  Avoid magic numbers in other files.
- One module per concern. Server modules return a table of functions.
  `ServerMain.server.luau` wires them; `ClientMain.client.luau` wires the client modules.
- Client code must never decide damage, hits, roles or wins. It only sends `Attack` aim points.
- New scripts must be added to the manifest in `tools/deploy.mjs` (the quick check enforces this).
- Test hooks live only in `src/tests/RunTest.server.luau` and must do nothing in normal play.
  Test-only role patches replace `RoleService.assign` inside the test harness only.
- Weapon gameplay state (owned, equipped/hidden, ammo) stays in `WeaponService` and is separate from
  the placeholder Tool model (`buildKnife`/`buildGun`/`buildWeapon`). Keep that separation for the
  future modular pixel-art character and weapon sprites. Do not put gameplay checks in the visual model.
- 2.5D pixel-art characters: `PixelArtData.luau` holds original code-generated pixel art
  (character atlas, separate Knife/Gun atlas, palette skins) and `PixelCharacterController.luau` is
  the client presentation layer (BillboardGui + Pixelated ImageLabel + runtime EditableImage). It
  draws a pixel sprite for EVERY player's character in normal play and hides the default 3D avatar
  locally. The Roblox character stays as the invisible gameplay proxy (movement, collision, hit
  detection, Tools unchanged). Set `ReplicatedStorage.PM_PixelCharacterPrototype = false` only for
  debugging. Weapon sprites must keep reading `PM_Weapon`/`PM_WeaponEquipped`; never put gameplay
  state in the visual layer. Keep new artwork original and code-generated or repo-local (no paid
  assets).
- 2.5D pixel-art world: `PixelWorldArt.luau` holds placeholder pixel tiles and prop sprites (same
  pixel density as characters, `PIXEL_STUDS = 0.16`), and `PixelWorldController.luau` paints them
  on the existing map parts (SurfaceGui + Pixelated ImageLabel / EditableImage for floors and
  walls, BillboardGui sprites for props). Map parts stay as gameplay/collision proxies. External
  artwork (Google Flow / Nano Banana) plugs in through the `ExternalFloorTiles`, `ExternalWallTiles`
  and `ExternalPropsAtlas` hooks in `PixelWorldArt.luau`. Image IDs live in the GENERATED
  `PixelWorldAssets.luau` (do not edit by hand; regenerate with the pipeline). Only the plaza and
  lobby zones are styled so far; other rooms still use placeholder blocks.
- Artwork pipeline (free, Node built-ins only): `tools/asset-pipeline.mjs` and `tools/assets/`.
  `assets/incoming/` -> (user approves; `approve` command or manual move) -> `assets/approved/` ->
  `process` -> `assets/processed/` + `assets/manifest.json` + `src/client/PixelWorldAssets.luau`.
  NEVER process, link or integrate artwork from `assets/incoming/` automatically; the user approves
  every asset first. `pixelSize`/prop layout rules live in `tools/assets/rules.mjs` and must match
  `PixelWorldArt.PROP_RECTS` (quick check enforces it). Keep the placeholder fallback working:
  nil image ID = code-generated placeholder. Full workflow: `assets/README.md`.
  Soft sprite categories for the floating lobby island: `foliage`, `ground`, `terrain`,
  `structures` (`tools/assets/sheet.mjs`, rules in `tools/assets/rules.mjs`). Sheet maps in
  `assets/sheetmaps/<id>.json` cut a sheet into crops; `preview <map-id>` writes non-destructive
  contact sheets and 32/48/64 color comparisons (`assets/previews/`, git-ignored), `extract`
  writes crops to `assets/incoming/` only. Soft sprites use the approved chain in
  `tools/assets/pixel.mjs`: area downscale + unsharp 0.9 -> gated shadow (bands 0/48/96/144/192)
  -> adaptive CIELAB k-means palette 48; 1 art pixel = 0.16 studs, target size is chosen per
  asset (never auto-divide). Lobby island targets: 1.5x the Phase 1 targets, 2x for the 18 hero
  items marked in `assets/sheetmaps/lobby_island.json` (enforced by the quick check).
  Sheet maps never approve or process; reference art lives in `assets/reference/` (never modified).
  Lobby island and playable maps are separate environments; do not change the map or gameplay
  when working on artwork. Missing artwork prompts: `assets/MISSING_ASSETS.md`.
- Custom hotbar: `HotbarController.luau` disables the default Backpack CoreGui and draws the custom
  slot bar (slot 1 = weapon). Number keys 1-9 are blocked on the server with
  `Tool.ManualActivationOnly = true` in `WeaponService`. Q stays the only equip/unequip control;
  weapon ownership and combat stay server-authoritative.
- Known Studio noise errors to ignore: `Failed to load plugin ... Assistant_...`, `Assistant plugin version`, `ContentId`.

## 5. Testing (tiers)

Run the smallest tier that covers your change. Details and commands are in `TESTING.md`.

1. **Quick check** (seconds, no Studio needed): `node tools/quick-check.mjs`.
   Use for: config tweaks, text, docs, small script edits, manifest check.
2. **Studio deploy + solo check** (about 1 minute): deploy the changed file, check `deploy.mjs` reports
   `ALL_OK=true`, run the relevant play mode only if logic changed.
3. **Automated regression** (`PM_Prototype`, 3 clients, about 3-5 minutes): use when round flow, roles,
   weapons, combat, win conditions or joining/leaving changed (or after changing weapon Tools). Command: `bash tools/run-regression.sh`.
   Expected: `PASS: 258 checks passed` in `tools/mp-out.txt` (the count changes only if tests are added).
4. **Visual overlay test** (`PM_Overlay`, 3 clients): use only for HUD, overlay, banner or camera changes.
   `bash tools/run-regression.sh --all` runs it too, or run it alone with `tools/capture-watch.sh` capturing screenshots.
5. **Live input / join tests** (`PM_LiveGun`, `PM_LiveJoin`, `PM_Visual`): use only for real mouse input,
   camera aim, grip or mid-round join changes. These need manual steps; see `TESTING.md`.

Prefer polling for a real condition (`tools/mcp-client.mjs` `waitFor`, `waitForFocus`) over fixed sleeps.
Do not repeat expensive multiplayer tests for unrelated changes.

## 6. Studio MCP notes

- `tools/studio.mjs`, `tools/luau.mjs` and `tools/deploy.mjs` talk to Studio through the official MCP
  launcher (`%LOCALAPPDATA%\Roblox\mcp.bat`). The connection can drop between calls; `callTool` retries.
- `execute_luau` only acts on the **focused DataModel** reported by `get_studio_state`
  (`Edit`, `Client` or `Server`). Check it first; use `waitForFocus("Server")` style polling.
- `user_mouse_input` needs `datamodel_type: "Client"` and works only during a live Play session.
- `UserInputService:GetMouseLocation()` includes the 58 px top-bar inset; `ScreenPointToRay` uses viewport pixels.
  `CameraController.getAimPoint` subtracts `GuiService:GetGuiInset()`; keep this fix.
- Only one server-created bot per session (`Players:CreateLocalPlayer`), and the bot has no client.
- If deploy or save seems to do nothing, check the focus and the Studio connection before assuming a code bug.

## 7. End-of-task handoff (required)

Before you finish, do all of these:

1. Commit and push; confirm that the push succeeded (for example `git-sync.sh` prints `RESULT: OK`).
2. Update `PROJECT_STATUS.md` (if state or next tasks changed) and add a `DEVLOG.md` entry (date, what changed,
   tests run, results, decisions, open issues).
3. Write a short handoff message that says exactly:
   - what was done,
   - what was tested and the result (only what you actually saw; if not tested, say so),
   - what remains and the next recommended task,
   - any step that needs the user's input (for example GitHub login, Studio interaction).

Only claim what you verified. Do not say "works" or "fixed" for behavior you did not run.
That rule applies to tests against mocks or emulators too.
