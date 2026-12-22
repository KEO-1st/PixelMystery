-- Pixel Mystery prototype map builder (placeholder arena).
-- Run in Roblox Studio Edit DataModel through execute_luau.

local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local PALETTE = {
	OuterWall = Color3.fromRGB(64, 68, 104),
	RoomWall = Color3.fromRGB(98, 86, 142),
	PlazaWall = Color3.fromRGB(236, 218, 182),
	Floor = Color3.fromRGB(201, 195, 184),
	CorridorFloor = Color3.fromRGB(178, 174, 198),
	PlazaFloor = Color3.fromRGB(240, 224, 188),
	Crate = Color3.fromRGB(198, 150, 98),
	CrateDark = Color3.fromRGB(162, 114, 72),
	Pillar = Color3.fromRGB(226, 220, 238),
	Hedge = Color3.fromRGB(94, 170, 118),
	Table = Color3.fromRGB(152, 110, 82),
	Counter = Color3.fromRGB(122, 126, 152),
	Shelf = Color3.fromRGB(144, 106, 80),
	Bench = Color3.fromRGB(112, 152, 202),
	Pedestal = Color3.fromRGB(246, 240, 228),
	LobbyFloor = Color3.fromRGB(234, 208, 230),
	LobbyWall = Color3.fromRGB(152, 120, 178),
}

-- Remove an older version of our map (and the default template parts).
local existing = Workspace:FindFirstChild("PM_Map")
if existing then
	existing:Destroy()
end
for _, name in ipairs({ "Baseplate", "SpawnLocation" }) do
	local old = Workspace:FindFirstChild(name)
	if old then
		old:Destroy()
	end
end

local root = Instance.new("Folder")
root.Name = "PM_Map"
local walls = Instance.new("Folder")
walls.Name = "Walls"
walls.Parent = root
local floors = Instance.new("Folder")
floors.Name = "Floors"
floors.Parent = root
local props = Instance.new("Folder")
props.Name = "Props"
props.Parent = root
local spawnPoints = Instance.new("Folder")
spawnPoints.Name = "SpawnPoints"
spawnPoints.Parent = root

local function newPart(propsTable, parent)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	local par = parent
	for key, value in pairs(propsTable) do
		if key == "Parent" then
			par = value
		else
			p[key] = value
		end
	end
	p.Parent = par
	return p
end

-- Generic box resting on a floor.
local function box(cx, cz, sx, sz, height, color, material, baseY, parent)
	local y0 = baseY or 0
	return newPart({
		Size = Vector3.new(sx, height, sz),
		Position = Vector3.new(cx, y0 + height / 2, cz),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	}, parent or props)
end

local function wall(cx, cz, sx, sz, height, color, material)
	return newPart({
		Name = "Wall",
		Size = Vector3.new(sx, height, sz),
		Position = Vector3.new(cx, height / 2, cz),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	}, walls)
end

-- Wall along X at z = cz, from x1 to x2.
local function wallX(x1, x2, cz, height, thickness, color, material)
	if x2 < x1 then
		x1, x2 = x2, x1
	end
	return wall((x1 + x2) / 2, cz, x2 - x1, thickness, height, color, material)
end

-- Wall along Z at x = cx, from z1 to z2.
local function wallZ(cx, z1, z2, height, thickness, color, material)
	if z2 < z1 then
		z1, z2 = z2, z1
	end
	return wall(cx, (z1 + z2) / 2, thickness, z2 - z1, height, color, material)
end

local function pillar(cx, cz, radius, height, color)
	local p = Instance.new("Part")
	p.Name = "Pillar"
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.CanCollide = true
	p.Material = Enum.Material.SmoothPlastic
	p.Color = color
	p.Size = Vector3.new(height, radius * 2, radius * 2)
	-- A cylinder's long axis is X, so rotate it to stand upright.
	p.CFrame = CFrame.new(cx, height / 2, cz) * CFrame.Angles(0, 0, math.rad(90))
	p.Parent = props
	return p
end

local function floorMat(cx, cz, sx, sz, color, material)
	return newPart({
		Name = "FloorMat",
		Size = Vector3.new(sx, 0.1, sz),
		Position = Vector3.new(cx, 0.05, cz),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		CanCollide = true,
	}, floors)
end

-- Base floor under the arena and the lobby --------------------------------
box(0, 11, 132, 154, 1, PALETTE.Floor, Enum.Material.Concrete, -1, floors)

