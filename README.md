# PixelMystery

PixelMystery is an original **2.5D pixel-art social-deduction game** for Roblox.
One player is the **Killer**, one is the **Sheriff**, and everyone else is an **Innocent**.
The game is server-authoritative. A working playable round comes before cosmetics.

> This repository is the **permanent source of truth**.
> Local `src/` holds the editable code. `PixelMystery.rbxl` is a saved backup of the Roblox Studio place.

## Design direction (do not lose these decisions)

- PixelMystery is a **2.5D pixel-art** game, **NOT a 3D character game**. The camera is locked top-down
  (`CameraType.Scriptable`, offset `(0, 34, 18)` from the player).
- The visual direction follows the previously discussed **Alabaster Dawn-style** reference in
  perspective and overall visual language, while using **original artwork and maps**.
  (Reference: top-down anime pixel-art perspective, soft pillar-lit scenery, crisp pixel characters.)
- Characters are anime/pixel-art characters with **modular character skins** and **independent weapon skins**.
- Killer, Sheriff and Innocents social-deduction gameplay.
- Killer and Sheriff **can equip and unequip their weapons to conceal their roles**.
  Their actual roles stay the same when a weapon is hidden. (Status: implemented, server-authoritative;
  see `WeaponService.luau` and the Q control below.)
- Playable game first. Cosmetics and monetization come later.
- Development must stay **$0**. No paid APIs, no paid services, no subscriptions.
- No new gameplay features or map changes unless the user asks for them.

## Gameplay (current prototype)

| Phase | Default time | What happens |
|---|---|---|
| Intermission | 15 s | Players are in the lobby. The round starts when at least `MinPlayers` (2) are present. |
| RoleReveal | 5 s | Roles are assigned on the server and everyone spawns in the arena. Each player sees a private client-side slot-machine roulette (`RoleRoulette.luau`) that stops on their own real role. No weapons exist yet. |
| Preparation | 10 s | Players know their role and can move into position. Weapons are still locked. |
| Round | 120 s | The round timer starts and weapons are distributed (Killer: Knife, Sheriff: Gun) **hidden and unequipped**. Press **Q** to equip. |
| PostRound | 6 s | Result banner is shown. Everyone returns to the lobby, weapons and roles are cleared. |

Win conditions (checked on the server):

- **Innocents win** when the Killer is eliminated, when the Killer leaves mid-round, or when time runs out.
- **Killer wins** when every other player is eliminated.
- If the **Sheriff leaves mid-round**, a random living Innocent is promoted to Sheriff, gets the Gun,
  and the round continues.

Rules:

- Roles, weapons, damage, cooldowns and win conditions are decided only on the server.
- Killer: Knife, cooldown 0.7 s, range 7, 100 damage, frontal arc. Walls block the hit.
- Sheriff: Gun, cooldown 1.0 s, range 250, 100 damage, 3 bullets, raycast hit.
- Innocents cannot attack and never receive a weapon.
- Killer and Sheriff own their weapon at the start of the combat phase, but it starts **hidden
  (unequipped)**. Press **Q** to equip it and press **Q** again to unequip/holster it. A hidden
  weapon is removed from the character and backpack, so other players do not see it. A hidden weapon
  cannot attack. Hiding a weapon does **not** change the real role. Equip requests are server-checked
  (round state, alive, real role, owned weapon) and have a short cooldown (`Config.EquipCooldown`)
  against spam. A player promoted to Sheriff mid-round also gets a hidden Gun and equips it with Q.
- The role assignment is server-authoritative. The role roulette is presentation only: each client
  receives only its own role and never sees another player's role through the animation.
- Joining during RoleReveal/Preparation makes the player a spectator for that round (lobby, no role,
  no weapon); they play the next round. Leaving during RoleReveal/Preparation cancels the round
  safely and returns to Intermission. Mid-round leaves keep the existing rules (Killer leaves ->
  Innocents win; Sheriff leaves -> living Innocent promoted).
- Players that join mid-round wait in the lobby as spectators and play the next round.
- Dead players see an overview camera and stay as spectators.

Controls: click (or tap) to attack while alive as Killer or Sheriff with the weapon equipped.
Press Q to equip or unequip (hide) your weapon. No jump (jump is disabled).

## Architecture

