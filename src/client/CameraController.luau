-- CameraController: locked top-down camera that follows the local player.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("PM_Shared"):WaitForChild("Config"))

local CameraController = {}
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local smoothedPosition = nil
local smoothedLookAt = nil

local function updateCamera(deltaTime)
	if not camera or not camera.Parent then
		camera = workspace.CurrentCamera
	end
	if not camera then
		return
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")

	local desiredPosition
	local desiredLookAt
	if root and humanoid and humanoid.Health > 0 and root.Parent then
		desiredLookAt = root.Position + Vector3.new(0, Config.Camera.LookHeight, 0)
		desiredPosition = root.Position + Config.Camera.Offset
	else
		-- Dead players (and players without a character) watch the arena from above.
		desiredLookAt = Config.Camera.OverviewLookAt
		desiredPosition = Config.Camera.OverviewLookAt + Config.Camera.OverviewOffset
	end

	local alpha = 1 - math.exp(-Config.Camera.Smoothing * deltaTime)
	if not smoothedPosition then
		smoothedPosition = desiredPosition
		smoothedLookAt = desiredLookAt
	else
		smoothedPosition = smoothedPosition:Lerp(desiredPosition, alpha)
		smoothedLookAt = smoothedLookAt:Lerp(desiredLookAt, alpha)
	end

	-- Scriptable camera: the mouse or right stick cannot rotate it.
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(smoothedPosition, smoothedLookAt)
end

function CameraController.init()
	camera = workspace.CurrentCamera
	player.CameraMode = Enum.CameraMode.Classic
	RunService:BindToRenderStep("PM_Camera", Enum.RenderPriority.Camera.Value + 1, updateCamera)
end

-- Returns the point on the player's horizontal plane under a screen position.
function CameraController.getAimPoint(screenPosition)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not camera then
		return nil
	end
	-- Mouse and touch positions include the GUI inset (the top bar). Camera rays
	-- use viewport pixels, so remove the inset first.
	local inset = GuiService:GetGuiInset()
	local ray = camera:ScreenPointToRay(screenPosition.X - inset.X, screenPosition.Y - inset.Y)
	if math.abs(ray.Direction.Y) < 0.0001 then
		return nil
	end
	local distance = (root.Position.Y - ray.Origin.Y) / ray.Direction.Y
	if distance <= 0 then
		return nil
	end
	return ray.Origin + ray.Direction * distance
end

return CameraController
