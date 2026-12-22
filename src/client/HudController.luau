-- HudController: builds and updates the placeholder pixel-style HUD.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Types = require(ReplicatedStorage:WaitForChild("PM_Shared"):WaitForChild("Types"))
local Config = require(ReplicatedStorage:WaitForChild("PM_Shared"):WaitForChild("Config"))
local RoleRoulette = require(script.Parent.RoleRoulette)

local HudController = {}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local COLORS = {
	Panel = Color3.fromRGB(22, 24, 42),
	PanelLight = Color3.fromRGB(52, 58, 96),
	Text = Color3.fromRGB(240, 242, 255),
	Muted = Color3.fromRGB(168, 176, 208),
	Innocent = Color3.fromRGB(235, 240, 255),
	Sheriff = Color3.fromRGB(95, 220, 255),
	Killer = Color3.fromRGB(255, 95, 110),
	InnocentsWin = Color3.fromRGB(125, 240, 170),
	KillerWin = Color3.fromRGB(255, 95, 110),
	Intermission = Color3.fromRGB(255, 214, 100),
	RoleReveal = Color3.fromRGB(196, 170, 255),
	Preparation = Color3.fromRGB(255, 214, 100),
	Round = Color3.fromRGB(245, 247, 255),
	PostRound = Color3.fromRGB(190, 210, 255),
}

local FONT = Enum.Font.Arcade
local DEFAULT_TOAST_TIME = 3.4

local gui
local stateLabel
local timerLabel
local playersLabel
local roleCard
local roleLabel
local roleHint
local toastArea
local bannerTitle
local bannerSubtitle
local statusPanel
local statusLabel
local overlay
local overlayTitle
local overlaySubtitle

local lastState = nil
local lastRoundRevealed = nil
local revealedRound = nil -- round number whose roulette finished (or was skipped)
local lastSnapshot = nil
local bannerToken = 0
local toastCounter = 0
local activeToasts = {}

local function newInstance(className, props)
	local instance = Instance.new(className)
	local parent = props.Parent
	for key, value in pairs(props) do
		if key ~= "Parent" then
			instance[key] = value
		end
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

local function newLabel(props)
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.BorderSizePixel = 0
	props.Font = props.Font or FONT
	props.TextColor3 = props.TextColor3 or COLORS.Text
	return newInstance("TextLabel", props)
end

local function addCorner(parent, radius)
	return newInstance("UICorner", { CornerRadius = UDim.new(0, radius), Parent = parent })
end

local function addStroke(parent, color, thickness, transparency)
	return newInstance("UIStroke", {
		Color = color,
		Thickness = thickness,
		Transparency = transparency or 0,
		Parent = parent,
	})
end

