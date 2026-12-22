-- EffectsController: simple placeholder visual effects for attacks (client only).
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Types = require(ReplicatedStorage:WaitForChild("PM_Shared"):WaitForChild("Types"))

local EffectsController = {}

local function fadeAndDestroy(part, duration)
	local tween = TweenService:Create(part, TweenInfo.new(duration), { Transparency = 1 })
	tween:Play()
	tween.Completed:Connect(function()
		part:Destroy()
	end)
end

local function makeEffectPart(size, color, cframe, shape)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Size = size
	part.CFrame = cframe
	part.Transparency = 0.1
	if shape then
		part.Shape = shape
	end
	part.Parent = workspace
	return part
end

local function gunShot(data)
	local origin = data.origin
	local hitPosition = data.hitPosition
	if typeof(origin) ~= "Vector3" or typeof(hitPosition) ~= "Vector3" then
		return
	end
	local delta = hitPosition - origin
	local distance = delta.Magnitude
	if distance < 1 then
		return
	end
	local midpoint = origin + delta * 0.5
	local part = makeEffectPart(
		Vector3.new(0.12, 0.12, distance),
		Color3.fromRGB(255, 240, 150),
		CFrame.lookAt(midpoint, hitPosition)
	)
	fadeAndDestroy(part, 0.18)
end

local function knifeSwing(data)
	local position = data.position
	local direction = data.direction
	if typeof(position) ~= "Vector3" or typeof(direction) ~= "Vector3" then
		return
	end
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 0.01 then
		return
	end
	flat = flat.Unit
	local center = Vector3.new(position.X, position.Y + 0.5, position.Z) + flat * 2.2
	local across = Vector3.new(-flat.Z, 0, flat.X)
	local part = makeEffectPart(
		Vector3.new(3.2, 0.15, 0.18),
		Color3.fromRGB(255, 255, 255),
		CFrame.lookAt(center, center + across)
	)
	fadeAndDestroy(part, 0.14)
end

local function knifeHit(data)
	local position = data.position
	if typeof(position) ~= "Vector3" then
		return
	end
	local part = makeEffectPart(
		Vector3.new(1.6, 1.6, 1.6),
		Color3.fromRGB(255, 80, 100),
		CFrame.new(position + Vector3.new(0, 0.5, 0)),
		Enum.PartType.Ball
	)
	part.Transparency = 0.25
	fadeAndDestroy(part, 0.25)
end

function EffectsController.init(remotes)
	remotes.CombatFeedback.OnClientEvent:Connect(function(data)
		if type(data) ~= "table" then
			return
		end
		if data.kind == Types.Feedback.GunShot then
			gunShot(data)
		elseif data.kind == Types.Feedback.KnifeSwing then
			knifeSwing(data)
		elseif data.kind == Types.Feedback.KnifeHit then
			knifeHit(data)
		end
	end)
end

return EffectsController
