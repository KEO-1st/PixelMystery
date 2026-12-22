-- Installs a feedback listener in the client and marks it installed (run in Client DataModel).
local folder = game:GetService("ReplicatedStorage"):WaitForChild("PM_Remotes")
local holder = workspace:FindFirstChild("PM_FeedbackLog")
if not holder then
	holder = Instance.new("StringValue")
	holder.Name = "PM_FeedbackLog"
	holder.Value = ""
	holder.Parent = workspace
	folder.CombatFeedback.OnClientEvent:Connect(function(data)
		if type(data) == "table" then
			local current = holder.Value
			local item = tostring(data.kind)
			if data.hit ~= nil then
				item ..= "(hit=" .. tostring(data.hit) .. ")"
			end
			holder.Value = current == "" and item or (current .. "," .. item)
		end
	end)
end
local player = game:GetService("Players").LocalPlayer
local char = player.Character
local root = char and char:FindFirstChild("HumanoidRootPart")
local gui = player:FindFirstChild("PlayerGui") and player:FindFirstChild("PlayerGui"):FindFirstChild("PM_Hud")
return string.format(
	"listener ready | char=%s root=%s hud=%s camera=%s",
	tostring(char ~= nil),
	root and string.format("(%.1f, %.1f, %.1f)", root.Position.X, root.Position.Y, root.Position.Z) or "nil",
	tostring(gui ~= nil),
	tostring(workspace.CurrentCamera and workspace.CurrentCamera.CameraType)
)
