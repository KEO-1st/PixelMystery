-- HotbarController: custom minimal hotbar that replaces the default Roblox Backpack UI.
--
-- * The default Backpack CoreGui is disabled on this client.
-- * Number keys 1-9 cannot equip weapons: each Tool is marked ManualActivationOnly on
--   the server (WeaponService) and the default Backpack UI is off.
-- * Q stays the only equip/unequip control (InputController).
-- * Weapon ownership and combat rules stay server-authoritative; this module only reads
--   the player's own snapshot and draws slots.
--
-- The slot list is the foundation for the future custom inventory UI. Slot 1 is the
-- weapon slot. Use HotbarController.setSlot(index, data) to fill a slot:
--   data = { name = "Knife", subtitle = "Q", active = true }
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Types = require(ReplicatedStorage:WaitForChild("PM_Shared"):WaitForChild("Types"))

local HotbarController = {}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local SLOT_COUNT = 3
local SLOT_SIZE = 62
local SLOT_GAP = 8

local COLORS = {
	Panel = Color3.fromRGB(22, 24, 42),
	Slot = Color3.fromRGB(34, 38, 64),
	SlotActive = Color3.fromRGB(74, 82, 132),
	Stroke = Color3.fromRGB(92, 100, 156),
	StrokeActive = Color3.fromRGB(255, 214, 100),
	Text = Color3.fromRGB(240, 242, 255),
	Muted = Color3.fromRGB(150, 158, 196),
	Accent = Color3.fromRGB(255, 214, 100),
	Killer = Color3.fromRGB(255, 95, 110),
	Sheriff = Color3.fromRGB(95, 220, 255),
}

local FONT = Enum.Font.Arcade

local gui = nil
local slots = {}
local slotData = {}

local function newInstance(className, props)
	local instance = Instance.new(className)
	local parent = props.Parent
	for key, value in pairs(props) do
		if key ~= "Parent" then
			instance[key] = value
		end
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

local function disableDefaultInventory()
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)
	local backpack = playerGui:FindFirstChild("Backpack")
	if backpack then
		backpack:Destroy()
	end
end

local function buildSlot(index, parent)
	local slot = newInstance("Frame", {
		Name = "Slot" .. tostring(index),
		LayoutOrder = index,
		Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE),
		BackgroundColor3 = COLORS.Slot,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		Parent = parent,
	})
	newInstance("UICorner", { CornerRadius = UDim.new(0, 8), Parent = slot })
	local stroke = newInstance("UIStroke", {
		Name = "Stroke",
		Color = COLORS.Stroke,
		Thickness = 2,
		Transparency = 0.15,
		Parent = slot,
	})
	local keyLabel = newInstance("TextLabel", {
		Name = "Key",
		Position = UDim2.fromOffset(5, 3),
		Size = UDim2.fromOffset(18, 14),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Font = FONT,
		TextSize = 11,
		TextColor3 = COLORS.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = (index == 1) and "Q" or tostring(index),
		Parent = slot,
	})
	local nameLabel = newInstance("TextLabel", {
		Name = "ItemName",
		Position = UDim2.fromOffset(2, 18),
		Size = UDim2.new(1, -4, 0, 18),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Font = FONT,
		TextSize = 14,
		TextColor3 = COLORS.Text,
		Text = "EMPTY",
		Parent = slot,
	})
	local subLabel = newInstance("TextLabel", {
		Name = "ItemSub",
		Position = UDim2.fromOffset(2, 38),
		Size = UDim2.new(1, -4, 0, 16),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Font = FONT,
		TextSize = 11,
		TextColor3 = COLORS.Muted,
		Text = "",
		Parent = slot,
	})
	return { frame = slot, stroke = stroke, key = keyLabel, name = nameLabel, sub = subLabel }
end

local function buildInterface()
	gui = newInstance("ScreenGui", {
		Name = "PM_Hotbar",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 9,
		Parent = playerGui,
	})
	local barWidth = SLOT_COUNT * SLOT_SIZE + (SLOT_COUNT - 1) * SLOT_GAP
	local bar = newInstance("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -68),
		Size = UDim2.fromOffset(barWidth, SLOT_SIZE),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	newInstance("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, SLOT_GAP),
		Parent = bar,
	})
	for index = 1, SLOT_COUNT do
		slots[index] = buildSlot(index, bar)
		slotData[index] = nil
	end
	gui:SetAttribute("PM_HotbarSlotCount", SLOT_COUNT)
end

local function refreshSlot(index)
	local slot = slots[index]
	if not slot then
		return
	end
	local data = slotData[index]
	local active = data ~= nil and data.active == true
	slot.name.Text = data and data.name or "EMPTY"
	slot.name.TextColor3 = active and COLORS.Accent or (data and COLORS.Text or COLORS.Muted)
	slot.sub.Text = data and (data.subtitle or "") or ""
	slot.frame.BackgroundColor3 = active and COLORS.SlotActive or COLORS.Slot
	slot.stroke.Color = active and COLORS.StrokeActive or COLORS.Stroke
	slot.stroke.Transparency = active and 0 or 0.15
end

-- Public slot API for the future inventory UI.
-- Pass nil to clear a slot.
function HotbarController.setSlot(index, data)
	if not gui or type(index) ~= "number" or index < 1 or index > SLOT_COUNT then
		return
	end
	if type(data) == "table" then
		slotData[index] = {
			name = tostring(data.name or ""),
			subtitle = data.subtitle and tostring(data.subtitle) or "",
			active = data.active == true,
		}
	else
		slotData[index] = nil
	end
	refreshSlot(index)
	if index == 1 then
		gui:SetAttribute("PM_HotbarWeapon", slotData[1] and slotData[1].name or "none")
		gui:SetAttribute("PM_HotbarEquipped", slotData[1] ~= nil and slotData[1].active == true)
	end
end

local function updateFromSnapshot(snapshot)
	if not gui then
		return
	end
	-- Slot 1 is the weapon slot. Only the player's own snapshot is used.
	if snapshot and snapshot.state == Types.State.Round and snapshot.alive and snapshot.weapon then
		local subtitle
		if snapshot.weapon == "Gun" then
			subtitle = snapshot.equipped and ("READY " .. tostring(snapshot.ammo or 0)) or "HIDDEN"
		else
			subtitle = snapshot.equipped and "READY" or "HIDDEN"
		end
		HotbarController.setSlot(1, {
			name = string.upper(tostring(snapshot.weapon)),
			subtitle = subtitle,
			active = snapshot.equipped == true,
		})
	else
		HotbarController.setSlot(1, nil)
	end
end

function HotbarController.init()
	if gui then
		return
	end
	disableDefaultInventory()
	buildInterface()
	-- The default Backpack can come back after a respawn on some clients.
	player.CharacterAdded:Connect(function()
		disableDefaultInventory()
	end)
end

function HotbarController.update(snapshot)
	updateFromSnapshot(snapshot)
end

return HotbarController
