-- Finds the bot on the local player's screen and checks the aim math the fixed
-- client will use for a click at that pixel. Run in the Client DataModel.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local localPlayer = Players.LocalPlayer
local target = nil
for _, p in ipairs(Players:GetPlayers()) do
	if p ~= localPlayer then
		target = p
	end
end
local cam = workspace.CurrentCamera
local vp = cam.ViewportSize
local myRoot = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart")
local theirRoot = target and target.Character and target.Character:FindFirstChild("HumanoidRootPart")
if not myRoot or not theirRoot then
	return "missing root"
end
local pos, onScreen = cam:WorldToScreenPoint(theirRoot.Position + Vector3.new(0, 1, 0))
local inset = GuiService:GetGuiInset()
local ray = cam:ScreenPointToRay(pos.X - inset.X, pos.Y - inset.Y)
local t = (myRoot.Position.Y - ray.Origin.Y) / ray.Direction.Y
local aim = ray.Origin + ray.Direction * t
local flat = Vector3.new(aim.X - myRoot.Position.X, 0, aim.Z - myRoot.Position.Z)
local off = Vector3.new(theirRoot.Position.X - myRoot.Position.X, 0, theirRoot.Position.Z - myRoot.Position.Z)
return string.format(
	"viewport=%dx%d targetScreen=(%.0f,%.0f) onScreen=%s aim=(%.2f,%.2f,%.2f) distance=%.2f dot=%.3f",
	vp.X,
	vp.Y,
	pos.X,
	pos.Y,
	tostring(onScreen),
	aim.X,
	aim.Y,
	aim.Z,
	off.Magnitude,
	flat.Unit:Dot(off.Unit)
)
