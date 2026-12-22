-- PixelWorldController: 2.5D pixel-art rendering layer for the map (client only).
--
-- The Roblox map parts stay in place as invisible/visible gameplay proxies (collision,
-- spawns, line-of-sight and combat raycasts are unchanged). This module paints pixel
-- art on them for the local client, using the same pixel density as the characters:
--   * Floors: a SurfaceGui on the top face with a Pixelated ImageLabel and a code-made
--     EditableImage texture (flagstones + mosaic medallion for the plaza, marble for
--     the lobby).
--   * Walls: pixel brick/plaster face textures on the front/back/side faces and a stone
--     cap on the top face. Textures are cached per kind and size.
--   * Props/decor: 2.5D billboard sprites (fountain, columns, potted plants, lanterns,
--     benches) anchored to the ground. They use AlwaysOnTop = false, so walls and other
--     geometry in front of them hide them (real depth/occlusion).
--
-- First pass covers two representative zones: the central plaza and the lobby. The same
-- zone table can style the rooms later. External artwork hooks live in PixelWorldArt.
local Workspace = game:GetService("Workspace")
local AssetService = game:GetService("AssetService")
local PixelWorldArt = require(script.Parent.PixelWorldArt)

local PixelWorldController = {}

local PIXEL = PixelWorldArt.PIXEL_STUDS
local FOLDER_NAME = "PM_PixelWorld"

local floorCache = {}
local wallCache = {}
local capCache = {}
local propsContent = nil
local propsTried = false
local rootFolder = nil

-- Zone definitions. Bounds select the existing map parts by their center position.
-- replaceProps hides matching placeholder blocks locally and puts a pixel sprite there.
local ZONES = {
	{
		name = "Plaza",
		bounds = { minX = -14.9, maxX = 14.9, minZ = -14.9, maxZ = 14.9 },
		floorKind = "Plaza",
		wallKind = "Plaza",
		medallion = true,
		bannerWalls = true,
		replaceProps = {
			{ shape = "Cylinder", sprite = "Column" },
			{ cx = 0, cz = 0, sx = 5, sz = 5, sprite = "Fountain" },
		},
		decor = {
			{ "Plant", -12, 12 },
			{ "Plant", 12, 12 },
			{ "Plant", -12, -12 },
			{ "Plant", 12, -12 },
			{ "Bench", -11, 4 },
			{ "Bench", 11, -4 },
			{ "Lantern", -4, 4.5 },
			{ "Lantern", 4, 4.5 },
			{ "Lantern", -4, -4.5 },
			{ "Lantern", 4, -4.5 },
		},
	},
	{
		name = "Lobby",
		bounds = { minX = -25.6, maxX = 25.6, minZ = 65.8, maxZ = 87.2 },
		floorKind = "Lobby",
		wallKind = "Lobby",
		medallion = false,
		bannerWalls = false,
		replaceProps = {},
		decor = {
			{ "Plant", -23, 68 },
			{ "Plant", 23, 68 },
			{ "Plant", -23, 84.5 },
			{ "Plant", 23, 84.5 },
			{ "Lantern", -6, 68.5 },
			{ "Lantern", 6, 68.5 },
		},
	},
}

local function makeEditableContent(texture)
	if not texture then
		return nil
	end
	local ok, content = pcall(function()
		local image = AssetService:CreateEditableImage({ Size = Vector2.new(texture.width, texture.height) })
		if not image then
			return nil
		end
		image:WritePixelsBuffer(Vector2.zero, Vector2.new(texture.width, texture.height), texture.buffer)
		return Content.fromObject(image)
	end)
	if not ok then
		return nil
	end
	return content
end

-- Returns a pixel content for the cached key. Returns nil if EditableImage failed.
local function getCachedContent(cache, key, builder)
	local cached = cache[key]
	if cached ~= nil then
		return cached or nil
	end
	local content = makeEditableContent(builder())
	cache[key] = content or false
	return content
end

local function pixelsFor(studs)
	return math.clamp(math.floor(studs / PIXEL + 0.5), 4, 1024)
end

local function makeSurfaceGui(part, face, wPx, hPx, zOffset)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "PM_PixelSurface"
	gui.Face = face
	gui.CanvasSize = Vector2.new(wPx, hPx)
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 1 / PIXEL
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.ZOffset = zOffset or 0.02
	gui.Parent = part
	local image = Instance.new("ImageLabel")
	image.Name = "Tile"
	image.BackgroundTransparency = 1
	image.BorderSizePixel = 0
	image.Size = UDim2.fromScale(1, 1)
	image.ResampleMode = Enum.ResamplerMode.Pixelated
	image.Parent = gui
	return gui, image
end

