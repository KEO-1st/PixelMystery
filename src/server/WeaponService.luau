-- WeaponService: builds placeholder weapon tools and tracks sheriff ammo.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("PM_Shared"):WaitForChild("Config"))

local WeaponService = {}
local ammo = {} -- [Player] = bullets left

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

-- Gives a fresh weapon tool to the player and equips it.
function WeaponService.giveWeapon(player, weaponName)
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

	local tool
	if weaponName == "Knife" then
		tool = buildKnife()
	elseif weaponName == "Gun" then
		tool = buildGun()
		ammo[player] = Config.Weapons.Gun.Ammo
	else
		return nil
	end

	tool.Parent = backpack
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		pcall(function()
			humanoid:EquipTool(tool)
		end)
	end
	ensureGrip(tool, character)
	return tool
end

function WeaponService.hasWeapon(player, weaponName)
	local character = player.Character
	if not character then
		return false
	end
	local containers = { character, player:FindFirstChildOfClass("Backpack") }
	for _, container in ipairs(containers) do
		if container then
			local tool = container:FindFirstChild(weaponName)
			if tool and tool:IsA("Tool") then
				return true
			end
		end
	end
	return false
end

function WeaponService.removeAllWeapons(player)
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
	ammo[player] = nil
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
	ammo[player] = nil
end

return WeaponService
