# PixelMystery - Project Status

Last updated: 2026-12-22 (later session)

## Current state

- **IN PROGRESS, NOT YET VERIFIED IN STUDIO**: pixel characters ON for all players in normal play,
  first pixel-art world pass (plaza + lobby, placeholder code-generated art), custom hotbar with the
  default Backpack disabled. Code is written and passes the static quick check (51 checks). Studio
  MCP was not reachable in this session, so NO Studio deploy, live or multiplayer test ran for these
  three changes. See DEVLOG.md top entry for the exact unverified list.

- **Playable prototype**: one full round loop works with 2-3 players in Studio multiplayer tests.
- **Repository**: private GitHub repository `KEO-1st/PixelMystery`, branch `main`.
- **Last verified test run**: 2026-12-22 round sequence pass: `PM_Prototype` 258 checks,
  `PM_Overlay` PASS, live roulette/preparation/Q key test PASS. Pixel-art character prototype
  live solo check (`PM_PixelChar`): sprite, 4-direction walk/idle, Q weapon sprite PASS. See DEVLOG.md.
- **Art**: placeholder. **Sounds**: none. **New animations**: none yet.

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

2.5D pixel-art character prototype (technical, off in normal play):

- [x] Rendering approach: the real character stays as an invisible gameplay proxy; the client draws an
      original 24x32 pixel-art character with a `BillboardGui` + `Pixelated` `ImageLabel` whose
      atlas is a runtime `EditableImage` built from code-generated art in `PixelArtData.luau`.
- [x] Directional movement: 4 facings from `Humanoid.MoveDirection` relative to the camera, 2-frame
      idle and 4-frame walk cycle; walk animates even when blocked by a wall.
- [x] Separate weapon sprites (Knife, Gun) on their own atlas, placed at per-facing hand anchors and
      shown/hidden from `PM_Weapon` / `PM_WeaponEquipped` without redrawing the character.
- [x] Skins as palette-only overrides (`Default`, `Moonlight`); same frames and hand anchors
      (verified: identical rects, only palette bytes differ).
- [ ] (UNVERIFIED) Pixel characters for ALL players ON in normal play (opt-out attribute `false`),
      scale set to 0.16 studs/pixel, boots aligned to the floor, default nametag/health bar hidden.
- [ ] (UNVERIFIED) Pixel-art world first pass: plaza + lobby floors/walls/prop billboards from
      `PixelWorldArt` (placeholder code-generated tiles, not final art) + external art hooks.
- [ ] (UNVERIFIED) Custom hotbar: default Backpack CoreGui disabled, `ManualActivationOnly` on Tools,
      minimal 3-slot hotbar with `setSlot` API.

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
- [x] Pixel prototype live solo test (`PM_PixelChar`): BillboardGui size 8x8 with EditableImage content,
      22/22 default parts hidden, idle frames change, W/A/S/D move and switch direction
      (up/left/down/right) with walk frames, first Q shows the Knife sprite at the hand and second Q
      hides it; client log `scriptErrors=0`. Screenshots `tools/captures/pixel-char-idle.jpg`,
      `pixel-char-weapon.jpg` inspected. `PixelArtData` atlas check: 96x256 character, 32x16 weapon,
      4 dirs x 2 anims, 2 idle + 4 walk frames, skin rects identical, palette bytes differ.
- [x] Zero script errors in the tested client and server logs (Studio plugin noise ignored).
- [x] Git repository, `.gitignore`, `.gitattributes`, quick check, regression runner, git sync helper.

## NOT implemented (do not claim otherwise)

- [ ] Modular character skins and independent weapon skins. Weapon visibility uses replicated
      character attributes (`PM_Weapon`, `PM_WeaponEquipped`) so pixel-art sprite layers can replace
      the placeholder Tools later, but those sprites do not exist yet.
- [ ] Final pixel-art characters, tiles, map art and the Alabaster Dawn-style visual pass. Only one
      code-generated prototype character exists; the Gun sprite, attack/death animations and the
      multiplayer sprite layer are not verified yet.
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
- The pixel-art character prototype was verified in solo live Play only; other clients seeing the
  sprite, the Gun sprite placement, attack/death animations and map/lighting integration are not
  verified. The billboard size is world-scaled in a simple way (not zoom-aware).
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

1. **VERIFY the new work in Studio** (Studio MCP was unreachable): deploy with `node tools/deploy.mjs`,
   run `PM_PixelChar` + `pixel-character-read.luau` + `pixel-world-read.luau` + screenshots, and a
   `PM_Prototype` run to check other players' sprites and number-key blocking. Fix anything that fails.
2. **Get real artwork** from Google Flow / Nano Banana (seamless 16x16 floor/wall tiles, 4x/8x export,
   prop sheet in the `PROP_RECTS` layout), upload to Roblox and fill the `External*` hooks in
   `PixelWorldArt.luau`. Then extend the zone table to the other rooms.
3. **Character art + animations**: final original character frames, attack/death animations, Gun anchor
   check for every facing.
4. **Results presentation** (Milestone 5) and **gameplay** (Milestone 4: coins, dropped gun, movement
   penalty) after visual verification.
5. **Weapon skins** as independent cosmetic layers (read `PM_Weapon`/`PM_WeaponEquipped`).
6. **Real two-account join test** (Studio Team Test with two logged-in accounts, or published private
   test place) to verify the real Roblox login/join flow and the player list.

## How to continue (quick reference)

- Read `AGENTS.md`, `README.md`, `TESTING.md`, newest `DEVLOG.md`.
- Run `git status`, `git pull`, `node tools/quick-check.mjs`.
- Deploy and test per `TESTING.md`; finish with `bash tools/git-sync.sh "type: message"` and update this file.
