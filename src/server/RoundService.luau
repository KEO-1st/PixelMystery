-- RoundService: lobby, intermission, round and post-round state machine.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("PM_Shared"):WaitForChild("Config"))
local Types = require(ReplicatedStorage:WaitForChild("PM_Shared"):WaitForChild("Types"))
local Remotes = require(script.Parent.Remotes)
local CharacterService = require(script.Parent.CharacterService)
local RoleService = require(script.Parent.RoleService)
local WeaponService = require(script.Parent.WeaponService)

local RoundService = {}

local state = Types.State.Intermission
local timeLeft = Config.IntermissionTime
local roundNumber = 0
local roundOver = true
local result = nil
local alive = {} -- [Player] = true while alive in the current round
local roundPlayers = {} -- [Player] = true when the player is part of the current round
local pendingJoins = {} -- [Player] = true while a joining player is being placed in the lobby

local COLOR_SYSTEM = Color3.fromRGB(215, 220, 240)
local COLOR_KILLER = Color3.fromRGB(255, 95, 110)
local COLOR_SHERIFF = Color3.fromRGB(95, 220, 255)
local COLOR_INNOCENT = Color3.fromRGB(240, 242, 255)

local finishRound -- forward declaration
local checkWin -- forward declaration

-- Read helpers ---------------------------------------------------------------

function RoundService.getState()
	return state
end

function RoundService.getTimeLeft()
	return timeLeft
end

function RoundService.getRoundNumber()
	return roundNumber
end

function RoundService.getResult()
	return result
end

function RoundService.isAlive(player)
	return alive[player] == true
end

function RoundService.isParticipating(player)
	return roundPlayers[player] == true
end

function RoundService.getAlivePlayers()
	local list = {}
	for player in pairs(alive) do
		if player.Parent then
			table.insert(list, player)
		end
	end
	return list
end

function RoundService.getAliveCount()
	local count = 0
	for _ in pairs(alive) do
		count += 1
	end
	return count
end

-- Messaging ------------------------------------------------------------------

local function notify(player, text, color)
	Remotes.Notify:FireClient(player, { text = text, color = color })
end

local function buildSnapshot(player)
	local role = nil
	local participating = false
	local weapon = nil
	local weaponEquipped = false
	if state == Types.State.Round and roundPlayers[player] then
		role = RoleService.getRole(player)
		participating = role ~= nil
		weapon = WeaponService.weaponForRole(role)
		if weapon then
			weaponEquipped = WeaponService.isEquipped(player, weapon)
		end
	end
	return {
		state = state,
		timeLeft = timeLeft,
		roundNumber = roundNumber,
		playerCount = #Players:GetPlayers(),
		aliveCount = RoundService.getAliveCount(),
		minPlayers = Config.MinPlayers,
		role = role,
		participating = participating,
		alive = alive[player] == true,
		weapon = weapon,
		equipped = weaponEquipped,
		ammo = (role == Types.Role.Sheriff) and WeaponService.getAmmo(player) or nil,
		result = (state == Types.State.PostRound) and result or nil,
	}
end

function RoundService.sendState(player)
	if player.Parent then
		Remotes.StateUpdate:FireClient(player, buildSnapshot(player))
	end
end

function RoundService.broadcastState()
	for _, player in ipairs(Players:GetPlayers()) do
		RoundService.sendState(player)
	end
end

-- Win conditions -------------------------------------------------------------

finishRound = function(winner, reason)
	if roundOver or state ~= Types.State.Round then
		return
	end
	roundOver = true
	local killer = RoleService.getKiller()
	result = {
		winner = winner,
		reason = reason,
		killerName = killer and killer.DisplayName or "Unknown",
		roundNumber = roundNumber,
	}
	RoundService.broadcastState()
end

