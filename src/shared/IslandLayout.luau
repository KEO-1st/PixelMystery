-- IslandLayout: single source of truth for the floating lobby island.
--
-- Used by BOTH the Edit-time builder (tools/build-island.luau: collision slabs,
-- steps, blockers, prop colliders, spawn point) and the client renderer
-- (PixelIslandController: ground tiles, prop sprites, water, waterfalls, clouds).
-- All coordinates are island-local studs: origin at the plaza centre, +X east,
-- +Z south (toward the default camera). Y values are walkable surface heights;
-- world position = ORIGIN + Vector3.new(x, y, z). Pixel density is 0.16 studs
-- per art pixel everywhere (sprite world size = art px from PixelWorldAssets
-- Sprites * 0.16).
--
-- Geography follows assets/reference/lobby_concept.jpg: round plaza + fountain
-- in the centre, pond/sakura terrace north-west, raised plateau north-east,
-- southern terrace + stream south, dock east. Artwork that does not exist yet
-- (water tiles, waterfalls, boats, well - see assets/MISSING_ASSETS.md) is
-- represented by procedural water/waterfall effects in the client controller,
-- never by pretending the sprite exists. Add real artwork later by linking its
-- id in PixelWorldAssets.Sprites and pointing the entries below at it; the
-- builder/controller pick it up with no geometry changes.
local IslandLayout = {}

IslandLayout.PIXEL = 0.16
-- World position of island-local (0, 0, 0). Far north of and above the match
-- map (which spans roughly x[-66,66], z[-66,88] at y=0) so the two areas never
-- interact visually or physically. Same place, no teleportation between places.
IslandLayout.ORIGIN = Vector3.new(0, 300, -850)

-- Walkable surface elevations (local Y).
IslandLayout.ELEV = {
	plaza = 0,
	pondTerrace = 1,
	plateau = 4,
	southTerrace = -1,
	dock = -2,
}