local function buildInterface()
	gui = newInstance("ScreenGui", {
		Name = "PM_Hud",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 10,
		Parent = playerGui,
	})

	-- Top bar: state, timer, player counts -----------------------------------
	local topBar = newInstance("Frame", {
		Name = "TopBar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(390, 96),
		BackgroundColor3 = COLORS.Panel,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		Parent = gui,
	})
	addCorner(topBar, 8)
	addStroke(topBar, COLORS.PanelLight, 2, 0.1)

	stateLabel = newLabel({
		Name = "StateLabel",
		Position = UDim2.new(0, 0, 0, 8),
		Size = UDim2.new(1, 0, 0, 20),
		TextSize = 16,
		TextColor3 = COLORS.Intermission,
		Text = "INTERMISSION",
		Parent = topBar,
	})
	timerLabel = newLabel({
		Name = "TimerLabel",
		Position = UDim2.new(0, 0, 0, 26),
		Size = UDim2.new(1, 0, 0, 44),
		TextSize = 40,
		TextColor3 = COLORS.Round,
		Text = "0:15",
		Parent = topBar,
	})
	playersLabel = newLabel({
		Name = "PlayersLabel",
		Position = UDim2.new(0, 0, 0, 70),
		Size = UDim2.new(1, 0, 0, 18),
		TextSize = 13,
		TextColor3 = COLORS.Muted,
		Text = "WAITING FOR PLAYERS",
		Parent = topBar,
	})

	-- Role card --------------------------------------------------------------
	roleCard = newInstance("Frame", {
		Name = "RoleCard",
		Position = UDim2.fromOffset(16, 16),
		Size = UDim2.fromOffset(262, 104),
		BackgroundColor3 = COLORS.Panel,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		Parent = gui,
	})
	addCorner(roleCard, 8)
	addStroke(roleCard, COLORS.PanelLight, 2, 0.1)

	newLabel({
		Name = "RoleTitle",
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.fromOffset(238, 16),
		TextSize = 13,
		TextColor3 = COLORS.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "YOUR ROLE",
		Parent = roleCard,
	})
	roleLabel = newLabel({
		Name = "RoleLabel",
		Position = UDim2.fromOffset(12, 25),
		Size = UDim2.fromOffset(238, 32),
		TextSize = 28,
		TextColor3 = COLORS.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "WAITING",
		Parent = roleCard,
	})
	roleHint = newLabel({
		Name = "RoleHint",
		Position = UDim2.fromOffset(12, 60),
		Size = UDim2.fromOffset(238, 38),
		TextSize = 13,
		TextColor3 = COLORS.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		Text = "Roles are picked when the round starts.",
		Parent = roleCard,
	})

	-- Toasts -----------------------------------------------------------------
	toastArea = newInstance("Frame", {
		Name = "Toasts",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 118),
		Size = UDim2.fromOffset(680, 140),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	newInstance("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
		Parent = toastArea,
	})

	-- Center banner (role reveal and round result) ---------------------------
	bannerTitle = newLabel({
		Name = "BannerTitle",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.40, 0),
		Size = UDim2.fromOffset(820, 70),
		TextSize = 54,
		TextColor3 = COLORS.Text,
		TextTransparency = 1,
		TextStrokeColor3 = Color3.fromRGB(8, 8, 16),
		TextStrokeTransparency = 1,
		Text = "",
		Parent = gui,
	})
	bannerSubtitle = newLabel({
		Name = "BannerSubtitle",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.40, 56),
		Size = UDim2.fromOffset(820, 30),
		TextSize = 18,
		TextColor3 = COLORS.Text,
		TextTransparency = 1,
		TextStrokeColor3 = Color3.fromRGB(8, 8, 16),
		TextStrokeTransparency = 1,
		Text = "",
		Parent = gui,
	})

	-- Attack hint ------------------------------------------------------------
	statusPanel = newInstance("Frame", {
		Name = "AttackHint",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -18),
		Size = UDim2.fromOffset(540, 38),
		BackgroundColor3 = COLORS.Panel,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Visible = false,
		Parent = gui,
	})
	addCorner(statusPanel, 19)
	statusLabel = newLabel({
		Name = "AttackHintLabel",
		Position = UDim2.new(0, 0, 0, 0),
		Size = UDim2.new(1, 0, 1, 0),
		TextSize = 15,
		TextColor3 = COLORS.Text,
		Text = "",
		Parent = statusPanel,
	})

	-- Spectator / death overlay ---------------------------------------------
	overlay = newInstance("Frame", {
		Name = "Overlay",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.fromRGB(10, 8, 16),
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Visible = false,
		Parent = gui,
	})
	overlayTitle = newLabel({
		Name = "OverlayTitle",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.42, 0),
		Size = UDim2.fromOffset(820, 56),
		TextSize = 42,
		TextColor3 = COLORS.Killer,
		TextStrokeColor3 = Color3.fromRGB(8, 8, 16),
		TextStrokeTransparency = 0.2,
		Text = "",
		Parent = overlay,
	})
	overlaySubtitle = newLabel({
		Name = "OverlaySubtitle",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.42, 52),
		Size = UDim2.fromOffset(820, 28),
		TextSize = 18,
		TextColor3 = COLORS.Muted,
		Text = "",
		Parent = overlay,
	})
end

-- Banner helpers -------------------------------------------------------------

local function tweenText(target, duration, transparency)
	TweenService:Create(target, TweenInfo.new(duration), {
		TextTransparency = transparency,
		TextStrokeTransparency = transparency,
	}):Play()
end

local function hideBanner()
	bannerToken += 1
	tweenText(bannerTitle, 0.3, 1)
	tweenText(bannerSubtitle, 0.3, 1)
end

