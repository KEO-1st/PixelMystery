-- CombatService: server-authoritative weapon use, damage and death handling.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("PM_Shared"):WaitForChild("Config"))
local Types = require(ReplicatedStorage:WaitForChild("PM_Shared"):WaitForChild("Types"))
local Remotes = require(script.Parent.Remotes)
local RoleService = require(script.Parent.RoleService)
local WeaponService = require(script.Parent.WeaponService)
local RoundService = require(script.Parent.RoundService)

local CombatService = {}
local lastAttack = {} -- [Player] = os.clock() of last accepted attack
local boundCharacters = setmetatable({}, { __mode = "k" })

local function isFiniteVector(value)
	if typeof(value) ~= "Vector3" then
		return false
	end
	if value.X ~= value.X or value.Y ~= value.Y or value.Z ~= value.Z then
		return false
	end
	return math.abs(value.X) < 1e6 and math.abs(value.Y) < 1e6 and math.abs(value.Z) < 1e6
end

local function checkCooldown(player, cooldown)
	local now = os.clock()
	local last = lastAttack[player]
	if last and now - last < cooldown then
		return false
	end
	lastAttack[player] = now
	return true
end

-- Characters of players that are not alive in this round must not block shots.
local function buildExcludeList(shooter, shooterCharacter)
	local exclude = { shooterCharacter }
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= shooter and not RoundService.isAlive(other) and other.Character then
			table.insert(exclude, other.Character)
		end
	end
	return exclude
end