-- Ground tile zones, in priority order: a tile centre claimed by an earlier
-- zone is skipped by later zones. kind "disc" uses cx/cz/r, "rect" x0..x1/z0..z1.
-- `tiles` is a sprite id or a list cycled deterministically by (column + row).
IslandLayout.TileZones = {
	{ kind = "disc", cx = 0, cz = 0, r = 27.5, elev = 0, tiles = { "ground_tile_stone_c" } },
	{ kind = "rect", x0 = -86, x1 = -38, z0 = -64, z1 = -34, elev = 0.5, tiles = { "ground_tile_dirt_grass_b" } }, -- pond basin floor
	{ kind = "disc", cx = -60, cz = -50, r = 8.5, elev = 1.35, tiles = { "ground_tile_grass_lush" } }, -- sakura mound
	{ kind = "rect", x0 = -40, x1 = -30, z0 = -36, z1 = -20, elev = 0.5, tiles = { "ground_tile_stone_b" } }, -- outlet stream bed
	{ kind = "rect", x0 = -44, x1 = -38, z0 = -20, z1 = 34, elev = -0.5, tiles = { "ground_tile_stone_b" } }, -- west stream bed
	{ kind = "rect", x0 = -75, x1 = 30, z0 = 34, z1 = 42, elev = -1.5, tiles = { "ground_tile_stone_b" } }, -- south stream bed
	{ kind = "rect", x0 = 26, x1 = 34, z0 = 42, z1 = 62, elev = -1.5, tiles = { "ground_tile_stone_b" } }, -- south-east stream bed
	{ kind = "rect", x0 = -10, x1 = 10, z0 = -64, z1 = -36, elev = 0, tiles = { "ground_tile_dirt_grass_a", "ground_tile_dirt_grass_b", "ground_tile_dirt_grass_c" } }, -- north path
	{ kind = "rect", x0 = -24, x1 = -10, z0 = -52, z1 = -34, elev = 0.5, tiles = { "ground_tile_dirt_grass_b" } }, -- pond connector
	{ kind = "rect", x0 = 44, x1 = 68, z0 = -6, z1 = 14, elev = 0, tiles = { "ground_tile_dirt_grass_a", "ground_tile_dirt_grass_c" } }, -- east path
	{ kind = "rect", x0 = 10, x1 = 32, z0 = -52, z1 = -34, elev = 0, tiles = { "ground_tile_grass_lush" } }, -- plateau shoulder
	{ kind = "rect", x0 = 48, x1 = 84, z0 = -62, z1 = -34, elev = 4, tiles = { "ground_tile_dirt_grass_a", "ground_tile_dirt_grass_b", "ground_tile_dirt_grass_c", "ground_tile_grass_patch" } }, -- plateau dirt field
	{ kind = "rect", x0 = 32, x1 = 92, z0 = -74, z1 = -24, elev = 4, tiles = { "ground_tile_grass_lush" } }, -- plateau
	{ kind = "rect", x0 = -98, x1 = -24, z0 = -76, z1 = -20, elev = 1, tiles = { "ground_tile_grass_lush" } }, -- pond terrace
	{ kind = "rect", x0 = 72, x1 = 128, z0 = -8, z1 = 52, elev = -2, tiles = { "ground_planks" } }, -- dock deck
	{ kind = "rect", x0 = -75, x1 = 60, z0 = 42, z1 = 62, elev = -1, tiles = { "ground_tile_grass_lush" } }, -- south terrace
	{ kind = "rect", x0 = 30, x1 = 60, z0 = 34, z1 = 42, elev = -1, tiles = { "ground_tile_grass_lush" } }, -- south terrace east strip
	{ kind = "rect", x0 = 44, x1 = 72, z0 = -24, z1 = 34, elev = 0, tiles = { "ground_tile_grass_lush" } }, -- east ground
	{ kind = "rect", x0 = 60, x1 = 72, z0 = 34, z1 = 50, elev = -2, tiles = { "ground_planks" } }, -- dock connector
	{ kind = "rect", x0 = -46, x1 = -40, z0 = -36, z1 = -26, elev = 0, tiles = { "ground_tile_grass_lush" } },
	{ kind = "rect", x0 = -30, x1 = 44, z0 = -36, z1 = -26, elev = 0, tiles = { "ground_tile_grass_lush" } },
	{ kind = "rect", x0 = -52, x1 = -44, z0 = -26, z1 = 34, elev = 0, tiles = { "ground_tile_grass_lush" } },
	{ kind = "rect", x0 = -38, x1 = -14, z0 = -26, z1 = 26, elev = 0, tiles = { "ground_tile_grass_lush" } },
	{ kind = "rect", x0 = -44, x1 = 44, z0 = 26, z1 = 34, elev = 0, tiles = { "ground_tile_grass_lush" } },
	{ kind = "rect", x0 = 14, x1 = 44, z0 = -26, z1 = 26, elev = 0, tiles = { "ground_tile_grass_lush" } },
}

