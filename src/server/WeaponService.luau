-- WeaponService: owns weapon gameplay state (who owns which weapon, equipped or hidden,
-- sheriff ammo) and builds the placeholder Tool models that show the weapon in the world.
-- Gameplay state is separate from the visual model, so the placeholder Roblox weapon
-- tools can be replaced by pixel-art weapon sprites later without changing the rules.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("PM_Shared"):WaitForChild("Config"))
local Types = require(ReplicatedStorage:WaitForChild("PM_Shared"):WaitForChild("Types"))

local WeaponService = {}
local owned = {} -- [Player] = "Knife" | "Gun" while the player owns the weapon this round
local equipped = {} -- [Player] = true while the owned weapon is visible and usable
local ammo = {} -- [Player] = bullets left
local lastToggle = {} -- [Player] = os.clock() of the last accepted equip/unequip

-- Replicated character attributes that describe the visual weapon state to every client.
-- Future pixel-art sprite layers can read these without touching gameplay code.
-- While a weapon is hidden, PM_Weapon is nil and PM_WeaponEquipped is false, so the
-- weapon name (and with it the role) is not replicated to other clients.
WeaponService.ATTR_WEAPON = "PM_Weapon"
WeaponService.ATTR_EQUIPPED = "PM_WeaponEquipped"

-- Weapon is visible and usable: publish the weapon name for sprite layers.
local function setCharacterEquipped(character, weaponName)
	if not character then
		return
	end
	character:SetAttribute(WeaponService.ATTR_WEAPON, weaponName)
	character:SetAttribute(WeaponService.ATTR_EQUIPPED, true)
end

-- Weapon is owned but hidden: no weapon name is replicated to other clients.
local function setCharacterHidden(character)
	if not character then
		return
	end
	character:SetAttribute(WeaponService.ATTR_WEAPON, nil)
	character:SetAttribute(WeaponService.ATTR_EQUIPPED, false)
end

local function clearCharacterVisual(character)
	if not character then
		return
	end
	character:SetAttribute(WeaponService.ATTR_WEAPON, nil)
	character:SetAttribute(WeaponService.ATTR_EQUIPPED, nil)
end

local function makePart(props)
	local part = Instance.new("Part")
	part.Anchored = false
	part.CanCollide = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = Enum.Material.SmoothPlastic
	for key, value in pairs(props) do
		part[key] = value
	end
	return part
end

-- Welds an extra part to the tool handle, at a given offset from the handle.
local function weldTo(handle, part, offset)
	part.CFrame = handle.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = part
	weld.Parent = handle
	part.Parent = handle.Parent
end

local function buildKnife()
	local tool = Instance.new("Tool")
	tool.Name = "Knife"
	tool.RequiresHandle = true
	tool.CanBeDropped = false
	-- The custom hotbar owns weapon control: number keys 1-9 must not equip tools.
	-- Scripts (Humanoid:EquipTool on equip) still work.
	tool.ManualActivationOnly = true
	tool.ToolTip = "Knife"

	local handle = makePart({
		Name = "Handle",
		Size = Vector3.new(0.55, 0.55, 2.6),
		Color = Color3.fromRGB(255, 120, 140),
		Material = Enum.Material.Neon,
		CFrame = CFrame.new(0, 0, 0),
		Parent = tool,
	})
	local guard = makePart({
		Name = "Guard",
		Size = Vector3.new(1.1, 1.1, 0.35),
		Color = Color3.fromRGB(70, 70, 85),
	})
	weldTo(handle, guard, CFrame.new(0, 0, -0.9))
	local tip = makePart({
		Name = "Tip",
		Size = Vector3.new(0.7, 0.7, 0.7),
		Color = Color3.fromRGB(255, 255, 255),
		Material = Enum.Material.Neon,
	})
	weldTo(handle, tip, CFrame.new(0, 0, 1.45))

	tool.GripPos = Vector3.new(0, 0, 0.4)
	return tool
end

local function buildGun()
	local tool = Instance.new("Tool")
	tool.Name = "Gun"
	tool.RequiresHandle = true
	tool.CanBeDropped = false
	-- The custom hotbar owns weapon control: number keys 1-9 must not equip tools.
	tool.ManualActivationOnly = true
	tool.ToolTip = "Gun"

	local handle = makePart({
		Name = "Handle",
		Size = Vector3.new(0.6, 0.9, 1.5),
		Color = Color3.fromRGB(60, 64, 80),
		CFrame = CFrame.new(0, 0, 0),
		Parent = tool,
	})
	local barrel = makePart({
		Name = "Barrel",
		Size = Vector3.new(0.4, 0.4, 2.0),
		Color = Color3.fromRGB(235, 235, 245),
		Material = Enum.Material.Neon,
	})
	weldTo(handle, barrel, CFrame.new(0, 0.3, 1.55))

	tool.GripPos = Vector3.new(0, 0, 0.2)
	return tool
end

-- The normal tool grip weld is made by the player's client. A slow client (or a
-- test bot without a client) would let the Handle fall and vanish, so the server
-- adds the same grip weld when it is missing.
local function ensureGrip(tool, character)
	local handle = tool:FindFirstChild("Handle")
	if not handle then
		return
	end
	for _, joint in ipairs(handle:GetJoints()) do
		if joint.Name == "RightGrip" then
			return
		end
	end
	local attachment = character:FindFirstChild("RightGripAttachment", true)
	local hand = attachment and attachment.Parent
	if not hand or not hand:IsA("BasePart") then
		return
	end
	local weld = Instance.new("Weld")
	weld.Name = "RightGrip"
	weld.Part0 = hand
	weld.Part1 = handle
	weld.C0 = attachment.CFrame
	weld.C1 = CFrame.new(tool.GripPos, tool.GripPos + tool.GripForward, tool.GripUp)
	weld.Parent = hand