local function applyTileImage(image, externalId, surfaceW, surfaceH, content, tilePx)
	if externalId then
		image.Image = externalId
		image.ScaleType = Enum.ScaleType.Tile
		local tileStuds = (tilePx or 16) * PIXEL
		image.TileSize = UDim2.fromScale(tileStuds / surfaceW, tileStuds / surfaceH)
	elseif content then
		image.ImageContent = content
		image.ScaleType = Enum.ScaleType.Stretch
	else
		return false
	end
	return true
end

-- Floors -----------------------------------------------------------------------

local function applyFloor(part, kind, withMedallion)
	local sx, sz = part.Size.X, part.Size.Z
	local wPx = pixelsFor(sx)
	local hPx = pixelsFor(sz)
	local external = PixelWorldArt.ExternalFloorTiles[kind]
	local externalId = external and external.image or nil
	local externalTilePx = external and external.tilePx or nil
	local content = nil
	if not externalId then
		local key = string.format("%s:%dx%d:%s", kind, wPx, hPx, tostring(withMedallion))
		content = getCachedContent(floorCache, key, function()
			return PixelWorldArt.buildFloorTexture(kind, wPx, hPx, withMedallion)
		end)
		if not content then
			return false
		end
	end
	local _, image = makeSurfaceGui(part, Enum.NormalId.Top, wPx, hPx, 0.02)
	if not applyTileImage(image, externalId, sx, sz, content, externalTilePx or 16) then
		return false
	end
	return true
end

-- Walls ------------------------------------------------------------------------

local function applyWallFace(part, face, widthStuds, heightPx, kind, withBanner)
	local wPx = pixelsFor(widthStuds)
	local external = PixelWorldArt.ExternalWallTiles[kind]
	local externalId = external and external.image or nil
	local externalTilePx = external and external.tilePx or nil
	local content = nil
	if not externalId then
		local key = string.format("%s:%dx%d:%s", kind, wPx, heightPx, tostring(withBanner))
		content = getCachedContent(wallCache, key, function()
			return PixelWorldArt.buildWallTexture(kind, wPx, heightPx, withBanner)
		end)
		if not content then
			return false
		end
	end
	local _, image = makeSurfaceGui(part, face, wPx, heightPx, 0.02)
	if not applyTileImage(image, externalId, widthStuds, part.Size.Y, content, externalTilePx or 16) then
		return false
	end
	return true
end

local function applyWallTop(part, kind)
	local sx, sz = part.Size.X, part.Size.Z
	local wPx = pixelsFor(sx)
	local dPx = math.clamp(pixelsFor(sz), 4, 64)
	local key = string.format("%s:%dx%d", kind, wPx, dPx)
	local content = getCachedContent(capCache, key, function()
		return PixelWorldArt.buildCapTexture(kind, wPx, dPx)
	end)
	if not content then
		return false
	end
	local _, image = makeSurfaceGui(part, Enum.NormalId.Top, wPx, dPx, 0.02)
	image.ImageContent = content
	image.ScaleType = Enum.ScaleType.Stretch
	return true
end

local function applyWall(part, kind, withBanner)
	local hPx = pixelsFor(part.Size.Y)
	local sx, sz = part.Size.X, part.Size.Z
	local banner = withBanner and sx >= 40
	local applied = 0
	-- Camera looks from +Z toward -Z, so the Back face (+Z) is the main visible side.
	if applyWallFace(part, Enum.NormalId.Back, sx, hPx, kind, banner) then
		applied += 1
	end
	if applyWallFace(part, Enum.NormalId.Front, sx, hPx, kind, banner) then
		applied += 1
	end
	if applyWallFace(part, Enum.NormalId.Left, sz, hPx, kind, false) then
		applied += 1
	end
	if applyWallFace(part, Enum.NormalId.Right, sz, hPx, kind, false) then
		applied += 1
	end
	if applyWallTop(part, kind) then
		applied += 1
	end
	return applied > 0
end

-- Props ------------------------------------------------------------------------

local function getPropsContent()
	if propsTried then
		return propsContent
	end
	propsTried = true
	propsContent = makeEditableContent(PixelWorldArt.buildPropsAtlas())
	return propsContent
end

