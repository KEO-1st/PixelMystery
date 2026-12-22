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

// Categories whose sources are soft painted art and are converted with the new model:
// area-average downscale, smart shadow handling and palette reduction.
// floors/architecture/props keep the original nearest-neighbor behavior as fallback.
export const SOFT_SPRITE_CATEGORIES = ["foliage", "ground", "terrain", "structures"];

// Pixel density reference. One world art pixel = 0.16 studs, the same as characters.
export const PIXEL_STUDS = 0.16;

// Palette sizes used in the conversion previews (user chooses the final one).
export const PALETTE_OPTIONS = [32, 48, 64];

// Defaults for soft sprite processing. Can be overridden per asset in the sidecar JSON.
export const SOFT_SPRITE_DEFAULTS = {
  downscale: "area",            // area-average downscale (true color, anti-aliased source)
  fit: "contain",               // keep aspect, bottom-center on the target canvas; "fill" stretches
  align: "bottom",
  shadowMode: "smart",          // smart = keep shadows with banded alpha and tint; hard = threshold; keep = no change
  shadowMaxLuminance: 110,      // semi-transparent pixels darker than this are treated as shadow
  shadowTint: 0.65,             // how far shadow pixels move toward shadowColor
  shadowColor: [24, 20, 44],
  shadowBands: [0, 80, 144, 255], // alpha below 48 -> 0, below 112 -> 80, below 192 -> 144, else 255
  paletteColors: 48,            // target palette size (32, 48 or 64)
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
