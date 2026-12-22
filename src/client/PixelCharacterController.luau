-- PixelCharacterController: 2.5D pixel-art character presentation layer (client only).
--
-- Every player's Roblox character stays in place as an invisible gameplay proxy
-- (movement, collision, health, combat hit detection and tools are unchanged on the
-- server). This module draws an original pixel-art sprite for EVERY player's character:
--   * a BillboardGui with a Pixelated ImageLabel shows the character atlas
--     (EditableImage made at runtime from PixelArtData, so no upload is needed);
--   * the default 3D body, accessories and placeholder Tools are made invisible locally;
--   * 4-direction movement is read from the character's real movement relative to
--     the local camera, with 2 idle frames and a 4-frame walk cycle;
--   * Knife and Gun are separate sprites placed at per-facing hand anchors. They are
--     shown from the replicated PM_Weapon / PM_WeaponEquipped attributes on each
--     character, so equipping or hiding a weapon updates every client;
--   * skins only change the palette used to build the atlas (same frames, anchors).
--
-- The layer is ON in normal play. Set the ReplicatedStorage attribute
-- PM_PixelCharacterPrototype to false to turn it off for debugging. If EditableImage
-- is not available, the normal character visuals stay visible.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AssetService = game:GetService("AssetService")
local PixelArtData = require(script.Parent.PixelArtData)

local PixelCharacterController = {}

local FLAG_NAME = "PM_PixelCharacterPrototype" -- optional opt-out (false) for debugging
local SKIN_ATTR = "PM_PixelCharacterSkin"

local enabled = false
local characterAtlas = nil
local characterContent = nil
local weaponContent = nil
local atlasReady = false
local currentSkin = nil
local updateConnection = nil

local records = {} -- array of per-character records
local recordByCharacter = {} -- [Model] = record

local function isEnabled()
	return ReplicatedStorage:GetAttribute(FLAG_NAME) ~= false
end

local function stageScale(x, y)
	return UDim2.fromScale(x / PixelArtData.STAGE_W, y / PixelArtData.STAGE_H)
end

-- Hides the default 3D avatar, accessories and any placeholder weapon Tools locally.
local function hideDefaultVisual(instance)
	if instance:IsA("BasePart") then
		instance.Transparency = 1
		instance.CastShadow = false
	elseif instance:IsA("Decal") or instance:IsA("Texture") then
		instance.Transparency = 1
	end
end

local function makeEditableImage(atlas)
	local success, result = pcall(function()
		local image = AssetService:CreateEditableImage({ Size = Vector2.new(atlas.width, atlas.height) })
		if not image then
			return nil
		end
		image:WritePixelsBuffer(Vector2.zero, Vector2.new(atlas.width, atlas.height), atlas.buffer)
		return image
	end)
	if not success or not result then
		return nil
	end
	local contentOk, content = pcall(function()
		return Content.fromObject(result)
	end)
	if not contentOk then
		return nil
	end
	return content
end

local function ensureAtlas()
	if atlasReady then
		return true
	end
	currentSkin = ReplicatedStorage:GetAttribute(SKIN_ATTR) or PixelArtData.DEFAULT_SKIN
	if not PixelArtData.Skins[currentSkin] then
		currentSkin = PixelArtData.DEFAULT_SKIN
	end
	characterAtlas = PixelArtData.buildCharacterAtlas(currentSkin)
	characterContent = makeEditableImage(characterAtlas)
	if not characterContent then
		warn("[PM_PixelCharacter] EditableImage is not available; keeping the default character visuals")
		return false
	end
	weaponContent = makeEditableImage(PixelArtData.buildWeaponAtlas())
	if not weaponContent then
		warn("[PM_PixelCharacter] weapon atlas could not be created; hiding weapons on the sprite")
	end
	atlasReady = true
	return true
end

