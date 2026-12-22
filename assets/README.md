# PixelMystery artwork pipeline

This folder holds all incoming, approved and processed artwork for the 2.5D pixel world.
The pipeline is free: Node.js built-ins only, no npm packages, no paid services.

**The pipeline never approves or integrates artwork by itself.** Only files in
`assets/approved/` are processed. Files in `assets/incoming/` stay untouched until you
approve them.

## Folder structure

```
assets/
  incoming/                 drop new artwork here (one sub-folder per category)
    floors/                 floor_<zone>.png            e.g. floor_plaza.png
    architecture/           wall_<zone>.png             e.g. wall_plaza.png
    props/                  prop_<name>.png  or  props_sheet.png + props_sheet.json
    characters/             character_<name>.png        (prepared only; not in game yet)
    weapons/                weapon_<name>.png           (prepared only; not in game yet)
    ui/                     ui_<name>.png               (prepared only; not in game yet)
    foliage/                foliage_<name>.png          trees, bushes, flowers, vines (lobby island)
    ground/                 ground_<name>.png           isometric ground tiles, steps, dock pieces
    terrain/                terrain_<name>.png          cliffs, rock chunks, rocks, pebbles
    structures/             struct_<name>.png           arch, fountain, bridge, bench, crates, ...
  approved/                 the same sub-folders; you move files here to approve them
  reference/                pristine reference art (concept image and environment sheet); never processed
  sheetmaps/                JSON crop maps for sprite sheets (for example lobby_island.json)
  previews/                 generated previews: contact sheets + 32/48/64 color comparisons (git-ignored)
  processed/
    tiles/                  1x art-pixel floor and wall tiles
    props/                  1x prop sprites + props_atlas.png (160x56)
    foliage/ ground/ terrain/ structures/   1x soft sprite art cut from sheets
    characters/ weapons/ ui/
    roblox/                 4x nearest-neighbor upload copies + IMPORT.md (generated)
  manifest.json             generated: every asset, its size, source hash, output files, Roblox ID
```

`src/client/PixelWorldAssets.luau` is the generated central mapping (zone -> Roblox image ID).
Replacing an image never needs a game-code edit: process it, upload it, link its ID.

## First integration targets (current game pass: Plaza and Lobby)

1. **Floor tiles** (`floors/`) - one seamless square tile per zone.
2. **Architecture tiles** (`architecture/`) - one seamless square tile per zone.
3. **Environmental props** (`props/`) - one sprite per prop, or one sheet.

Floor and wall tiles are 16x16 art pixels (one world pixel = 0.16 studs). Use the same
art style and palette as the characters (hard pixels, limited palette, no blur).

### Required input files

| What | File name | Art size (1x) | Notes |
|---|---|---|---|
| Plaza floor | `incoming/floors/floor_plaza.png` | 16x16 tile | seamless, opaque |
| Lobby floor | `incoming/floors/floor_lobby.png` | 16x16 tile | seamless, opaque |
| Plaza wall | `incoming/architecture/wall_plaza.png` | 16x16 tile | seamless, opaque brick/plaster |
| Lobby wall | `incoming/architecture/wall_lobby.png` | 16x16 tile | seamless, opaque |
| Fountain | `incoming/props/prop_fountain.png` | 40x36 | transparent background |
| Column | `incoming/props/prop_column.png` | 18x56 | transparent background |
| Plant | `incoming/props/prop_plant.png` | 24x32 | transparent background |
| Lantern | `incoming/props/prop_lantern.png` | 12x36 | transparent background |
| Bench | `incoming/props/prop_bench.png` | 40x22 | transparent background |
| Banner | `incoming/props/prop_banner.png` | 16x36 | transparent background |

Prop sprites stand on the ground: keep the bottom of the object at the bottom edge of its
rectangle. If your prop image has a different size or aspect, the pipeline crops the
transparent border, scales it with nearest-neighbor to fit, and aligns it bottom-center.

### Recommended export from Google Flow / Nano Banana

- Generate on a clear pixel grid (16x16 logical pixels for tiles; the prop sizes above).
- Export PNG with **hard pixels**: no anti-aliasing, no blur, no soft shadows.
- Scale with **nearest-neighbor to 4x or 8x** (for example 16x16 -> 64x64 or 128x128,
  40x36 -> 160x144 or 320x288), or export at 1x. The pipeline samples the exact block
  centers, so the 1x art pixels stay exact and the layout is preserved.
- Other sizes still work, but the pipeline crops and nearest-fits them (a warning is shown).
- Props must have a **transparent background** (PNG alpha). Semi-transparent pixels are
  hardened at alpha 128 (configurable).
