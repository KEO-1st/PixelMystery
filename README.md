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

Floating lobby island: players spawn on `PM_Island` at (0, 300, -850) in the SAME place -
a permanent explorable lobby (plaza/fountain, pond + great sakura terrace, raised plateau,
southern terrace, wooden dock, cliff underside, cloud sea) rendered client-side by
`PixelIslandController` from the linked `PixelWorldAssets.Sprites` at 0.16 studs/px, with
collision geometry built by `tools/build-island.luau` from the shared
`src/shared/IslandLayout.luau`. The match arena stays at the origin, unchanged; rounds
teleport players between the island and the arena (no cross-place teleport). The old
PM_Map lobby room is kept as a fallback if PM_Island is absent. To rebuild the island on a
new machine: deploy `src/`, then run `node tools/luau.mjs tools/build-island.luau Edit`.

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
    PixelArtData.luau      original code-generated pixel art: character atlas (4 facings,
                           2 idle + 4 walk frames), Knife/Gun sprites, palette/skins
    PixelCharacterController.luau  2.5D pixel-art character layer (all players, on in normal play)
    HotbarController.luau  custom hotbar; disables the default Backpack UI
    PixelWorldArt.luau     placeholder pixel tiles/prop sprites + external art hooks
    PixelWorldAssets.luau  GENERATED central asset map (zone/prop -> Roblox image id)
    PixelWorldController.luau  2.5D pixel-art world layer (plaza + lobby first pass)
  tests/
    RunTest.server.luau    test-only harness; does nothing in normal play
tools/                     MCP helpers, deploy script, test runners, live test helpers,
                           captures (see TESTING.md)
  assets/                  artwork pipeline (incoming -> approved -> processed; see assets/README.md)
  asset-pipeline.mjs       artwork pipeline CLI; tools/assets/ holds PNG codec, pixel ops, rules
assets/                    incoming/, approved/, processed/ artwork + manifest.json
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
                                 HudController, RoleRoulette, InputController, EffectsController,
                                 PixelArtData, PixelCharacterController, HotbarController,
                                 PixelWorldAssets, PixelWorldArt, PixelWorldController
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

## 2.5D pixel-art character layer (on in normal play)

The pixel character layer is **ON in normal play for every player**. Each client draws a pixel
sprite for all players' characters (including other players) and hides the default Roblox avatars
locally. Set `ReplicatedStorage.PM_PixelCharacterPrototype = false` only for debugging. The real
character, Humanoid, collision, hit detection, camera and Tools work as before.

Architecture decisions for the first character:

- **Gameplay proxy stays Roblox-native.** The real character, Humanoid, collision, hit detection,
  camera and Tools do not change. The client hides the default 3D parts (`Transparency = 1`) and draws
  a 2D sprite at the same position instead. No gameplay rule depends on the visual layer.
- **Rendering:** a `BillboardGui` attached to `HumanoidRootPart` with a `Pixelated` `ImageLabel`
  (`ResampleMode = Enum.ResamplerMode.Pixelated`). The atlas is an `EditableImage` created at
  runtime from pixel data in `PixelArtData.luau` (`AssetService:CreateEditableImage` +
  `WritePixelsBuffer`, shown through `ImageLabel.ImageContent = Content.fromObject(...)`). This is
  original art generated in code: no external images and no uploads ($0).
- **One character, 4 facings, 8 tracks:** 24x32 pixel chibi, atlases 96x256 (4 frames x 8 tracks:
  down/up/left/right x idle/walk). Idle uses 2 frames, walk uses a 4-frame cycle.
- **Direction and animation:** `Humanoid.MoveDirection` is converted to screen space with the current
  camera's Right/Look vectors. Horizontal-dominant movement picks left/right; vertical-dominant
  movement picks down (toward camera) or up (away from camera, shows the back). The walk cycle keeps
  playing even when a wall blocks movement. Idle keeps the last facing.
- **Separate weapon sprites:** Knife (10x14) and Gun (18x12) live on their own 32x16 atlas. A second
  `ImageLabel` is placed at a per-facing hand anchor (`PixelArtData.HAND_ANCHORS - grip`). Visibility
  follows the replicated character attributes `PM_Weapon` / `PM_WeaponEquipped`, so equipping or
  hiding with Q shows/hides the weapon without redrawing the character.
- **Skins:** palette-only overrides in `PixelArtData.Skins` (`Default`, `Moonlight`). Every skin uses
  the same frames and hand anchors; only the colors change.
- **Live debugging:** the client billboard publishes `PM_Direction`, `PM_Anim`, `PM_Frame`,
  `PM_WeaponSprite`, `PM_Skin` attributes for the live test tools.

What is still placeholder: final character art, more animations (attack/death), lighting integration,
weapon sprites for all poses/attacks, and multiplayer visual testing of the sprite layer.

