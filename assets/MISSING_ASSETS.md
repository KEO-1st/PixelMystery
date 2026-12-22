# Missing assets for the floating lobby island

The 64 usable objects on the environment sheet are cut by `assets/sheetmaps/lobby_island.json`.
The list below holds artwork that the approved concept needs but the sheet does **not** contain.

All sizes are in art pixels (1 art pixel = 0.16 studs at the character-scale reference). Generate
each image as original pixel art in the same style and palette as the environment sheet: soft
painted pixel-art, crisp silhouette, limited colors (32-64), no text, no watermark. For sprites,
use a transparent background (PNG alpha). To add one: save it as `assets/incoming/<category>/<id>.png`
with a sidecar JSON that has `"pixelSize": [w, h]`, then `scan` -> `approve` -> `process`.
All prompts are written for Nano Banana (or Google Flow). Adjust wording freely.

## 1. Water and waterfalls (category `ground` or `structures`)

| Asset id | Target (art px) | Used for | Suggested prompt |
|---|---|---|---|
| `ground_water_tile_a` | 48x24 | Pond and stream surface, isometric tile | "Isometric 2:1 diamond water tile, calm light blue pond water with small white ripples and a few lily pads, soft painted pixel art, 32-64 colors, transparent background, no text, game asset, top-down 2.5D isometric view, seamless style" |
| `ground_water_tile_b` | 48x24 | Stream surface, faster water variant | "Isometric 2:1 diamond water tile, flowing stream water with diagonal white foam streaks, turquoise and light blue, soft painted pixel art, 32-64 colors, transparent background, no text, game asset, top-down 2.5D isometric view" |
| `ground_water_edge_a` | 48x24 | Pond rim with water edge and grass | "Isometric 2:1 diamond water edge tile, half water half grassy stone bank with rounded gray stones, soft painted pixel art, 32-64 colors, transparent background, no text, game asset, top-down 2.5D isometric view" |
| `struct_waterfall_short` | 16x32 | Small waterfall from the pond terrace to the stream | "Small vertical pixel-art waterfall strip, white and light blue falling water with foam at the bottom, soft painted style, 32 colors, transparent background, no text, game asset, front view" |
| `struct_waterfall_tall` | 24x64 | Two tall waterfalls off the island cliff edge | "Tall vertical pixel-art waterfall strip falling off a cliff, white and cyan water streaks with mist at the bottom, soft painted style, 32 colors, transparent background, no text, game asset, front view" |
| `struct_fountain_water_frames` | 32x32 | Fountain water animation sheet (4 frames in a row, each 32x32) | "Sprite sheet of 4 animation frames, each 32x32 pixels, 3-tier stone fountain water spray and falling water loop, light blue and white pixel art, soft painted style, 32 colors, transparent background, evenly spaced frames in one row, no text" |

## 2. Island underside and backdrop (category `terrain` or `ground`)

| Asset id | Target (art px) | Used for | Suggested prompt |
|---|---|---|---|
| `terrain_island_underside` | 96x64 | Dark jagged rock underside of the floating island | "Floating island underside, dark jagged layered rock pointing down, hanging roots and vines, mossy top edge, soft painted pixel art, 32-48 colors, transparent background, no text, game asset, front view, wide" |
| `terrain_island_root_hanging` | 16x32 | Hanging roots under the island edge | "Single cluster of hanging tree roots and thin vines with a few leaves, dark brown and green, soft painted pixel art, 32 colors, transparent background, no text, game asset, front view" |
| `ground_cloud_sea_tile` | 64x24 | Cloud sea backdrop strip (tileable horizontally) | "Seamless horizontally tileable sea of soft clouds, pastel white and lavender clouds at sunset, wide thin strip, soft painted pixel art, 32 colors, opaque, no text, game asset" |

## 3. Boats and dock extras (category `structures`)

| Asset id | Target (art px) | Used for | Suggested prompt |
|---|---|---|---|
| `struct_sailboat` | 64x56 | Masted sailboat moored at the right side of the dock | "Small wooden sailboat with one cream sail and a short mast, side view, soft painted pixel art, 32-48 colors, transparent background, no text, game asset, front view" |
| `struct_rowboat` | 36x18 | Rowboat floating below the dock | "Small empty wooden rowboat with two oars, side view, soft painted pixel art, 32 colors, transparent background, no text, game asset, front view" |
| `struct_dock_ladder` | 12x24 | Dock ladder at the water edge | "Small wooden dock ladder with four rungs, front view, soft painted pixel art, 32 colors, transparent background, no text, game asset" |
| `struct_dock_ramp` | 32x16 | Ramp from the grass terrace to the dock | "Isometric wooden dock ramp, sloped planks with side beams, soft painted pixel art, 32 colors, transparent background, no text, game asset, top-down 2.5D isometric view" |
| `struct_mooring_post` | 8x14 | Rope post at the dock edge | "Short wooden mooring post with a rope coil, front view, soft painted pixel art, 32 colors, transparent background, no text, game asset" |