local function updateWeaponPlacement(rec, info)
	local weaponLabel = rec.weaponLabel
	if not weaponLabel then
		return
	end
	if not info then
		local name = rec.gui and rec.gui:GetAttribute("PM_WeaponSprite")
		info = name and PixelArtData.WeaponSprites[name] or nil
	end
	if not info then
		return
	end
	local anchor = PixelArtData.HAND_ANCHORS[rec.state.facing] or PixelArtData.HAND_ANCHORS.down
	weaponLabel.Position = stageScale(anchor.X - info.grip.X, anchor.Y - info.grip.Y)
end

local function updateWeaponSprite(rec)
	if not rec or not rec.gui or not rec.character or not rec.weaponLabel then
		return
	end
	if not rec.character.Parent then
		return
	end
	-- WeaponService stores these attributes on the character Model (replicated).
	local weaponName = rec.character:GetAttribute("PM_Weapon")
	local equipped = rec.character:GetAttribute("PM_WeaponEquipped") == true
	local info = equipped and PixelArtData.WeaponSprites[weaponName] or nil
	local weaponLabel = rec.weaponLabel
	if info and weaponContent then
		weaponLabel.ImageContent = weaponContent
		weaponLabel.ImageRectOffset = info.rect.offset
		weaponLabel.ImageRectSize = info.rect.size
		weaponLabel.Size = UDim2.fromScale(info.rect.size.X / PixelArtData.STAGE_W, info.rect.size.Y / PixelArtData.STAGE_H)
		weaponLabel.Visible = true
		rec.gui:SetAttribute("PM_WeaponSprite", weaponName)
		updateWeaponPlacement(rec, info)
	else
		weaponLabel.Visible = false
		rec.gui:SetAttribute("PM_WeaponSprite", "none")
	end
end

