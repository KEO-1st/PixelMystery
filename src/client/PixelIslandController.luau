-- PixelIslandController: client renderer for the floating lobby island.
--
-- The collision geometry (Workspace.PM_Island, built by tools/build-island.luau
-- from the same IslandLayout data) stays as invisible/visible gameplay proxies.
-- This module draws the island for the local client only:
--   * Ground: individual isometric tile parts (SurfaceGui on the top face,
--     Pixelated, one linked sprite per tile from PixelWorldAssets.Sprites).
--     Tiles are laid on an iso lattice (row step = tileHeight/2, alternate rows
--     offset by half a tile) with a tiny per-row Y rise, so southern rows paint
--     over northern ones the way 2.5D artwork does. Transparent tile corners
--     show the builder slab colour underneath.
--   * Props: BillboardGui sprites at their layout positions (AlwaysOnTop =
--     false, so real depth/occlusion applies), bottom-anchored on the ground
--     or hanging from cliff edges.
--   * Water/waterfalls/clouds: no such sprites exist yet (see
--     assets/MISSING_ASSETS.md), so these use small procedural EditableImage
--     effects generated here in the same pixel style. When real artwork is
--     linked later, swap these for sprite entries in IslandLayout.
--
-- Pixel density is 0.16 studs per art pixel everywhere, the same as the
-- characters and the match-map pixel layer. Nothing here affects gameplay:
-- the match map, roles, weapons and combat are unchanged.
local Workspace = game:GetService("Workspace")
local AssetService = game:GetService("AssetService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IslandLayout = require(ReplicatedStorage:WaitForChild("PM_Shared"):WaitForChild("IslandLayout"))
local PixelWorldAssets = require(script.Parent.PixelWorldAssets)

local PixelIslandController = {}

local PIXEL = IslandLayout.PIXEL
local ORIGIN = IslandLayout.ORIGIN
local FOLDER_NAME = "PM_PixelIsland"

local rootFolder = nil
local animated = {} -- { kind = "waterfall", label = ImageLabel } | { kind = "cloud", anchor = Part, speed = number }

local function worldPos(x, y, z)
	return ORIGIN + Vector3.new(x, y, z)
end

local function makeEditableContent(width, height, buffer)
	local ok, content = pcall(function()
		local image = AssetService:CreateEditableImage({ Size = Vector2.new(width, height) })
		if not image then
			return nil
		end
		image:WritePixelsBuffer(Vector2.zero, Vector2.new(width, height), buffer)
		return Content.fromObject(image)
	end)
	if not ok then
		return nil
	end
	return content
end

-- Deterministic byte source for procedural textures.
local function rng(seed)
	local state = seed
	return function()
		state = (state * 1103515245 + 12345) % 2147483648
		return state / 2147483648
	end
end

local function clampByte(v)
	return math.clamp(math.floor(v + 0.5), 0, 255)
end

-- Builds an EditableImage from a per-pixel function returning r, g, b, a.
-- WritePixelsBuffer needs a real buffer object (not a string).
local function textureFromPixels(width, height, pixelFn)
	local buf = buffer.create(width * height * 4)
	local offset = 0
	for y = 0, height - 1 do
		for x = 0, width - 1 do
			local r, g, b, a = pixelFn(x, y)
			buffer.writeu8(buf, offset, clampByte(r))
			buffer.writeu8(buf, offset + 1, clampByte(g))
			buffer.writeu8(buf, offset + 2, clampByte(b))
			buffer.writeu8(buf, offset + 3, clampByte(a))
			offset += 4
		end
	end
	return makeEditableContent(width, height, buf)
end

local function waterTexture()
	-- 128x128 calm water: blue base, lighter ripple streaks, soft alpha.
	local rand = rng(7101)
	local sparkle = {}
	for y = 0, 127 do
		sparkle[y] = {}
		for x = 0, 127 do
			sparkle[y][x] = rand()
		end
	end
	return textureFromPixels(128, 128, function(x, y)
		local s = sparkle[y][x]
		if s > 0.965 then
			return 190, 230, 250, 185
		elseif s > 0.90 then
			return 120, 185, 235, 175
		end
		local wave = 8 * math.sin((x + y * 2) * 0.35)
		return 66 + wave, 148 + wave, 212, 172
	end)
end

local function waterfallTexture()
	-- 64x128 falling streaks, periodic every 64 px vertically so the scroll loops.
	return textureFromPixels(64, 128, function(x, y)
		local yy = y % 64
		local streak = math.sin(x * 1.7) * 0.5 + math.sin(x * 0.43 + 2) * 0.5
		local foam = ((x * 73 + yy * 149) % 97) / 97
		if foam > 0.93 then
			return 245, 252, 255, 230
		elseif streak > 0.25 then
			return 200, 238, 252, 215
		end
		return 130, 200, 240, 195
	end)
end

local function cloudTexture()
	-- 128x64 soft puff: overlapping ellipses with soft alpha falloff.
	local puffs = { { 34, 40, 26, 15 }, { 64, 32, 34, 19 }, { 94, 42, 28, 15 }, { 50, 46, 24, 11 }, { 82, 47, 22, 10 } }
	return textureFromPixels(128, 64, function(x, y)
		local best = 0
		for _, p in ipairs(puffs) do
			local dx = (x - p[1]) / p[3]
			local dy = (y - p[2]) / p[4]
			local d = dx * dx + dy * dy
			if d < 1 then
				best = math.max(best, 1 - d * 0.55)
			end
		end
		return 252, 253, 255, math.clamp(best, 0, 1) * 235
	end)
end

-- Ground tiles -----------------------------------------------------------------

local function zoneContains(zone, x, z)
	if zone.kind == "disc" then
		local dx = x - zone.cx
		local dz = z - zone.cz
		return dx * dx + dz * dz <= (zone.r + 1) * (zone.r + 1)
	elseif zone.kind == "rect" then
		return x >= zone.x0 and x <= zone.x1 and z >= zone.z0 and z <= zone.z1
	end
	return false
end

local function addTilePart(x, y, z, wStuds, hStuds, wPx, hPx, imageId)
	local part = Instance.new("Part")
	part.Name = "PM_IslandTile"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(wStuds, 0.06, hStuds)
	part.Position = worldPos(x, y, z)
	part.Parent = rootFolder

	local gui = Instance.new("SurfaceGui")
	gui.Name = "PM_IslandTileGui"
	gui.Face = Enum.NormalId.Top
	gui.CanvasSize = Vector2.new(wPx, hPx)
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 1 / PIXEL
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.ZOffset = 0.02
	gui.Parent = part

	local label = Instance.new("ImageLabel")
	label.Name = "Tile"
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Size = UDim2.fromScale(1, 1)
	label.ResampleMode = Enum.ResamplerMode.Pixelated
	label.ScaleType = Enum.ScaleType.Stretch
	label.Image = imageId
	label.Parent = gui
end

local function buildTiles()
	local placed = 0
	local missing = 0
	local zones = IslandLayout.TileZones
	for zi, zone in ipairs(zones) do
		local minX, maxX, minZ, maxZ
		if zone.kind == "disc" then
			minX, maxX = zone.cx - zone.r, zone.cx + zone.r
			minZ, maxZ = zone.cz - zone.r, zone.cz + zone.r
		else
			minX, maxX, minZ, maxZ = zone.x0, zone.x1, zone.z0, zone.z1
		end
		-- One tile size per zone (first listed sprite defines the lattice).
		local firstId = zone.tiles[1]
		local first = PixelWorldAssets.Sprites[firstId]
		if not first then
			missing += 1
			continue
		end
		local tileW = first.width * PIXEL
		local tileH = first.height * PIXEL
		local row = 0
		local z = minZ - tileH * 0.25
		while z <= maxZ + tileH * 0.25 do
			local offset = (row % 2 == 1) and (tileW / 2) or 0
			local col = 0
			local x = minX - tileW * 0.25 + offset
			while x <= maxX + tileW * 0.25 do
				if zoneContains(zone, x, z) then
					local claimed = false
					for pi = 1, zi - 1 do
						if zoneContains(zones[pi], x, z) then
							claimed = true
							break
						end
					end
					if not claimed then
						local tileId = zone.tiles[((col + row) % #zone.tiles) + 1]
						local entry = PixelWorldAssets.Sprites[tileId]
						if entry then
							addTilePart(x, zone.elev + 0.03 + row * 0.004, z, entry.width * PIXEL, entry.height * PIXEL, entry.width, entry.height, entry.image)
							placed += 1
						else
							missing += 1
						end
					end
				end
				x += tileW
				col += 1
			end
			z += tileH / 2
			row += 1
		end
	end
	return placed, missing
end

-- Prop billboards --------------------------------------------------------------

local function addPropBillboard(prop, sizeScale)
	local entry = PixelWorldAssets.Sprites[prop.id]
	if not entry then
		return false
	end
	local wStuds = entry.width * PIXEL * (sizeScale or 1)
	local hStuds = entry.height * PIXEL * (sizeScale or 1)
	local anchor = Instance.new("Part")
	anchor.Name = "PM_IslandProp_" .. prop.id
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanTouch = false
	anchor.CanQuery = false
	anchor.CastShadow = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = worldPos(prop.x, prop.y, prop.z)
	anchor.Parent = rootFolder

	local gui = Instance.new("BillboardGui")
	gui.Name = "PM_IslandSprite"
	gui.Adornee = anchor
	gui.Size = UDim2.fromScale(wStuds, hStuds)
	if prop.hang then
		gui.StudsOffset = Vector3.new(0, -hStuds / 2 + 0.3, 0)
	else
		gui.StudsOffset = Vector3.new(0, hStuds / 2, 0)
	end
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.MaxDistance = 900
	gui.Parent = anchor

	local label = Instance.new("ImageLabel")
	label.Name = "Sprite"
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Size = UDim2.fromScale(1, 1)
	label.ResampleMode = Enum.ResamplerMode.Pixelated
	label.ScaleType = Enum.ScaleType.Stretch
	label.Image = entry.image
	label.Parent = gui
	return true
end

local function buildProps()
	local placed = 0
	local missing = 0
	for _, prop in ipairs(IslandLayout.Props) do
		if addPropBillboard(prop, 1) then
			placed += 1
		else
			missing += 1
		end
	end
	for _, prop in ipairs(IslandLayout.ScatterProps) do
		if addPropBillboard(prop, 1) then
			placed += 1
		else
			missing += 1
		end
	end
	-- Distant floating scenery (scaled cliff/rock sprites far below the rim).
	for _, far in ipairs({
		{ id = "terrain_rock_big", x = -210, z = -170, y = -35, scale = 2.4 },
		{ id = "terrain_cliff_float_dark", x = 230, z = -90, y = -30, scale = 2.2 },
		{ id = "terrain_cliff_float_vines", x = 170, z = 210, y = -28, scale = 2.0 },
	}) do
		if addPropBillboard({ id = far.id, x = far.x, z = far.z, y = far.y, hang = true }, far.scale) then
			placed += 1
		else
			missing += 1
		end
	end
	return placed, missing
end

-- Water, waterfalls, clouds ----------------------------------------------------

local function surfacePart(name, size, pos, face, canvasW, canvasH, content, tileScale)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = size
	part.Position = pos
	part.Parent = rootFolder

	local gui = Instance.new("SurfaceGui")
	gui.Name = name .. "Gui"
	gui.Face = face
	gui.CanvasSize = Vector2.new(canvasW, canvasH)
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 1 / PIXEL
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.Parent = part

	local label = Instance.new("ImageLabel")
	label.Name = "Effect"
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Size = UDim2.fromScale(1, 1)
	label.ResampleMode = Enum.ResamplerMode.Pixelated
	if content then
		label.ImageContent = content
	end
	if tileScale then
		label.ScaleType = Enum.ScaleType.Tile
		label.TileSize = tileScale
	else
		label.ScaleType = Enum.ScaleType.Stretch
	end
	label.Parent = gui
	return part, label
end

local function buildWater()
	local content = waterTexture()
	local placed = 0
	for _, w in ipairs(IslandLayout.Waters) do
		local widthStuds = w.x1 - w.x0
		local depthStuds = w.z1 - w.z0
		local cx = (w.x0 + w.x1) / 2
		local cz = (w.z0 + w.z1) / 2
		local part, _ = surfacePart("PM_IslandWater", Vector3.new(widthStuds, 0.08, depthStuds), worldPos(cx, w.y, cz), Enum.NormalId.Top, math.max(16, math.floor(widthStuds / PIXEL)), math.max(16, math.floor(depthStuds / PIXEL)), content, UDim2.fromScale(18 / widthStuds, 18 / depthStuds))
		if part then
			placed += 1
		end
	end
	return placed
end

local function buildWaterfalls()
	local content = waterfallTexture()
	local placed = 0
	for _, fall in ipairs(IslandLayout.Waterfalls) do
		local heightStuds = fall.y0 - fall.y1
		local part, label = surfacePart("PM_IslandWaterfall", Vector3.new(fall.w, heightStuds, 0.3), worldPos(fall.x, (fall.y0 + fall.y1) / 2, fall.z), Enum.NormalId.Back, 64, math.max(16, math.floor(heightStuds / PIXEL) * 2), content, nil)
		if part and label then
			label.ImageRectSize = Vector2.new(64, 64)
			table.insert(animated, { kind = "waterfall", label = label, speed = 26 })
			placed += 1
		end
		-- Foam disc at the base.
		local foam = Instance.new("Part")
		foam.Name = "PM_IslandFoam"
		foam.Shape = Enum.PartType.Cylinder
		foam.Anchored = true
		foam.CanCollide = false
		foam.CanTouch = false
		foam.CanQuery = false
		foam.CastShadow = false
		foam.Transparency = 0.35
		foam.Color = Color3.fromRGB(225, 244, 252)
		foam.Size = Vector3.new(0.25, fall.w * 1.5, fall.w * 1.1)
		foam.CFrame = CFrame.new(worldPos(fall.x, fall.y1 + 0.15, fall.z + 1.2)) * CFrame.Angles(0, 0, math.rad(90))
		foam.Parent = rootFolder
	end
	return placed
end

local function buildClouds()
	local content = cloudTexture()
	if not content then
		return 0
	end
	local placed = 0
	local function addCloud(x, y, z, wStuds, speed)
		local anchor = Instance.new("Part")
		anchor.Name = "PM_IslandCloud"
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanTouch = false
		anchor.CanQuery = false
		anchor.CastShadow = false
		anchor.Transparency = 1
		anchor.Size = Vector3.new(0.2, 0.2, 0.2)
		anchor.Position = worldPos(x, y, z)
		anchor.Parent = rootFolder
		local gui = Instance.new("BillboardGui")
		gui.Name = "PM_CloudSprite"
		gui.Adornee = anchor
		gui.Size = UDim2.fromScale(wStuds, wStuds * 0.42)
		gui.AlwaysOnTop = false
		gui.LightInfluence = 0
		gui.MaxDistance = 0
		gui.Parent = anchor
		local label = Instance.new("ImageLabel")
		label.Name = "Cloud"
		label.BackgroundTransparency = 1
		label.BorderSizePixel = 0
		label.Size = UDim2.fromScale(1, 1)
		label.ResampleMode = Enum.ResamplerMode.Pixelated
		label.ScaleType = Enum.ScaleType.Stretch
		label.ImageContent = content
		label.Parent = gui
		table.insert(animated, { kind = "cloud", anchor = anchor, speed = speed })
		placed += 1
	end
	-- Ring of drifting clouds below and around the island (golden-angle scatter).
	for i = 1, 20 do
		local angle = i * 2.399963
		local radius = 150 + (i * 53) % 190
		local x = math.cos(angle) * radius
		local z = math.sin(angle) * radius * 0.8 - 10
		addCloud(x, -26 - (i % 5) * 6, z, 55 + (i * 29) % 55, 0.8 + (i % 4) * 0.35)
	end
	-- Denser cloud bank to the south (behind the play camera's horizon).
	for i = 1, 7 do
		addCloud(-180 + i * 52, -30 - (i % 3) * 5, 130 + (i * 17) % 40, 70 + (i * 13) % 40, 1.0)
	end
	return placed
end

-- Build ------------------------------------------------------------------------

local function build()
	local existing = Workspace:FindFirstChild(FOLDER_NAME)
	if existing then
		existing:Destroy()
	end
	rootFolder = Instance.new("Folder")
	rootFolder.Name = FOLDER_NAME

	local tiles, tileMissing = buildTiles()
	local props, propMissing = buildProps()
	local waters = buildWater()
	local falls = buildWaterfalls()
	local clouds = buildClouds()

	rootFolder:SetAttribute("PM_Tiles", tiles)
	rootFolder:SetAttribute("PM_Props", props)
	rootFolder:SetAttribute("PM_Waters", waters)
	rootFolder:SetAttribute("PM_Waterfalls", falls)
	rootFolder:SetAttribute("PM_Clouds", clouds)
	rootFolder:SetAttribute("PM_MissingSprites", tileMissing + propMissing)
	rootFolder.Parent = Workspace

	if #animated > 0 then
		RunService.Heartbeat:Connect(function(dt)
			local t = os.clock()
			for _, item in ipairs(animated) do
				if item.kind == "waterfall" and item.label.Parent then
					item.label.ImageRectOffset = Vector2.new(0, math.floor(t * item.speed) % 64)
				elseif item.kind == "cloud" and item.anchor.Parent then
					local p = item.anchor.Position
					local localX = p.X - ORIGIN.X + item.speed * dt
					if localX > 360 then
						localX = -360
					end
					item.anchor.Position = Vector3.new(ORIGIN.X + localX, p.Y, p.Z)
				end
			end
		end)
	end
end

function PixelIslandController.init()
	if Workspace:FindFirstChild(FOLDER_NAME) then
		return
	end
	task.spawn(function()
		local island = Workspace:WaitForChild("PM_Island", 30)
		if not island then
			return
		end
		build()
	end)
end

return PixelIslandController
