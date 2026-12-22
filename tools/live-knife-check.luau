-- Checks the bot's Knife grip weld during a round (Server DataModel, live Play).
local Players = game:GetService("Players")
local bot = nil
for _, p in ipairs(Players:GetPlayers()) do
	if p.UserId == 0 then
		bot = p
	end
end
if not bot or not bot.Character then
	return "no bot character"
end
local char = bot.Character
local knife = char:FindFirstChild("Knife")
local where = "char"
if not knife then
	local bp = bot:FindFirstChildOfClass("Backpack")
	knife = bp and bp:FindFirstChild("Knife")
	where = "backpack"
end
if not knife then
	return "bot has no Knife"
end
local handle = knife:FindFirstChild("Handle")
local hand = char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")
local root = char:FindFirstChild("HumanoidRootPart")
local hum = char:FindFirstChildOfClass("Humanoid")
local out = {
	string.format(
		"knife in %s; gripped=%s; handle=(%.1f,%.1f,%.1f); hand=(%.1f,%.1f,%.1f); root=(%.1f,%.1f,%.1f); hp=%s",
		where,
		tostring(knife.Grip),
		handle and handle.Position.X or 0,
		handle and handle.Position.Y or 0,
		handle and handle.Position.Z or 0,
		hand and hand.Position.X or 0,
		hand and hand.Position.Y or 0,
		hand and hand.Position.Z or 0,
		root and root.Position.X or 0,
		root and root.Position.Y or 0,
		root and root.Position.Z or 0,
		hum and tostring(hum.Health) or "nil"
	),
}
local weld = hand and hand:FindFirstChild("RightGrip")
if weld then
	table.insert(out, string.format("hand RightGrip (%s): Part0=%s Part1=%s", weld.ClassName, tostring(weld.Part0 and weld.Part0.Name), tostring(weld.Part1 and weld.Part1.Name)))
else
	table.insert(out, "no RightGrip on the hand")
end
local joints = handle and handle:GetJoints() or {}
local names = {}
for _, j in ipairs(joints) do
	table.insert(names, j.Name .. "(" .. j.ClassName .. ")")
end
table.insert(out, "handle joints: " .. (#names > 0 and table.concat(names, ",") or "none"))
local anchored = handle and handle.Anchored
table.insert(out, "handle anchored=" .. tostring(anchored))
return table.concat(out, "\n")
