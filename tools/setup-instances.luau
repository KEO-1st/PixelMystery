-- Creates the folders and RemoteEvents used by Pixel Mystery (safe to re-run).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")

local function ensure(parent, name, className)
	local inst = parent:FindFirstChild(name)
	if inst and not inst:IsA(className) then
		inst:Destroy()
		inst = nil
	end
	if not inst then
		inst = Instance.new(className)
		inst.Name = name
		inst.Parent = parent
	end
	return inst
end

ensure(ReplicatedStorage, "PM_Shared", "Folder")
local remotes = ensure(ReplicatedStorage, "PM_Remotes", "Folder")
for _, name in ipairs({ "StateUpdate", "RequestState", "Notify", "Attack", "Equip", "CombatFeedback" }) do
	ensure(remotes, name, "RemoteEvent")
end

ensure(ServerScriptService, "PM_Server", "Folder")
ensure(ServerScriptService, "PM_Tests", "Folder")

local starterPlayerScripts = StarterPlayer:WaitForChild("StarterPlayerScripts")
ensure(starterPlayerScripts, "PM_Client", "Folder")

local names = {}
for _, child in ipairs(remotes:GetChildren()) do
	table.insert(names, child.Name .. ":" .. child.ClassName)
end
return "Remotes: " .. table.concat(names, ", ")
