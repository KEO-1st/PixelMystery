-- RoleRoulette: client-side presentation of the private role roulette.
-- The animation is presentation only: the server assigns the real role and sends
-- each player only their own role. The reel cycles Innocent, Sheriff and "MURDERER"
-- (the Killer role) and stops on the local player's real role after the configured
-- RoleRevealTime. It can be cancelled if the round is cancelled or the player leaves.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("PM_Shared"):WaitForChild("Config"))
local Types = require(ReplicatedStorage:WaitForChild("PM_Shared"):WaitForChild("Types"))

local RoleRoulette = {}

local COLORS = {
	Panel = Color3.fromRGB(22, 24, 42),
	Window = Color3.fromRGB(11, 12, 24),
	PanelLight = Color3.fromRGB(52, 58, 96),
	Text = Color3.fromRGB(240, 242, 255),
	Muted = Color3.fromRGB(168, 176, 208),
	Innocent = Color3.fromRGB(235, 240, 255),
	Sheriff = Color3.fromRGB(95, 220, 255),
	Killer = Color3.fromRGB(255, 95, 110),
	Accent = Color3.fromRGB(255, 214, 100),
}

-- Display labels used only by the roulette. The Killer role is shown as "MURDERER"
-- to match the agreed design text; gameplay and the role card still use "KILLER".
local REEL_LABELS = {
	[Types.Role.Innocent] = "INNOCENT",
	[Types.Role.Sheriff] = "SHERIFF",
	[Types.Role.Killer] = "MURDERER",
}

local ITEM_HEIGHT = 56
local WINDOW_WIDTH = 300
local WINDOW_HEIGHT = 168
local CENTER_OFFSET = (WINDOW_HEIGHT - ITEM_HEIGHT) / 2
local REEL_CYCLES = 9

local panel
local window
local strip
local highlight
local stroke

local playing = false
local playKey = nil
local playRole = nil
local playDuration = 0
local startedAt = 0
local finalOffset = 0
local connection = nil
local onCompleteCallback = nil
local token = 0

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

local function buildInterface(gui)
	panel = newInstance("Frame", {
		Name = "RoleRoulette",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.fromOffset(380, 272),
		BackgroundColor3 = COLORS.Panel,
		BackgroundTransparency = 0.04,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 5,
		Parent = gui,
	})
	newInstance("UICorner", { CornerRadius = UDim.new(0, 12), Parent = panel })
	stroke = newInstance("UIStroke", {
		Color = COLORS.Accent,
		Thickness = 2,
		Transparency = 0.15,
		Parent = panel,
	})

	newInstance("TextLabel", {
		Name = "RouletteTitle",
		Position = UDim2.fromOffset(0, 14),
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Font = Enum.Font.Arcade,
		TextSize = 16,
		TextColor3 = COLORS.Accent,
		Text = "ROLE REVEAL",
		Parent = panel,
	})
	newInstance("TextLabel", {
		Name = "RouletteHint",
		Position = UDim2.new(0, 0, 1, -30),
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Font = Enum.Font.Arcade,
		TextSize = 11,
		TextColor3 = COLORS.Muted,
		Text = "SPINNING YOUR PRIVATE ROLE",
		Parent = panel,
	})

	window = newInstance("Frame", {
		Name = "ReelWindow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, -6),
		Size = UDim2.fromOffset(WINDOW_WIDTH, WINDOW_HEIGHT),
		BackgroundColor3 = COLORS.Window,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = panel,
	})
	newInstance("UICorner", { CornerRadius = UDim.new(0, 8), Parent = window })
	newInstance("UIStroke", {
		Color = COLORS.PanelLight,
		Thickness = 2,
		Transparency = 0.1,
		Parent = window,
	})

	strip = newInstance("Frame", {
		Name = "ReelStrip",
		Position = UDim2.fromOffset(0, CENTER_OFFSET),
		Size = UDim2.fromOffset(WINDOW_WIDTH, ITEM_HEIGHT),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = window,
	})

	-- Center marker row so the read line looks like a slot machine.
	highlight = newInstance("Frame", {
		Name = "ReelHighlight",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.fromOffset(WINDOW_WIDTH, ITEM_HEIGHT),
		BackgroundColor3 = COLORS.Accent,
		BackgroundTransparency = 0.88,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = window,
	})
	newInstance("UICorner", { CornerRadius = UDim.new(0, 6), Parent = highlight })
	newInstance("UIStroke", {
		Color = COLORS.Accent,
		Thickness = 2,
		Transparency = 0.25,
		Parent = highlight,
	})
	for _, side in ipairs({ "Left", "Right" }) do
		newInstance("TextLabel", {
			Name = "Marker" .. side,
			AnchorPoint = Vector2.new(side == "Left" and 0 or 1, 0.5),
			Position = UDim2.new(side == "Left" and 0 or 1, side == "Left" and 6 or -6, 0.5, 0),
			Size = UDim2.fromOffset(16, ITEM_HEIGHT),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Font = Enum.Font.Arcade,
			TextSize = 16,
			TextColor3 = COLORS.Accent,
			Text = side == "Left" and ">" or "<",
			Parent = highlight,
		})
	end