-- Collision slabs (builder). tops sit a hair below the tile surface.
-- kind "box": x0..x1, z0..z1 at `top`. kind "cylinder": cx/cz/r at `top`.
-- `color` matches the tile family so gaps between iso tiles read as ground.
IslandLayout.Slabs = {
	{ kind = "cylinder", cx = 0, cz = 0, r = 28, top = 0, color = { 205, 198, 178 } },
	{ kind = "box", x0 = -46, x1 = -40, z0 = -36, z1 = -26, top = 0, color = { 58, 105, 42 } },
	{ kind = "box", x0 = -30, x1 = 44, z0 = -36, z1 = -26, top = 0, color = { 58, 105, 42 } },
	{ kind = "box", x0 = -52, x1 = -44, z0 = -26, z1 = 34, top = 0, color = { 58, 105, 42 } },
	{ kind = "box", x0 = -38, x1 = -14, z0 = -26, z1 = 26, top = 0, color = { 58, 105, 42 } },
	{ kind = "box", x0 = -44, x1 = 44, z0 = 26, z1 = 34, top = 0, color = { 58, 105, 42 } },
	{ kind = "box", x0 = 14, x1 = 44, z0 = -26, z1 = 26, top = 0, color = { 58, 105, 42 } },
	{ kind = "box", x0 = -10, x1 = 10, z0 = -64, z1 = -36, top = 0, color = { 205, 180, 140 } },
	{ kind = "box", x0 = -24, x1 = -10, z0 = -52, z1 = -34, top = 0.5, color = { 205, 180, 140 } },
	{ kind = "box", x0 = 44, x1 = 72, z0 = -24, z1 = 34, top = 0, color = { 58, 105, 42 } },
	{ kind = "box", x0 = 10, x1 = 32, z0 = -52, z1 = -34, top = 0, color = { 58, 105, 42 } },
	{ kind = "box", x0 = 32, x1 = 92, z0 = -74, z1 = -24, top = 4, color = { 58, 105, 42 } },
	{ kind = "box", x0 = -98, x1 = -24, z0 = -76, z1 = -36, top = 1, color = { 58, 105, 42 } },
	{ kind = "box", x0 = -98, x1 = -40, z0 = -36, z1 = -20, top = 1, color = { 58, 105, 42 } },
	{ kind = "box", x0 = -30, x1 = -24, z0 = -36, z1 = -20, top = 1, color = { 58, 105, 42 } },
	{ kind = "box", x0 = -86, x1 = -38, z0 = -64, z1 = -34, top = 0.5, color = { 150, 160, 140 } },
	{ kind = "cylinder", cx = -60, cz = -50, r = 9, top = 1.35, color = { 58, 105, 42 } },
	{ kind = "box", x0 = -40, x1 = -30, z0 = -36, z1 = -20, top = 0.5, color = { 140, 155, 140 } },
	{ kind = "box", x0 = -44, x1 = -38, z0 = -20, z1 = 34, top = -0.5, color = { 140, 155, 140 } },
	{ kind = "box", x0 = -75, x1 = 30, z0 = 34, z1 = 42, top = -1.5, color = { 140, 155, 140 } },
	{ kind = "box", x0 = 26, x1 = 34, z0 = 42, z1 = 62, top = -1.5, color = { 140, 155, 140 } },
	{ kind = "box", x0 = -75, x1 = 26, z0 = 42, z1 = 62, top = -1, color = { 58, 105, 42 } },
	{ kind = "box", x0 = 34, x1 = 60, z0 = 42, z1 = 62, top = -1, color = { 58, 105, 42 } },
	{ kind = "box", x0 = 30, x1 = 60, z0 = 34, z1 = 42, top = -1, color = { 58, 105, 42 } },
	{ kind = "box", x0 = 72, x1 = 128, z0 = -8, z1 = 52, top = -2, color = { 165, 120, 80 } },
	{ kind = "box", x0 = 60, x1 = 72, z0 = 34, z1 = 50, top = -2, color = { 165, 120, 80 } },
	-- Bridge decks (walkable; the bridge sprites stand on them).
	{ kind = "box", x0 = -57, x1 = -51, z0 = -41, z1 = -31, top = 1.35, color = { 132, 124, 112 }, bridge = true },
	{ kind = "box", x0 = -40, x1 = -30, z0 = -28, z1 = -24, top = 0, color = { 132, 124, 112 }, bridge = true },
	{ kind = "box", x0 = -6, x1 = 2, z0 = 34, z1 = 42, top = 0, color = { 132, 124, 112 }, bridge = true },
}

-- Step boxes (builder, visible stone). Jump is disabled, so every elevation
-- change is split into steps of at most ~1 stud.
IslandLayout.Steps = {
	{ x0 = 28, x1 = 29, z0 = -46, z1 = -34, top = 1 },
	{ x0 = 29, x1 = 30, z0 = -46, z1 = -34, top = 2 },
	{ x0 = 30, x1 = 31, z0 = -46, z1 = -34, top = 3 },
	{ x0 = 31, x1 = 32, z0 = -46, z1 = -34, top = 4 },
	{ x0 = 68, x1 = 70, z0 = -2, z1 = 10, top = -1 },
	{ x0 = 70, x1 = 72, z0 = -2, z1 = 10, top = -2 },
	{ x0 = -57, x1 = -51, z0 = -31, z1 = -30, top = 1.12 },
	{ x0 = -57, x1 = -51, z0 = -30, z1 = -29, top = 1.23 },
	{ x0 = -6, x1 = 2, z0 = 42, z1 = 44, top = -0.5 },
	{ x0 = -16, x1 = -8, z0 = 32, z1 = 34, top = -0.75 },
	{ x0 = -40, x1 = -38, z0 = -21, z1 = -20, top = 0 },
}