end

-- Returns the weapon name for a role, or nil for roles without a weapon (Innocents).
function WeaponService.weaponForRole(role)
	return Types.RoleWeapon[role]
end

-- Destroys every Tool the player holds or carries. Used when a weapon is hidden,
-- removed on death or reset between rounds.
local function clearTools(player)
	local character = player.Character
	if character then
		for _, child in ipairs(character:GetChildren()) do
			if child:IsA("Tool") then
				child:Destroy()
			end
		end
	end
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		for _, child in ipairs(backpack:GetChildren()) do
			if child:IsA("Tool") then
				child:Destroy()
			end
		end
	end
end

-- Builds the placeholder model for a weapon. Replace this function (or the builders)
-- when real pixel-art weapon models/sprites are added.
local function buildWeapon(weaponName)
	if weaponName == "Knife" then
		return buildKnife()
	elseif weaponName == "Gun" then
		return buildGun()
	end
	return nil
end

-- Creates the visible Tool and puts it in the player's hand with the server-side grip.
local function createEquippedTool(player, weaponName)
	local character = player.Character
	if not character then
		return nil
	end
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		backpack = player:WaitForChild("Backpack", 5)
	end
	if not backpack then
		return nil
	end
	local tool = buildWeapon(weaponName)
	if not tool then
		return nil
	end
	tool.Parent = backpack
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		pcall(function()
			humanoid:EquipTool(tool)
		end)
	end
	if tool.Parent ~= character then
		-- Some clients/bots do not move the tool on their own. Attach it on the server
		-- so every other player still sees the weapon in the hand.
		tool.Parent = character
	end
	ensureGrip(tool, character)
	return tool
end

-- Gives ownership of the weapon to the player. The weapon starts hidden: no Tool is
-- created and the equipped state is false. The player must equip it with Q. Resets ammo
-- and equip state. Returns true on success.
function WeaponService.giveWeapon(player, weaponName)
	local character = player.Character
	if not character then
		return nil
	end
	if weaponName ~= "Knife" and weaponName ~= "Gun" then
		return nil
	end

	clearTools(player)
	owned[player] = weaponName
	equipped[player] = false
	lastToggle[player] = nil
	if weaponName == "Gun" then
		ammo[player] = Config.Weapons.Gun.Ammo
	else
		ammo[player] = nil
	end
	setCharacterHidden(character)
	return true
end

-- Shows (or re-creates) the player's owned weapon. Keeps the current ammo.
function WeaponService.equipWeapon(player)
	local weaponName = owned[player]
	if not weaponName then
		return nil
	end
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	clearTools(player)
	local tool = createEquippedTool(player, weaponName)
	if not tool then
		return nil
	end
	equipped[player] = true
	setCharacterEquipped(character, weaponName)
	return true
end

-- Hides the player's weapon: the Tool is removed from the character and backpack,
-- so other clients do not see it. Ownership, role and ammo stay the same.
function WeaponService.unequipWeapon(player)
	local weaponName = owned[player]
	if not weaponName then
		return nil
	end
	clearTools(player)
	equipped[player] = false
	setCharacterHidden(player.Character)
	return true
end

-- Server-side equip/unequip toggle with a cooldown to block spam.
-- Returns true when the weapon is now equipped, false when it is now hidden,
-- or nil when the toggle is rejected (no weapon, cooldown, dead character).
function WeaponService.toggleEquip(player)
	local weaponName = owned[player]
	if not weaponName then
		return nil
	end
	local now = os.clock()
	local last = lastToggle[player]
	if last and now - last < Config.EquipCooldown then
		return nil
	end
	lastToggle[player] = now
	if equipped[player] then
		if WeaponService.unequipWeapon(player) then
			return false
		end
		return nil
	end
	if WeaponService.equipWeapon(player) then
		return true
	end
	return nil
end

-- True when the player owns the weapon this round (even while it is hidden).
function WeaponService.hasWeapon(player, weaponName)
	if weaponName == nil then
		return owned[player] ~= nil
	end
	return owned[player] == weaponName
end

-- True when the player owns the weapon and it is currently equipped and usable.
function WeaponService.isEquipped(player, weaponName)
	if owned[player] == nil or equipped[player] ~= true then
		return false
	end
	if weaponName ~= nil and owned[player] ~= weaponName then
		return false
	end
	return true
end

function WeaponService.removeAllWeapons(player)
	clearTools(player)
	clearCharacterVisual(player.Character)
	owned[player] = nil
	equipped[player] = false
	ammo[player] = nil
	lastToggle[player] = nil
end

function WeaponService.getAmmo(player)
	return ammo[player] or 0
end

-- Uses one bullet. Returns the remaining ammo, or nil when out of ammo.
function WeaponService.consumeAmmo(player)
	local current = ammo[player] or 0
	if current <= 0 then
		return nil
	end
	ammo[player] = current - 1
	return current - 1
end

function WeaponService.clearPlayer(player)
	WeaponService.removeAllWeapons(player)
end

return WeaponService
