-- Reads the client HUD text, camera and feedback log (run in Client DataModel during Play).
local player = game:GetService("Players").LocalPlayer
local holder = workspace:FindFirstChild("PM_FeedbackLog")
local events = holder and holder.Value or ""
local gui = player:FindFirstChild("PlayerGui") and player:FindFirstChild("PlayerGui"):FindFirstChild("PM_Hud")
local texts = {}
if gui then
	for _, d in ipairs(gui:GetDescendants()) do
		if d:IsA("TextLabel") and d.Text ~= "" and d.TextTransparency < 0.9 then
			local visible = true
			local ancestor = d.Parent
			while ancestor and ancestor ~= gui do
				if ancestor:IsA("GuiObject") and not ancestor.Visible then
					visible = false
					break
				end
				ancestor = ancestor.Parent
			end
			if visible then
				table.insert(texts, d.Name .. "=" .. d.Text)
			end
		end
	end
end
local camera = workspace.CurrentCamera
local char = player.Character
local root = char and char:FindFirstChild("HumanoidRootPart")
local hum = char and char:FindFirstChildOfClass("Humanoid")
return string.format(
	"feedback=[%s]\ncamera=%s pos=(%.1f, %.1f, %.1f) lookDir=(%.2f, %.2f, %.2f)\nchar=%s root=%s hp=%s\nhud:\n%s",
	events,
	tostring(camera and camera.CameraType),
	camera and camera.CFrame.Position.X or 0,
	camera and camera.CFrame.Position.Y or 0,
	camera and camera.CFrame.Position.Z or 0,
	camera and camera.CFrame.LookVector.X or 0,
	camera and camera.CFrame.LookVector.Y or 0,
	camera and camera.CFrame.LookVector.Z or 0,
	tostring(char ~= nil),
	root and string.format("(%.1f, %.1f, %.1f)", root.Position.X, root.Position.Y, root.Position.Z) or "nil",
	hum and string.format("%.0f", hum.Health) or "nil",
	table.concat(texts, " | ")
)