## 4. Paths, plaza and garden pieces (category `ground` or `structures`)

| Asset id | Target (art px) | Used for | Suggested prompt |
|---|---|---|---|
| `ground_tile_dirt_plain` | 48x24 | Dirt field on the north-east plateau | "Isometric 2:1 diamond plain dirt tile, warm tan soil with small pebbles, soft painted pixel art, 32 colors, transparent background, no text, game asset, top-down 2.5D isometric view" |
| `ground_tile_grass_dirt_edge` | 48x24 | Grass edge over dirt (transition tile) | "Isometric 2:1 diamond tile, grass top edge meeting bare dirt below, soft painted pixel art, 32 colors, transparent background, no text, game asset, top-down 2.5D isometric view" |
| `ground_kerb_straight` | 32x16 | Straight stone kerb / pond retaining wall | "Isometric 2:1 straight stone kerb segment with grass on the top edge, soft painted pixel art, 32 colors, transparent background, no text, game asset, top-down 2.5D isometric view" |
| `ground_plaza_mosaic` | 96x48 | Large round stone mosaic disc at the plaza center | "Isometric 2:1 diamond plaza floor with a round interlocking cobble mosaic medallion in warm beige and gray stone, soft painted pixel art, 32-48 colors, transparent background, no text, game asset, top-down 2.5D isometric view" |
| `ground_pond_rim` | 32x16 | Stone rim for the pond terrace | "Isometric 2:1 stone pond rim segment, rounded gray stones with moss, soft painted pixel art, 32 colors, transparent background, no text, game asset, top-down 2.5D isometric view" |
| `struct_well` | 24x28 | Small well / stone pedestal on the south terrace | "Small round stone well with wooden roof and bucket, soft painted pixel art, 32-48 colors, transparent background, no text, game asset, front view" |

## 5. More foliage (category `foliage`)

| Asset id | Target (art px) | Used for | Suggested prompt |
|---|---|---|---|
| `foliage_sakura_sapling` | 24x28 | Small sakura tree near the pond terrace | "Young small pink cherry blossom tree, soft painted pixel art, 32 colors, transparent background, no text, game asset, front view" |
| `foliage_bamboo_cluster` | 16x36 | Tall greenery behind the pond terrace | "Small cluster of three green bamboo stalks with leaves, soft painted pixel art, 32 colors, transparent background, no text, game asset, front view" |
| `foliage_lantern_glow` | 16x24 | Soft warm glow overlay for lanterns (placed additively in game) | "Soft round warm yellow-orange light glow, radial falloff, pixel art halo, transparent background, no hard edges, no text, game asset" |

## 6. Characters (category `characters`, separate pipeline; prepared but not used yet)

The concept shows about 8-10 characters around the island. These are not in the sheet and belong to
the character sprite pipeline (`character_<name>.png`, 96x256 atlas: 4 facings x 2 tracks, 24x32
frames), not to the environment sprite categories.

| Asset id | Target (art px) | Used for | Suggested prompt |
|---|---|---|---|
| `character_lobby_guard` | 24x32 frames | Character standing near the plaza | "Chibi anime pixel-art character, friendly island guard, cream and blue tunic, 4-direction walk and idle sprite sheet, 24x32 pixels per frame, transparent background, no text" |
| `character_lobby_villager` | 24x32 frames | Character near the notice board / dock | "Chibi anime pixel-art character, island villager with straw hat and green apron, 4-direction walk and idle sprite sheet, 24x32 pixels per frame, transparent background, no text" |

## 7. Effects / not on the sheet

| Asset id | Target (art px) | Used for | Suggested prompt |
|---|---|---|---|
| `ground_cloud_shadow` | 64x32 | Soft cloud shadow overlay on the island | "Soft oval cloud shadow, blue-violet semi-transparent soft edge, pixel art, transparent background, no text, game asset" |
| `struct_water_spray` | 24x16 | Splash at the waterfall base | "Pixel-art water splash and foam spray for a waterfall base, white and light blue, soft painted style, 32 colors, transparent background, no text, game asset" |

## Notes

- The concept image and the environment sheet are kept unchanged in `assets/reference/`. Copies of
  the user originals stay in `assets/incoming/lobby/` and are not processed.
- The concept is a JPEG reference, not a texture source. The pipeline decodes PNG only.
- After you generate any item: drop it into `assets/incoming/<category>/`, add a sidecar JSON with
  `pixelSize` (and `paletteColors` when you pick a final palette), and follow `assets/README.md`.