- Tiles must be **square and seamless** (edges must tile without a visible seam).

### Optional metadata (sidecar JSON)

Put a JSON file next to the image with the same name: `floor_plaza.json`, `prop_plant.json`, ...
All fields are optional.

```json
{
  "pixelSize": [16, 16],
  "alphaThreshold": 128,
  "crop": true,
  "seamless": true,
  "align": "bottom",
  "source": "Google Flow, prompt ...",
  "notes": "free text"
}
```

- `pixelSize` overrides the target art size `[width, height]`.
- `alphaThreshold`: pixels with alpha below this become fully transparent (default 128).
- `crop`: `true` (default) crops transparent borders before fitting sprites; `false` stretches.
- `align`: `"bottom"` (default for props), `"center"`, or `"top"`.
- `source`, `notes`: stored in the manifest.

### Prop sheet option (`props_sheet.png` + `props_sheet.json`)

Instead of six files you can submit one grid sheet:

```json
{
  "cols": 6,
  "rows": 1,
  "cell": [160, 144],
  "order": ["Fountain", "Column", "Plant", "Lantern", "Bench", "Banner"],
  "crop": true,
  "alphaThreshold": 128
}
```

- `cell` is the size of one grid cell in **source pixels**.
- `order` lists the prop in each cell, left-to-right, top-to-bottom.
- Each cell is cropped and fitted to the prop's art size. Cells can be larger than the
  prop size; keep the sprite inside its cell with a transparent margin.
- The pipeline then builds `processed/props/props_atlas.png` in the layout of
  `PixelWorldArt.PROP_RECTS` (Fountain 40x36 at 0,0; Column 18x56 at 40,0; Plant 24x32 at
  58,0; Lantern 12x36 at 82,0; Bench 40x22 at 94,0; Banner 16x36 at 134,0).

## Step-by-step workflow

1. **Drop** new images into `assets/incoming/<category>/`.
2. **Check** them: `node tools/asset-pipeline.mjs scan`
   Shows incoming files, problems and warnings. Nothing is changed.
3. **Approve** the images you like (copy the file names from the scan output):
   `node tools/asset-pipeline.mjs approve floor_plaza.png prop_fountain.png`
   This moves the images (and their sidecar JSON) from `incoming/` to `approved/`.
   You can also move them by hand in Explorer. Files left in `incoming/` are never processed.
4. **Process** everything approved:
   `node tools/asset-pipeline.mjs process`
   This makes the 1x art PNGs, the 4x Roblox copies, the props atlas (when all six props
   exist), `assets/manifest.json`, `assets/processed/roblox/IMPORT.md` and the Luau map.
5. **Upload** the PNGs from `assets/processed/roblox/` to Roblox (Creator Dashboard ->
   Development Items -> Images, or drag them into Studio). The file names are
   `<asset-id>@4x.png`, for example `floor_plaza@4x.png`. `IMPORT.md` lists every file.
6. **Link** each uploaded image ID:
   `node tools/asset-pipeline.mjs link floor_plaza rbxassetid://1234567890`
   The Luau map is regenerated. Deploy with `node tools/deploy.mjs` (or
   `node tools/deploy.mjs PixelWorldAssets`).
7. **Fallback**: any asset without a linked ID keeps its code-generated placeholder, so
   partial uploads are safe. Use `node tools/asset-pipeline.mjs unlink <id>` to go back to
   the placeholder. If you replace an approved image, process resets its link; upload and
   link the new version again.
8. **Validate** any time: `node tools/asset-pipeline.mjs validate` (also part of the quick
   check) and `node tools/asset-pipeline.mjs status`.

Approval rule: the props atlas is used only when **all six** prop sprites are approved and
processed. Floors and walls are independent per zone.

Other commands:

- `node tools/asset-pipeline.mjs init` - (re)create the folders, manifest and Luau map.
- `node tools/asset-pipeline.mjs self-test` - full end-to-end test in a temp folder with
  synthetic images. It never touches project artwork.

## Soft sprite assets (floating lobby island)

The floating lobby island concept uses four new sprite categories. Their sources are soft painted
art (not a strict pixel grid), so they use the **soft sprite model** instead of the old nearest
sampling. The old categories (`floors`, `architecture`, `props`) keep their old behavior as fallback.