## 2.5D pixel-art world (first pass: plaza + lobby)

The map parts stay as gameplay proxies (collision, spawns, raycasts unchanged). The client paints
pixel art on them:

- **Floors:** `SurfaceGui` on the top face with a Pixelated `ImageLabel` and a runtime
  `EditableImage` (flagstones + mosaic medallion in the plaza, marble in the lobby).
- **Walls:** brick/plaster face textures on front, back and side faces, plus a stone cap on top.
  Textures are cached per kind and size.
- **Props/decor:** 2.5D `BillboardGui` sprites (fountain, columns, potted plants, lanterns,
  benches) with `AlwaysOnTop = false`, so geometry in front hides them. The plaza pillars and
  pedestal are hidden locally and replaced by sprites; their collision stays.
- **Pixel scale:** one world art pixel = 0.16 studs, the same as characters.
- **Placeholder art:** `PixelWorldArt.luau` generates the current tiles/sprites in code. This is a
  rendering proof, **not final art**. Approved external artwork (Google Flow / Nano Banana) plugs in
  through `ExternalFloorTiles`, `ExternalWallTiles` and `ExternalPropsAtlas` in `PixelWorldArt.luau`.
  The Roblox image IDs live in the generated `PixelWorldAssets.luau`; the free asset pipeline fills
  it (`node tools/asset-pipeline.mjs link <id> rbxassetid://...`). Any asset without a linked ID
  keeps the placeholder. See `assets/README.md` for naming rules and the upload workflow.
- Only the central plaza and the lobby are styled. The other rooms still show placeholder blocks.

## Custom hotbar

- The default Roblox Backpack CoreGui is disabled on the client (`HotbarController.luau`).
- Number keys 1-9 cannot equip tools: Knife and Gun Tools have `ManualActivationOnly = true`
  (server, `WeaponService`). Q remains the only equip/unequip control.
- A minimal 3-slot custom hotbar is drawn at the bottom (slot 1 = weapon, shows READY/HIDDEN and
  Gun ammo). `HotbarController.setSlot(index, data)` is the foundation for the future inventory UI.

## Artwork pipeline (free, approval-gated)

Approved artwork flows through `assets/`: `incoming/` -> (you approve) `approved/` -> `processed/`.

- `node tools/asset-pipeline.mjs scan` detects and validates new images in `assets/incoming/`.
- `node tools/asset-pipeline.mjs approve <file...>` moves chosen files to `assets/approved/`.
- `node tools/asset-pipeline.mjs process` converts approved images to 1x pixel-art resolution
  (nearest-neighbor), hardens alpha, crops sprites and builds the 40x36-layout props atlas,
  writes the 4x upload copies in `assets/processed/roblox/`, `assets/manifest.json` and the
  central Luau map `src/client/PixelWorldAssets.luau`.
- `node tools/asset-pipeline.mjs link <id> rbxassetid://<ID>` records an uploaded image ID.
- `node tools/asset-pipeline.mjs validate` / `status` / `self-test` for checks and the temp test.
- Soft sprite categories for the floating lobby island: `foliage/` (`foliage_`), `ground/`
  (`ground_`), `terrain/` (`terrain_`) and `structures/` (`struct_`). They use the approved soft
  sprite model: area-average downscale + unsharp 0.9 to an explicit target size (0.16 studs per
  art pixel), gated shadow handling, adaptive CIELAB palette reduction (approved: 48 colors;
  previews also show 32/64). Lobby targets are 1.5x the Phase 1 sizes, 2x for the 18 hero items.
  Old categories keep the old behavior, and `smart`/`median` remain per-asset fallbacks.
- Sheet maps (`assets/sheetmaps/<id>.json`) cut a multi-object sheet into named crops.
  `preview <map-id>` writes non-destructive contact sheets and 32/48/64 color comparisons to
  `assets/previews/<map-id>/`; `extract <map-id>` writes crops to `assets/incoming/` and waits for
  approval; `detect-sheet <png>` finds crops from the alpha channel. Reference copies of the
  concept image and environment sheet live in `assets/reference/`.
- The lobby sheet map is `assets/sheetmaps/lobby_island.json` (64 items). Missing artwork and
  Nano Banana prompts: `assets/MISSING_ASSETS.md`.

The pipeline never approves or integrates artwork by itself. First targets: floor tiles,
architecture tiles and environmental props for Plaza and Lobby. Full instructions, naming rules
and metadata: `assets/README.md`. Rules and prop layout: `tools/assets/rules.mjs`.

## Dependencies

- **Roblox Studio** (with the Studio MCP server enabled for the tool scripts) to run and test.
- **Node.js 18+** (no npm packages needed; tools and the asset pipeline use only built-in modules).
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