-- Perimeter blockers (builder, invisible). Rects are the wall footprints;
-- `elev` is the walkable surface height next to the wall.
IslandLayout.Blockers = {
	{ x0 = -98, x1 = -24, z0 = -76.5, z1 = -75.5, elev = 1 },
	{ x0 = 32, x1 = 92, z0 = -74.5, z1 = -73.5, elev = 4 },
	{ x0 = -24, x1 = 10, z0 = -64.5, z1 = -63.5, elev = 0 },
	{ x0 = -98.5, x1 = -97.5, z0 = -76, z1 = -20, elev = 1 },
	{ x0 = -52.5, x1 = -51.5, z0 = -20, z1 = 34, elev = 0 },
	{ x0 = -10.5, x1 = -9.5, z0 = -64, z1 = -52, elev = 0 },
	{ x0 = 10, x1 = 28, z0 = -52.5, z1 = -51.5, elev = 0 },
	{ x0 = -75.5, x1 = -74.5, z0 = 28, z1 = 62, elev = -1 },
	{ x0 = 92.5, x1 = 93.5, z0 = -74, z1 = -24, elev = 4 },
	{ x0 = 128.5, x1 = 129.5, z0 = -8, z1 = 52, elev = -2 },
	{ x0 = 72.5, x1 = 73.5, z0 = -6, z1 = -2, elev = 0 },
	{ x0 = 72.5, x1 = 73.5, z0 = 10, z1 = 34, elev = 0 },
	{ x0 = 72.5, x1 = 73.5, z0 = 50, z1 = 52, elev = 0 },
	{ x0 = -75, x1 = 60, z0 = 62.5, z1 = 63.5, elev = -1 },
	{ x0 = 32, x1 = 92, z0 = -24.5, z1 = -23.5, elev = 4 },
	{ x0 = 31.5, x1 = 32.5, z0 = -74, z1 = -46, elev = 4 },
	{ x0 = 31.5, x1 = 32.5, z0 = -34, z1 = -24, elev = 4 },
	{ x0 = 72, x1 = 128, z0 = -8.5, z1 = -7.5, elev = -2 },
	{ x0 = 32, x1 = 92, z0 = -24.5, z1 = -23.5, elev = 0 },
	{ x0 = 31.5, x1 = 32.5, z0 = -74, z1 = -46, elev = 0 },
	{ x0 = 31.5, x1 = 32.5, z0 = -34, z1 = -24, elev = 0 },
	{ x0 = 59.5, x1 = 60.5, z0 = 50, z1 = 62, elev = -1 },
	{ x0 = 60, x1 = 72, z0 = 50.5, z1 = 51.5, elev = -2 },
}

-- Water planes (client procedural texture; no water sprite exists yet).
-- y is the surface height; the basin slab below is ~0.3 lower, so players wade.
IslandLayout.Waters = {
	{ x0 = -86, x1 = -38, z0 = -64, z1 = -34, y = 0.82 },
	{ x0 = -40, x1 = -30, z0 = -36, z1 = -20, y = 0.72 },
	{ x0 = -44, x1 = -38, z0 = -20, z1 = 34, y = -0.28 },
	{ x0 = -75, x1 = 30, z0 = 34, z1 = 42, y = -1.28 },
	{ x0 = 26, x1 = 34, z0 = 42, z1 = 62, y = -1.28 },
}

-- Waterfall effect planes (client procedural streak texture, scrolling).
-- Vertical planes just outside the island rim; top is y0, bottom is y1.
IslandLayout.Waterfalls = {
	{ x = -76.5, z = 38, y0 = -1, y1 = -14, w = 7 },
	{ x = 30, z = 63.5, y0 = -1, y1 = -17, w = 6 },
	{ x = -41, z = -19, y0 = 1, y1 = -0.5, w = 5 },
}