| Category | Prefix | Folder (incoming/approved) | Processed folder | Content |
|---|---|---|---|---|
| foliage | `foliage_` | `foliage/` | `processed/foliage/` | trees, bushes, flowers, reeds, vines, pots |
| ground | `ground_` | `ground/` | `processed/ground/` | isometric ground tiles, steps, kerbs, planks, dock platforms |
| terrain | `terrain_` | `terrain/` | `processed/terrain/` | cliff blocks, floating cliff chunks, rocks, pebbles |
| structures | `struct_` | `structures/` | `processed/structures/` | arch, fountain, bridge, bench, crates, signpost, notice board, lanterns, crane, fence |

**Pixel density rule.** One world art pixel = 0.16 studs, the same as the characters. Each asset
has an explicit target size in art pixels (chosen per asset, so its in-world size is right). The
pipeline never divides every source by a fixed number. The sheet map holds the target size.

**Soft sprite conversion** (approved chain, defaults in `tools/assets/rules.mjs`
`SOFT_SPRITE_DEFAULTS`; implementations in `tools/assets/pixel.mjs`):

1. Crop the item from the sheet (exact crop box from the sheet map).
2. Area-average downscale to the target size, then an unsharp mask (`sharpen: 0.9`,
   `sharpenThreshold: 3`) for crisp edges with clean flats (`fit: contain` keeps the aspect and
   aligns the sprite bottom-center; `fit: fill` stretches to the exact target, used for 2:1
   isometric tiles).
3. Gated shadow handling (`shadowMode: gated`, the default): only a dark semi-transparent pixel
   with no opaque pixel within 1 px counts as cast shadow. It is tinted toward `shadowColor`
   (tint 0.55) and its alpha snapped to five soft bands (`shadowBands` 0/48/96/144/192, never
   fully opaque). Dark semi-transparent edge pixels next to opaque art are hardened like normal
   edges instead of being tinted, so foliage/cliff edges keep their shape. Light semi-transparent
   pixels (glow, water highlight) use the normal alpha threshold. Fallbacks per asset: `smart`
   (old banded shadow), `hard` (remove all semi-transparent pixels), `keep` (leave alpha).
4. Adaptive palette reduction to `paletteColors` (approved: **48**): weighted k-means in
   CIELAB seeded from median cut (`paletteMethod: adaptive`, no dithering). `paletteMethod:
   median` keeps the old median-cut behaviour as a fallback. Previews still show 32/48/64.
5. Outputs: 1x art PNG, 4x nearest-neighbor Roblox copy, manifest entry (method, palette
   method/colors, sharpen and shadow stats), Luau map entry under
   `PixelWorldAssets.Sprites[id]` (nil image until linked).

Sidecar JSON for a single soft sprite (in `incoming/<category>/` or `approved/<category>/`):

```json
{
  "pixelSize": [48, 24],
  "fit": "fill",
  "sharpen": 0.9,
  "shadowMode": "gated",
  "paletteMethod": "adaptive",
  "paletteColors": 48,
  "source": "lobby_island sheet",
  "notes": "free text"
}
```

`pixelSize` is required for the four soft categories. `paletteColors` defaults to 48 when omitted.

### Sheet maps (`assets/sheetmaps/<id>.json`)

A sheet map lists the crop of every object on one sheet image and its target art size. The
reference images are stored in `assets/reference/` (copies; the originals are never changed).

```json
{
  "id": "lobby_island",
  "source": "reference/lobby_environment_sheet.png",
  "paletteColors": 48,
  "items": [
    { "id": "foliage_sakura_great", "category": "foliage", "crop": [57, 35, 471, 464],
      "target": [160, 160], "scale": 2, "hero": true, "fit": "contain", "notes": "Great pink sakura" }
  ]
}
```

- `crop` is `[x, y, width, height]` in source pixels. `target` is `[width, height]` in art pixels.
- Item ids must use their category prefix (`foliage_`, `ground_`, `terrain_`, `struct_`).
- `paletteColors` at map level is the palette for previews and for extracted sidecars (approved: 48).
- `scale` records how the target was derived from the Phase 1 target (`round(base * scale)`).
  Approved lobby rule: `scale: 1.5` for every item, `scale: 2` plus `hero: true` for the 18 hero
  items (great/major sakura and trees, fountain, arch, bridge, notice board, crane, major cliff
  pieces, big rock, large dock structures). The quick check enforces this for `lobby_island`.

Sheet map commands (none of them approves, processes or uploads anything by itself):