-- Zone floor mats -----------------------------------------------------------
floorMat(0, 0, 28, 28, PALETTE.PlazaFloor) -- central plaza
floorMat(0, -20, 52, 12, PALETTE.CorridorFloor) -- ring corridor north
floorMat(0, 20, 52, 12, PALETTE.CorridorFloor) -- ring corridor south
floorMat(-20, 0, 12, 28, PALETTE.CorridorFloor) -- ring corridor west
floorMat(20, 0, 12, 28, PALETTE.CorridorFloor) -- ring corridor east
for _, x in ipairs({ -20, 20 }) do
	for _, z in ipairs({ -20, 20 }) do
		floorMat(x, z, 12, 12, PALETTE.CorridorFloor) -- corner junctions
	end
end

-- Room mats
floorMat(-38, -43.5, 44, 33, Color3.fromRGB(242, 198, 194)) -- NW storage
floorMat(0, -43.5, 28, 33, Color3.fromRGB(191, 215, 234)) -- N library
floorMat(38, -43.5, 44, 33, Color3.fromRGB(201, 228, 202)) -- NE kitchen
floorMat(-43.5, -18, 33, 14, Color3.fromRGB(154, 200, 158)) -- W1 garden
floorMat(-43.5, 0, 33, 18, Color3.fromRGB(214, 198, 225)) -- W2 lounge
floorMat(-43.5, 18, 33, 14, Color3.fromRGB(232, 214, 196)) -- W3 pillar hall
floorMat(43.5, -18, 33, 14, Color3.fromRGB(245, 214, 160)) -- E1 crates
floorMat(43.5, 0, 33, 18, Color3.fromRGB(200, 226, 222)) -- E2 courtyard
floorMat(43.5, 18, 33, 14, Color3.fromRGB(168, 212, 176)) -- E3 hedges
floorMat(-38, 43.5, 44, 33, Color3.fromRGB(199, 217, 183)) -- SW crate hall
floorMat(0, 43.5, 28, 33, Color3.fromRGB(240, 201, 165)) -- S fountain hall
floorMat(38, 43.5, 44, 33, Color3.fromRGB(168, 212, 176)) -- SE hedge maze
floorMat(0, 76, 48, 20, PALETTE.LobbyFloor) -- lobby

-- Outer boundary walls (height 10) -----------------------------------------
local OUTER_H = 10
wallX(-63, 63, -61.5, OUTER_H, 3, PALETTE.OuterWall, Enum.Material.Concrete)
wallX(-63, 63, 61.5, OUTER_H, 3, PALETTE.OuterWall, Enum.Material.Concrete)
wallZ(-61.5, -63, 63, OUTER_H, 3, PALETTE.OuterWall, Enum.Material.Concrete)
wallZ(61.5, -63, 63, OUTER_H, 3, PALETTE.OuterWall, Enum.Material.Concrete)

-- Central plaza walls (height 9) with 8-wide doors on each side -------------
local WALL_H = 9
wallX(-14, -4, -14, WALL_H, 2, PALETTE.PlazaWall)
wallX(4, 14, -14, WALL_H, 2, PALETTE.PlazaWall)
wallX(-14, -4, 14, WALL_H, 2, PALETTE.PlazaWall)
wallX(4, 14, 14, WALL_H, 2, PALETTE.PlazaWall)
wallZ(-14, -14, -4, WALL_H, 2, PALETTE.PlazaWall)
wallZ(-14, 4, 14, WALL_H, 2, PALETTE.PlazaWall)
wallZ(14, -14, -4, WALL_H, 2, PALETTE.PlazaWall)
wallZ(14, 4, 14, WALL_H, 2, PALETTE.PlazaWall)

-- Ring corridor outer walls (separate corridor from the rooms) --------------
-- z = -26 and z = 26 with doors at x = -38, 0, 38 (door width 8)
for _, z in ipairs({ -26, 26 }) do
	wallX(-60, -42, z, WALL_H, 2, PALETTE.RoomWall)
	wallX(-34, -4, z, WALL_H, 2, PALETTE.RoomWall)
	wallX(4, 34, z, WALL_H, 2, PALETTE.RoomWall)
	wallX(42, 60, z, WALL_H, 2, PALETTE.RoomWall)
end
-- x = -26 and x = 26 with doors at z = -18, 0, 18 (door width 8)
for _, x in ipairs({ -26, 26 }) do
	wallZ(x, -60, -22, WALL_H, 2, PALETTE.RoomWall)
	wallZ(x, -14, -4, WALL_H, 2, PALETTE.RoomWall)
	wallZ(x, 4, 14, WALL_H, 2, PALETTE.RoomWall)
	wallZ(x, 22, 60, WALL_H, 2, PALETTE.RoomWall)
end

-- Room divider walls --------------------------------------------------------
wallZ(-15, -60, -26, WALL_H, 2, PALETTE.RoomWall)
wallZ(15, -60, -26, WALL_H, 2, PALETTE.RoomWall)
wallZ(-15, 26, 60, WALL_H, 2, PALETTE.RoomWall)
wallZ(15, 26, 60, WALL_H, 2, PALETTE.RoomWall)
wallX(-60, -26, -10, WALL_H, 2, PALETTE.RoomWall)
wallX(-60, -26, 10, WALL_H, 2, PALETTE.RoomWall)
wallX(26, 60, -10, WALL_H, 2, PALETTE.RoomWall)
wallX(26, 60, 10, WALL_H, 2, PALETTE.RoomWall)

