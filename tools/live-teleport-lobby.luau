-- Moves the bot player (UserId 0) to the lobby floor for a test "miss" shot.
-- Run in the Server DataModel during a Play session.
local Players = game:GetService("Players")
local bot = nil
for _, p in ipairs(Players:GetPlayers()) do
	if p.UserId == 0 then
		bot = p
	end
end
if not bot or not bot.Character then
	return "no bot"
end
bot.Character:PivotTo(CFrame.new(0, 4, 80))
task.wait(0.4)
local root = bot.Character and bot.Character:FindFirstChild("HumanoidRootPart")
return root and string.format("bot at (%.1f,%.1f,%.1f)", root.Position.X, root.Position.Y, root.Position.Z) or "no bot root"