local function applyFrame(rec)
	if not rec.sprite or not rec.gui or not characterAtlas then
		return
	end
	local track = characterAtlas.rects[rec.state.facing] and characterAtlas.rects[rec.state.facing][rec.state.anim]
	if not track then
		return
	end
	local frameIndex = math.clamp(rec.state.frame, 1, #track)
	local rect = track[frameIndex]
	rec.sprite.ImageRectOffset = rect.offset
	rec.sprite.ImageRectSize = rect.size
	rec.gui:SetAttribute("PM_Direction", rec.state.facing)
	rec.gui:SetAttribute("PM_Anim", rec.state.anim)
	rec.gui:SetAttribute("PM_Frame", frameIndex)
	updateWeaponPlacement(rec)
end

local function cleanupRecord(rec)
	if not rec then
		return
	end
	if recordByCharacter[rec.character] == rec then
		recordByCharacter[rec.character] = nil
	end
	local index = table.find(records, rec)
	if index then
		table.remove(records, index)
	end
	for _, connection in ipairs(rec.connections) do
		connection:Disconnect()
	end
	table.clear(rec.connections)
	if rec.gui then
		rec.gui:Destroy()
	end
	rec.gui = nil
	rec.sprite = nil
	rec.weaponLabel = nil
	rec.root = nil
	rec.humanoid = nil
end

local function cleanupCharacter(character)
	local rec = character and recordByCharacter[character]
	if rec then
		cleanupRecord(rec)
	end
end

local function bindCharacter(player, character)
	if not enabled or not atlasReady or not character then
		return
	end
	if recordByCharacter[character] then
		return
	end
	local rec = {
		player = player,
		character = character,
		state = { facing = "down", anim = "idle", frame = 1, timer = 0 },
		lastApplied = { facing = "down", anim = "idle", frame = 0 },
		connections = {},
	}
	recordByCharacter[character] = rec
	table.insert(records, rec)

	task.spawn(function()
		local newRoot = character:WaitForChild("HumanoidRootPart", 10)
		local newHumanoid = newRoot and (character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 10))
		if
			not newRoot
			or not newHumanoid
			or not enabled
			or recordByCharacter[character] ~= rec
			or not character:IsDescendantOf(workspace)
		then
			if recordByCharacter[character] == rec then
				cleanupRecord(rec)
			end
			return
		end

		rec.root = newRoot
		rec.humanoid = newHumanoid

		-- Hide the default avatar immediately and whenever a part or Tool is added later.
		for _, descendant in ipairs(character:GetDescendants()) do
			hideDefaultVisual(descendant)
		end
		table.insert(
			rec.connections,
			character.DescendantAdded:Connect(function(descendant)
				hideDefaultVisual(descendant)
			end)
		)
		pcall(function()
			newHumanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			newHumanoid.NameDisplayDistance = 0
			newHumanoid.HealthDisplayDistance = 0
		end)

		-- Build the billboard and its 2D labels.
		local newGui = Instance.new("BillboardGui")
		newGui.Name = "PM_PixelCharacter"
		newGui.Adornee = newRoot
		newGui.Size = UDim2.fromScale(
			PixelArtData.STAGE_W * PixelArtData.PIXEL_STUDS,
			PixelArtData.STAGE_H * PixelArtData.PIXEL_STUDS
		)
		newGui.StudsOffset = PixelArtData.STAGE_OFFSET_STUDS
		-- AlwaysOnTop = false keeps real depth: walls and props in front hide the sprite.
		newGui.AlwaysOnTop = false
		newGui.LightInfluence = 0
		newGui.MaxDistance = 500
		newGui.Parent = newRoot
		rec.gui = newGui

		local newSprite = Instance.new("ImageLabel")
		newSprite.Name = "Sprite"
		newSprite.BackgroundTransparency = 1
		newSprite.BorderSizePixel = 0
		newSprite.Position = stageScale(PixelArtData.CHAR_OFFSET.X, PixelArtData.CHAR_OFFSET.Y)
		newSprite.Size = UDim2.fromScale(PixelArtData.FRAME_W / PixelArtData.STAGE_W, PixelArtData.FRAME_H / PixelArtData.STAGE_H)
		newSprite.ResampleMode = Enum.ResamplerMode.Pixelated
		newSprite.ScaleType = Enum.ScaleType.Stretch
		newSprite.ImageContent = characterContent
		newSprite.ZIndex = 1
		newSprite.Parent = newGui
		rec.sprite = newSprite

		local newWeapon = Instance.new("ImageLabel")
		newWeapon.Name = "Weapon"
		newWeapon.BackgroundTransparency = 1
		newWeapon.BorderSizePixel = 0
		newWeapon.Size = UDim2.fromScale(0.25, 0.35)
		newWeapon.ResampleMode = Enum.ResamplerMode.Pixelated
		newWeapon.ScaleType = Enum.ScaleType.Stretch
		newWeapon.Visible = false
		newWeapon.ZIndex = 2
		newWeapon.Parent = newGui
		rec.weaponLabel = newWeapon

		newGui:SetAttribute("PM_Skin", currentSkin)
		newGui:SetAttribute("PM_CharacterPrototype", true)
		newGui:SetAttribute("PM_Owner", player and player.Name or "")

		table.insert(
			rec.connections,
			character:GetAttributeChangedSignal("PM_Weapon"):Connect(function()
				updateWeaponSprite(rec)
			end)
		)
		table.insert(
			rec.connections,
			character:GetAttributeChangedSignal("PM_WeaponEquipped"):Connect(function()
				updateWeaponSprite(rec)
			end)
		)
		table.insert(
			rec.connections,
			newHumanoid.Died:Connect(function()
				if rec.gui then
					rec.gui.Enabled = false
				end
			end)
		)
		table.insert(
			rec.connections,
			character.AncestryChanged:Connect(function()
				if not character:IsDescendantOf(workspace) then
					cleanupRecord(rec)
				end
			end)
		)

		applyFrame(rec)
		updateWeaponSprite(rec)
	end)
end

