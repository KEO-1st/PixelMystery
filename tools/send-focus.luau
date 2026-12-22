-- Sends a test-only focus signal from the attached client (run in Client DataModel).
-- The server test harness listens for the string "PM_FOCUS" on the Attack remote
-- and uses it to know which client the screen capture targets.
local Players = game:GetService("Players")
local folder = game:GetService("ReplicatedStorage"):FindFirstChild("PM_Remotes")
local remote = folder and folder:FindFirstChild("Attack")
if not remote then
	return "no remote"
end
local p = Players.LocalPlayer
remote:FireServer("PM_FOCUS")
return "focus:" .. tostring(p and p.Name)
