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
local roundCancelRequested = false -- set when a player leaves during RoleReveal/Preparation
local lastPhaseDurations = {} -- [phaseName] = measured seconds of the last completed countdown phase

local COLOR_SYSTEM = Color3.fromRGB(215, 220, 240)
local COLOR_KILLER = Color3.fromRGB(255, 95, 110)
local COLOR_SHERIFF = Color3.fromRGB(95, 220, 255)
local COLOR_INNOCENT = Color3.fromRGB(240, 242, 255)

local finishRound -- forward declaration
local checkWin -- forward declaration

-- Read helpers ---------------------------------------------------------------

-- True while a round is active (pre-combat phases and the combat phase).
local function isActiveRound()
	return state == Types.State.RoleReveal or state == Types.State.Preparation or state == Types.State.Round
end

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

-- Measured durations (seconds) of the last completed RoleReveal and Preparation phases.
function RoundService.getLastPhaseDurations()
	return lastPhaseDurations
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
	local inRound = isActiveRound()
	local role = nil
	local participating = false
	local weapon = nil
	local weaponEquipped = false
	local ammo = nil
	-- Only the player's own role is ever placed in a snapshot, and each snapshot is
	-- sent to that player alone. Weapon data exists only in the combat phase.
	if inRound and roundPlayers[player] then
		role = RoleService.getRole(player)
		participating = role ~= nil
		if state == Types.State.Round then
			weapon = WeaponService.weaponForRole(role)
			if weapon then
				weaponEquipped = WeaponService.isEquipped(player, weapon)
			end
			if role == Types.Role.Sheriff then
				ammo = WeaponService.getAmmo(player)
			end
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
		ammo = ammo,
		result = (state == Types.State.PostRound) and result or nil,
	}
end

-- Returns the personal snapshot that would be sent to the player (used by tests).
function RoundService.getSnapshotFor(player)
	return buildSnapshot(player)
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
	if roundOver or not isActiveRound() then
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
	if roundOver or not isActiveRound() then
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
			if isActiveRound() then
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
				notify(chosen, "The Sheriff left. You are now the Sheriff! Press Q to equip the Gun.", COLOR_SHERIFF)
				RoundService.broadcastState()
			end
			-- Even with nobody left to promote, the round may now be over.
			checkWin()
		else
			checkWin()
		end
	elseif (state == Types.State.RoleReveal or state == Types.State.Preparation) and not roundOver then
		-- Leaving during the role roulette or preparation cancels the round safely.
		roundCancelRequested = true
	end
	RoundService.broadcastState()
end

-- Round start / end ----------------------------------------------------------

-- Starts the round flow: assigns the secret roles and spawns the players in the arena.
-- The round enters RoleReveal first. No weapons are distributed yet.
local function beginRoleReveal()
	waitForPendingJoins()

	local eligible = Players:GetPlayers()
	if #eligible < Config.MinPlayers then
		return false
	end

	roundNumber += 1
	result = nil
	roundOver = false
	roundCancelRequested = false
	alive = {}
	roundPlayers = {}
	state = Types.State.RoleReveal
	timeLeft = Config.RoleRevealTime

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
		end
	end

	RoundService.broadcastState()
	return true
end

-- Starts the preparation phase. Players know their role and can move into position,
-- but no weapon exists yet.
local function beginPreparation()
	if state ~= Types.State.RoleReveal or roundOver then
		return
	end
	state = Types.State.Preparation
	timeLeft = Config.PreparationTime
	for _, player in ipairs(Players:GetPlayers()) do
		if roundPlayers[player] and alive[player] then
			local role = RoleService.getRole(player)
			if role == Types.Role.Killer then
				notify(player, "You are the Killer. Get in position. Your Knife unlocks when the round starts.", COLOR_KILLER)
			elseif role == Types.Role.Sheriff then
				notify(player, "You are the Sheriff. Get in position. Your Gun unlocks when the round starts.", COLOR_SHERIFF)
			elseif role == Types.Role.Innocent then
				notify(player, "You are unarmed. Get in position and survive.", COLOR_INNOCENT)
			end
		end
	end
	RoundService.broadcastState()
end

-- Runs the RoleReveal or Preparation countdown. Returns true when the round must be
-- cancelled (a player left during the phase or too few players remain).
local function runCountdownPhase(phaseName, duration)
	local startedAt = os.clock()
	while true do
		if roundCancelRequested then
			return true
		end
		if #Players:GetPlayers() < Config.MinPlayers then
			return true
		end
		if roundOver then
			lastPhaseDurations[phaseName] = os.clock() - startedAt
			return false
		end
		local remaining = duration - (os.clock() - startedAt)
		if remaining <= 0 then
			timeLeft = 0
			lastPhaseDurations[phaseName] = os.clock() - startedAt
			return false
		end
		timeLeft = remaining
		RoundService.broadcastState()
		task.wait(math.min(0.2, remaining))
	end
end

-- Starts the combat phase: the round timer starts and weapons are distributed.
-- Weapons start hidden (owned but not equipped); Killer and Sheriff equip with Q.
local function startCombatPhase()
	state = Types.State.Round
	timeLeft = Config.RoundTime
	for _, player in ipairs(Players:GetPlayers()) do
		if roundPlayers[player] and alive[player] then
			local role = RoleService.getRole(player)
			if role == Types.Role.Killer then
				WeaponService.giveWeapon(player, "Knife")
				notify(player, "Your Knife is hidden. Press Q to equip it.", COLOR_KILLER)
			elseif role == Types.Role.Sheriff then
				WeaponService.giveWeapon(player, "Gun")
				notify(player, "Your Gun is hidden. Press Q to equip it.", COLOR_SHERIFF)
			end
		end
	end
	RoundService.broadcastState()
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
			roundCancelRequested = false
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

			-- ===== ROLE REVEAL =====
			if not beginRoleReveal() then
				continue
			end
			if runCountdownPhase("RoleReveal", Config.RoleRevealTime) then
				continue
			end

			-- ===== PREPARATION =====
			if not roundOver then
				beginPreparation()
				if runCountdownPhase("Preparation", Config.PreparationTime) then
					continue
				end
			end

			-- ===== ROUND =====
			if not roundOver then
				startCombatPhase()
				local deadline = os.clock() + Config.RoundTime
				while not roundOver and os.clock() < deadline do
					timeLeft = math.max(0, deadline - os.clock())
					RoundService.broadcastState()
					task.wait(0.2)
				end
				if not roundOver then
					finishRound(Types.Winner.Innocents, "Time ran out before the Killer finished the job.")
				end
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