checkWin = function()
	if roundOver or state ~= Types.State.Round then
		return
	end
	local killer = RoleService.getKiller()
	if not killer or not alive[killer] then
		finishRound(Types.Winner.Innocents, "The Killer was eliminated.")
		return
	end
	if RoundService.getAliveCount() <= 1 then
		finishRound(Types.Winner.Killer, "All innocents were eliminated.")
	end
end

-- Deaths ---------------------------------------------------------------------

function RoundService.markDead(player, character)
	if state ~= Types.State.Round or not alive[player] then
		return
	end
	alive[player] = nil
	WeaponService.removeAllWeapons(player)

	local role = RoleService.getRole(player)
	local displayName = player.DisplayName
	if role == Types.Role.Sheriff then
		Remotes.Notify:FireAllClients({
			text = displayName .. " (Sheriff) was eliminated.",
			color = COLOR_SHERIFF,
		})
	else
		Remotes.Notify:FireAllClients({
			text = displayName .. " was eliminated.",
			color = COLOR_SYSTEM,
		})
	end

	-- Remove the body after a short delay. Only this character instance is touched.
	task.delay(Config.DeathFadeTime, function()
		if character and character.Parent then
			character:Destroy()
		end
	end)

	RoundService.broadcastState()
	checkWin()
end

-- Lobby helpers --------------------------------------------------------------

local function resetPlayerToLobby(player)
	WeaponService.removeAllWeapons(player)
	local lobbyCFrame = CharacterService.getLobbyCFrame()
	if CharacterService.isAlive(player) then
		CharacterService.teleport(player, lobbyCFrame)
	else
		CharacterService.spawnAt(player, lobbyCFrame)
	end
end

local function sendAllToLobby()
	for _, player in ipairs(Players:GetPlayers()) do
		resetPlayerToLobby(player)
	end
end

local function waitForPendingJoins()
	local waited = 0
	while next(pendingJoins) ~= nil and waited < 6 do
		task.wait(0.1)
		waited += 0.1
	end
end

-- Players joining / leaving --------------------------------------------------

function RoundService.onPlayerAdded(player)
	pendingJoins[player] = true
	task.spawn(function()
		-- Presence can stay "Loading" while a mobile player watches a pre-roll ad.
		pcall(function()
			local waited = 0
			while player.Parent and player.Presence == Enum.PlayerPresence.Loading and waited < 15 do
				task.wait(0.2)
				waited += 0.2
			end
		end)
		if not player.Parent then
			pendingJoins[player] = nil
			return
		end
		local lobbyCFrame = CharacterService.getLobbyCFrame()
		CharacterService.spawnAt(player, lobbyCFrame)
		if not RoundService.isParticipating(player) then
			CharacterService.teleport(player, lobbyCFrame)
			if state == Types.State.Round then
				notify(player, "A round is in progress. You will join the next round.", COLOR_SYSTEM)
			elseif state == Types.State.PostRound then
				notify(player, "A new round is starting soon.", COLOR_SYSTEM)
			end
		end
		pendingJoins[player] = nil
		RoundService.broadcastState()
	end)
end

