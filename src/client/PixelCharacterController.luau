-- PixelCharacterController: 2.5D pixel-art character presentation layer (client only).
--
-- The normal Roblox character stays in place as an invisible gameplay proxy (movement,
-- collision, health, combat hit detection and tools are unchanged on the server).
-- This module draws an original pixel-art sprite for that character:
--   * a BillboardGui with a Pixelated ImageLabel shows the character atlas
--     (EditableImage made at runtime from PixelArtData, so no upload is needed);
--   * the default 3D body and placeholder Tools are made invisible locally;
--   * 4-direction movement is read from the character's real movement relative to
--     the camera, with 2 idle frames and a 4-frame walk cycle;
--   * Knife and Gun are separate sprites placed at per-facing hand anchors. They are
--     shown from the replicated PM_Weapon / PM_WeaponEquipped attributes, so equipping
--     or hiding a weapon never redraws the character;
--   * skins only change the palette used to build the atlas (same frames, anchors).
--
-- The prototype is off in normal play. It turns on when the server sets the
-- ReplicatedStorage attribute PM_PixelCharacterPrototype (run with test mode
-- PM_PixelChar). If EditableImage is not available, the normal game still works.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AssetService = game:GetService("AssetService")
local PixelArtData = require(script.Parent.PixelArtData)

local PixelCharacterController = {}

local FLAG_NAME = "PM_PixelCharacterPrototype"
local SKIN_ATTR = "PM_PixelCharacterSkin"
local player = Players.LocalPlayer

local enabled = false
local characterAtlas = nil
local characterContent = nil
local weaponContent = nil
local atlasReady = false

local character = nil
local root = nil
local humanoid = nil
local gui = nil
local sprite = nil
local weaponLabel = nil

local connections = {}
local updateConnection = nil
local currentSkin = nil

local state = {
	facing = "down",
	anim = "idle",
	frame = 1,
	timer = 0,
}
local lastApplied = { facing = "down", anim = "idle", frame = 1 }
local lastPosition = nil

local function disconnectAll()
	for i = #connections, 1, -1 do
		local connection = connections[i]
		if connection then
			connection:Disconnect()
		end
		connections[i] = nil
	end
end

local function stageScale(x, y)
	return UDim2.fromScale(x / PixelArtData.STAGE_W, y / PixelArtData.STAGE_H)
end

-- Hides the default 3D avatar and any placeholder weapon Tools locally.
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

local function updateWeaponPlacement(info)
	if not weaponLabel then
		return
	end
	if not info then
		local name = gui and gui:GetAttribute("PM_WeaponSprite")
		info = name and PixelArtData.WeaponSprites[name] or nil
	end
	if not info then
		return
	end
	local anchor = PixelArtData.HAND_ANCHORS[state.facing] or PixelArtData.HAND_ANCHORS.down
	weaponLabel.Position = stageScale(anchor.X - info.grip.X, anchor.Y - info.grip.Y)
end

local function updateWeaponSprite()
	if not gui or not character or not weaponLabel then
		return
	end
	-- WeaponService stores these attributes on the character Model (replicated).
	local weaponName = character:GetAttribute("PM_Weapon")
	local equipped = character:GetAttribute("PM_WeaponEquipped") == true
	local info = equipped and PixelArtData.WeaponSprites[weaponName] or nil
	if info and weaponContent then
		weaponLabel.ImageContent = weaponContent
		weaponLabel.ImageRectOffset = info.rect.offset
		weaponLabel.ImageRectSize = info.rect.size
		weaponLabel.Size = UDim2.fromScale(info.rect.size.X / PixelArtData.STAGE_W, info.rect.size.Y / PixelArtData.STAGE_H)
		weaponLabel.Visible = true
		gui:SetAttribute("PM_WeaponSprite", weaponName)
		updateWeaponPlacement(info)
	else
		weaponLabel.Visible = false
		gui:SetAttribute("PM_WeaponSprite", "none")
	end
end

