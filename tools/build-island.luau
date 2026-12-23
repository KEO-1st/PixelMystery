-- Pixel Mystery floating island lobby builder (Edit DataModel via execute_luau).
-- Run AFTER deploying src/ (it requires the shared IslandLayout module):
--   node tools/deploy.mjs
--   node tools/luau.mjs tools/build-island.luau Edit
-- Creates Workspace.PM_Island (collision geometry only; the pixel visuals are
-- drawn client-side by PixelIslandController from the same layout data).
-- Re-running replaces the previous PM_Island. The match map (PM_Map) is untouched.

local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IslandLayout = require(ReplicatedStorage:WaitForChild("PM_Shared"):WaitForChild("IslandLayout"))
local ORIGIN = IslandLayout.ORIGIN

local existing = Workspace:FindFirstChild("PM_Island")
if existing then
	existing:Destroy()
end

local root = Instance.new("Folder")
root.Name = "PM_Island"
root:SetAttribute("Origin", ORIGIN)
local slabsFolder = Instance.new("Folder")
slabsFolder.Name = "Slabs"
slabsFolder.Parent = root
local stepsFolder = Instance.new("Folder")
stepsFolder.Name = "Steps"
stepsFolder.Parent = root
local blockersFolder = Instance.new("Folder")
blockersFolder.Name = "Blockers"
blockersFolder.Parent = root
local collidersFolder = Instance.new("Folder")
collidersFolder.Name = "Colliders"
collidersFolder.Parent = root

local function worldPos(x, y, z)
	return ORIGIN + Vector3.new(x, y, z)
end

local function box(name, cx, topY, cz, sx, sy, sz, color, material, parent, collide, transparency)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = collide
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = material
	p.Color = color
	p.Transparency = transparency
	p.Size = Vector3.new(sx, sy, sz)
	p.Position = worldPos(cx, topY - sy / 2, cz)
	p.Parent = parent
	return p
end

local function disc(name, cx, topY, cz, radius, thickness, color, material, parent, collide, transparency)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.CanCollide = collide
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = material
	p.Color = color
	p.Transparency = transparency
	p.Size = Vector3.new(thickness, radius * 2, radius * 2)
	p.CFrame = CFrame.new(worldPos(cx, topY - thickness / 2, cz)) * CFrame.Angles(0, 0, math.rad(90))
	p.Parent = parent
	return p
end

-- Walkable slabs (visible coloured tops; tile sprites sit just above them).
for i, slab in ipairs(IslandLayout.Slabs) do
	local topY = slab.top - 0.06 - (i % 5) * 0.004
	local color = Color3.fromRGB(slab.color[1], slab.color[2], slab.color[3])
	if slab.kind == "cylinder" then
		disc("SlabPlaza", slab.cx, topY, slab.cz, slab.r, 1, color, Enum.Material.SmoothPlastic, slabsFolder, true, 0)
	else
		box("Slab", (slab.x0 + slab.x1) / 2, topY, (slab.z0 + slab.z1) / 2, slab.x1 - slab.x0, 1, slab.z1 - slab.z0, color, Enum.Material.SmoothPlastic, slabsFolder, true, 0)
	end
end

-- Stone steps between elevations.
for _, step in ipairs(IslandLayout.Steps) do
	box("Step", (step.x0 + step.x1) / 2, step.top, (step.z0 + step.z1) / 2, step.x1 - step.x0, 1.2, step.z1 - step.z0, Color3.fromRGB(118, 112, 102), Enum.Material.Concrete, stepsFolder, true, 0)
end

-- Invisible perimeter/cliff blockers so players cannot walk off the island.
for _, b in ipairs(IslandLayout.Blockers) do
	local p = box("Blocker", (b.x0 + b.x1) / 2, b.elev + 5, (b.z0 + b.z1) / 2, b.x1 - b.x0, 8, b.z1 - b.z0, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, blockersFolder, true, 1)
	p.CanQuery = false
end

-- Prop colliders (invisible boxes/cylinders at sprite bases).
local colliderCount = 0
for _, prop in ipairs(IslandLayout.Props) do
	local col = prop.col
	if col == "arch" then
		for _, dx in ipairs({ -3.4, 3.4 }) do
			local p = Instance.new("Part")
			p.Name = "ArchPillar"
			p.Anchored = true
			p.CanCollide = true
			p.CanTouch = false
			p.CanQuery = false
			p.CastShadow = false
			p.Transparency = 1
			p.Size = Vector3.new(1.8, 9, 1.8)
			p.Position = worldPos(prop.x + dx, prop.y + 4.5, prop.z)
			p.Parent = collidersFolder
			colliderCount += 1
		end
	elseif type(col) == "table" and col.r then
		disc("PropCollider", prop.x, prop.y + col.h, prop.z, col.r, col.h, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, collidersFolder, true, 1)
		colliderCount += 1
	elseif type(col) == "table" then
		box("PropCollider", prop.x, prop.y + col.h, prop.z, col.w, col.h, col.d, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, collidersFolder, true, 1)
		colliderCount += 1
	end
end

-- Spawn marker (CharacterService prefers PM_Island LobbySpawn over PM_Map).
local spawn = IslandLayout.LobbySpawn
local spawnPart = Instance.new("Part")
spawnPart.Name = "LobbySpawn"
spawnPart.Anchored = true
spawnPart.CanCollide = false
spawnPart.CanTouch = false
spawnPart.CanQuery = false
spawnPart.CastShadow = false
spawnPart.Transparency = 1
spawnPart.Size = Vector3.new(1, 1, 1)
spawnPart.CFrame = CFrame.new(worldPos(spawn.x, spawn.y + 0.5, spawn.z))
spawnPart.Parent = root

-- Atmosphere: gentle distance fog hides the match map from the island (and
-- vice versa) without touching the match map's close-range view.
Lighting.FogColor = Color3.fromRGB(185, 210, 240)
Lighting.FogStart = 140
Lighting.FogEnd = 650
Lighting.ClockTime = 13.5
Lighting.Brightness = 2.5

root.Parent = Workspace

return string.format(
	"PM_Island built: slabs=%d steps=%d blockers=%d colliders=%d total=%d origin=%s",
	#IslandLayout.Slabs,
	#IslandLayout.Steps,
	#IslandLayout.Blockers,
	colliderCount,
	#root:GetDescendants(),
	tostring(ORIGIN)
)
