// Central asset rules for the PixelMystery artwork pipeline.
// Change sizes, zone keys, prop layout or folder names here, not in the pipeline code.
// IMPORTANT: PROP_RECTS must match PixelWorldArt.PROP_RECTS in src/client/PixelWorldArt.luau.
// The quick check verifies this so the game and the pipeline can never drift apart.

// Roblox upload copies are scaled by this integer factor with nearest-neighbor.
// The 1x art-pixel image is the source of truth in the repository.
export const ROBLOX_SCALE = 4;

// Category folder layout. "processed" is relative to assets/.
export const CATEGORIES = {
  floors: {
    label: "Floor tiles",
    folder: "floors",
    processed: "processed/tiles",
    prefix: "floor",
    defaultPixelSize: [16, 16],
    seamless: true,
    sprite: false,
  },
  architecture: {
    label: "Architecture tiles",
    folder: "architecture",
    processed: "processed/tiles",
    prefix: "wall",
    defaultPixelSize: [16, 16],
    seamless: true,
    sprite: false,
  },
  props: {
    label: "Environmental props",
    folder: "props",
    processed: "processed/props",
    prefix: "prop",
    defaultPixelSize: null, // per-prop size from PROP_RECTS
    seamless: false,
    sprite: true,
  },
  characters: {
    label: "Characters",
    folder: "characters",
    processed: "processed/characters",
    prefix: "character",
    defaultPixelSize: [96, 256],
    seamless: false,
    sprite: false,
  },
  weapons: {
    label: "Weapons",
    folder: "weapons",
    processed: "processed/weapons",
    prefix: "weapon",
    defaultPixelSize: [32, 16],
    seamless: false,
    sprite: false,
  },
  ui: {
    label: "UI",
    folder: "ui",
    processed: "processed/ui",
    prefix: "ui",
    defaultPixelSize: [32, 32],
    seamless: false,
    sprite: false,
  },
  // ---- Floating lobby island artwork (concept + environment sheet) ----
  // New sprite categories use explicit target sizes (sidecar pixelSize or a sheet map).
  // The target size is chosen per asset so the visual pixel density stays near the
  // character reference (PIXEL_STUDS = 0.16 studs per art pixel). Do not auto-divide by 6.
  foliage: {
    label: "Trees, bushes and plants",
    folder: "foliage",
    processed: "processed/foliage",
    prefix: "foliage",
    defaultPixelSize: null,
    seamless: false,
    sprite: true,
  },
  ground: {
    label: "Ground tiles and platforms",
    folder: "ground",
    processed: "processed/ground",
    prefix: "ground",
    defaultPixelSize: null,
    seamless: false,
    sprite: true,
  },
  terrain: {
    label: "Cliffs, rocks and island terrain",
    folder: "terrain",
    processed: "processed/terrain",
    prefix: "terrain",
    defaultPixelSize: null,
    seamless: false,
    sprite: true,
  },
  structures: {
    label: "Buildings and built props",
    folder: "structures",
    processed: "processed/structures",
    prefix: "struct",
    defaultPixelSize: null,
    seamless: false,
    sprite: true,
  },
};

// Categories whose sources are soft painted art and are converted with the improved model:
// area-average downscale + unsharp, gated shadow handling and adaptive palette reduction.
// floors/architecture/props keep the original nearest-neighbor behavior as fallback.
export const SOFT_SPRITE_CATEGORIES = ["foliage", "ground", "terrain", "structures"];

// Pixel density reference. One world art pixel = 0.16 studs, the same as characters.
export const PIXEL_STUDS = 0.16;

// Palette sizes used in the conversion previews. The approved final palette is 48 colors.
export const PALETTE_OPTIONS = [32, 48, 64];

