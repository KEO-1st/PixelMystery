-- CharacterService: spawns, places and configures player characters.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("PM_Shared"):WaitForChild("Config"))
local IslandLayout = require(ReplicatedStorage:WaitForChild("PM_Shared"):WaitForChild("IslandLayout"))

local CharacterService = {}

local function getMapRoot()
	return workspace:FindFirstChild("PM_Map")
end

function CharacterService.getLobbyCFrame()
	-- The floating island (PM_Island) is the permanent lobby. The old lobby
	-- room in PM_Map remains as a fallback when the island is not built.
	local island = workspace:FindFirstChild("PM_Island")
	local lobbySpawn = island and island:FindFirstChild("LobbySpawn", true)
	if not (lobbySpawn and lobbySpawn:IsA("BasePart")) then
		local map = getMapRoot()
		lobbySpawn = map and map:FindFirstChild("LobbySpawn", true)
	end
	if lobbySpawn and lobbySpawn:IsA("BasePart") then
		return lobbySpawn.CFrame + Vector3.new(0, 3.5, 0)
	end
	return CFrame.new(0, 4, 76)
end

function CharacterService.getArenaSpawnCFrames()
	local map = getMapRoot()
	local result = {}
	local folder = map and map:FindFirstChild("SpawnPoints")
	if folder then
		for _, part in ipairs(folder:GetChildren()) do
			if part:IsA("BasePart") then
				table.insert(result, CFrame.new(part.Position + Vector3.new(0, 3.5, 0)))
			end
		end
	end
	if #result == 0 then
		table.insert(result, CFrame.new(0, 4, 0))
	end
	return result
end

function CharacterService.setupCharacter(player, character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	humanoid.WalkSpeed = Config.WalkSpeed
	humanoid.UseJumpPower = true
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	-- Island fall rescue: if a character ever slips off the floating island
	-- (perimeter blockers should prevent this), return them to the lobby
	-- spawn instead of falling forever. The horizontal distance check keeps
	-- this from ever touching players in the match arena far below/south.
	task.spawn(function()
		while character.Parent and humanoid.Parent and humanoid.Health > 0 do
			task.wait(0.5)
			local root = character:FindFirstChild("HumanoidRootPart")
			if root then
				local rel = root.Position - IslandLayout.ORIGIN
				if rel.Y < -30 and (rel.X * rel.X + rel.Z * rel.Z) < 260 * 260 then
					CharacterService.teleport(player, CharacterService.getLobbyCFrame())
				end
			end
		end
	end)
end

function CharacterService.handleCharacterAdded(player, character)
	CharacterService.setupCharacter(player, character)
end

function CharacterService.loadCharacter(player)
	if not player.Parent then
		return false
	end
	local ok = pcall(function()
		player:LoadCharacter()
	end)
	if not ok then
		-- The previous character may still be shutting down. Try once more.
		task.wait(0.25)
		ok = pcall(function()
			player:LoadCharacter()
		end)
	end
	return ok and player.Character ~= nil
end

-- Loads a fresh character for the player and moves it to the CFrame.
function CharacterService.spawnAt(player, cframe)
	if not player.Parent then
		return false
	end
	local ok = CharacterService.loadCharacter(player)
	if not ok then
		return false
	end
	local character = player.Character
	if character then
		CharacterService.setupCharacter(player, character)
		character:PivotTo(cframe)
	end
	return character ~= nil
end

function CharacterService.teleport(player, cframe)
	local character = player.Character
	if not character then
		return false
	end
	if not character.PrimaryPart and not character:FindFirstChild("HumanoidRootPart") then
		return false
	end
	character:PivotTo(cframe)
	return true
end

function CharacterService.isAlive(player)
	local character = player.Character
	if not character then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

return CharacterService
