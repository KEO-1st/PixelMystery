-- Dumps live server state during a playtest (run with execute_luau datamodel Server).
local Players = game:GetService("Players")
local RoundService = require(game.ServerScriptService.PM_Server.RoundService)
local RoleService = require(game.ServerScriptService.PM_Server.RoleService)
local WeaponService = require(game.ServerScriptService.PM_Server.WeaponService)

local out = {}
table.insert(out, "state=" .. tostring(RoundService.getState()))
table.insert(out, "timeLeft=" .. string.format("%.1f", RoundService.getTimeLeft()))
table.insert(out, "round=" .. tostring(RoundService.getRoundNumber()))
table.insert(out, "aliveCount=" .. tostring(RoundService.getAliveCount()))
for _, p in ipairs(Players:GetPlayers()) do
	local char = p.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local tools = {}
	if char then
		for _, d in ipairs(char:GetDescendants()) do
			if d:IsA("Tool") then
				table.insert(tools, d.Name .. "@Character")
			end
		end
	end
	local backpack = p:FindFirstChildOfClass("Backpack")
	if backpack then
		for _, d in ipairs(backpack:GetChildren()) do
			if d:IsA("Tool") then
				table.insert(tools, d.Name .. "@Backpack")
			end
		end
	end
	table.insert(
		out,
		string.format(
			"%s role=%s alive=%s participating=%s pos=%s hp=%s ammo=%s tools=%s",
			p.Name,
			tostring(RoleService.getRole(p)),
			tostring(RoundService.isAlive(p)),
			tostring(RoundService.isParticipating(p)),
			root and string.format("(%.1f, %.1f, %.1f)", root.Position.X, root.Position.Y, root.Position.Z) or "nil",
			hum and string.format("%.0f", hum.Health) or "nil",
			tostring(WeaponService.getAmmo(p)),
			#tools > 0 and table.concat(tools, ",") or "none"
		)
	)
end
return table.concat(out, "\n")
