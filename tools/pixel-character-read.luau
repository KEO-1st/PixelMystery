-- Reads the pixel-art character prototype state on the client (run in Client DataModel).
local Players = game:GetService("Players")
local player = Players.LocalPlayer
local character = player.Character
if not character then
	return "no character"
end

local out = {}
local gui = nil
for _, d in ipairs(character:GetDescendants()) do
	if d:IsA("BillboardGui") and d.Name == "PM_PixelCharacter" then
		gui = d
		break
	end
end

if not gui then
	return "PM_PixelCharacter billboard: NOT FOUND"
end

local sprite = gui:FindFirstChild("Sprite")
local weapon = gui:FindFirstChild("Weapon")
local function rectText(label)
	if not label then
		return "nil"
	end
	local r = label.ImageRectOffset
	local s = label.ImageRectSize
	return string.format("offset=(%d,%d) size=(%d,%d)", r.X, r.Y, s.X, s.Y)
end

local parts = 0
local hidden = 0
local visibleParts = {}
for _, d in ipairs(character:GetDescendants()) do
	if d:IsA("BasePart") then
		parts += 1
		if d.Transparency >= 0.99 then
			hidden += 1
		elseif #visibleParts < 6 then
			table.insert(visibleParts, d.Name .. ":" .. string.format("%.2f", d.Transparency))
		end
	end
end

table.insert(out, "gui=" .. gui.Name .. " enabled=" .. tostring(gui.Enabled) .. " size=" .. tostring(gui.Size.X.Scale) .. "x" .. tostring(gui.Size.Y.Scale))
table.insert(out, "skin=" .. tostring(gui:GetAttribute("PM_Skin")))
table.insert(out, "direction=" .. tostring(gui:GetAttribute("PM_Direction")))
table.insert(out, "anim=" .. tostring(gui:GetAttribute("PM_Anim")))
table.insert(out, "frame=" .. tostring(gui:GetAttribute("PM_Frame")))
table.insert(out, "weaponSprite=" .. tostring(gui:GetAttribute("PM_WeaponSprite")))
table.insert(out, "sprite=" .. (sprite and (tostring(sprite.ClassName) .. " " .. rectText(sprite) .. " pixelated=" .. tostring(sprite.ResampleMode)) or "nil"))
table.insert(out, "spriteContent=" .. (sprite and sprite.ImageContent and tostring(sprite.ImageContent) or "nil"))
table.insert(
	out,
	"weaponLabel="
		.. (
			weapon
				and (
					"visible="
					.. tostring(weapon.Visible)
					.. " "
					.. rectText(weapon)
					.. " pos=("
					.. string.format("%.3f,%.3f", weapon.Position.X.Scale, weapon.Position.Y.Scale)
					.. ")"
				)
			or "nil"
		)
)
table.insert(out, string.format("defaultParts=%d hidden=%d visible=[%s]", parts, hidden, table.concat(visibleParts, ",")))
local root = character:FindFirstChild("HumanoidRootPart")
local humanoid = character:FindFirstChildOfClass("Humanoid")
table.insert(out, "rootPos=" .. (root and string.format("(%.1f, %.1f, %.1f)", root.Position.X, root.Position.Y, root.Position.Z) or "nil"))
table.insert(out, "moveDir=" .. (humanoid and string.format("(%.2f, %.2f, %.2f)", humanoid.MoveDirection.X, humanoid.MoveDirection.Y, humanoid.MoveDirection.Z) or "nil"))
table.insert(out, "attrWeapon=" .. tostring(character:GetAttribute("PM_Weapon")) .. " attrEquipped=" .. tostring(character:GetAttribute("PM_WeaponEquipped")))
-- Other players' pixel characters (multiplayer check).
local others = {}
for _, other in ipairs(Players:GetPlayers()) do
	if other ~= player and other.Character then
		for _, d in ipairs(other.Character:GetDescendants()) do
			if d:IsA("BillboardGui") and d.Name == "PM_PixelCharacter" then
				table.insert(
					others,
					string.format(
						"%s: dir=%s anim=%s frame=%s weapon=%s enabled=%s",
						other.Name,
						tostring(d:GetAttribute("PM_Direction")),
						tostring(d:GetAttribute("PM_Anim")),
						tostring(d:GetAttribute("PM_Frame")),
						tostring(d:GetAttribute("PM_WeaponSprite")),
						tostring(d.Enabled)
					)
				)
			end
		end
	end
end
table.insert(out, "otherPlayers=" .. tostring(#others) .. " [" .. table.concat(others, "; ") .. "]")

-- Custom hotbar and default inventory state.
local StarterGui = game:GetService("StarterGui")
local playerGui = player:FindFirstChild("PlayerGui")
local backpackEnabled = "unknown"
pcall(function()
	backpackEnabled = tostring(StarterGui:GetCoreGuiEnabled(Enum.CoreGuiType.Backpack))
end)
local hotbar = playerGui and playerGui:FindFirstChild("PM_Hotbar")
table.insert(
	out,
	"backpackCoreGui="
		.. backpackEnabled
		.. " hotbarGui="
		.. tostring(hotbar ~= nil)
		.. " hotbarWeapon="
		.. tostring(hotbar and hotbar:GetAttribute("PM_HotbarWeapon"))
		.. " hotbarEquipped="
		.. tostring(hotbar and hotbar:GetAttribute("PM_HotbarEquipped"))
)

return table.concat(out, "\n")
