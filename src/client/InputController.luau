-- InputController: turns mouse clicks, screen taps and the Q key into requests.
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Types = require(ReplicatedStorage:WaitForChild("PM_Shared"):WaitForChild("Types"))
local CameraController = require(script.Parent.CameraController)

local InputController = {}

local Remotes = nil
local getSnapshot = nil

local function tryToggleEquip()
	local snapshot = getSnapshot and getSnapshot()
	if not snapshot or snapshot.state ~= Types.State.Round or not snapshot.alive then
		return
	end
	if snapshot.role ~= Types.Role.Killer and snapshot.role ~= Types.Role.Sheriff then
		return
	end
	-- The server checks the real role, owned weapon, round state and cooldown.
	Remotes.Equip:FireServer()
end

local function tryAttack(screenPosition)
	local snapshot = getSnapshot and getSnapshot()
	if not snapshot or snapshot.state ~= Types.State.Round or not snapshot.alive then
		return
	end
	if snapshot.role ~= Types.Role.Killer and snapshot.role ~= Types.Role.Sheriff then
		return
	end
	local aimPoint = CameraController.getAimPoint(screenPosition)
	if aimPoint then
		Remotes.Attack:FireServer(aimPoint)
	end
end

function InputController.init(remotes, snapshotGetter)
	Remotes = remotes
	getSnapshot = snapshotGetter

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Q then
			tryToggleEquip()
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			tryAttack(UserInputService:GetMouseLocation())
		elseif input.UserInputType == Enum.UserInputType.Touch then
			tryAttack(input.Position)
		end
	end)
end

return InputController
