-- Teleports the bot player (UserId 0) near the real local player at a clear spot.
-- Run in the Server DataModel during a Play session.
local Players = game:GetService("Players")
local real, bot = nil, nil
for _, p in ipairs(Players:GetPlayers()) do
	if p.UserId == 0 then
		bot = p
	else
		real = p
	end
end
if not real or not bot then
	return "missing players"
end
local c1, c2 = real.Character, bot.Character
local r1, r2 = c1 and c1:FindFirstChild("HumanoidRootPart"), c2 and c2:FindFirstChild("HumanoidRootPart")
if not r1 or not r2 then
	return "missing root"
end
local base = r1.Position
local offsets = {
	Vector3.new(0, 0, -4),
	Vector3.new(4, 0, 0),
	Vector3.new(-4, 0, 0),
	Vector3.new(0, 0, 4),
	Vector3.new(3, 0, -3),
	Vector3.new(-3, 0, -3),
	Vector3.new(3, 0, 3),
	Vector3.new(-3, 0, 3),
	Vector3.new(0, 0, -6),
	Vector3.new(6, 0, 0),
	Vector3.new(-6, 0, 0),
	Vector3.new(0, 0, 6),
}
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.FilterDescendantsInstances = { c1, c2 }
local chosen = nil
for _, off in ipairs(offsets) do
	local hit = workspace:Raycast(base + Vector3.new(0, 1, 0), Vector3.new(off.X, 0, off.Z), params)
	if not hit then
		chosen = base + off
		break
	end
end
if not chosen then
	return "no clear spot"
end
c2:PivotTo(CFrame.new(chosen.X, base.Y, chosen.Z))
task.wait(0.4)
local r = bot.Character and bot.Character:FindFirstChild("HumanoidRootPart")
if not r then
	return "bot root lost after teleport"
end
return string.format(
	"teleported bot to (%.1f,%.1f,%.1f); real at (%.1f,%.1f,%.1f)",
	r.Position.X,
	r.Position.Y,
	r.Position.Z,
	base.X,
	base.Y,
	base.Z
)
