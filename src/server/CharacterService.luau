-- CharacterService: spawns, places and configures player characters.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("PM_Shared"):WaitForChild("Config"))

local CharacterService = {}

local function getMapRoot()
	return workspace:FindFirstChild("PM_Map")
end

function CharacterService.getLobbyCFrame()
	local map = getMapRoot()
	local lobbySpawn = map and map:FindFirstChild("LobbySpawn", true)
	if lobbySpawn and lobbySpawn:IsA("BasePart") then
		return CFrame.new(lobbySpawn.Position + Vector3.new(0, 3.5, 0))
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
