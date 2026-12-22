# PixelMystery - Development Log

Newest entries are at the top. Each entry says what changed, what was tested, the result, and decisions.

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