local function handleKnife(player, character, root, direction)
	local settings = Config.Weapons.Knife
	-- A hidden Knife cannot be used, even though the Killer still owns it.
	if not WeaponService.isEquipped(player, "Knife") then
		return
	end
	if not checkCooldown(player, settings.Cooldown) then
		return
	end

	local origin = root.Position
	local alivePlayers = RoundService.getAlivePlayers()

	-- Knife line of sight ignores characters, so only walls and props block it.
	local exclude = buildExcludeList(player, character)
	for _, other in ipairs(alivePlayers) do
		if other ~= player and other.Character then
			table.insert(exclude, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude

	local bestTarget = nil
	local bestDistance = math.huge
	for _, other in ipairs(alivePlayers) do
		if other ~= player then
			local otherCharacter = other.Character
			local otherRoot = otherCharacter and otherCharacter:FindFirstChild("HumanoidRootPart")
			local otherHumanoid = otherCharacter and otherCharacter:FindFirstChildOfClass("Humanoid")
			if otherRoot and otherHumanoid and otherHumanoid.Health > 0 then
				local offset = Vector3.new(otherRoot.Position.X - origin.X, 0, otherRoot.Position.Z - origin.Z)
				local distance = offset.Magnitude
				if distance > 0.01 and distance <= settings.Range then
					local dot = direction:Dot(offset.Unit)
					if dot >= settings.ArcDot and distance < bestDistance then
						local rayOrigin = origin + Vector3.new(0, 1, 0)
						local rayDirection = Vector3.new(offset.X, 0, offset.Z)
						local hit = workspace:Raycast(rayOrigin, rayDirection, params)
						if not hit then
							bestTarget = other
							bestDistance = distance
						end
					end
				end
			end
		end
	end

	-- Tell clients to draw the swing, and a hit flash when someone was hit.
	Remotes.CombatFeedback:FireAllClients({
		kind = Types.Feedback.KnifeSwing,
		position = origin,
		direction = direction,
		hit = bestTarget ~= nil,
	})

	if bestTarget then
		local targetCharacter = bestTarget.Character
		local targetRoot = targetCharacter and targetCharacter:FindFirstChild("HumanoidRootPart")
		local targetHumanoid = targetCharacter and targetCharacter:FindFirstChildOfClass("Humanoid")
		if targetRoot then
			Remotes.CombatFeedback:FireAllClients({
				kind = Types.Feedback.KnifeHit,
				position = targetRoot.Position,
			})
		end
		if targetHumanoid and targetHumanoid.Health > 0 then
			targetHumanoid:TakeDamage(settings.Damage)
		end
	end
end

local function handleGun(player, character, root, direction)
	local settings = Config.Weapons.Gun
	-- A holstered Gun cannot be used, even though the Sheriff still owns it.
	if not WeaponService.isEquipped(player, "Gun") then
		return
	end
	if not checkCooldown(player, settings.Cooldown) then
		return
	end
	local remainingAmmo = WeaponService.consumeAmmo(player)
	if not remainingAmmo then
		return
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = buildExcludeList(player, character)
	params.IgnoreWater = true

	local origin = root.Position
	local lookVector = direction * settings.Range
	local result = workspace:Raycast(origin, lookVector, params)
	local hitPosition = result and result.Position or (origin + lookVector)
	local hitPlayer = nil
	if result and result.Instance then
		local model = result.Instance:FindFirstAncestorOfClass("Model")
		local candidate = model and Players:GetPlayerFromCharacter(model)
		if candidate and candidate ~= player and RoundService.isAlive(candidate) then
			hitPlayer = candidate
		end
	end

	Remotes.CombatFeedback:FireAllClients({
		kind = Types.Feedback.GunShot,
		origin = origin,
		hitPosition = hitPosition,
		hitPlayer = hitPlayer ~= nil,
	})

	if hitPlayer then
		local targetHumanoid = hitPlayer.Character and hitPlayer.Character:FindFirstChildOfClass("Humanoid")
		if targetHumanoid and targetHumanoid.Health > 0 then
			targetHumanoid:TakeDamage(settings.Damage)
		end
	end

	-- Send the new ammo count to the shooter.
	RoundService.sendState(player)
end

-- Entry point for the Attack RemoteEvent (and for tests).
function CombatService.onAttackRequest(player, aimPoint)
	if not player or not player.Parent then
		return
	end
	if RoundService.getState() ~= Types.State.Round then
		return
	end
	if not RoundService.isAlive(player) then
		return
	end
	local role = RoleService.getRole(player)
	if role ~= Types.Role.Killer and role ~= Types.Role.Sheriff then
		return
	end
	if not isFiniteVector(aimPoint) then
		return
	end
	local character = player.Character
	if not character then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return
	end

	local flat = Vector3.new(aimPoint.X - root.Position.X, 0, aimPoint.Z - root.Position.Z)
	if flat.Magnitude < 0.05 then
		return
	end
	local direction = flat.Unit

	if role == Types.Role.Killer then
		handleKnife(player, character, root, direction)
	elseif role == Types.Role.Sheriff then
		handleGun(player, character, root, direction)
	end
end

-- Entry point for the Equip RemoteEvent (and for tests). The client only asks to
-- toggle; the server checks the round state, alive state, real role and owned weapon.
-- The request takes no arguments. Any payload is treated as an invalid request.
function CombatService.onEquipRequest(player, payload)
	if payload ~= nil then
		return
	end
	if not player or not player.Parent then
		return
	end
	if RoundService.getState() ~= Types.State.Round then
		return
	end
	if not RoundService.isAlive(player) then
		return
	end
	local role = RoleService.getRole(player)
	local weaponName = WeaponService.weaponForRole(role)
	if not weaponName then
		return
	end
	if not WeaponService.hasWeapon(player, weaponName) then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local result = WeaponService.toggleEquip(player)
	if result ~= nil then
		RoundService.sendState(player)
	end
end

function CombatService.bindCharacter(player, character)
	if boundCharacters[character] then
		return
	end
	boundCharacters[character] = true
	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 5)
	if not humanoid then
		return
	end
	humanoid.Died:Connect(function()
		CombatService.onCharacterDied(player, character)
	end)
end

function CombatService.onCharacterDied(player, character)
	if RoundService.getState() ~= Types.State.Round then
		return
	end
	if player.Character ~= character then
		return
	end
	if not RoundService.isAlive(player) then
		return
	end
	RoundService.markDead(player, character)
end

function CombatService.clearPlayer(player)
	lastAttack[player] = nil
end

function CombatService.init()
	Remotes.Attack.OnServerEvent:Connect(function(player, aimPoint)
		CombatService.onAttackRequest(player, aimPoint)
	end)
	Remotes.Equip.OnServerEvent:Connect(function(player, ...)
		-- Reject extra arguments: the equip request must be only a toggle.
		local args = table.pack(...)
		local payload = (args.n == 1 and args[1]) or (args.n > 1 and "invalid") or nil
		CombatService.onEquipRequest(player, payload)
	end)
end

return CombatService