local function showBanner(title, subtitle, color, holdTime)
	bannerToken += 1
	local token = bannerToken
	bannerTitle.Text = title
	bannerTitle.TextColor3 = color
	bannerSubtitle.Text = subtitle or ""
	bannerTitle.TextTransparency = 1
	bannerTitle.TextStrokeTransparency = 1
	bannerSubtitle.TextTransparency = 1
	bannerSubtitle.TextStrokeTransparency = 1
	tweenText(bannerTitle, 0.25, 0)
	tweenText(bannerSubtitle, 0.25, 0)
	if holdTime then
		task.delay(holdTime, function()
			if bannerToken ~= token then
				return
			end
			tweenText(bannerTitle, 0.45, 1)
			tweenText(bannerSubtitle, 0.45, 1)
		end)
	end
end

local function showResult(result)
	if result.winner == Types.Winner.Killer then
		showBanner(
			"KILLER WINS",
			result.reason .. "  |  Killer: " .. tostring(result.killerName),
			COLORS.KillerWin,
			nil
		)
	else
		showBanner(
			"INNOCENTS WIN",
			result.reason .. "  |  Killer: " .. tostring(result.killerName),
			COLORS.InnocentsWin,
			nil
		)
	end
end

-- Public API -----------------------------------------------------------------

function HudController.init()
	if gui then
		return
	end
	buildInterface()
	RoleRoulette.init(gui)
end

function HudController.toast(text, color, duration)
	if not toastArea then
		return
	end
	toastCounter += 1
	local toastLabel = newLabel({
		Name = "Toast",
		Size = UDim2.fromOffset(680, 24),
		TextSize = 16,
		TextColor3 = typeof(color) == "Color3" and color or COLORS.Text,
		TextStrokeColor3 = Color3.fromRGB(8, 8, 16),
		TextStrokeTransparency = 0.25,
		TextTransparency = 1,
		LayoutOrder = -toastCounter,
		Text = text,
		Parent = toastArea,
	})
	table.insert(activeToasts, toastLabel)
	while #activeToasts > 4 do
		local old = table.remove(activeToasts, 1)
		if old then
			old:Destroy()
		end
	end
	TweenService:Create(toastLabel, TweenInfo.new(0.2), { TextTransparency = 0, TextStrokeTransparency = 0.25 }):Play()
	task.delay(duration or DEFAULT_TOAST_TIME, function()
		if not toastLabel.Parent then
			return
		end
		local out = TweenService:Create(toastLabel, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 })
		out:Play()
		out.Completed:Wait()
		local index = table.find(activeToasts, toastLabel)
		if index then
			table.remove(activeToasts, index)
		end
		toastLabel:Destroy()
	end)
end

