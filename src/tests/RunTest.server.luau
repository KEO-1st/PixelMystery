-- RunTest: automated test harness.
-- It does nothing in normal play. It only runs when launched with test args:
--   StudioTestService:ExecuteMultiplayerTestAsync(3, { test = "PM_Prototype" })
--   StudioTestService:ExecutePlayModeAsync({ test = "PM_Visual" | "PM_LiveGun" | "PM_LiveJoin" })
local StudioTestService = game:GetService("StudioTestService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local testArgs = StudioTestService:GetTestArgs()
local testMode = type(testArgs) == "table" and testArgs.test or nil
local KNOWN_MODES = {
	PM_Prototype = true,
	PM_Visual = true,
	PM_LiveGun = true,
	PM_LiveJoin = true,
	PM_Overlay = true,
	PM_PixelChar = true,
}
if type(testMode) ~= "string" or not KNOWN_MODES[testMode] then
	return
end

local Config = require(ReplicatedStorage.PM_Shared.Config)
local Types = require(ReplicatedStorage.PM_Shared.Types)

if testMode == "PM_Visual" then
	-- Solo visual test: one player starts a round as the Killer and the round stays open.
	Config.MinPlayers = 1
	Config.IntermissionTime = 3
	Config.RoundTime = 120
	Config.PostRoundTime = 30
	print("[PM_TEST] PM_Visual solo test mode active")
	return
end

if testMode == "PM_PixelChar" then
	-- Solo fast setup for the pixel-art character layer (it is ON in normal play).
	-- Gameplay is unchanged.
	Config.MinPlayers = 1
	Config.IntermissionTime = 3
	Config.RoleRevealTime = 1
	Config.PreparationTime = 3
	Config.RoundTime = 300
	Config.PostRoundTime = 30
	ReplicatedStorage:SetAttribute("PM_PixelCharacterPrototype", true)
	print("[PM_TEST] PM_PixelChar pixel character fast solo mode active")
	return
end

local RoundService = require(game.ServerScriptService.PM_Server.RoundService)
local RoleService = require(game.ServerScriptService.PM_Server.RoleService)
local WeaponService = require(game.ServerScriptService.PM_Server.WeaponService)
local CombatService = require(game.ServerScriptService.PM_Server.CombatService)
local CharacterService = require(game.ServerScriptService.PM_Server.CharacterService)
local Remotes = require(game.ServerScriptService.PM_Server.Remotes)

local randomAssign = RoleService.assign

-- The visual test watcher tells the server which client it is attached to by
-- sending a string on the Attack remote. CombatService ignores non-Vector3 aims.
local focusPlayer = nil
Remotes.Attack.OnServerEvent:Connect(function(player, payload)
	if type(payload) == "string" and payload == "PM_FOCUS" then
		focusPlayer = player
	end
end)

local finished = false
local function finish(resultText)
	if finished then
		return
	end
	finished = true
	StudioTestService:EndTest(resultText)
end

-- Test-only role patches. They replace the random role pick so the test can
-- decide who gets which role. They only exist while a test mode is active.
local function patchRolesForBots(realRole)
	-- Real players (UserId ~= 0) get realRole; bots fill the other roles.
	RoleService.assign = function(players)
		RoleService.clear()
		local real, bots = {}, {}
		for _, player in ipairs(players) do
			if player.UserId ~= 0 then
				table.insert(real, player)
			else
				table.insert(bots, player)
			end
		end
		local remaining = {}
		if real[1] then
			RoleService.setRole(real[1], realRole)
			for i = 2, #real do
				table.insert(remaining, real[i])
			end
		end
		for _, bot in ipairs(bots) do
			table.insert(remaining, bot)
		end
		local fill
		if realRole == Types.Role.Sheriff then
			fill = { Types.Role.Killer, Types.Role.Innocent }
		elseif realRole == Types.Role.Killer then
			fill = { Types.Role.Sheriff, Types.Role.Innocent }
		else
			fill = { Types.Role.Killer, Types.Role.Sheriff }
		end
		for i, player in ipairs(remaining) do
			RoleService.setRole(player, fill[math.min(i, #fill)])
		end
	end
end

local lastFocused = nil
local function patchRolesForFocusedClient()
	-- The visual round kills the focused client first, so the round keeps going
	-- for the others.
	RoleService.assign = function(players)
		RoleService.clear()
		local focused = focusPlayer
		if not focused or focused.Parent ~= Players then
			focused = Players:FindFirstChild("Player3") or players[#players]
		end
		lastFocused = focused
		local others = {}
		for _, player in ipairs(players) do
			if player ~= focused then
				table.insert(others, player)
			end
		end
		if focused then
			RoleService.setRole(focused, Types.Role.Innocent)
		end
		if others[1] then
			RoleService.setRole(others[1], Types.Role.Killer)
		end
		for i = 2, #others do
			RoleService.setRole(others[i], Types.Role.Sheriff)
		end
	end
end

if testMode == "PM_LiveGun" then
	-- Live gun test: the real client is the Sheriff, one bot is the Killer.
	Config.MinPlayers = 2
	Config.IntermissionTime = 6
	Config.RoundTime = 300
	Config.PostRoundTime = 15
	patchRolesForBots(Types.Role.Sheriff)
	print("[PM_TEST] PM_LiveGun live test mode active (real player = Sheriff, bot = Killer)")
	return
end

if testMode == "PM_LiveJoin" then
	-- Live join test: round 1 starts solo; a bot joins during the round and
	-- must play in round 2 as the Sheriff. Round 1 stays short; later rounds
	-- stay open so the live input checks have time to run.
	Config.MinPlayers = 1
	Config.IntermissionTime = 4
	Config.RoundTime = 45
	Config.PostRoundTime = 4
	patchRolesForBots(Types.Role.Killer)
	task.spawn(function()
		while RoundService.getRoundNumber() < 1 do
			task.wait(0.2)
		end
		while RoundService.getState() == Types.State.Round and RoundService.getRoundNumber() == 1 do
			task.wait(0.2)
		end
		Config.RoundTime = 300
	end)
	print("[PM_TEST] PM_LiveJoin live test mode active (real player = Killer, bot = Sheriff)")
	return
end

if testMode == "PM_Overlay" then
	-- 3-client visual test: the focused client (the Innocent) dies first, then
	-- the Sheriff eliminates the Killer. The stages are held for the watcher.
	Config.MinPlayers = 3
	Config.IntermissionTime = 25
	Config.PostRoundTime = 30
	Config.RoundTime = 120
	patchRolesForFocusedClient()
	task.delay(180, function()
		workspace:SetAttribute("PM_Stage", "")
		finish("FAIL: overlay test hit the 180s timeout")
	end)
	task.spawn(function()
		local ok, err = xpcall(function()
			local joinStart = os.clock()
			while #Players:GetPlayers() < 3 do
				if os.clock() - joinStart > 80 then
					error("TIMEOUT waiting for 3 players", 0)
				end
				task.wait(0.1)
			end
			for _, player in ipairs(Players:GetPlayers()) do
				local playerWait = os.clock()
				while not player.Character or not player.Character:FindFirstChild("HumanoidRootPart") do
					if os.clock() - playerWait > 20 then
						error("TIMEOUT waiting for " .. player.Name .. " to spawn", 0)
					end
					task.wait(0.1)
				end
			end
			-- Ask the watcher which client it captures (fallback: Player3).
			-- The round starts after the 25s intermission, so the signal has time.
			workspace:SetAttribute("PM_Stage", "need_focus")
			local focusWait = os.clock()
			while not focusPlayer and os.clock() - focusWait < 20 do
				task.wait(0.2)
			end
			workspace:SetAttribute("PM_Stage", "")
			local roundWait = os.clock()
			while RoundService.getState() ~= Types.State.Round or RoundService.getRoundNumber() < 1 do
				if os.clock() - roundWait > 60 then
					error("TIMEOUT waiting for round 1", 0)
				end
				task.wait(0.1)
			end
			local function rolePlayers(role)
				return RoleService.getPlayersWithRole(role)
			end
			local roleWait = os.clock()
			while #rolePlayers(Types.Role.Killer) < 1 or #rolePlayers(Types.Role.Sheriff) < 1 or #rolePlayers(Types.Role.Innocent) < 1 do
				if os.clock() - roleWait > 20 then
					error("TIMEOUT waiting for roles", 0)
				end
				task.wait(0.1)
			end
			local focused = lastFocused or Players:FindFirstChild("Player3") or Players:GetPlayers()[#Players:GetPlayers()]
			if RoleService.getRole(focused) ~= Types.Role.Innocent then
				error(
					"the focused client ("
						.. tostring(focused and focused.Name)
						.. ") is not the Innocent; roles: K="
						.. tostring(rolePlayers(Types.Role.Killer)[1] and rolePlayers(Types.Role.Killer)[1].Name)
						.. " S="
						.. tostring(rolePlayers(Types.Role.Sheriff)[1] and rolePlayers(Types.Role.Sheriff)[1].Name)
						.. " I="
						.. tostring(rolePlayers(Types.Role.Innocent)[1] and rolePlayers(Types.Role.Innocent)[1].Name)
						.. " state="
						.. tostring(RoundService.getState()),
					0
				)
			end
			local killer = rolePlayers(Types.Role.Killer)[1]
			local sheriff = rolePlayers(Types.Role.Sheriff)[1]
			local weaponWait = os.clock()
			while not (WeaponService.hasWeapon(killer, "Knife") and WeaponService.hasWeapon(sheriff, "Gun")) do
				if os.clock() - weaponWait > 10 then
					error("TIMEOUT waiting for weapons", 0)
				end
				task.wait(0.1)
			end
			-- Weapons start hidden: equip them before attacking.
			CombatService.onEquipRequest(killer, nil)
			CombatService.onEquipRequest(sheriff, nil)
			-- Let the role reveal banner fade before the kill.
			task.wait(5)
			focused.Character:PivotTo(CFrame.new(0, 4, -8))
			killer.Character:PivotTo(CFrame.new(0, 4, -5))
			task.wait(0.3)
			CombatService.onAttackRequest(killer, focused.Character.HumanoidRootPart.Position)
			task.wait(0.6)
			if RoundService.isAlive(focused) then
				error("the focused client did not die", 0)
			end
			if RoundService.getState() ~= Types.State.Round then
				error("the round ended when the focused client died", 0)
			end
			workspace:SetAttribute("PM_Stage", "dead")
			task.wait(30)
			-- Sheriff eliminates the Killer: Innocents win.
			sheriff.Character:PivotTo(CFrame.new(0, 4, -8))
			task.wait(0.3)
			CombatService.onAttackRequest(sheriff, killer.Character.HumanoidRootPart.Position)
			task.wait(1.0)
			local result = RoundService.getResult()
			if RoundService.getState() ~= Types.State.PostRound or not result or result.winner ~= Types.Winner.Innocents then
				error("expected an Innocents win after the Sheriff shot", 0)
			end
			workspace:SetAttribute("PM_Stage", "result")
			task.wait(28)
			workspace:SetAttribute("PM_Stage", "")
			finish(
				"PASS: overlay test | focused="
					.. focused.Name
					.. " | killer="
					.. killer.Name
					.. " | sheriff="
					.. sheriff.Name
					.. " | death overlay and Innocents win banner were shown"
			)
		end, function(e)
			return tostring(e) .. "\n" .. debug.traceback()
		end)
		if not ok then
			workspace:SetAttribute("PM_Stage", "")
			finish("FAIL: " .. tostring(err))
		end
	end)
	print("[PM_TEST] PM_Overlay visual test mode active")
	return
end

-- ===================== PM_Prototype: 3-client automated test =====================

local checksPassed = 0
local logLines = {}

local EXPECT_FULL = { total = 3, killer = 1, sheriff = 1, innocent = 1 }
local EXPECT_DUO = { total = 2, killer = 1, sheriff = 1, innocent = 0 }
local EXPECT_SOLO = { total = 1, killer = 1, sheriff = 0, innocent = 0 }

local function note(message)
	print("[PM_TEST] " .. message)
	table.insert(logLines, message)
end

local function check(condition, message)
	if not condition then
		error("FAIL: " .. message, 0)
	end
	checksPassed += 1
	note("ok - " .. message)
end

local function waitFor(predicate, timeout, label)
	local startTime = os.clock()
	while os.clock() - startTime < timeout do
		local ok, result = pcall(predicate)
		if ok and result then
			return result
		end
		task.wait(0.05)
	end
	error("TIMEOUT waiting for: " .. tostring(label), 0)
end

local function getRoles()
	local roles = { killer = {}, sheriff = {}, innocent = {} }
	for _, player in ipairs(Players:GetPlayers()) do
		local role = RoleService.getRole(player)
		if role == Types.Role.Killer then
			table.insert(roles.killer, player)
		elseif role == Types.Role.Sheriff then
			table.insert(roles.sheriff, player)
		elseif role == Types.Role.Innocent then
			table.insert(roles.innocent, player)
		end
	end
	return roles
end

local function countTools(player)
	local count = 0
	local character = player.Character
	if character then
		for _, d in ipairs(character:GetDescendants()) do
			if d:IsA("Tool") then
				count += 1
			end
		end
	end
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		for _, d in ipairs(backpack:GetChildren()) do
			if d:IsA("Tool") then
				count += 1
			end
		end
	end
	return count
end

local function getRootPosition(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root and root.Position or nil
end

local function teleport(player, x, z)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		error("Cannot teleport " .. player.Name .. " (no living character)", 0)
	end
	character:PivotTo(CFrame.new(x, 4, z))
	task.wait(0.2)
end

local function waitEquipCooldown()
	task.wait(Config.EquipCooldown + 0.05)
end

-- The lobby is the floating island (PM_Island LobbySpawn; the old PM_Map
-- lobby is the fallback). "In the lobby" means near the active lobby spawn,
-- wherever that is.
local function inLobby(position)
	if position == nil then
		return false
	end
	local lobbyPos = CharacterService.getLobbyCFrame().Position
	return (position - lobbyPos).Magnitude < 45
end

local function assertInLobby(players, label)
	for _, player in ipairs(players) do
		local character = player.Character
		local position = getRootPosition(player)
		check(character ~= nil and position ~= nil, label .. ": " .. player.Name .. " has a character")
		check(inLobby(position), label .. ": " .. player.Name .. " is in the lobby")
		check(countTools(player) == 0, label .. ": " .. player.Name .. " has no weapons")
	end
end

local function waitForRoundStart(expectedRound, label, expected)
	waitFor(function()
		return RoundService.getState() == Types.State.Round and RoundService.getRoundNumber() == expectedRound
	end, 40, label .. " round " .. tostring(expectedRound) .. " start")
	-- The state changes before the server finishes spawning every character.
	local roles
	waitFor(function()
		if RoundService.getAliveCount() ~= expected.total then
			return false
		end
		roles = getRoles()
		if #roles.killer ~= expected.killer or #roles.sheriff ~= expected.sheriff or #roles.innocent ~= expected.innocent then
			return false
		end
		local weaponsReady = true
		for _, k in ipairs(roles.killer) do
			weaponsReady = weaponsReady and WeaponService.hasWeapon(k, "Knife")
		end
		for _, s in ipairs(roles.sheriff) do
			weaponsReady = weaponsReady and WeaponService.hasWeapon(s, "Gun")
		end
		return weaponsReady
	end, 20, label .. " round setup (roles + weapons)")
	check(RoundService.getAliveCount() == expected.total, label .. ": " .. expected.total .. " players alive at round start")
	check(#roles.killer == expected.killer, label .. ": expected " .. expected.killer .. " Killer(s)")
	check(#roles.sheriff == expected.sheriff, label .. ": expected " .. expected.sheriff .. " Sheriff(s)")
	check(#roles.innocent == expected.innocent, label .. ": expected " .. expected.innocent .. " Innocent(s)")
	return roles
end

local function runTest()
	note("3-player multiplayer test started")
	workspace:SetAttribute("PM_Stage", "")

	-- Faster timings for the test. The first round keeps the real role reveal and
	-- preparation durations; later rounds use shorter ones to save time.
	Config.MinPlayers = 3
	Config.IntermissionTime = 2
	Config.PostRoundTime = 2
	Config.RoundTime = 120
	Config.RoleRevealTime = 5
	Config.PreparationTime = 10

	local joinStart = os.clock()
	while #Players:GetPlayers() < 3 do
		if os.clock() - joinStart > 110 then
			error("TIMEOUT waiting for 3 players to join (have " .. tostring(#Players:GetPlayers()) .. ")", 0)
		end
		task.wait(0.1)
	end
	note(string.format("3 players joined after %.1f seconds", os.clock() - joinStart))
	local everyone = Players:GetPlayers()
	for _, player in ipairs(everyone) do
		waitFor(function()
			return player.Character ~= nil and player.Character:FindFirstChild("HumanoidRootPart") ~= nil
		end, 20, player.Name .. " to spawn in the lobby")
		waitFor(function()
			local pos = getRootPosition(player)
			return inLobby(pos)
		end, 10, player.Name .. " to be placed in the lobby")
	end
	check(RoundService.getState() == Types.State.Intermission, "players start in the Intermission state")
	check(RoundService.getAliveCount() == 0, "nobody is alive in Intermission")
	assertInLobby(everyone, "Intermission")
	CombatService.onEquipRequest(everyone[1], nil)
	check(
		countTools(everyone[1]) == 0
			and not WeaponService.hasWeapon(everyone[1], "Knife")
			and not WeaponService.hasWeapon(everyone[1], "Gun"),
		"Intermission: equip requests are ignored"
	)

	-- ================= ROUND 1: role reveal, preparation, killer route =================
	-- RoleReveal: the server assigns roles and each player only gets their own role.
	waitFor(function()
		return RoundService.getState() == Types.State.RoleReveal
			and RoundService.getRoundNumber() == 1
			and RoundService.getAliveCount() == EXPECT_FULL.total
	end, 20, "R1 role reveal start")
	local roles = getRoles()
	check(
		#roles.killer == 1 and #roles.sheriff == 1 and #roles.innocent == 1,
		"RoleReveal: one Killer, one Sheriff and one Innocent are assigned"
	)
	local killer = roles.killer[1]
	local sheriff = roles.sheriff[1]
	local innocent = roles.innocent[1]

	-- Each player's personal snapshot carries only that player's own role.
	local snapshotRoles = {}
	for _, player in ipairs(everyone) do
		local snap = RoundService.getSnapshotFor(player)
		check(snap.state == Types.State.RoleReveal, "RoleReveal: " .. player.Name .. " snapshot is in RoleReveal")
		check(snap.role == RoleService.getRole(player), "RoleReveal: " .. player.Name .. " only receives their own role")
		check(snap.participating == true and snap.alive == true, "RoleReveal: " .. player.Name .. " is a living participant")
		check(
			snap.weapon == nil and snap.equipped == false and snap.ammo == nil,
			"RoleReveal: " .. player.Name .. " gets no weapon data before preparation ends"
		)
		local leakedFields = 0
		for key, value in pairs(snap) do
			if
				key ~= "role"
				and type(value) == "string"
				and (value == "Killer" or value == "Sheriff" or value == "Innocent")
			then
				leakedFields += 1
			end
		end
		check(leakedFields == 0, "RoleReveal: " .. player.Name .. " snapshot has no other role fields")
		snapshotRoles[player] = snap.role
	end
	local snapshotCount = 0
	for _ in pairs(snapshotRoles) do
		snapshotCount += 1
	end
	check(snapshotCount == EXPECT_FULL.total, "RoleReveal: all 3 players got a private snapshot")
	check(
		snapshotRoles[killer] == Types.Role.Killer
			and snapshotRoles[sheriff] == Types.Role.Sheriff
			and snapshotRoles[innocent] == Types.Role.Innocent,
		"RoleReveal: private snapshots match the real roles"
	)

	-- No weapons exist yet during RoleReveal, and actions are ignored.
	for _, player in ipairs(everyone) do
		check(countTools(player) == 0, "RoleReveal: " .. player.Name .. " has no weapon Tool")
		check(
			not WeaponService.hasWeapon(player, "Knife") and not WeaponService.hasWeapon(player, "Gun"),
			"RoleReveal: " .. player.Name .. " owns no weapon yet"
		)
		local character = player.Character
		check(
			character:GetAttribute(WeaponService.ATTR_WEAPON) == nil
				and character:GetAttribute(WeaponService.ATTR_EQUIPPED) == nil,
			"RoleReveal: " .. player.Name .. " has no weapon attributes yet"
		)
	end
	CombatService.onEquipRequest(killer, nil)
	CombatService.onAttackRequest(killer, getRootPosition(innocent))
	task.wait(0.2)
	check(
		not WeaponService.hasWeapon(killer, "Knife") and countTools(killer) == 0,
		"RoleReveal: equip requests are ignored during the roulette"
	)
	check(
		RoundService.isAlive(innocent) and RoundService.getAliveCount() == 3,
		"RoleReveal: attack requests are ignored during the roulette"
	)

	-- Wait for Preparation and measure the RoleReveal (roulette) duration.
	waitFor(function()
		return RoundService.getState() == Types.State.Preparation and RoundService.getRoundNumber() == 1
	end, 12, "R1 preparation start")
	local prepTimeLeftAtStart = RoundService.getTimeLeft()
	local durations = RoundService.getLastPhaseDurations()
	check(
		durations.RoleReveal ~= nil
			and durations.RoleReveal >= Config.RoleRevealTime - 0.3
			and durations.RoleReveal <= Config.RoleRevealTime + 0.6,
		string.format(
			"RoleReveal: roulette phase lasted %.2f s (expected ~%.1f s)",
			durations.RoleReveal or -1,
			Config.RoleRevealTime
		)
	)

	-- Preparation: roles are known, players can move, weapons are still not distributed.
	check(
		prepTimeLeftAtStart <= Config.PreparationTime and prepTimeLeftAtStart >= Config.PreparationTime - 0.6,
		"Preparation: countdown starts at about 10 seconds"
	)
	check(prepTimeLeftAtStart < Config.RoundTime, "Preparation: the round timer has not started")
	for _, player in ipairs(everyone) do
		local snap = RoundService.getSnapshotFor(player)
		check(
			snap.state == Types.State.Preparation and snap.role == RoleService.getRole(player) and snap.alive == true,
			"Preparation: " .. player.Name .. " knows their role and is alive"
		)
		check(snap.weapon == nil and snap.ammo == nil, "Preparation: " .. player.Name .. " snapshot still has no weapon")
		check(
			countTools(player) == 0
				and not WeaponService.hasWeapon(player, "Knife")
				and not WeaponService.hasWeapon(player, "Gun"),
			"Preparation: " .. player.Name .. " has no weapon before the preparation ends"
		)
		check(
			player.Character:GetAttribute(WeaponService.ATTR_EQUIPPED) == nil,
			"Preparation: " .. player.Name .. " has no weapon attributes yet"
		)
	end
	CombatService.onEquipRequest(killer, nil)
	CombatService.onEquipRequest(sheriff, nil)
	check(
		countTools(killer) == 0
			and countTools(sheriff) == 0
			and not WeaponService.isEquipped(killer)
			and not WeaponService.isEquipped(sheriff),
		"Preparation: equip requests are ignored before weapons are distributed"
	)

	-- Players can move during preparation.
	local beforeMove = getRootPosition(innocent)
	teleport(innocent, 0, -8)
	local afterMove = getRootPosition(innocent)
	check(
		beforeMove ~= nil and afterMove ~= nil and (afterMove - beforeMove).Magnitude > 0.5,
		"Preparation: players can move during preparation"
	)

	-- The preparation countdown goes down while the weapons stay locked.
	waitFor(function()
		return RoundService.getState() == Types.State.Preparation and RoundService.getTimeLeft() <= Config.PreparationTime - 2
	end, 6, "R1 preparation countdown")
	local midPrepLeft = RoundService.getTimeLeft()
	check(midPrepLeft > 0 and midPrepLeft < Config.PreparationTime, "Preparation: countdown decreases over time")
	check(
		not WeaponService.hasWeapon(killer, "Knife") and not WeaponService.hasWeapon(sheriff, "Gun"),
		"Preparation: weapons are still not distributed mid-countdown"
	)

	-- The combat phase starts after preparation.
	waitFor(function()
		return RoundService.getState() == Types.State.Round and RoundService.getRoundNumber() == 1
	end, 14, "R1 round start after preparation")
	durations = RoundService.getLastPhaseDurations()
	check(
		durations.Preparation ~= nil
			and durations.Preparation >= Config.PreparationTime - 0.3
			and durations.Preparation <= Config.PreparationTime + 0.6,
		string.format(
			"Preparation: lasted %.2f s (expected ~%.1f s)",
			durations.Preparation or -1,
			Config.PreparationTime
		)
	)

	roles = waitForRoundStart(1, "R1", EXPECT_FULL)
	killer = roles.killer[1]
	sheriff = roles.sheriff[1]
	innocent = roles.innocent[1]

	check(
		RoundService.getTimeLeft() > Config.RoundTime - 2 and RoundService.getTimeLeft() <= Config.RoundTime,
		"R1: round timer starts after preparation"
	)
	for _, player in ipairs(everyone) do
		local pos = getRootPosition(player)
		check(pos ~= nil and math.abs(pos.X) <= 60 and math.abs(pos.Z) <= 60, "R1: " .. player.Name .. " spawned inside the arena")
	end
	check(WeaponService.hasWeapon(killer, "Knife"), "R1: Killer owns the Knife")
	check(WeaponService.hasWeapon(sheriff, "Gun"), "R1: Sheriff owns the Gun")
	check(not WeaponService.hasWeapon(sheriff, "Knife"), "R1: Sheriff has no Knife")
	check(
		not WeaponService.hasWeapon(innocent, "Knife") and countTools(innocent) == 0,
		"R1: Innocent is unarmed"
	)
	check(WeaponService.getAmmo(sheriff) == Config.Weapons.Gun.Ammo, "R1: Sheriff starts with full ammo")

	local innocentRound1Character = innocent.Character

	-- ===== Weapons start hidden; manual equip with Q =====
	check(not WeaponService.isEquipped(killer, "Knife"), "R1: Killer's Knife starts hidden (not equipped)")
	check(not WeaponService.isEquipped(sheriff, "Gun"), "R1: Sheriff's Gun starts hidden (not equipped)")
	check(countTools(killer) == 0 and countTools(sheriff) == 0, "R1: no weapon Tools are visible at round start")
	check(killer.Character:FindFirstChild("Knife") == nil, "R1: hidden Knife is not in the Killer character (hidden from other clients)")
	check(sheriff.Character:FindFirstChild("Gun") == nil, "R1: hidden Gun is not in the Sheriff character (hidden from other clients)")
	check(
		killer.Character:GetAttribute(WeaponService.ATTR_EQUIPPED) == false,
		"R1: replicated weapon visibility state is false for the hidden Knife"
	)
	check(
		killer.Character:GetAttribute(WeaponService.ATTR_WEAPON) == nil,
		"R1: hidden Knife does not replicate the weapon name"
	)
	check(not WeaponService.isEquipped(sheriff, "Knife"), "R1: Sheriff does not own the Knife")
	check(RoleService.getRole(killer) == Types.Role.Killer, "R1: Killer keeps the real Killer role")

	-- Killer equips the Knife with the equip toggle (Q key).
	CombatService.onEquipRequest(killer, nil)
	check(WeaponService.isEquipped(killer, "Knife"), "R1: Killer can equip the Knife manually with Q")
	check(countTools(killer) == 1, "R1: equipped Knife is now on the Killer")
	check(killer.Character:FindFirstChild("Knife") ~= nil, "R1: equipped Knife is in the Killer character (visible to all clients)")
	check(
		killer.Character:GetAttribute(WeaponService.ATTR_EQUIPPED) == true,
		"R1: replicated weapon visibility state is true for the equipped Knife"
	)
	check(
		killer.Character:GetAttribute(WeaponService.ATTR_WEAPON) == "Knife",
		"R1: equipped Knife replicates the weapon name"
	)

	-- Killer hides the Knife with the equip toggle.
	waitEquipCooldown()
	CombatService.onEquipRequest(killer, nil)
	check(WeaponService.hasWeapon(killer, "Knife"), "R1: hidden Killer still owns the Knife")
	check(not WeaponService.isEquipped(killer, "Knife"), "R1: Killer can unequip the Knife")
	check(countTools(killer) == 0, "R1: hidden Knife is not in the Killer's hand or backpack")
	check(killer.Character:FindFirstChild("Knife") == nil, "R1: hidden Knife is removed from the Killer character (hidden from other clients)")
		check(killer.Character:GetAttribute(WeaponService.ATTR_EQUIPPED) == false,
		"R1: replicated weapon visibility state is false for the hidden Knife")
	check(
		killer.Character:GetAttribute(WeaponService.ATTR_WEAPON) == nil,
		"R1: hidden Knife no longer replicates the weapon name"
	)
	check(RoleService.getRole(killer) == Types.Role.Killer, "R1: hiding the Knife does not change the Killer role")

	-- Hidden Killer cannot attack.
	teleport(innocent, 0, -8)
	teleport(killer, 0, -5)
	CombatService.onAttackRequest(killer, getRootPosition(innocent))
	task.wait(0.3)
	check(RoundService.isAlive(innocent), "R1: hidden Killer cannot attack with the Knife")
	check(RoundService.getAliveCount() == 3, "R1: nobody dies from a hidden Killer attack")

	-- Re-equipping restores combat.
	waitEquipCooldown()
	CombatService.onEquipRequest(killer, nil)
	check(WeaponService.isEquipped(killer, "Knife"), "R1: Killer can re-equip the Knife")
	check(countTools(killer) == 1, "R1: re-equipped Knife is back on the Killer")
	check(killer.Character:FindFirstChild("Knife") ~= nil, "R1: re-equipped Knife is in the Killer character again")
	check(
		killer.Character:GetAttribute(WeaponService.ATTR_EQUIPPED) == true,
		"R1: replicated weapon visibility state is true after re-equipping the Knife"
	)

	-- Equip spam and invalid requests are ignored.
	waitEquipCooldown()
	CombatService.onEquipRequest(killer, nil) -- hide
	check(not WeaponService.isEquipped(killer, "Knife"), "R1: first toggle request works")
	CombatService.onEquipRequest(killer, nil) -- within cooldown -> ignored
	check(not WeaponService.isEquipped(killer, "Knife"), "R1: equip spam within the cooldown is ignored")
	CombatService.onEquipRequest(killer, "Knife")
	CombatService.onEquipRequest(killer, {})
	check(not WeaponService.isEquipped(killer, "Knife"), "R1: invalid equip payloads are ignored")
	waitEquipCooldown()
	CombatService.onEquipRequest(killer, nil)
	check(WeaponService.isEquipped(killer, "Knife"), "R1: Killer is equipped again after the cooldown")

	-- Innocents cannot equip weapons or fake a role.
	CombatService.onEquipRequest(innocent, nil)
	check(
		countTools(innocent) == 0
			and not WeaponService.hasWeapon(innocent, "Knife")
			and not WeaponService.hasWeapon(innocent, "Gun")
			and not WeaponService.isEquipped(innocent),
		"R1: Innocent cannot equip any weapon"
	)
	check(RoleService.getRole(innocent) == Types.Role.Innocent, "R1: Innocent cannot fake a role through equip")

	-- Innocent cannot attack.
	teleport(innocent, 0, -8)
	teleport(killer, 0, -5)
	CombatService.onAttackRequest(innocent, getRootPosition(killer))
	task.wait(0.3)
	check(RoundService.getAliveCount() == 3, "R1: Innocent attack request is ignored")
	check(RoundService.getState() == Types.State.Round, "R1: round continues after innocent attack attempt")

	-- Killer stabs an Innocent within range.
	CombatService.onAttackRequest(killer, getRootPosition(innocent))
	waitFor(function()
		return not RoundService.isAlive(innocent)
	end, 2, "Innocent to die from the Knife")
	check(not RoundService.isAlive(innocent), "R1: Killer knife eliminates the Innocent in range")
	check(RoundService.getAliveCount() == 2, "R1: 2 players alive after the stab")
	check(RoundService.getState() == Types.State.Round, "R1: round continues after the first kill")

	-- Dead players cannot equip or attack.
	CombatService.onEquipRequest(innocent, nil)
	CombatService.onAttackRequest(innocent, getRootPosition(killer))
	check(
		countTools(innocent) == 0
			and not WeaponService.hasWeapon(innocent, "Knife")
			and not WeaponService.hasWeapon(innocent, "Gun")
			and not WeaponService.isEquipped(innocent),
		"R1: dead player cannot equip a weapon"
	)
	check(RoundService.getAliveCount() == 2, "R1: dead player cannot attack")

	-- Knife cooldown: an immediate second stab must not land. Move to the open
	-- corridor so the dead body does not push the fighters around.
	teleport(sheriff, 0, -18)
	teleport(killer, 0, -21)
	CombatService.onAttackRequest(killer, getRootPosition(sheriff))
	task.wait(0.25)
	check(RoundService.isAlive(sheriff), "R1: knife cooldown blocks an instant second stab")
	check(RoundService.getAliveCount() == 2, "R1: nobody died during knife cooldown")

	-- After the cooldown the next stab kills the Sheriff, so the Killer wins.
	-- Hold the post-round screen long enough for the visual check.
	task.wait(Config.Weapons.Knife.Cooldown + 0.1)
	Config.PostRoundTime = 24
	workspace:SetAttribute("PM_Stage", "killer_result")
	task.wait(0.3)
	teleport(killer, 0, -21)
	teleport(sheriff, 0, -18)
	CombatService.onAttackRequest(killer, getRootPosition(sheriff))
	waitFor(function()
		return RoundService.getState() == Types.State.PostRound
	end, 4, "R1 PostRound after the Killer kills the Sheriff")
	local result1 = RoundService.getResult()
	check(result1 ~= nil, "R1: result exists")
	check(result1.winner == Types.Winner.Killer, "R1: Killer wins when all others are eliminated")
	check(string.find(result1.reason, "All innocents", 1, true) ~= nil, "R1: result reason mentions all innocents eliminated")
	check(result1.killerName == killer.DisplayName, "R1: result names the Killer")

	waitFor(function()
		for _, player in ipairs(everyone) do
			local pos = getRootPosition(player)
			if not inLobby(pos) then
				return false
			end
		end
		return true
	end, 5, "R1 return to lobby")
	assertInLobby(everyone, "R1 PostRound")
	check(RoleService.getKiller() == nil, "R1: roles are cleared in PostRound")
	check(
		not WeaponService.hasWeapon(killer, "Knife") and not WeaponService.isEquipped(killer, "Knife"),
		"R1: Killer weapon state is cleared in PostRound"
	)
	check(
		not WeaponService.hasWeapon(sheriff, "Gun") and not WeaponService.isEquipped(sheriff, "Gun"),
		"R1: Sheriff weapon state is cleared in PostRound"
	)
	CombatService.onEquipRequest(killer, nil)
	check(countTools(killer) == 0 and not WeaponService.hasWeapon(killer, "Knife"), "R1 PostRound: equip requests are ignored after the round ends")
	check(innocentRound1Character.Parent == nil, "R1: the dead body from round 1 is gone after PostRound")
	-- Keep the result banner on screen for the watcher, then move on.
	task.wait(20)
	workspace:SetAttribute("PM_Stage", "")
	Config.PostRoundTime = 2

	-- Shorter reveal/preparation phases for the remaining rounds (the real durations
	-- were checked in round 1).
	Config.RoleRevealTime = 1
	Config.PreparationTime = 1

	-- ================= ROUND 2: innocents route =================
	roles = waitForRoundStart(2, "R2", EXPECT_FULL)
	killer = roles.killer[1]
	sheriff = roles.sheriff[1]
	innocent = roles.innocent[1]
	check(RoundService.getAliveCount() == 3, "R2: all 3 players are alive again")
	check(WeaponService.getAmmo(sheriff) == Config.Weapons.Gun.Ammo, "R2: Sheriff has full ammo again")
	check(
		WeaponService.hasWeapon(sheriff, "Gun") and WeaponService.hasWeapon(killer, "Knife"),
		"R2: weapons are owned again at round start (state reset works)"
	)
	check(
		not WeaponService.isEquipped(sheriff, "Gun") and not WeaponService.isEquipped(killer, "Knife"),
		"R2: weapons start hidden again in the new round"
	)
	check(countTools(sheriff) == 0 and countTools(killer) == 0, "R2: no weapon Tools are visible at round start")
	check(
		sheriff.Character:GetAttribute(WeaponService.ATTR_EQUIPPED) == false
			and sheriff.Character:GetAttribute(WeaponService.ATTR_WEAPON) == nil,
		"R2: hidden Gun does not replicate weapon state at round start"
	)

	-- Sheriff equips the Gun manually with Q.
	CombatService.onEquipRequest(sheriff, nil)
	check(WeaponService.isEquipped(sheriff, "Gun"), "R2: Sheriff can equip the Gun manually with Q")
	check(countTools(sheriff) == 1 and sheriff.Character:FindFirstChild("Gun") ~= nil, "R2: equipped Gun is in the Sheriff character (visible to all clients)")

	-- Put everyone far apart, then let the Sheriff holster the Gun and try to shoot.
	teleport(sheriff, 0, -6)
	teleport(killer, 38, -42)
	teleport(innocent, -40, 42)

	-- Sheriff holsters the Gun and cannot shoot.
	waitEquipCooldown()
	CombatService.onEquipRequest(sheriff, nil)
	check(WeaponService.hasWeapon(sheriff, "Gun"), "R2: holstered Sheriff still owns the Gun")
	check(not WeaponService.isEquipped(sheriff, "Gun"), "R2: Sheriff can holster the Gun")
	check(countTools(sheriff) == 0, "R2: holstered Gun is not in the Sheriff's hand or backpack")
	check(sheriff.Character:FindFirstChild("Gun") == nil, "R2: holstered Gun is removed from the Sheriff character (hidden from other clients)")
	check(
		sheriff.Character:GetAttribute(WeaponService.ATTR_EQUIPPED) == false,
		"R2: replicated weapon visibility state is false for the holstered Gun"
	)
	check(
		sheriff.Character:GetAttribute(WeaponService.ATTR_WEAPON) == nil,
		"R2: holstered Gun no longer replicates the weapon name"
	)
	check(RoleService.getRole(sheriff) == Types.Role.Sheriff, "R2: holstering the Gun does not change the Sheriff role")
	CombatService.onAttackRequest(sheriff, Vector3.new(0, 4, -20))
	task.wait(0.25)
	check(WeaponService.getAmmo(sheriff) == Config.Weapons.Gun.Ammo, "R2: holstered Sheriff cannot shoot (ammo unchanged)")
	check(RoundService.getAliveCount() == 3, "R2: holstered Sheriff cannot hurt anyone")

	-- Re-equipping restores shooting.
	waitEquipCooldown()
	CombatService.onEquipRequest(sheriff, nil)
	check(WeaponService.isEquipped(sheriff, "Gun"), "R2: Sheriff can re-equip the Gun")
	check(countTools(sheriff) == 1 and sheriff.Character:FindFirstChild("Gun") ~= nil, "R2: re-equipped Gun is back on the Sheriff")
	check(
		sheriff.Character:GetAttribute(WeaponService.ATTR_EQUIPPED) == true,
		"R2: replicated weapon visibility state is true after re-equipping the Gun"
	)

	-- Let the Sheriff miss once on purpose.
	CombatService.onAttackRequest(sheriff, Vector3.new(0, 4, -20))
	task.wait(0.25)
	check(WeaponService.getAmmo(sheriff) == Config.Weapons.Gun.Ammo - 1, "R2: a missed shot uses one bullet")
	check(RoundService.getAliveCount() == 3, "R2: a missed shot hurts nobody")

	-- Gun cooldown: an instant second shot must not use another bullet.
	CombatService.onAttackRequest(sheriff, Vector3.new(0, 4, -20))
	task.wait(0.2)
	check(WeaponService.getAmmo(sheriff) == Config.Weapons.Gun.Ammo - 1, "R2: gun cooldown blocks an instant second shot")

	-- The Innocent still cannot attack.
	CombatService.onAttackRequest(innocent, getRootPosition(killer))
	task.wait(0.2)
	check(RoundService.getAliveCount() == 3, "R2: Innocent attack request is still ignored")

	-- Sheriff shoots the Killer.
	task.wait(Config.Weapons.Gun.Cooldown + 0.1)
	teleport(sheriff, 0, -5)
	teleport(killer, 0, -8)
	CombatService.onAttackRequest(sheriff, getRootPosition(killer))
	waitFor(function()
		return not RoundService.isAlive(killer)
	end, 2, "Killer to die from the Gun")
	check(not RoundService.isAlive(killer), "R2: Sheriff gun eliminates the Killer")
	check(WeaponService.getAmmo(sheriff) == Config.Weapons.Gun.Ammo - 2, "R2: the hit shot also uses a bullet")
	waitFor(function()
		return RoundService.getState() == Types.State.PostRound
	end, 4, "R2 PostRound after the Killer dies")
	local result2 = RoundService.getResult()
	check(result2 ~= nil and result2.winner == Types.Winner.Innocents, "R2: Innocents win when the Killer is eliminated")
	check(string.find(result2.reason, "Killer was eliminated", 1, true) ~= nil, "R2: result reason mentions the Killer was eliminated")
	check(result2.killerName == killer.DisplayName, "R2: result names the Killer")
	waitFor(function()
		for _, player in ipairs(Players:GetPlayers()) do
			local pos = getRootPosition(player)
			if not inLobby(pos) then
				return false
			end
		end
		return true
	end, 5, "R2 return to lobby")
	assertInLobby(Players:GetPlayers(), "R2 PostRound")

	-- ================= ROUND 3: round timer runs out =================
	Config.RoundTime = 3
	roles = waitForRoundStart(3, "R3", EXPECT_FULL)
	killer = roles.killer[1]
	sheriff = roles.sheriff[1]
	innocent = roles.innocent[1]
	waitFor(function()
		return RoundService.getState() == Types.State.PostRound
	end, 8, "R3 PostRound after the round timer runs out")
	local result3 = RoundService.getResult()
	check(result3 ~= nil and result3.winner == Types.Winner.Innocents, "R3: Innocents win when the round timer runs out")
	check(string.find(result3.reason, "Time ran out", 1, true) ~= nil, "R3: result reason mentions time ran out")
	check(result3.killerName == killer.DisplayName, "R3: result names the Killer on timeout")
	check(
		not WeaponService.hasWeapon(killer, "Knife") and not WeaponService.isEquipped(killer, "Knife"),
		"R3: Killer weapon state is cleared after the round ends"
	)
	check(
		not WeaponService.hasWeapon(sheriff, "Gun") and not WeaponService.isEquipped(sheriff, "Gun"),
		"R3: Sheriff weapon state is cleared after the round ends"
	)
	check(
		countTools(killer) == 0 and countTools(sheriff) == 0 and countTools(innocent) == 0,
		"R3: no weapons remain after the round ends"
	)

	-- ================= ROUND 4: visual checks (death overlay + result banner) =================
	-- The focused client is the Innocent. It dies first, the round keeps going,
	-- and then the Sheriff eliminates the Killer.
	-- A longer intermission gives the watcher time to tell us which client it
	-- captures. Without a watcher the fallback (Player3) is used.
	patchRolesForFocusedClient()
	Config.RoundTime = 120
	Config.PostRoundTime = 30
	Config.IntermissionTime = 12
	workspace:SetAttribute("PM_Stage", "need_focus")
	if not focusPlayer then
		local focusWait = os.clock()
		while not focusPlayer and os.clock() - focusWait < 25 do
			task.wait(0.2)
		end
	end
	note("R4: focused client = " .. tostring(focusPlayer and focusPlayer.Name or "(fallback)"))
	workspace:SetAttribute("PM_Stage", "")
	roles = waitForRoundStart(4, "R4", EXPECT_FULL)
	killer = roles.killer[1]
	sheriff = roles.sheriff[1]
	innocent = roles.innocent[1]
	local focused = lastFocused or Players:FindFirstChild("Player3") or Players:GetPlayers()[#Players:GetPlayers()]
	check(focused == innocent, "R4: the focused client is the Innocent")
	Config.IntermissionTime = 2

	-- Weapons start hidden: equip the Knife and the Gun before the scene starts.
	CombatService.onEquipRequest(killer, nil)
	CombatService.onEquipRequest(sheriff, nil)
	-- Let the role reveal banner fade before the scene starts.
	task.wait(5)
	teleport(focused, 0, -8)
	teleport(killer, 0, -5)
	CombatService.onAttackRequest(killer, getRootPosition(focused))
	waitFor(function()
		return not RoundService.isAlive(focused)
	end, 2, "focused client to die")
	check(RoundService.getState() == Types.State.Round, "R4: round continues after the focused client dies")
	check(RoundService.getAliveCount() == 2, "R4: 2 players alive after the focused client dies")
	workspace:SetAttribute("PM_Stage", "dead")
	task.wait(22)

	-- The Sheriff eliminates the Killer after the death overlay hold.
	teleport(sheriff, 0, -8)
	CombatService.onAttackRequest(sheriff, getRootPosition(killer))
	waitFor(function()
		return RoundService.getState() == Types.State.PostRound
	end, 4, "R4 PostRound after the Sheriff kills the Killer")
	local resultVisual = RoundService.getResult()
	check(resultVisual ~= nil and resultVisual.winner == Types.Winner.Innocents, "R4: Innocents win in the visual round")
	workspace:SetAttribute("PM_Stage", "result")
	task.wait(26)
	workspace:SetAttribute("PM_Stage", "")
	RoleService.assign = randomAssign

	-- ================= ROUND 5: Sheriff leaves mid-round =================
	Config.RoundTime = 30
	Config.PostRoundTime = 2
	roles = waitForRoundStart(5, "R5", EXPECT_FULL)
	killer = roles.killer[1]
	sheriff = roles.sheriff[1]
	innocent = roles.innocent[1]
	note("R5: kicking the Sheriff to simulate a mid-round disconnect")
	-- Two players will remain after the kick, so lower the minimum for the next round.
	Config.MinPlayers = 2
	sheriff:Kick("pm test: sheriff disconnect")
	waitFor(function()
		return RoleService.getRole(innocent) == Types.Role.Sheriff
	end, 4, "a living Innocent to be promoted to Sheriff")
	check(#Players:GetPlayers() == 2, "R5: the Sheriff is gone from the game")
	check(RoleService.getRole(innocent) == Types.Role.Sheriff, "R5: a living Innocent is promoted to Sheriff")
	check(WeaponService.hasWeapon(innocent, "Gun"), "R5: the new Sheriff gets the Gun")
	check(not WeaponService.isEquipped(innocent, "Gun"), "R5: the new Sheriff's Gun starts hidden")
	check(
		countTools(innocent) == 0 and innocent.Character:FindFirstChild("Gun") == nil,
		"R5: the promoted Gun is hidden until equipped"
	)
	check(WeaponService.getAmmo(innocent) == Config.Weapons.Gun.Ammo, "R5: the new Sheriff starts with full ammo")
	check(RoundService.getState() == Types.State.Round, "R5: the round continues after the Sheriff leaves")
	check(RoundService.isAlive(killer), "R5: the Killer is still alive")
	check(RoundService.isAlive(innocent), "R5: the promoted player is still alive")
	check(#getRoles().innocent == 0, "R5: the promoted player is no longer an Innocent")
	check(#getRoles().sheriff == 1, "R5: there is still exactly one Sheriff")
	check(not RoundService.isAlive(sheriff), "R5: the old Sheriff is no longer alive")

	-- The promoted Sheriff equips the Gun with Q, then eliminates the Killer.
	CombatService.onEquipRequest(innocent, nil)
	check(WeaponService.isEquipped(innocent, "Gun"), "R5: the promoted Sheriff can equip the Gun with Q")
	check(countTools(innocent) == 1, "R5: the promoted Sheriff now shows the Gun")
	teleport(innocent, 0, -8)
	teleport(killer, 0, -5)
	CombatService.onAttackRequest(innocent, getRootPosition(killer))
	waitFor(function()
		return not RoundService.isAlive(killer)
	end, 2, "Killer to die from the promoted Sheriff's Gun")
	check(WeaponService.getAmmo(innocent) == Config.Weapons.Gun.Ammo - 1, "R5: the promoted Sheriff's shot uses one bullet")
	waitFor(function()
		return RoundService.getState() == Types.State.PostRound
	end, 4, "R5 PostRound after the promoted Sheriff kills the Killer")
	local result5 = RoundService.getResult()
	check(result5 ~= nil and result5.winner == Types.Winner.Innocents, "R5: Innocents win after the Sheriff leaves")
	check(string.find(result5.reason, "Killer was eliminated", 1, true) ~= nil, "R5: result reason mentions the Killer was eliminated")
	waitFor(function()
		local current = Players:GetPlayers()
		if #current ~= 2 then
			return false
		end
		for _, player in ipairs(current) do
			local pos = getRootPosition(player)
			if not inLobby(pos) then
				return false
			end
		end
		return true
	end, 6, "R5 return to lobby")
	assertInLobby(Players:GetPlayers(), "R5 PostRound")

	-- ================= ROUND 6: Killer leaves mid-round =================
	Config.RoundTime = 30
	roles = waitForRoundStart(6, "R6", EXPECT_DUO)
	killer = roles.killer[1]
	sheriff = roles.sheriff[1]
	check(#Players:GetPlayers() == 2, "R6: two players remain")
	note("R6: kicking the Killer to simulate a mid-round disconnect")
	killer:Kick("pm test: killer disconnect")
	waitFor(function()
		return RoundService.getState() == Types.State.PostRound
	end, 6, "R6 PostRound after the Killer left")
	local result6 = RoundService.getResult()
	check(result6 ~= nil and result6.winner == Types.Winner.Innocents, "R6: Innocents win when the Killer leaves mid-round")
	check(string.find(result6.reason, "Killer was eliminated", 1, true) ~= nil, "R6: leaving Killer counts as eliminated")

	-- ================= ROUND 7: a player joins during Preparation =================
	check(#Players:GetPlayers() == 1, "R7: one player remains after the kicks")
	Config.MinPlayers = 1
	Config.RoleRevealTime = 3
	-- The added client needs about 15 s to connect in Studio, so the preparation
	-- phase stays open long enough for the join to happen during Preparation.
	Config.PreparationTime = 20
	Config.RoundTime = 6
	Config.PostRoundTime = 2
	waitFor(function()
		return RoundService.getState() == Types.State.Preparation and RoundService.getRoundNumber() == 7
	end, 25, "R7 preparation start")
	local soloPlayer = Players:GetPlayers()[1]
	check(RoleService.getRole(soloPlayer) == Types.Role.Killer, "R7: the solo player is the Killer during preparation")
	check(
		countTools(soloPlayer) == 0 and not WeaponService.hasWeapon(soloPlayer, "Knife"),
		"R7: solo Killer has no weapon during preparation"
	)
	check(
		RoundService.getSnapshotFor(soloPlayer).role == Types.Role.Killer and RoundService.getSnapshotFor(soloPlayer).weapon == nil,
		"R7: solo Killer sees only the role during preparation"
	)
	local beforeJoinCount = #Players:GetPlayers()
	local existingPlayers = {}
	for _, player in ipairs(Players:GetPlayers()) do
		existingPlayers[player] = true
	end
	local joinOk, joinErr = pcall(function()
		StudioTestService:AddPlayers(1)
	end)
	check(joinOk, "R7: a player can join during preparation" .. (joinOk and "" or (" (" .. tostring(joinErr) .. ")")))
	local bot = nil
	local stateWhenJoined = nil
	waitFor(function()
		for _, player in ipairs(Players:GetPlayers()) do
			if not existingPlayers[player] then
				bot = player
				stateWhenJoined = RoundService.getState()
				return true
			end
		end
		return false
	end, 45, "joining player to appear")
	check(stateWhenJoined == Types.State.Preparation, "R7: the new player joined while the phase was Preparation")
	if bot then
		waitFor(function()
			return bot.Parent == Players and bot.Character ~= nil and bot.Character:FindFirstChild("HumanoidRootPart") ~= nil
		end, 10, "joining player to spawn in the lobby")
		waitFor(function()
			local pos = getRootPosition(bot)
			return inLobby(pos)
		end, 5, "joining player to wait in the lobby")
		local botPos = getRootPosition(bot)
		check(inLobby(botPos), "R7: the joining player waits in the lobby")
		check(RoleService.getRole(bot) == nil, "R7: the joining player has no role in the running round")
		check(not RoundService.isParticipating(bot) and not RoundService.isAlive(bot), "R7: the joining player is a spectator")
		local botSnap = RoundService.getSnapshotFor(bot)
		check(
			botSnap.role == nil and botSnap.weapon == nil and botSnap.participating == false,
			"R7: the joining player snapshot has no role or weapon"
		)
		check(countTools(bot) == 0, "R7: the joining player has no weapons")
		check(#Players:GetPlayers() == beforeJoinCount + 1, "R7: the joining player was added")
		check(
			RoundService.getState() == Types.State.Preparation or RoundService.getState() == Types.State.Round,
			"R7: the round continues after a joining player arrives during preparation"
		)
		roles = waitForRoundStart(7, "R7", EXPECT_SOLO)
		soloPlayer = roles.killer[1]
		check(
			WeaponService.hasWeapon(soloPlayer, "Knife") and not WeaponService.isEquipped(soloPlayer, "Knife"),
			"R7: solo Killer owns the hidden Knife at round start"
		)
		check(
			not WeaponService.hasWeapon(bot, "Knife") and not WeaponService.hasWeapon(bot, "Gun") and countTools(bot) == 0,
			"R7: the joining spectator gets no weapon in the running round"
		)
		waitFor(function()
			return RoundService.getState() == Types.State.PostRound
		end, 20, "R7 PostRound after the round timer runs out")
		check(RoleService.getRole(bot) == nil, "R7: the spectator still has no role in PostRound")
	end

	-- ================= ROUND 8: a player leaves during Preparation =================
	Config.MinPlayers = 2
	Config.RoleRevealTime = 1
	Config.PreparationTime = 4
	Config.RoundTime = 10
	waitFor(function()
		return RoundService.getState() == Types.State.Preparation and RoundService.getRoundNumber() == 8
	end, 25, "R8 preparation start")
	local round8Roles = getRoles()
	check(#Players:GetPlayers() == 2, "R8: two players are in the cancelled round")
	check(#round8Roles.killer == 1 and #round8Roles.sheriff == 1, "R8: roles are assigned to both players")
	check(
		not WeaponService.hasWeapon(round8Roles.killer[1], "Knife")
			and not WeaponService.hasWeapon(round8Roles.sheriff[1], "Gun"),
		"R8: no weapons are distributed before the preparation ends"
	)
	check(
		countTools(round8Roles.killer[1]) == 0 and countTools(round8Roles.sheriff[1]) == 0,
		"R8: nobody has a weapon Tool in preparation"
	)
	note("R8: kicking the Killer during preparation to cancel the round safely")
	round8Roles.killer[1]:Kick("pm test: killer leaves during preparation")
	waitFor(function()
		return RoundService.getState() == Types.State.Intermission
	end, 10, "R8 return to Intermission after a player left during preparation")
	check(RoundService.getState() == Types.State.Intermission, "R8: leaving during preparation cancels the round safely")
	check(RoundService.getResult() == nil, "R8: a cancelled preparation gives no win result")
	check(
		RoleService.getKiller() == nil and #getRoles().killer == 0 and #getRoles().sheriff == 0 and #getRoles().innocent == 0,
		"R8: roles are cleared after the cancelled round"
	)
	check(#Players:GetPlayers() == 1, "R8: the remaining player is still in the game")
	local remaining = Players:GetPlayers()[1]
	waitFor(function()
		local pos = getRootPosition(remaining)
		return inLobby(pos)
	end, 8, "R8 remaining player to return to the lobby")
	check(inLobby(getRootPosition(remaining)) and countTools(remaining) == 0, "R8: the remaining player is back in the lobby with no weapons")

	-- The server output must not contain script errors from this test run.
	local LogService = game:GetService("LogService")
	local errorLines = {}
	for _, entry in ipairs(LogService:GetLogHistory()) do
		-- Ignore Studio plugin loading noise; only game script errors matter here.
		local message = entry.message
		if
			entry.messageType == Enum.MessageType.MessageError
			and string.find(message, "Failed to load plugin", 1, true) == nil
			and string.find(message, "Assistant plugin version", 1, true) == nil
		then
			table.insert(errorLines, message)
		end
	end
	check(#errorLines == 0, "server log has no script errors" .. (#errorLines > 0 and (": " .. table.concat(errorLines, " || ")) or ""))

	return string.format("PASS: %d checks passed | %s", checksPassed, table.concat(logLines, " | "))
end

task.delay(380, function()
	finish("FAIL: test harness hit the 380s timeout")
end)

task.spawn(function()
	local ok, resultText = xpcall(runTest, function(err)
		return tostring(err) .. "\n" .. debug.traceback()
	end)
	if ok then
		print("[PM_TEST] " .. resultText)
		finish(resultText)
	else
		print("[PM_TEST] " .. tostring(resultText))
		local tail = {}
		for i = math.max(1, #logLines - 7), #logLines do
			table.insert(tail, logLines[i])
		end
		finish(
			"FAIL after "
				.. tostring(checksPassed)
				.. " checks: "
				.. tostring(resultText)
				.. "\nLOG: "
				.. table.concat(tail, " | ")
		)
	end
end)