function RoundService.onPlayerRemoving(player)
	pendingJoins[player] = nil
	local wasAlive = alive[player] == true
	local role = RoleService.getRole(player)

	alive[player] = nil
	roundPlayers[player] = nil
	RoleService.clearPlayer(player)
	WeaponService.clearPlayer(player)

	if state == Types.State.Round and not roundOver then
		if role == Types.Role.Killer then
			checkWin()
		elseif role == Types.Role.Sheriff and wasAlive then
			-- Promote a random living Innocent so the innocents can still win.
			local candidates = {}
			for other in pairs(alive) do
				if RoleService.getRole(other) == Types.Role.Innocent then
					table.insert(candidates, other)
				end
			end
			if #candidates > 0 then
				local chosen = candidates[math.random(1, #candidates)]
				RoleService.setRole(chosen, Types.Role.Sheriff)
				WeaponService.giveWeapon(chosen, "Gun")
				notify(chosen, "The Sheriff left. You are now the Sheriff!", COLOR_SHERIFF)
				RoundService.broadcastState()
			end
			-- Even with nobody left to promote, the round may now be over.
			checkWin()
		else
			checkWin()
		end
	end
	RoundService.broadcastState()
end

-- Round start / end ----------------------------------------------------------

local function startRound()
	waitForPendingJoins()

	local eligible = Players:GetPlayers()
	if #eligible < Config.MinPlayers then
		return false
	end

	roundNumber += 1
	result = nil
	roundOver = false
	alive = {}
	roundPlayers = {}
	state = Types.State.Round
	timeLeft = Config.RoundTime

	RoleService.assign(eligible)

	local spawns = CharacterService.getArenaSpawnCFrames()
	for i = #spawns, 2, -1 do
		local j = math.random(1, i)
		spawns[i], spawns[j] = spawns[j], spawns[i]
	end

	for index, player in ipairs(eligible) do
		if player.Parent then
			local spawnCFrame = spawns[((index - 1) % #spawns) + 1]
			roundPlayers[player] = true
			local spawned = CharacterService.spawnAt(player, spawnCFrame)
			if spawned then
				alive[player] = true
			end
			local role = RoleService.getRole(player)
			if role == Types.Role.Killer then
				WeaponService.giveWeapon(player, "Knife")
				notify(player, "Eliminate everyone before time runs out.", COLOR_KILLER)
			elseif role == Types.Role.Sheriff then
				WeaponService.giveWeapon(player, "Gun")
				notify(player, "Find and eliminate the Killer.", COLOR_SHERIFF)
			elseif role == Types.Role.Innocent then
				notify(player, "You are unarmed. Survive and hide.", COLOR_INNOCENT)
			end
		end
	end

	RoundService.broadcastState()
	return true
end

local function preparePostRound()
	-- Send everyone back to the lobby without weapons before the next intermission.
	for _, player in ipairs(Players:GetPlayers()) do
		resetPlayerToLobby(player)
	end
	alive = {}
	roundPlayers = {}
	RoleService.clear()
end

-- Main loop ------------------------------------------------------------------

function RoundService.start()
	task.spawn(function()
		while true do
			-- ===== INTERMISSION =====
			state = Types.State.Intermission
			timeLeft = Config.IntermissionTime
			result = nil
			roundOver = false
			alive = {}
			roundPlayers = {}
			RoleService.clear()
			sendAllToLobby()
			RoundService.broadcastState()

			-- Wait until enough players are in the lobby.
			while #Players:GetPlayers() < Config.MinPlayers do
				timeLeft = Config.IntermissionTime
				RoundService.broadcastState()
				task.wait(0.5)
			end

			local startedAt = os.clock()
			local aborted = false
			while true do
				if #Players:GetPlayers() < Config.MinPlayers then
					aborted = true
					break
				end
				local remaining = Config.IntermissionTime - (os.clock() - startedAt)
				if remaining <= 0 then
					break
				end
				timeLeft = remaining
				RoundService.broadcastState()
				task.wait(math.min(0.2, remaining))
			end
			if aborted then
				continue
			end

			-- ===== ROUND =====
			if not startRound() then
				continue
			end

			local deadline = os.clock() + Config.RoundTime
			while not roundOver and os.clock() < deadline do
				timeLeft = math.max(0, deadline - os.clock())
				RoundService.broadcastState()
				task.wait(0.2)
			end
			if not roundOver then
				finishRound(Types.Winner.Innocents, "Time ran out before the Killer finished the job.")
			end

			-- ===== POST ROUND =====
			state = Types.State.PostRound
			timeLeft = Config.PostRoundTime
			preparePostRound()
			RoundService.broadcastState()

			local postDeadline = os.clock() + Config.PostRoundTime
			while os.clock() < postDeadline do
				timeLeft = math.max(0, postDeadline - os.clock())
				RoundService.broadcastState()
				task.wait(0.2)
			end
		end
	end)
end

return RoundService
