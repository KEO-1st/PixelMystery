-- Returns a safe in-viewport click point near the local player for a test "miss" shot.
-- The point is offset to the side of the local player and is not the other player.
local Players = game:GetService("Players")
local cam = workspace.CurrentCamera
local vp = cam.ViewportSize
local localPlayer = Players.LocalPlayer
local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart")
if not root then
	return "no local root"
end
local pos = cam:WorldToScreenPoint(root.Position)
local x = pos.X - 260
local y = pos.Y + 20
if x < 30 then
	x = pos.X + 260
end
x = math.clamp(x, 30, vp.X - 30)
y = math.clamp(y, 160, vp.Y - 30)
return string.format("screen=(%.0f,%.0f) clickPoint=(%.0f,%.0f)", pos.X, pos.Y, x, y)