| Command | What it does |
|---|---|
| `preview <map-id>` | Cuts every item and writes `assets/previews/<map-id>/`: `contact-sheet.png`, `contact-32-colors.png`, `contact-48-colors.png`, `contact-64-colors.png`, `compare-detail.png`, `index.md`, `report.json`. Never changes the sheet, manifest or approved files. Options: `--palettes 32,48,64`, `--detail id,id`, `--zoom 2`, `--detail-zoom 4`, `--chosen 48`. |
| `extract <map-id> [item-id...]` | Writes source-resolution crops as PNG plus sidecar JSON into `assets/incoming/<category>/`. These files wait for the normal `approve` step. `--overwrite` replaces an existing incoming file. |
| `detect-sheet <png> [map-id]` | Finds separate objects from the alpha channel of a sheet (dilation + connected areas) and prints the crops. With `map-id` it writes a draft map to `assets/sheetmaps/<map-id>.json` that you then rename and size. |

The current lobby map is `assets/sheetmaps/lobby_island.json` (64 items cut from the environment
sheet). All 64 crops were extracted to `incoming/`, approved by the user, processed (2026-12-22)
into `processed/{foliage,ground,terrain,structures}/` with 4x upload copies in
`processed/roblox/IMPORT.md`, **uploaded to Roblox (64/64, 0 failures) and linked** — every
`PixelWorldAssets.Sprites` entry now has a real image ID, deployed to Studio and visually
sampled in a Play client. Approved sources remain in `assets/approved/` so any asset can be
replaced and reprocessed (changing a source resets its link; re-upload and re-link).
Upload route used: Studio Assistant `upload_image` accepts only http(s) URLs, so serve
`assets/processed/roblox/` from a local http server (e.g. a tiny Node static server on
127.0.0.1), upload `http://127.0.0.1:<port>/<id>@4x.png` URLs in batches, then `link` each
returned ID. The game does not render island sprites in the world yet (Phase 4/5).
Missing artwork that is not on the sheet is listed with prompts in `assets/MISSING_ASSETS.md`.

### Quality investigation tooling (approved and integrated)

The Phase 1 previews looked softer than the source sheet. The investigation compared conversion
methods at the intended display size and the user approved the result on 2026-12-22: **area
downscale + unsharp 0.9 -> gated shadow -> adaptive CIELAB palette 48, at 0.16 studs/px, with
1.5x targets for all lobby items and 2x for the 18 hero items**. That chain is now the pipeline
default (`tools/assets/pixel.mjs`, `SOFT_SPRITE_DEFAULTS` in `rules.mjs`) and the `lobby_island`
sheet map stores the approved targets. Canonical previews are regenerated with
`node tools/asset-pipeline.mjs preview lobby_island` (git-ignored `assets/previews/lobby_island/`:
`contact-48-colors.png`, `compare-detail.png`, plus 32/64 comparisons). No lobby asset has been
extracted, approved, processed or uploaded yet.

`tools/asset-quality-lab.mjs` and `tools/assets/lab.mjs` remain as archived, read-only
investigation tooling (they reproduce the Phase 1-relative measurements; the lab delegates its
sharpen/gated/adaptive implementations to `pixel.mjs`). They never approve, extract, process or
upload anything; images go to git-ignored `assets/previews/lobby_island/lab/`. Findings:
`assets/QUALITY_INVESTIGATION.md`.

## What the pipeline does to each image

- Decodes PNG (RGB, RGBA, gray, gray-alpha, palette; non-interlaced).
- Hardens alpha (fully transparent or fully opaque, no soft edges).
- Converts to genuine pixel-art resolution:
  - integer-multiple source (recommended): exact nearest-neighbor block sampling;
  - other source: crop transparent border, nearest-neighbor uniform fit, bottom-center align.
- Preserves transparency for props.
- Crops sprites from sheets and prepares the props atlas.
- Validates names, zones, prop names, dimensions, aspect, transparency and palette size.
- Writes 1x art files, 4x nearest-neighbor Roblox copies, the manifest and the Luau map.

## Rules that the pipeline enforces

- File names and keys must match the game: zones `plaza` and `lobby`, props `fountain`,
  `column`, `plant`, `lantern`, `bench`, `banner` (see `tools/assets/rules.mjs`), and the soft
  categories `foliage_`, `ground_`, `terrain_`, `struct_`. Soft sprite files need a `pixelSize`.
- Sheet maps must be valid: known sprite category, correct id prefix, crop inside the sheet image,
  positive whole-number target size (`validate` and the quick check enforce this).
- The prop layout in `tools/assets/rules.mjs` must match `PixelWorldArt.PROP_RECTS` in
  `src/client/PixelWorldArt.luau`; the quick check fails if they drift apart.
- Roblox upload copies are always 4x nearest-neighbor; the game scales the atlas rects by
  the same factor (`PixelWorldAssets.PropsAtlas.scale`).