-- Lobby walls (height 5) ----------------------------------------------------
wallX(-25.5, 25.5, 86.25, 5, 1.5, PALETTE.LobbyWall)
wallX(-25.5, 25.5, 66.75, 5, 1.5, PALETTE.LobbyWall)
wallZ(-25.5, 66.75, 86.25, 5, 1.5, PALETTE.LobbyWall)
wallZ(25.5, 66.75, 86.25, 5, 1.5, PALETTE.LobbyWall)

-- Props: central plaza ------------------------------------------------------
pillar(8, 8, 1.6, WALL_H, PALETTE.Pillar)
pillar(-8, 8, 1.6, WALL_H, PALETTE.Pillar)
pillar(8, -8, 1.6, WALL_H, PALETTE.Pillar)
pillar(-8, -8, 1.6, WALL_H, PALETTE.Pillar)
box(0, 0, 5, 5, 4, PALETTE.Pedestal)

-- Props: ring corridor ------------------------------------------------------
box(20, 20, 4, 4, 4.5, PALETTE.Crate)
box(-20, 20, 4, 4, 4.5, PALETTE.Crate)
box(20, -20, 4, 4, 4.5, PALETTE.Crate)
box(-20, -20, 4, 4, 4.5, PALETTE.Crate)
box(-46, -20, 4, 4, 4.5, PALETTE.CrateDark)
box(46, -20, 4, 4, 4.5, PALETTE.CrateDark)
box(-46, 20, 4, 4, 4.5, PALETTE.CrateDark)
box(46, 20, 4, 4, 4.5, PALETTE.CrateDark)

-- Props: NW storage ---------------------------------------------------------
box(-52, -52, 5, 5, 4.5, PALETTE.Crate)
box(-45, -52, 5, 5, 4.5, PALETTE.CrateDark)
box(-52, -45, 5, 5, 4.5, PALETTE.CrateDark)
box(-52, -34, 5, 5, 4.5, PALETTE.Crate)
box(-30, -36, 5, 5, 4.5, PALETTE.Crate)
box(-24, -36, 5, 5, 4.5, PALETTE.CrateDark)
box(-34, -55, 12, 2, 6, PALETTE.Shelf)
box(-22, -48, 2, 10, 6, PALETTE.Shelf)

-- Props: N library ----------------------------------------------------------
box(-9, -52, 8, 2, 6.5, PALETTE.Shelf)
box(9, -52, 8, 2, 6.5, PALETTE.Shelf)
box(-9, -40, 8, 2, 6.5, PALETTE.Shelf)
box(9, -40, 8, 2, 6.5, PALETTE.Shelf)
box(0, -56, 6, 3, 2.8, PALETTE.Table)

-- Props: NE kitchen ---------------------------------------------------------
box(28, -44, 10, 4, 2.8, PALETTE.Table)
box(48, -44, 10, 4, 2.8, PALETTE.Table)
box(38, -57.5, 20, 3, 4, PALETTE.Counter)
box(24, -56, 4, 4, 4.5, PALETTE.Crate)
box(54, -35, 4, 4, 4.5, PALETTE.Crate)
box(22, -32, 4, 4, 4.5, PALETTE.CrateDark)

-- Props: W1 garden ----------------------------------------------------------
box(-52, -21, 10, 2.5, 5, PALETTE.Hedge)
box(-42, -14, 10, 2.5, 5, PALETTE.Hedge)
box(-32, -22, 5, 2.5, 5, PALETTE.Hedge)

-- Props: W2 lounge ----------------------------------------------------------
box(-51, -5, 8, 3, 2.5, PALETTE.Bench)
box(-51, 5, 8, 3, 2.5, PALETTE.Bench)
box(-34, 0, 5, 3, 2.2, PALETTE.Table)
pillar(-44, -7, 1.3, 8, PALETTE.Pillar)
pillar(-44, 7, 1.3, 8, PALETTE.Pillar)

-- Props: W3 pillar hall -----------------------------------------------------
pillar(-54, 14, 1.6, WALL_H, PALETTE.Pillar)
pillar(-38, 14, 1.6, WALL_H, PALETTE.Pillar)
pillar(-54, 22, 1.6, WALL_H, PALETTE.Pillar)
pillar(-38, 22, 1.6, WALL_H, PALETTE.Pillar)