-- Explicit prop placements. y is the ground elevation at (x, z) (or the
-- attachment height when hang = true). `col` is the collision footprint
-- { w, d, h } in studs, { r, h } for a cylinder, or "arch" for the two
-- pillar boxes of an arch sprite. Props without col have no collider.
IslandLayout.Props = {
	-- Central plaza
	{ id = "struct_fountain", x = 0, z = 0, y = 0, col = { r = 7.5, h = 3 } },
	{ id = "struct_arch", x = 0, z = -26, y = 0, col = "arch" },
	{ id = "struct_arch", x = -24, z = 8, y = 0, col = "arch" },
	{ id = "struct_arch", x = -18, z = 22, y = 0, col = "arch" },
	{ id = "struct_notice_board", x = 12, z = -22, y = 0, col = { w = 8, d = 1.5, h = 5 } },
	{ id = "foliage_tree_purple", x = 24, z = -16, y = 0, col = { w = 2, d = 2, h = 6 } },
	{ id = "struct_signpost", x = 32, z = 2, y = 0, col = { w = 1, d = 1, h = 4 } },
	{ id = "struct_bench", x = -13, z = 9, y = 0, col = { w = 5, d = 1.5, h = 1.6 } },
	{ id = "struct_bench", x = 15, z = 12, y = 0, col = { w = 5, d = 1.5, h = 1.6 } },
	{ id = "struct_lantern_double", x = -18, z = -18, y = 0, col = { w = 0.8, d = 0.8, h = 3 } },
	{ id = "struct_lantern_double", x = 18, z = -18, y = 0, col = { w = 0.8, d = 0.8, h = 3 } },
	{ id = "struct_lantern_double", x = -18, z = 18, y = 0, col = { w = 0.8, d = 0.8, h = 3 } },
	{ id = "struct_lantern_double", x = 18, z = 18, y = 0, col = { w = 0.8, d = 0.8, h = 3 } },
	{ id = "foliage_planter_box", x = -10, z = 24, y = 0, col = { w = 4, d = 1.5, h = 1.6 } },
	{ id = "foliage_planter_box", x = 10, z = 24, y = 0, col = { w = 4, d = 1.5, h = 1.6 } },
	{ id = "foliage_plant_pot", x = 16, z = -20, y = 0, col = { w = 1, d = 1, h = 2 } },
	{ id = "foliage_plant_pot_small", x = -16, z = -20, y = 0, col = { w = 0.8, d = 0.8, h = 1.5 } },
	{ id = "foliage_bush_cluster", x = -24, z = -16, y = 0, col = { w = 6, d = 3, h = 2.5 } },
	{ id = "foliage_bush_cluster", x = 24, z = 16, y = 0, col = { w = 6, d = 3, h = 2.5 } },
	-- Pond and garden terrace
	{ id = "foliage_sakura_great", x = -60, z = -50, y = 1.35, col = { w = 4, d = 4, h = 8 } },
	{ id = "foliage_cherry_weeping", x = -84, z = -42, y = 1, col = { w = 2, d = 2, h = 6 } },
	{ id = "foliage_cherry_weeping", x = -36, z = -58, y = 1, col = { w = 2, d = 2, h = 6 } },
	{ id = "foliage_sakura", x = -80, z = -64, y = 1, col = { w = 2.5, d = 2.5, h = 7 } },
	{ id = "struct_bridge", x = -54, z = -36, y = 1.35 },
	{ id = "struct_bridge", x = -35, z = -26, y = 0 },
	{ id = "struct_lantern_single", x = -48, z = -28, y = 1, col = { w = 0.7, d = 0.7, h = 3 } },
	{ id = "struct_lantern_double", x = -66, z = -34, y = 1, col = { w = 0.8, d = 0.8, h = 3 } },
	{ id = "foliage_reeds", x = -84, z = -36, y = 0.5 },
	{ id = "foliage_reeds", x = -40, z = -60, y = 0.5 },
	{ id = "terrain_rock_medium", x = -90, z = -30, y = 1, col = { w = 4, d = 3, h = 2.5 } },
	{ id = "terrain_rock_small", x = -32, z = -66, y = 1, col = { w = 2.5, d = 2, h = 1.5 } },
	{ id = "foliage_fern", x = -28, z = -48, y = 1 },
	{ id = "foliage_bush", x = -90, z = -58, y = 1, col = { w = 3, d = 2, h = 2 } },
	{ id = "foliage_flowers_purple", x = -70, z = -28, y = 1 },
	-- Raised plateau
	{ id = "foliage_tree_green", x = 78, z = -58, y = 4, col = { w = 2.5, d = 2.5, h = 7 } },
	{ id = "foliage_stump", x = 40, z = -60, y = 4, col = { w = 3, d = 2, h = 2 } },
	{ id = "foliage_bush_cluster", x = 60, z = -30, y = 4, col = { w = 6, d = 3, h = 2.5 } },
	{ id = "foliage_bush_cluster", x = 85, z = -40, y = 4, col = { w = 6, d = 3, h = 2.5 } },
	{ id = "terrain_rock_big", x = 88, z = -68, y = 4, col = { w = 8, d = 5, h = 4 } },
	-- Southern terrace
	{ id = "struct_bridge", x = -2, z = 38, y = 0 },
	{ id = "struct_bench", x = -24, z = 50, y = -1, col = { w = 5, d = 1.5, h = 1.6 } },
	{ id = "foliage_bush_cluster", x = -50, z = 52, y = -1, col = { w = 6, d = 3, h = 2.5 } },
	{ id = "foliage_flowers_pink", x = -10, z = 54, y = -1 },
	{ id = "foliage_flowers_white", x = 20, z = 50, y = -1 },
	{ id = "terrain_rock_small", x = -65, z = 58, y = -1, col = { w = 2.5, d = 2, h = 1.5 } },
	{ id = "struct_lantern_single", x = 8, z = 46, y = -1, col = { w = 0.7, d = 0.7, h = 3 } },
	-- Dock
	{ id = "struct_crane", x = 100, z = -2, y = -2, col = { w = 3, d = 3, h = 6 } },
	{ id = "struct_crane", x = 116, z = 34, y = -2, col = { w = 3, d = 3, h = 6 } },
	{ id = "ground_dock_set", x = 76, z = 14, y = -2 },
	{ id = "ground_platform_wood", x = 92, z = 42, y = -2 },
	{ id = "ground_platform_wood", x = 118, z = 8, y = -2 },
	{ id = "struct_crates", x = 84, z = 36, y = -2, col = { w = 6, d = 4, h = 3.5 } },
	{ id = "struct_crates", x = 122, z = 40, y = -2, col = { w = 6, d = 4, h = 3.5 } },
	{ id = "struct_barrels", x = 80, z = 6, y = -2, col = { w = 4.5, d = 3, h = 3 } },
	{ id = "struct_rope_fence", x = 84, z = 50, y = -2 },
	{ id = "struct_rope_fence", x = 100, z = 50, y = -2 },
	{ id = "struct_rope_fence", x = 116, z = 50, y = -2 },
	{ id = "struct_rope_fence", x = 124, z = 20, y = -2 },
	{ id = "struct_rope_fence", x = 124, z = 36, y = -2 },
	{ id = "struct_fence_post", x = 74, z = 50, y = -2 },
	{ id = "struct_fence_post", x = 126, z = -4, y = -2 },
	{ id = "struct_fence_post", x = 126, z = 44, y = -2 },
	{ id = "struct_lantern_double", x = 78, z = -4, y = -2, col = { w = 0.8, d = 0.8, h = 3 } },
	{ id = "struct_lantern_double", x = 120, z = 48, y = -2, col = { w = 0.8, d = 0.8, h = 3 } },
	-- Cliff faces and underside (hanging billboards; y is the top attachment).
	{ id = "terrain_cliff_grass", x = -68, z = 63, y = -1, hang = true },
	{ id = "terrain_cliff_grass", x = -54, z = 63, y = -1, hang = true },
	{ id = "terrain_cliff_grass", x = -40, z = 63, y = -1, hang = true },
	{ id = "terrain_cliff_grass", x = -26, z = 63, y = -1, hang = true },
	{ id = "terrain_cliff_grass", x = -12, z = 63, y = -1, hang = true },
	{ id = "terrain_cliff_grass", x = 2, z = 63, y = -1, hang = true },
	{ id = "terrain_cliff_grass", x = 16, z = 63, y = -1, hang = true },
	{ id = "terrain_cliff_grass", x = 42, z = 63, y = -1, hang = true },
	{ id = "terrain_cliff_grass", x = 56, z = 63, y = -1, hang = true },
	{ id = "terrain_cliff_float_vines", x = -76, z = 30, y = -1, hang = true },
	{ id = "terrain_cliff_float_vines", x = -76, z = 52, y = -1, hang = true },
	{ id = "terrain_cliff_path", x = 93, z = -40, y = 4, hang = true },
	{ id = "terrain_cliff_grass", x = 38, z = -23, y = 4, hang = true },
	{ id = "terrain_cliff_grass", x = 52, z = -23, y = 4, hang = true },
	{ id = "terrain_cliff_grass", x = 66, z = -23, y = 4, hang = true },
	{ id = "terrain_cliff_grass", x = 80, z = -23, y = 4, hang = true },
	{ id = "terrain_cliff_corner", x = 31, z = -60, y = 4, hang = true },
	{ id = "terrain_cliff_corner", x = 31, z = -32, y = 4, hang = true },
	{ id = "terrain_cliff_corner", x = -99, z = -30, y = 1, hang = true },
	{ id = "terrain_cliff_corner", x = -99, z = -50, y = 1, hang = true },
	{ id = "terrain_cliff_float_dark", x = -30, z = 66, y = -6, hang = true },
	{ id = "terrain_cliff_float_dark", x = 20, z = 66, y = -6, hang = true },
	{ id = "terrain_rock_big", x = 0, z = 68, y = -10, hang = true },
	{ id = "foliage_vine_hanging", x = -18, z = 63, y = -1, hang = true },
	{ id = "foliage_vine_hanging", x = 38, z = 63, y = -1, hang = true },
	{ id = "foliage_vine_arch", x = -76, z = 20, y = 0, hang = true },
	{ id = "terrain_cliff_float_vines", x = -45, z = -70, y = -15, hang = true },
	{ id = "terrain_cliff_float_dark", x = 60, z = -82, y = -15, hang = true },
	{ id = "terrain_cliff_float_vines", x = 20, z = 82, y = -15, hang = true },
}