local function applyFrame()
	if not sprite or not gui or not characterAtlas then
		return
	end
	local track = characterAtlas.rects[state.facing] and characterAtlas.rects[state.facing][state.anim]
	if not track then
		return
	end
	local frameIndex = math.clamp(state.frame, 1, #track)
	local rect = track[frameIndex]
	sprite.ImageRectOffset = rect.offset
	sprite.ImageRectSize = rect.size
	gui:SetAttribute("PM_Direction", state.facing)
	gui:SetAttribute("PM_Anim", state.anim)
	gui:SetAttribute("PM_Frame", frameIndex)
	updateWeaponPlacement()
end

local function cleanupCharacter()
	disconnectAll()
	if gui then
		gui:Destroy()
	end
	character = nil
	root = nil
	humanoid = nil
	gui = nil
	sprite = nil
	weaponLabel = nil
	lastPosition = nil
	lastApplied = { facing = "down", anim = "idle", frame = 0 }
end

local function bindCharacter(newCharacter)
	cleanupCharacter()
	if not enabled or not newCharacter or not atlasReady then
		return
	end
	local newRoot = newCharacter:WaitForChild("HumanoidRootPart", 10)
	local newHumanoid = newCharacter:FindFirstChildOfClass("Humanoid") or newCharacter:WaitForChild("Humanoid", 10)
	if not newRoot or not newHumanoid or player.Character ~= newCharacter then
		return
	end
	character = newCharacter
	root = newRoot
	humanoid = newHumanoid

	-- Hide the default avatar immediately and whenever a part or Tool is added later.
	for _, descendant in ipairs(newCharacter:GetDescendants()) do
		hideDefaultVisual(descendant)
	end
	table.insert(
		connections,
		newCharacter.DescendantAdded:Connect(function(descendant)
			hideDefaultVisual(descendant)
		end)
	)

	-- Build the billboard and its 2D labels.
	local newGui = Instance.new("BillboardGui")
	newGui.Name = "PM_PixelCharacter"
	newGui.Adornee = newRoot
	newGui.Size = UDim2.fromScale(
		PixelArtData.STAGE_W * PixelArtData.PIXEL_STUDS,
		PixelArtData.STAGE_H * PixelArtData.PIXEL_STUDS
	)
	newGui.StudsOffset = PixelArtData.STAGE_OFFSET_STUDS
	newGui.AlwaysOnTop = false
	newGui.LightInfluence = 0
	newGui.MaxDistance = 500
	newGui.Parent = newRoot
	gui = newGui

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
	sprite = newSprite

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
	weaponLabel = newWeapon

	newGui:SetAttribute("PM_Skin", currentSkin)
	newGui:SetAttribute("PM_CharacterPrototype", true)

	state.facing = "down"
	state.anim = "idle"
	state.frame = 1
	state.timer = 0
	lastApplied = { facing = "down", anim = "idle", frame = 1 }
	lastPosition = nil

	table.insert(
		connections,
		newCharacter:GetAttributeChangedSignal("PM_Weapon"):Connect(updateWeaponSprite)
	)
	table.insert(
		connections,
		newCharacter:GetAttributeChangedSignal("PM_WeaponEquipped"):Connect(updateWeaponSprite)
	)
	table.insert(
		connections,
		newHumanoid.Died:Connect(function()
			if gui then
				gui.Enabled = false
			end
		end)
	)
	table.insert(
		connections,
		newCharacter.AncestryChanged:Connect(function()
			if not newCharacter:IsDescendantOf(workspace) then
				cleanupCharacter()
			end
		end)
	)

	applyFrame()
	updateWeaponSprite()
end

local function updateMovement(deltaTime)
	if not enabled or not root or not humanoid or not gui then
		return
	end
	if humanoid.Health <= 0 or not root.Parent then
		return
	end
	-- MoveDirection is the character's real movement input, so the walk cycle keeps
	-- playing even when a wall blocks the character.
	local moveDir = humanoid.MoveDirection
	local direction = Vector3.new(moveDir.X, 0, moveDir.Z)
	local moving = direction.Magnitude > 0.1

	if moving then
		direction = direction.Unit
		local camera = workspace.CurrentCamera
		local right = camera and camera.CFrame.RightVector or Vector3.new(1, 0, 0)
		local look = camera and camera.CFrame.LookVector or Vector3.new(0, 0, -1)
		local rx, rz = right.X, right.Z
		local fx, fz = look.X, look.Z
		local rm = math.sqrt(rx * rx + rz * rz)
		if rm < 0.01 then
			rx, rz, rm = 1, 0, 1
		end
		local fm = math.sqrt(fx * fx + fz * fz)
		if fm < 0.01 then
			fx, fz, fm = 0, -1, 1
		end
		local screenX = direction.X * (rx / rm) + direction.Z * (rz / rm)
		local screenY = direction.X * (fx / fm) + direction.Z * (fz / fm)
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

	if
		lastApplied.facing ~= state.facing
		or lastApplied.anim ~= state.anim
		or lastApplied.frame ~= state.frame
	then
		lastApplied = { facing = state.facing, anim = state.anim, frame = state.frame }
		applyFrame()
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
	if player.Character then
		bindCharacter(player.Character)
	end
end

local function disable()
	enabled = false
	cleanupCharacter()
end

function PixelCharacterController.init()
	-- These two listeners live for the whole session; per-character connections are
	-- stored in the connections list and removed by cleanupCharacter().
	player.CharacterAdded:Connect(function(newCharacter)
		if enabled then
			bindCharacter(newCharacter)
		end
	end)
	player.CharacterRemoving:Connect(function()
		if enabled then
			cleanupCharacter()
		end
	end)

	ReplicatedStorage:GetAttributeChangedSignal(FLAG_NAME):Connect(function()
		if ReplicatedStorage:GetAttribute(FLAG_NAME) == true then
			enable()
		else
			disable()
		end
	end)

	if updateConnection == nil then
		updateConnection = RunService.RenderStepped:Connect(updateMovement)
	end

	if ReplicatedStorage:GetAttribute(FLAG_NAME) == true then
		enable()
	end
end

return PixelCharacterController