local function addPropBillboard(x, z, spriteName)
	local info = PixelWorldArt.PROP_RECTS[spriteName]
	if not info then
		return false
	end
	local wPx, hPx = info.size.X, info.size.Y
	local wStuds, hStuds = wPx * PIXEL, hPx * PIXEL
	local anchor = Instance.new("Part")
	anchor.Name = "PM_Prop_" .. spriteName
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = Vector3.new(x, 0, z)
	anchor.Parent = rootFolder

	local gui = Instance.new("BillboardGui")
	gui.Name = "PM_PixelProp"
	gui.Adornee = anchor
	gui.Size = UDim2.fromScale(wStuds, hStuds)
	gui.StudsOffset = Vector3.new(0, hStuds / 2, 0)
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.MaxDistance = 500
	gui.Parent = anchor

	local image = Instance.new("ImageLabel")
	image.Name = "Sprite"
	image.BackgroundTransparency = 1
	image.BorderSizePixel = 0
	image.Size = UDim2.fromScale(1, 1)
	image.ResampleMode = Enum.ResamplerMode.Pixelated
	image.ScaleType = Enum.ScaleType.Stretch
	if PixelWorldArt.ExternalPropsAtlas then
		image.Image = PixelWorldArt.ExternalPropsAtlas
	else
		local content = getPropsContent()
		if not content then
			gui:Destroy()
			anchor:Destroy()
			return false
		end
		image.ImageContent = content
	end
	-- External atlases are uploaded at 4x (nearest-neighbor); PROP_RECTS stays in 1x art pixels.
	local atlasScale = PixelWorldArt.ExternalPropsAtlasScale or 1
	image.ImageRectOffset = Vector2.new(info.offset.X * atlasScale, info.offset.Y * atlasScale)
	image.ImageRectSize = Vector2.new(info.size.X * atlasScale, info.size.Y * atlasScale)
	image.Parent = gui
	return true
end

local function hidePartLocally(part)
	part.Transparency = 1
	part.CastShadow = false
end

-- Zone pass --------------------------------------------------------------------

local function inBounds(part, bounds)
	local p = part.Position
	return p.X >= bounds.minX and p.X <= bounds.maxX and p.Z >= bounds.minZ and p.Z <= bounds.maxZ
end

local function applyZone(zone)
	local map = Workspace:FindFirstChild("PM_Map")
	if not map then
		return
	end
	local bounds = zone.bounds
	local stats = { floors = 0, walls = 0, props = 0, replaced = 0 }

	local floors = map:FindFirstChild("Floors")
	if floors then
		for _, part in ipairs(floors:GetChildren()) do
			if part:IsA("BasePart") and inBounds(part, bounds) then
				if part.Size.X <= (bounds.maxX - bounds.minX) + 1 and part.Size.Z <= (bounds.maxZ - bounds.minZ) + 1 then
					if applyFloor(part, zone.floorKind, zone.medallion) then
						stats.floors += 1
					end
				end
			end
		end
	end

	local walls = map:FindFirstChild("Walls")
	if walls then
		for _, part in ipairs(walls:GetChildren()) do
			if part:IsA("BasePart") and inBounds(part, bounds) then
				if applyWall(part, zone.wallKind, zone.bannerWalls) then
					stats.walls += 1
				end
			end
		end
	end

	-- Replace matching placeholder blocks with pixel sprites.
	local props = map:FindFirstChild("Props")
	if props then
		for _, part in ipairs(props:GetChildren()) do
			if part:IsA("BasePart") and inBounds(part, bounds) then
				for _, rule in ipairs(zone.replaceProps or {}) do
					local matches = false
					if rule.shape == "Cylinder" then
						matches = part.Shape == Enum.PartType.Cylinder
					elseif rule.cx then
						matches = math.abs(part.Position.X - rule.cx) < 0.5
							and math.abs(part.Position.Z - rule.cz) < 0.5
							and math.abs(part.Size.X - rule.sx) < 0.5
							and math.abs(part.Size.Z - rule.sz) < 0.5
					end
					if matches then
						if addPropBillboard(part.Position.X, part.Position.Z, rule.sprite) then
							hidePartLocally(part)
							stats.props += 1
							stats.replaced += 1
						end
						break
					end
				end
			end
		end
	end

	for _, item in ipairs(zone.decor or {}) do
		if addPropBillboard(item[2], item[3], item[1]) then
			stats.props += 1
		end
	end

	return stats
end

local function build()
	local existing = Workspace:FindFirstChild(FOLDER_NAME)
	if existing then
		existing:Destroy()
	end
	rootFolder = Instance.new("Folder")
	rootFolder.Name = FOLDER_NAME
	local totals = { floors = 0, walls = 0, props = 0, replaced = 0 }
	local names = {}
	for _, zone in ipairs(ZONES) do
		local stats = applyZone(zone)
		if stats then
			totals.floors += stats.floors
			totals.walls += stats.walls
			totals.props += stats.props
			totals.replaced += stats.replaced
		end
		table.insert(names, zone.name)
	end
	rootFolder:SetAttribute("PM_Zones", table.concat(names, ","))
	rootFolder:SetAttribute("PM_Floors", totals.floors)
	rootFolder:SetAttribute("PM_Walls", totals.walls)
	rootFolder:SetAttribute("PM_Props", totals.props)
	rootFolder:SetAttribute("PM_ReplacedProps", totals.replaced)
	rootFolder.Parent = Workspace
end

function PixelWorldController.init()
	if Workspace:FindFirstChild(FOLDER_NAME) then
		return
	end
	-- The map parts must exist before decorating. Wait in the background so startup never blocks.
	task.spawn(function()
		local map = Workspace:WaitForChild("PM_Map", 30)
		if not map then
			return
		end
		build()
	end)
end

return PixelWorldController
