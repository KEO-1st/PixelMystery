-- Creates one bot player (UserId 424242) in a live Play session.
-- Run in the Server DataModel. Prints every player with position and tools.
local Players = game:GetService("Players")
local before = #Players:GetPlayers()
local ok, res = pcall(function()
	return Players:CreateLocalPlayer(424242)
end)
task.wait(2)
local out = { string.format("before=%d create=%s -> %s", before, tostring(ok), tostring(res)) }
for _, p in ipairs(Players:GetPlayers()) do
	local char = p.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local tools = {}
	if char then
		for _, d in ipairs(char:GetChildren()) do
			if d:IsA("Tool") then
				table.insert(tools, d.Name .. "@char")
			end
		end
	end
	local bp = p:FindFirstChildOfClass("Backpack")
	if bp then
		for _, d in ipairs(bp:GetChildren()) do
			if d:IsA("Tool") then
				table.insert(tools, d.Name .. "@bag")
			end
		end
	end
	table.insert(
		out,
		string.format(
			"%s userId=%s pos=%s tools=%s",
			p.Name,
			tostring(p.UserId),
			root and string.format("(%.1f,%.1f,%.1f)", root.Position.X, root.Position.Y, root.Position.Z) or "nil",
			#tools > 0 and table.concat(tools, ",") or "none"
		)
	)
end
return table.concat(out, "\n")
