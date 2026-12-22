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
};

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