local function updateRecordMovement(rec, deltaTime, right, look, rightMag, lookMag)
	if not rec or not rec.root or not rec.humanoid or not rec.gui then
		return
	end
	if not rec.root.Parent or rec.humanoid.Health <= 0 then
		return
	end
	local state = rec.state
	-- MoveDirection is the character's real movement input, so the walk cycle keeps
	-- playing even when a wall blocks the character.
	local moveDir = rec.humanoid.MoveDirection
	local direction = Vector3.new(moveDir.X, 0, moveDir.Z)
	local moving = direction.Magnitude > 0.1

	if moving then
		direction = direction.Unit
		local screenX = direction.X * (right.X / rightMag) + direction.Z * (right.Z / rightMag)
		local screenY = direction.X * (look.X / lookMag) + direction.Z * (look.Z / lookMag)
		local facing
		if math.abs(screenX) > math.abs(screenY) + 0.05 then
			facing = screenX > 0 and "right" or "left"
		else
			-- Moving away from the camera shows the character's back ("up").
			facing = screenY > 0 and "up" or "down"
		end
		if state.anim ~= "walk" then
			state.anim = "walk"
			state.timer = 0
		end
		state.facing = facing
		state.timer = (state.timer + deltaTime) % (PixelArtData.FRAME_COUNTS.walk * PixelArtData.WALK_FRAME_TIME)
		state.frame = math.floor(state.timer / PixelArtData.WALK_FRAME_TIME) + 1
	else
		if state.anim ~= "idle" then
			state.anim = "idle"
			state.timer = 0
		end
		state.timer = (state.timer + deltaTime) % (PixelArtData.FRAME_COUNTS.idle * PixelArtData.IDLE_FRAME_TIME)
		state.frame = math.floor(state.timer / PixelArtData.IDLE_FRAME_TIME) + 1
	end

	local applied = rec.lastApplied
	if applied.facing ~= state.facing or applied.anim ~= state.anim or applied.frame ~= state.frame then
		rec.lastApplied = { facing = state.facing, anim = state.anim, frame = state.frame }
		applyFrame(rec)
	end
end

local function updateAll(deltaTime)
	if not enabled then
		return
	end
	local camera = workspace.CurrentCamera
	local right = camera and camera.CFrame.RightVector or Vector3.new(1, 0, 0)
	local look = camera and camera.CFrame.LookVector or Vector3.new(0, 0, -1)
	local rightMag = math.sqrt(right.X * right.X + right.Z * right.Z)
	if rightMag < 0.01 then
		right = Vector3.new(1, 0, 0)
		rightMag = 1
	end
	local lookMag = math.sqrt(look.X * look.X + look.Z * look.Z)
	if lookMag < 0.01 then
		look = Vector3.new(0, 0, -1)
		lookMag = 1
	end
	for i = #records, 1, -1 do
		local rec = records[i]
		updateRecordMovement(rec, deltaTime, right, look, rightMag, lookMag)
	end
end

local function watchPlayer(player)
	player.CharacterAdded:Connect(function(character)
		if enabled then
			bindCharacter(player, character)
		end
	end)
	player.CharacterRemoving:Connect(function(character)
		cleanupCharacter(character)
	end)
	if player.Character then
		bindCharacter(player, character)
	end
end

local function enable()
	if enabled then
		return
	end
	if not ensureAtlas() then
		return
	end
	enabled = true
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			bindCharacter(player, player.Character)
		end
	end
end

local function disable()
	enabled = false
	for i = #records, 1, -1 do
		cleanupRecord(records[i])
	end
end

function PixelCharacterController.init()
	-- These listeners live for the whole session; per-character connections are
	-- stored in each record and removed by cleanupRecord().
	for _, player in ipairs(Players:GetPlayers()) do
		watchPlayer(player)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerRemoving:Connect(function(player)
		if player.Character then
			cleanupCharacter(player.Character)
		end
	end)

	ReplicatedStorage:GetAttributeChangedSignal(FLAG_NAME):Connect(function()
		if isEnabled() then
			enable()
		else
			disable()
		end
	end)

	if updateConnection == nil then
		updateConnection = RunService.RenderStepped:Connect(updateAll)
	end

	if isEnabled() then
		enable()
		-- Characters that were already in the workspace before this script ran.
		for _, player in ipairs(Players:GetPlayers()) do
			if player.Character then
				bindCharacter(player, player.Character)
			end
		end
	end
end

return PixelCharacterController
