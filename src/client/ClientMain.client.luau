-- ClientMain: wires the client modules together.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage:WaitForChild("PM_Remotes")

local CameraController = require(script.Parent.CameraController)
local HudController = require(script.Parent.HudController)
local InputController = require(script.Parent.InputController)
local EffectsController = require(script.Parent.EffectsController)
local PixelCharacterController = require(script.Parent.PixelCharacterController)

local snapshot = nil

CameraController.init()
HudController.init()
EffectsController.init(Remotes)
PixelCharacterController.init()
InputController.init(Remotes, function()
	return snapshot
end)

Remotes.StateUpdate.OnClientEvent:Connect(function(newSnapshot)
	if type(newSnapshot) ~= "table" then
		return
	end
	snapshot = newSnapshot
	HudController.update(newSnapshot)
end)

Remotes.Notify.OnClientEvent:Connect(function(payload)
	if type(payload) == "table" and type(payload.text) == "string" then
		HudController.toast(payload.text, payload.color)
	end
end)

Remotes.RequestState:FireServer()