-- Seeded scatter (small ground clutter, no colliders). Deterministic: the
-- builder and the client generate identical placements from the same seed.
IslandLayout.ScatterZones = {
	{ x0 = -44, x1 = 44, z0 = -36, z1 = 34, y = 0, count = 26, items = { "foliage_bush_small", "foliage_grass_tuft", "foliage_flowers_white", "foliage_flowers_yellow" } },
	{ x0 = -98, x1 = -24, z0 = -76, z1 = -20, y = 1, count = 22, items = { "foliage_grass_tuft", "foliage_fern", "foliage_bush_small", "foliage_flowers_purple", "foliage_flowers_pink_small" } },
	{ x0 = 32, x1 = 92, z0 = -74, z1 = -24, y = 4, count = 20, items = { "foliage_grass_tuft", "foliage_flowers_white_tall", "foliage_bush_small", "foliage_flowers_yellow" } },
	{ x0 = -75, x1 = 60, z0 = 42, z1 = 62, y = -1, count = 22, items = { "foliage_flowers_pink", "foliage_flowers_white", "foliage_grass_tuft", "foliage_bush_small" } },
	{ x0 = -44, x1 = 44, z0 = -64, z1 = -36, y = 0, count = 8, items = { "foliage_grass_tuft", "foliage_bush_small" } },
}

local rng = Random.new(20261222)
IslandLayout.ScatterProps = {}
for _, zone in ipairs(IslandLayout.ScatterZones) do
	for _ = 1, zone.count do
		local id = zone.items[rng:NextInteger(1, #zone.items)]
		table.insert(IslandLayout.ScatterProps, {
			id = id,
			x = rng:NextNumber(zone.x0, zone.x1),
			z = rng:NextNumber(zone.z0, zone.z1),
			y = zone.y,
		})
	end
end

-- Player spawn (plaza, south of the fountain, facing it).
IslandLayout.LobbySpawn = {
	x = 0,
	z = 20,
	y = 0,
}

return IslandLayout