-- Props: E1 crate room ------------------------------------------------------
box(33, -22, 4, 4, 4.5, PALETTE.Crate)
box(33, -13, 4, 4, 4.5, PALETTE.CrateDark)
box(46, -22, 4, 4, 4.5, PALETTE.Crate)
box(46, -13, 4, 4, 4.5, PALETTE.CrateDark)
box(55, -17.5, 5, 5, 4.5, PALETTE.Crate)

-- Props: E2 courtyard -------------------------------------------------------
box(36, -5.5, 8, 4, 3, PALETTE.Hedge)
box(50, -5.5, 8, 4, 3, PALETTE.Hedge)
box(36, 5.5, 8, 4, 3, PALETTE.Hedge)
box(50, 5.5, 8, 4, 3, PALETTE.Hedge)
pillar(43, 0, 1.4, 8, PALETTE.Pillar)

-- Props: E3 hedge garden ----------------------------------------------------
box(36, 13.5, 8, 2.5, 5, PALETTE.Hedge)
box(52, 14, 6, 2.5, 5, PALETTE.Hedge)
box(48, 22, 8, 2.5, 5, PALETTE.Hedge)
box(32, 22, 6, 2.5, 5, PALETTE.Hedge)

-- Props: SW crate hall ------------------------------------------------------
box(-52, 35, 5, 5, 4.5, PALETTE.Crate)
box(-52, 44, 5, 5, 4.5, PALETTE.CrateDark)
box(-45, 54, 6, 4, 4.5, PALETTE.Crate)
box(-29, 34, 5, 5, 4.5, PALETTE.Crate)
box(-26, 50, 6, 5, 4.5, PALETTE.CrateDark)
box(-20, 56, 4, 4, 4.5, PALETTE.Crate)

-- Props: S fountain hall ----------------------------------------------------
pillar(-8, 34, 1.6, WALL_H, PALETTE.Pillar)
pillar(8, 34, 1.6, WALL_H, PALETTE.Pillar)
box(0, 45, 9, 9, 3.2, PALETTE.Pedestal)
box(10, 54, 4, 4, 4.5, PALETTE.Crate)
box(-10, 54, 4, 4, 4.5, PALETTE.CrateDark)

-- Props: SE hedge maze ------------------------------------------------------
box(25, 34, 8, 2.5, 5, PALETTE.Hedge)
box(42, 34, 8, 2.5, 5, PALETTE.Hedge)
box(33, 43, 10, 2.5, 5, PALETTE.Hedge)
box(52, 40, 8, 2.5, 5, PALETTE.Hedge)
box(25, 50, 10, 2.5, 5, PALETTE.Hedge)
box(48, 50, 10, 2.5, 5, PALETTE.Hedge)
box(53, 57, 6, 2.5, 5, PALETTE.Hedge)

-- Props: lobby lounge -------------------------------------------------------
box(-19, 78, 4, 8, 2.2, PALETTE.Bench)
box(19, 78, 4, 8, 2.2, PALETTE.Bench)
box(-21, 69.5, 3, 3, 3.5, PALETTE.Crate)
box(21, 83, 3, 3, 3.5, PALETTE.CrateDark)

-- Spawn markers -------------------------------------------------------------
local ARENA_SPAWNS = {
	{ 0, -10 },
	{ 10, 0 },
	{ 0, 10 },
	{ -10, 0 },
	{ -37, -43 },
	{ 0, -43 },
	{ 38, -43 },
	{ -43, 0 },
	{ 37.5, 0 },
	{ 0, 36 },
	{ -38, 44 },
	{ 40.5, 46 },
}

for index, coords in ipairs(ARENA_SPAWNS) do
	newPart({
		Name = string.format("Spawn_%02d", index),
		Size = Vector3.new(1, 1, 1),
		Position = Vector3.new(coords[1], 0.5, coords[2]),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	}, spawnPoints)
end

newPart({
	Name = "LobbySpawn",
	Size = Vector3.new(1, 1, 1),
	Position = Vector3.new(0, 0.5, 76),
	Transparency = 1,
	CanCollide = false,
	CanQuery = false,
	CanTouch = false,
	CastShadow = false,
}, root)

-- Lighting and workspace settings -------------------------------------------
Lighting.ClockTime = 13.5
Lighting.Brightness = 2.5
Lighting.Ambient = Color3.fromRGB(92, 92, 112)
Lighting.OutdoorAmbient = Color3.fromRGB(140, 140, 162)
pcall(function()
	Workspace.StreamingEnabled = false
end)

root.Parent = Workspace

local wallCount = #walls:GetChildren()
local propCount = #props:GetChildren()
local floorCount = #floors:GetChildren()
local spawnCount = #spawnPoints:GetChildren()
return string.format(
	"PM_Map built: walls=%d floors=%d props=%d spawns=%d total=%d",
	wallCount,
	floorCount,
	propCount,
	spawnCount,
	#root:GetDescendants()
)