// Lobby island target-size rule (approved 2026-12-22, see assets/QUALITY_INVESTIGATION.md):
// every item uses 1.5x its Phase 1 target, hero items use 2x. Hero ids are marked per item
// ("hero": true, "scale": 2) in assets/sheetmaps/lobby_island.json; all other items are
// "scale": 1.5. The quick check enforces this rule for the lobby_island map.
export const LOBBY_ISLAND_DEFAULT_SCALE = 1.5;
export const LOBBY_ISLAND_HERO_SCALE = 2;
export const LOBBY_ISLAND_HERO_IDS = [
  "foliage_sakura_great",
  "foliage_sakura",
  "foliage_cherry_weeping",
  "foliage_tree_purple",
  "foliage_tree_green",
  "struct_fountain",
  "struct_arch",
  "struct_bridge",
  "struct_notice_board",
  "struct_crane",
  "terrain_cliff_grass",
  "terrain_cliff_corner",
  "terrain_cliff_path",
  "terrain_cliff_float_vines",
  "terrain_cliff_float_dark",
  "terrain_rock_big",
  "ground_dock_set",
  "ground_platform_wood",
];

// Defaults for soft sprite processing. Can be overridden per asset in the sidecar JSON.
// Approved conversion chain (quality investigation, 2026-12-22):
//   area downscale -> unsharp 0.9 (threshold 3) -> gated shadow -> adaptive CIELAB palette 48.
// "smart" shadow mode and the median-cut palette remain available per asset as fallbacks.
export const SOFT_SPRITE_DEFAULTS = {
  downscale: "area-sharp",      // area-average downscale followed by an unsharp mask
  sharpen: 0.9,                 // unsharp amount applied after the area downscale
  sharpenThreshold: 3,          // RGB differences at or below this are left alone
  fit: "contain",               // keep aspect, bottom-center on the target canvas; "fill" stretches
  align: "bottom",
  shadowMode: "gated",          // gated = only dark semi pixels away from opaque edges are shadow; smart/hard/keep = fallbacks
  shadowMaxLuminance: 100,      // gated: semi-transparent pixels darker than this can be shadow
  shadowTint: 0.55,             // how far gated shadow pixels move toward shadowColor
  shadowColor: [24, 20, 44],
  shadowBands: [0, 48, 96, 144, 192], // five soft alpha levels for gated shadows (never opaque)
  shadowGap: 1,                 // gated: no opaque pixel within this Chebyshev distance means cast shadow
  opaqueCut: 200,               // gated: alpha at or above this counts as an opaque edge pixel
  paletteColors: 48,            // approved target palette size
  paletteMethod: "adaptive",    // adaptive = CIELAB k-means seeded from median cut; median = old fallback
  paletteWeightGamma: 0.75,     // adaptive palette weight exponent (rare vivid colours count more)
};

// Reference artwork folder (concept art and sheets). Never processed directly.
export const REFERENCE_FOLDER = "reference";
// Sheet maps describe how to cut a multi-object sheet into named asset crops.
export const SHEETMAP_FOLDER = "sheetmaps";
// Generated previews (contact sheets, palette comparisons).
export const PREVIEW_FOLDER = "previews";

// Zones that exist in the game world pass. Keys are the lower-case name used in filenames.
export const FLOOR_ZONES = {
  plaza: { key: "Plaza", pixelSize: [16, 16], tilePx: 16 },
  lobby: { key: "Lobby", pixelSize: [16, 16], tilePx: 16 },
};

export const WALL_ZONES = {
  plaza: { key: "Plaza", pixelSize: [16, 16], tilePx: 16 },
  lobby: { key: "Lobby", pixelSize: [16, 16], tilePx: 16 },
};

// Prop sprite layout, in 1x art pixels. Keep in sync with PixelWorldArt.PROP_RECTS.
export const PROP_RECTS = {
  Fountain: { offset: [0, 0], size: [40, 36] },
  Column: { offset: [40, 0], size: [18, 56] },
  Plant: { offset: [58, 0], size: [24, 32] },
  Lantern: { offset: [82, 0], size: [12, 36] },
  Bench: { offset: [94, 0], size: [40, 22] },
  Banner: { offset: [134, 0], size: [16, 36] },
};

export const PROPS_ATLAS = { width: 160, height: 56, id: "props_atlas" };

export const SIDECAR_DEFAULTS = {
  alphaThreshold: 128,
  crop: true,
};

export function zoneByLower(table, lower) {
  const entry = table[lower];
  return entry || null;
}

export function propByLower(lower) {
  for (const name of Object.keys(PROP_RECTS)) {
    if (name.toLowerCase() === lower) return name;
  }
  return null;
}
