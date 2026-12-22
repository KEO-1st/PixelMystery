-- ServerMain: boots and connects the server-side services.
local Players = game:GetService("Players")

local Remotes = require(script.Parent.Remotes)
local CharacterService = require(script.Parent.CharacterService)
local CombatService = require(script.Parent.CombatService)
local RoundService = require(script.Parent.RoundService)

-- The server decides when characters spawn (lobby, round start, post-round).
Players.CharacterAutoLoads = false

CombatService.init()

Remotes.RequestState.OnServerEvent:Connect(function(player)
	RoundService.sendState(player)
end)

local function bindPlayer(player)
	player.CharacterAdded:Connect(function(character)
		CharacterService.handleCharacterAdded(player, character)
		CombatService.bindCharacter(player, character)
	end)
	RoundService.onPlayerAdded(player)
end

Players.PlayerAdded:Connect(bindPlayer)

Players.PlayerRemoving:Connect(function(player)
	CombatService.clearPlayer(player)
	RoundService.onPlayerRemoving(player)
end)

-- In case a player somehow joined before this script ran.
for _, player in ipairs(Players:GetPlayers()) do
	bindPlayer(player)
end

RoundService.start()