end

local function applyOffset(pixelOffset)
	if strip then
		strip.Position = UDim2.fromOffset(0, CENTER_OFFSET + pixelOffset)
	end
end

local function clearReel()
	if not strip then
		return
	end
	for _, child in ipairs(strip:GetChildren()) do
		child:Destroy()
	end
end

-- Builds the reel items. Complete cycles come first; the last three items always
-- end on the player's real role.
local function buildReel(finalRole)
	clearReel()
	local order = Types.RouletteOrder
	local items = {}
	for cycle = 1, REEL_CYCLES - 1 do
		local shift = (cycle + math.random(0, 2)) % 3
		for step = 0, 2 do
			table.insert(items, order[((step + shift) % 3) + 1])
		end
	end
	for _, role in ipairs(order) do
		if role ~= finalRole then
			table.insert(items, role)
		end
	end
	table.insert(items, finalRole)

	strip.Size = UDim2.fromOffset(WINDOW_WIDTH, #items * ITEM_HEIGHT)
	for index, role in ipairs(items) do
		newInstance("TextLabel", {
			Name = "ReelItem",
			Position = UDim2.fromOffset(0, (index - 1) * ITEM_HEIGHT),
			Size = UDim2.fromOffset(WINDOW_WIDTH, ITEM_HEIGHT),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Font = Enum.Font.Arcade,
			TextSize = 34,
			TextColor3 = COLORS[role] or COLORS.Text,
			Text = REEL_LABELS[role] or tostring(role),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
			ZIndex = 1,
			Parent = strip,
		})
	end
	return #items
end

function RoleRoulette.init(gui)
	if panel then
		return
	end
	buildInterface(gui)
end

function RoleRoulette.isPlaying()
	return playing
end

-- Returns the state of the current roulette (used by live test tools):
-- playing (boolean), round key, final role.
function RoleRoulette.getInfo()
	return playing, playKey, playRole
end

-- Starts the roulette for one round. Repeated calls for the same round are ignored,
-- so the incoming state snapshots do not restart the animation.
function RoleRoulette.start(roundKey, role, duration, onComplete)
	if not panel then
		return false
	end
	if playing and playKey == roundKey then
		return false
	end
	if playing then
		RoleRoulette.cancel()
	end
	local finalRole = REEL_LABELS[role] and role or Types.Role.Innocent
	local count = buildReel(finalRole)
	finalOffset = -(count - 1) * ITEM_HEIGHT
	applyOffset(0)

	token += 1
	local myToken = token
	playing = true
	playKey = roundKey
	playRole = finalRole
	playDuration = math.max(0.1, duration or Config.RoleRevealTime)
	startedAt = os.clock()
	onCompleteCallback = onComplete
	panel.Visible = true
	highlight.BackgroundTransparency = 0.88
	stroke.Color = COLORS.Accent
	stroke.Transparency = 0.15

	local function finish()
		if not playing or token ~= myToken then
			return
		end
		applyOffset(finalOffset)
		playing = false
		connection = nil
		panel.Visible = false
		local callback = onCompleteCallback
		onCompleteCallback = nil
		if callback then
			callback(playKey, playRole)
		end
	end

	connection = RunService.RenderStepped:Connect(function()
		if not playing or token ~= myToken then
			return
		end
		local progress = math.clamp((os.clock() - startedAt) / playDuration, 0, 1)
		-- Quadratic ease-out: fast start, clear slow-down before the stop.
		local eased = 1 - (1 - progress) * (1 - progress)
		applyOffset(finalOffset * eased)
		if progress >= 1 then
			if connection then
				connection:Disconnect()
				connection = nil
			end
			finish()
		end
	end)
	return true
end

-- Stops the animation immediately and reports completion with the real role.
-- Used when the server moves on to the next phase before the animation ends.
function RoleRoulette.finishNow()
	if not playing then
		return
	end
	local key = playKey
	local role = playRole
	local callback = onCompleteCallback
	token += 1
	if connection then
		connection:Disconnect()
		connection = nil
	end
	playing = false
	applyOffset(finalOffset)
	if panel then
		panel.Visible = false
	end
	onCompleteCallback = nil
	if callback then
		callback(key, role)
	end
end

-- Stops the animation without reporting completion. Used when the round is
-- cancelled, the phase ends early or the player stops being a participant.
function RoleRoulette.cancel()
	token += 1
	if connection then
		connection:Disconnect()
		connection = nil
	end
	playing = false
	playKey = nil
	playRole = nil
	onCompleteCallback = nil
	if panel then
		panel.Visible = false
	end
end

return RoleRoulette
