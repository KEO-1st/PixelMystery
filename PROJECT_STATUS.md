# PixelMystery - Project Status

Last updated: 2026-12-22

## Current state

- **Playable prototype**: one full round loop works with 2-3 players in Studio multiplayer tests.
- **Repository**: private GitHub repository `KEO-1st/PixelMystery`, branch `main`.
- **Last verified test run**: 2026-12-22 weapon equip/unequip pass: `PM_Prototype` 164 checks,
  `PM_Overlay` PASS, live Q key test PASS. See DEVLOG.md.
- **Art**: placeholder. **Sounds**: none. **New animations**: none yet.

## Completed and verified features

Gameplay (server-authoritative):

- [x] Intermission -> Round -> PostRound round loop (`RoundService`).
- [x] Lobby with no weapons; arena spawn points; characters respawn each round.
- [x] Random role assignment: 1 Killer, 1 Sheriff (with >= 2 players), rest Innocents (`RoleService`).
- [x] Killer weapon: Knife (cooldown 0.7 s, range 7, 100 damage, frontal arc, walls block).
- [x] Sheriff weapon: Gun (cooldown 1.0 s, range 250, 100 damage, 3 bullets, raycast).
- [x] Innocents cannot attack (server ignores their requests).
- [x] Weapon equip/unequip role concealment for Killer and Sheriff: Q toggles the weapon, hidden
      weapon is removed from the character/backpack and replicated attribute `PM_WeaponEquipped`
      becomes false, hidden weapon cannot attack, real role never changes. Server-authoritative
      (owned/equipped state in `WeaponService`, `Equip` remote validated in `CombatService`,
      0.3 s cooldown against spam). Weapon state resets each round, on death, on leave and on role
      change. HUD shows the Q hint and equipped/hidden state.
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

Testing and tooling:

- [x] Automated 3-client test `PM_Prototype`: **164 checks passed** (`tools/mp-out.txt` from the last run).
      Covers Killer knife equip/unequip, Sheriff gun equip/holster, hidden weapon cannot attack,
      re-equip restores combat, Innocents cannot equip, replicated visibility state, dead players,
      round reset, equip spam/invalid payloads, plus all earlier win/ammo/cooldown/combat checks.
- [x] Live real Q key press tested in a solo Killer round (`PM_Visual`): Knife hidden and restored,
      replicated Tool/attribute and HUD hints updated correctly.
- [x] Live real mouse input tested for the Killer (knife click kill) and the Sheriff
      (gun miss click, gun hit click), with screenshots captured.
- [x] Live mid-round join tested with a server-created bot (spectator in round 2, Sheriff in round 3).
- [x] Death overlay and result banners captured and checked (`tools/captures/`).
- [x] Zero script errors in the tested client and server logs (Studio plugin noise ignored).
- [x] Git repository, `.gitignore`, `.gitattributes`, quick check, regression runner, git sync helper.

## NOT implemented (do not claim otherwise)

- [ ] Modular character skins and independent weapon skins. Weapon visibility uses replicated
      character attributes (`PM_Weapon`, `PM_WeaponEquipped`) so pixel-art sprite layers can replace
      the placeholder Tools later, but those sprites do not exist yet.
- [ ] Final pixel-art characters, tiles, map art and the Alabaster Dawn-style visual pass.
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

1. **Real two-account join test** (Studio Team Test with two logged-in accounts, or published private
   test place) to verify the real Roblox login/join flow and the player list.
2. **Art direction pass**: original anime pixel-art characters and Alabaster Dawn-style perspective
   and lighting, then modular skins.
3. **Weapon skins** as independent cosmetic layers (read `PM_Weapon`/`PM_WeaponEquipped`).
4. **Sounds** and attack/death animations.
5. **Map design** (rooms, corridors, spawn points) after the art style is fixed.

## How to continue (quick reference)

- Read `AGENTS.md`, `README.md`, `TESTING.md`, newest `DEVLOG.md`.
- Run `git status`, `git pull`, `node tools/quick-check.mjs`.
- Deploy and test per `TESTING.md`; finish with `bash tools/git-sync.sh "type: message"` and update this file.
