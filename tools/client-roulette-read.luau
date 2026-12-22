-- Reads the client HUD and role roulette state (run in Client DataModel during Play).
local Players = game:GetService("Players")
local player = Players.LocalPlayer
local playerGui = player:FindFirstChild("PlayerGui")
local hud = playerGui and playerGui:FindFirstChild("PM_Hud")
if not hud then
	return "no PM_Hud"
end

local function textOf(name)
	local d = hud:FindFirstChild(name, true)
	if d and d:IsA("TextLabel") then
		return d.Text
	end
	return "nil"
end

local out = {}
table.insert(out, "state=" .. textOf("StateLabel"))
table.insert(out, "timer=" .. textOf("TimerLabel"))
table.insert(out, "players=" .. textOf("PlayersLabel"))
table.insert(out, "role=" .. textOf("RoleLabel"))
table.insert(out, "roleHint=" .. textOf("RoleHint"))
table.insert(out, "status=" .. textOf("AttackHintLabel"))

local panel = hud:FindFirstChild("RoleRoulette")
local rouletteVisible = panel ~= nil and panel.Visible == true
table.insert(out, "rouletteVisible=" .. tostring(rouletteVisible))
if panel then
	local window = panel:FindFirstChild("ReelWindow")
	local strip = window and window:FindFirstChild("ReelStrip")
	if strip then
		local stripY = strip.Position.Y.Offset
		table.insert(out, "stripY=" .. tostring(stripY))
		local centerIndex = math.floor((47 - stripY) / 56 + 0.5) + 1
		local labels = {}
		for _, child in ipairs(strip:GetChildren()) do
			if child:IsA("TextLabel") then
				table.insert(labels, child.Text)
			end
		end
		table.insert(out, "itemCount=" .. tostring(#labels))
		table.insert(out, "centerItem=" .. tostring(labels[math.clamp(centerIndex, 1, math.max(1, #labels))]))
		table.insert(out, "items=" .. table.concat(labels, ","))
	end
end

local banner = hud:FindFirstChild("BannerTitle")
if banner then
	table.insert(out, string.format("banner=%s(t=%.2f)", banner.Text, banner.TextTransparency))
end

local char = player.Character
local root = char and char:FindFirstChild("HumanoidRootPart")
local tools = {}
if char then
	for _, d in ipairs(char:GetChildren()) do
		if d:IsA("Tool") then
			table.insert(tools, d.Name)
		end
	end
end
table.insert(out, "pos=" .. (root and string.format("(%.1f, %.1f, %.1f)", root.Position.X, root.Position.Y, root.Position.Z) or "nil"))
table.insert(out, "tools=" .. (#tools > 0 and table.concat(tools, ",") or "none"))
local equippedAttr = char and char:GetAttribute("PM_WeaponEquipped")
local weaponAttr = char and char:GetAttribute("PM_Weapon")
table.insert(out, "attrEquipped=" .. tostring(equippedAttr) .. " attrWeapon=" .. tostring(weaponAttr))
return table.concat(out, "\n")