function HudController.update(snapshot)
	if not gui then
		return
	end
	lastSnapshot = snapshot
	local state = snapshot.state
	local roundKey = snapshot.roundNumber
	local seconds = math.max(0, math.ceil(snapshot.timeLeft or 0))
	local timeText = string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
	local playerCount = snapshot.playerCount or 0
	local minPlayers = snapshot.minPlayers or 2
	local aliveCount = snapshot.aliveCount or 0

	-- Role roulette (client-side presentation only) --------------------------
	if state == Types.State.RoleReveal and snapshot.role and snapshot.alive then
		if not RoleRoulette.isPlaying() and revealedRound ~= roundKey then
			RoleRoulette.start(roundKey, snapshot.role, Config.RoleRevealTime, function(doneKey)
				revealedRound = doneKey
				if lastSnapshot and lastSnapshot.roundNumber == doneKey then
					HudController.update(lastSnapshot)
				end
			end)
		end
	elseif RoleRoulette.isPlaying() then
		if state == Types.State.Preparation or state == Types.State.Round then
			-- The server already moved on: snap the reel to the real role.
			RoleRoulette.finishNow()
		else
			-- Round cancelled, player left or role is gone: stop without a reveal.
			RoleRoulette.cancel()
		end
	end

	-- Top bar ----------------------------------------------------------------
	timerLabel.Text = timeText
	if state == Types.State.Intermission then
		local waiting = playerCount < minPlayers
		stateLabel.Text = waiting and "WAITING FOR PLAYERS" or "INTERMISSION"
		stateLabel.TextColor3 = COLORS.Intermission
		timerLabel.TextColor3 = COLORS.Intermission
		playersLabel.Text = string.format("PLAYERS %d / %d NEEDED", playerCount, minPlayers)
	elseif state == Types.State.RoleReveal then
		stateLabel.Text = "ROLE REVEAL"
		stateLabel.TextColor3 = COLORS.RoleReveal
		timerLabel.TextColor3 = COLORS.RoleReveal
		playersLabel.Text = "GET READY"
	elseif state == Types.State.Preparation then
		stateLabel.Text = "PREPARATION"
		stateLabel.TextColor3 = COLORS.Preparation
		timerLabel.TextColor3 = (seconds <= 3) and COLORS.Killer or COLORS.Preparation
		playersLabel.Text = "WEAPONS UNLOCK AT ROUND START"
	elseif state == Types.State.Round then
		stateLabel.Text = "ROUND " .. tostring(snapshot.roundNumber or "")
		stateLabel.TextColor3 = COLORS.Round
		timerLabel.TextColor3 = (seconds <= 10) and COLORS.Killer or COLORS.Round
		playersLabel.Text = string.format("ALIVE %d / %d", aliveCount, playerCount)
	else
		stateLabel.Text = "ROUND OVER"
		stateLabel.TextColor3 = COLORS.PostRound
		timerLabel.TextColor3 = COLORS.PostRound
		playersLabel.Text = "NEXT ROUND STARTING SOON"
	end

	-- Role card --------------------------------------------------------------
	local isSpectatorState = state == Types.State.RoleReveal
		or state == Types.State.Preparation
		or state == Types.State.Round
	if state == Types.State.RoleReveal and snapshot.role and snapshot.alive then
		if revealedRound == roundKey then
			local role = snapshot.role
			if role == Types.Role.Killer then
				roleLabel.Text = "KILLER"
				roleLabel.TextColor3 = COLORS.Killer
			elseif role == Types.Role.Sheriff then
				roleLabel.Text = "SHERIFF"
				roleLabel.TextColor3 = COLORS.Sheriff
			else
				roleLabel.Text = "INNOCENT"
				roleLabel.TextColor3 = COLORS.Innocent
			end
			roleHint.Text = "Get in position. Your weapon arrives when the round starts."
		else
			roleLabel.Text = "???"
			roleLabel.TextColor3 = COLORS.Muted
			roleHint.Text = "Picking your role..."
		end
		roleCard.Visible = true
	elseif state == Types.State.Preparation and snapshot.role then
		local role = snapshot.role
		if role == Types.Role.Killer then
			roleLabel.Text = "KILLER"
			roleLabel.TextColor3 = COLORS.Killer
			roleHint.Text = snapshot.alive and "Get in position. Knife unlocks at round start."
				or "You were eliminated."
		elseif role == Types.Role.Sheriff then
			roleLabel.Text = "SHERIFF"
			roleLabel.TextColor3 = COLORS.Sheriff
			roleHint.Text = snapshot.alive and "Get in position. Gun unlocks at round start."
				or "You were eliminated."
		else
			roleLabel.Text = "INNOCENT"
			roleLabel.TextColor3 = COLORS.Innocent
			roleHint.Text = snapshot.alive and "Unarmed. Move into position." or "You were eliminated."
		end
		roleCard.Visible = true
	elseif state == Types.State.Round and snapshot.role then
		local role = snapshot.role
		local equipped = snapshot.equipped == true
		if role == Types.Role.Killer then
			roleLabel.Text = "KILLER"
			roleLabel.TextColor3 = COLORS.Killer
			roleHint.Text = snapshot.alive
					and (equipped and "Knife equipped. Q hides it. Eliminate everyone."
						or "Knife hidden. Q equips it.")
				or "You were eliminated."
		elseif role == Types.Role.Sheriff then
			roleLabel.Text = "SHERIFF"
			roleLabel.TextColor3 = COLORS.Sheriff
			roleHint.Text = snapshot.alive
					and (equipped
						and string.format("Gun equipped (Ammo: %d). Q holsters it.", snapshot.ammo or 0)
						or "Gun holstered. Q equips it.")
				or "You were eliminated."
		else
			roleLabel.Text = "INNOCENT"
			roleLabel.TextColor3 = COLORS.Innocent
			roleHint.Text = snapshot.alive and "Unarmed. Survive and hide." or "You were eliminated."
		end
		roleCard.Visible = true
	elseif isSpectatorState then
		roleLabel.Text = "SPECTATOR"
		roleLabel.TextColor3 = COLORS.Muted
		roleHint.Text = "You will join the next round."
		roleCard.Visible = true
	elseif state == Types.State.Intermission then
		roleLabel.Text = "WAITING"
		roleLabel.TextColor3 = COLORS.Muted
		roleHint.Text = "Roles are picked when the round starts."
		roleCard.Visible = true
	else
		roleCard.Visible = false
	end

	-- Attack hint ------------------------------------------------------------
	local verb = UserInputService.PreferredInput == Enum.PreferredInput.Touch and "TAP" or "CLICK"
	local armed = state == Types.State.Round
		and snapshot.alive
		and (snapshot.role == Types.Role.Killer or snapshot.role == Types.Role.Sheriff)
	if armed then
		local equipped = snapshot.equipped == true
		if snapshot.role == Types.Role.Killer then
			if equipped then
				statusLabel.Text = verb .. " TO STAB WITH YOUR KNIFE  -  Q TO HIDE"
			else
				statusLabel.Text = "PRESS Q TO EQUIP YOUR KNIFE"
			end
		else
			if equipped then
				statusLabel.Text = verb .. " TO SHOOT  -  AMMO " .. tostring(snapshot.ammo or 0) .. "  -  Q TO HOLSTER"
			else
				statusLabel.Text = "PRESS Q TO EQUIP YOUR GUN"
			end
		end
		statusPanel.Visible = true
	elseif state == Types.State.Preparation and snapshot.alive and snapshot.role then
		if snapshot.role == Types.Role.Killer then
			statusLabel.Text = "PREPARATION  -  YOUR KNIFE UNLOCKS WHEN THE ROUND STARTS"
		elseif snapshot.role == Types.Role.Sheriff then
			statusLabel.Text = "PREPARATION  -  YOUR GUN UNLOCKS WHEN THE ROUND STARTS"
		else
			statusLabel.Text = "PREPARATION  -  FIND A HIDING SPOT"
		end
		statusPanel.Visible = true
	else
		statusPanel.Visible = false
	end

	-- Death / spectator overlay ---------------------------------------------
	if state == Types.State.Round and snapshot.role and not snapshot.alive then
		overlay.Visible = true
		overlayTitle.Text = "YOU WERE ELIMINATED"
		overlayTitle.TextColor3 = COLORS.Killer
		overlaySubtitle.Text = "Spectating - the round continues"
	elseif isSpectatorState and not snapshot.role then
		overlay.Visible = true
		overlayTitle.Text = "ROUND IN PROGRESS"
		overlayTitle.TextColor3 = COLORS.Muted
		overlaySubtitle.Text = "You will join the next round"
	else
		overlay.Visible = false
	end

	-- State transitions and banners -----------------------------------------
	if state ~= lastState then
		if state == Types.State.PostRound and snapshot.result then
			showResult(snapshot.result)
		elseif state == Types.State.Intermission then
			hideBanner()
		end
		lastState = state
	end

	-- Role reveal banner: shown once the roulette has stopped on the real role.
	local roleRevealed = snapshot.role ~= nil
		and snapshot.alive
		and (
			state == Types.State.Preparation
			or state == Types.State.Round
			or (state == Types.State.RoleReveal and revealedRound == roundKey)
		)
	if roleRevealed and roundKey ~= lastRoundRevealed then
		lastRoundRevealed = roundKey
		if snapshot.role == Types.Role.Killer then
			showBanner("YOU ARE THE KILLER", "Get in position. Your Knife unlocks when the round starts.", COLORS.Killer, 3.5)
		elseif snapshot.role == Types.Role.Sheriff then
			showBanner("YOU ARE THE SHERIFF", "Get in position. Your Gun unlocks when the round starts.", COLORS.Sheriff, 3.5)
		else
			showBanner("YOU ARE INNOCENT", "Stay alive and help the Sheriff.", COLORS.Innocent, 3.5)
		end
	end
end

return HudController
