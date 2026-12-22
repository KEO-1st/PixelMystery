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

local RoundService = require(game.ServerScriptService.PM_Server.RoundService)
local RoleService = require(game.ServerScriptService.PM_Server.RoleService)
local WeaponService = require(game.ServerScriptService.PM_Server.WeaponService)
local CombatService = require(game.ServerScriptService.PM_Server.CombatService)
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

local function assertInLobby(players, label)
	for _, player in ipairs(players) do
		local character = player.Character
		local position = getRootPosition(player)
		check(character ~= nil and position ~= nil, label .. ": " .. player.Name .. " has a character")
		check(position.Z > 64 and math.abs(position.X) < 26, label .. ": " .. player.Name .. " is in the lobby")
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

	-- Faster timings for the test.
	Config.MinPlayers = 3
	Config.IntermissionTime = 2
	Config.PostRoundTime = 2
	Config.RoundTime = 120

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
			return pos ~= nil and pos.Z > 64 and math.abs(pos.X) < 26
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

	-- ================= ROUND 1: killer route =================
	local roles = waitForRoundStart(1, "R1", EXPECT_FULL)
	local killer = roles.killer[1]
	local sheriff = roles.sheriff[1]
	local innocent = roles.innocent[1]

	check(RoundService.getTimeLeft() > 100, "R1: round timer is close to 120 seconds")
	for _, player in ipairs(everyone) do
		local pos = getRootPosition(player)
		check(pos ~= nil and math.abs(pos.X) <= 60 and math.abs(pos.Z) <= 60, "R1: " .. player.Name .. " spawned inside the arena")
	end
	check(WeaponService.hasWeapon(killer, "Knife"), "R1: Killer has the Knife")
	check(WeaponService.hasWeapon(sheriff, "Gun"), "R1: Sheriff has the Gun")
	check(not WeaponService.hasWeapon(sheriff, "Knife"), "R1: Sheriff has no Knife")
	check(countTools(innocent) == 0, "R1: Innocent is unarmed")
	check(WeaponService.getAmmo(sheriff) == Config.Weapons.Gun.Ammo, "R1: Sheriff starts with full ammo")

	local innocentRound1Character = innocent.Character

	-- ===== Weapon equip / unequip (role concealment) checks =====
	check(WeaponService.isEquipped(killer, "Knife"), "R1: Killer starts with the Knife equipped")
	check(not WeaponService.isEquipped(sheriff, "Knife"), "R1: Sheriff does not own the Knife")
	check(WeaponService.hasWeapon(killer, "Knife"), "R1: Killer owns the Knife")
	check(killer.Character:FindFirstChild("Knife") ~= nil, "R1: equipped Knife is in the Killer character (visible to all clients)")
	check(
		killer.Character:GetAttribute(WeaponService.ATTR_EQUIPPED) == true,
		"R1: replicated weapon visibility state is true for the equipped Knife"
	)

	-- Killer hides the Knife with the equip toggle.
	CombatService.onEquipRequest(killer, nil)
	check(WeaponService.hasWeapon(killer, "Knife"), "R1: hidden Killer still owns the Knife")
	check(not WeaponService.isEquipped(killer, "Knife"), "R1: Killer can unequip the Knife")
	check(countTools(killer) == 0, "R1: hidden Knife is not in the Killer's hand or backpack")
	check(killer.Character:FindFirstChild("Knife") == nil, "R1: hidden Knife is removed from the Killer character (hidden from other clients)")
	check(
		killer.Character:GetAttribute(WeaponService.ATTR_EQUIPPED) == false,
		"R1: replicated weapon visibility state is false for the hidden Knife"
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
			if not pos or pos.Z <= 64 then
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

	-- ================= ROUND 2: innocents route =================
	roles = waitForRoundStart(2, "R2", EXPECT_FULL)
	killer = roles.killer[1]
	sheriff = roles.sheriff[1]
	innocent = roles.innocent[1]
	check(RoundService.getAliveCount() == 3, "R2: all 3 players are alive again")
	check(WeaponService.getAmmo(sheriff) == Config.Weapons.Gun.Ammo, "R2: Sheriff has full ammo again")
	check(WeaponService.isEquipped(sheriff, "Gun"), "R2: Sheriff starts with the Gun equipped")
	check(WeaponService.isEquipped(killer, "Knife"), "R2: Killer starts with the Knife equipped again in the new round")
	check(countTools(sheriff) == 1 and countTools(killer) == 1, "R2: weapons are back at round start (state reset works)")
	check(sheriff.Character:FindFirstChild("Gun") ~= nil, "R2: equipped Gun is in the Sheriff character (visible to all clients)")

	-- Put everyone far apart, then let the Sheriff holster the Gun and try to shoot.
	teleport(sheriff, 0, -6)
	teleport(killer, 38, -42)
	teleport(innocent, -40, 42)

	-- Sheriff holsters the Gun and cannot shoot.
	CombatService.onEquipRequest(sheriff, nil)
	check(WeaponService.hasWeapon(sheriff, "Gun"), "R2: holstered Sheriff still owns the Gun")
	check(not WeaponService.isEquipped(sheriff, "Gun"), "R2: Sheriff can holster the Gun")
	check(countTools(sheriff) == 0, "R2: holstered Gun is not in the Sheriff's hand or backpack")
	check(sheriff.Character:FindFirstChild("Gun") == nil, "R2: holstered Gun is removed from the Sheriff character (hidden from other clients)")
	check(
		sheriff.Character:GetAttribute(WeaponService.ATTR_EQUIPPED) == false,
		"R2: replicated weapon visibility state is false for the holstered Gun"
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
			if not pos or pos.Z <= 64 then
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
	check(WeaponService.isEquipped(innocent, "Gun"), "R5: the new Sheriff has the Gun equipped")
	check(WeaponService.getAmmo(innocent) == Config.Weapons.Gun.Ammo, "R5: the new Sheriff starts with full ammo")
	check(RoundService.getState() == Types.State.Round, "R5: the round continues after the Sheriff leaves")
	check(RoundService.isAlive(killer), "R5: the Killer is still alive")
	check(RoundService.isAlive(innocent), "R5: the promoted player is still alive")
	check(#getRoles().innocent == 0, "R5: the promoted player is no longer an Innocent")
	check(#getRoles().sheriff == 1, "R5: there is still exactly one Sheriff")
	check(not RoundService.isAlive(sheriff), "R5: the old Sheriff is no longer alive")

	-- The promoted Sheriff eliminates the Killer, so the Innocents can still win.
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
			if not pos or pos.Z <= 64 then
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

task.delay(320, function()
	finish("FAIL: test harness hit the 320s timeout")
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