```
src/
  shared/
    Config.luau            tuning values: times, camera offsets, weapon stats
    Types.luau             shared string constants: Role, State, Winner, Feedback
  server/
    Remotes.luau           RemoteEvent references in ReplicatedStorage.PM_Remotes
    CharacterService.luau  character spawn, teleport, WalkSpeed, jump disabled
    RoleService.luau       random role assignment and role lookup
    WeaponService.luau     owns weapon state (owned, equipped/hidden, ammo), builds Knife/Gun
                           Tool placeholders, grip weld, removal; gameplay state is separate
                           from the visual Tool model (for future pixel-art weapon sprites)
    CombatService.luau     attack validation, knife arc + LOS, gun raycast, damage, death
    RoundService.luau      Intermission -> RoleReveal -> Preparation -> Round -> PostRound
                           state machine, personal snapshots, win checks, join/leave handling
    ServerMain.server.luau boots all server modules (character hook, remotes, loop)
  client/
    ClientMain.client.luau wires the client modules, receives StateUpdate/Notify
    CameraController.luau  scriptable top-down camera, aim point from screen position
    HudController.luau     placeholder pixel-style HUD: phase label, countdown, role card,
                           toasts, death overlay, result banner
    RoleRoulette.luau      private client-side slot-machine role reveal animation
    InputController.luau   mouse/touch -> Attack remote (only when allowed)
    EffectsController.luau placeholder attack effects (slash, tracer, hit flash)
  tests/
    RunTest.server.luau    test-only harness; does nothing in normal play
tools/                     MCP helpers, deploy script, test runners, live test helpers,
                           captures (see TESTING.md)
PixelMystery.rbxl          saved Roblox Studio place (backup / play copy)
```

### Roblox Studio instance tree

```
ReplicatedStorage
  PM_Shared            (Folder)  Config, Types
  PM_Remotes           (Folder)  StateUpdate, RequestState, Notify, Attack, Equip, CombatFeedback
ServerScriptService
  PM_Server            (Folder)  Remotes, CharacterService, RoleService, WeaponService,
                                 CombatService, RoundService, ServerMain (Script)
  PM_Tests             (Folder)  RunTest (Script)
StarterPlayer.StarterPlayerScripts
  PM_Client            (Folder)  ClientMain (LocalScript), CameraController,
                                 HudController, RoleRoulette, InputController, EffectsController
Workspace
  PM_Map               (Folder)  placeholder arena + lobby (built by tools/build-map.luau)
```

### Server-client messages (RemoteEvents)

| Remote | Direction | Purpose |
|---|---|---|
| `StateUpdate` | Server -> client | personal snapshot: state, time, round, own role, alive, weapon, equipped, ammo, result (weapon data only in Round) |
| `RequestState` | Client -> server | ask for a snapshot on join |
| `Notify` | Server -> client | short HUD toast message |
| `Attack` | Client -> server | aim point on the player's plane; server validates everything (weapon must be equipped) |
| `Equip` | Client -> server | toggle equip/unequip of the player's own weapon; no arguments; server validates everything |
| `CombatFeedback` | Server -> all | visual effect events: `KnifeSwing`, `KnifeHit`, `GunShot` |

Replicated weapon visibility for every client uses character attributes on the player's character:
`PM_Weapon` (weapon name while equipped, nil while hidden) and `PM_WeaponEquipped` (boolean). When a
weapon is hidden, the Tool is destroyed, `PM_Weapon` is cleared (the weapon name and role are not
replicated) and `PM_WeaponEquipped` becomes `false`. Future pixel-art character/weapon sprite code
can read these attributes without changing the gameplay rules.

Test-only: a string payload `"PM_FOCUS"` on `Attack` is ignored by `CombatService`
and read by `RunTest` to identify the watched client.

## Dependencies

- **Roblox Studio** (with the Studio MCP server enabled for the tool scripts) to run and test.
- **Node.js 18+** (no npm packages needed; tools use only built-in modules).
- **Git**; **GitHub CLI (`gh`)** is optional, only helpful for repo setup.
- **bash** (Git Bash on Windows) for the `.sh` helpers.

No npm install step. No paid services. No credentials live in this repository.

## Setup on a new PC

1. Install Roblox Studio, Node.js and Git. Install GitHub CLI if you want to create repos or log in easily.
2. Log in to GitHub: `gh auth login` (choose HTTPS and "Login with a web browser").
3. Clone the repository: `git clone https://github.com/KEO-1st/PixelMystery.git`
   (Use a Git credential helper or `gh auth setup-git` so pushes do not ask for a password each time.)
4. Open `PixelMystery.rbxl` in Roblox Studio.
5. If the place is empty or new, run `tools/setup-instances.luau` and `tools/build-map.luau`
   with `node tools/luau.mjs tools/setup-instances.luau Edit` in the Edit DataModel
   (the committed place already has them).
6. Deploy the local source into Studio: `node tools/deploy.mjs` (or `node tools/deploy.mjs WeaponService` for one file).
7. Run a quick check: `node tools/quick-check.mjs`.
8. Start a play test: press **Play** in Studio (or use a test runner in TESTING.md).

### Editing workflow

Local `src/` is the source of truth. The Studio place is a copy.

1. Edit files under `src/`.
2. Deploy: `node tools/deploy.mjs` (or with a filter for the changed file).
3. Test (see TESTING.md).
4. Save the place in Studio: `node tools/studio.mjs save_place '{}'`.
5. Commit and push with `bash tools/git-sync.sh "type: short message"` (or plain git).
6. Update `DEVLOG.md` and `PROJECT_STATUS.md`.

## Documentation

- `AGENTS.md` - permanent rules and handoff steps for any AI agent.
- `PROJECT_STATUS.md` - what is done, what is broken, what is next.
- `DEVLOG.md` - dated history of changes, tests and decisions.
- `TESTING.md` - test tiers, commands, expected results, Studio MCP notes.
