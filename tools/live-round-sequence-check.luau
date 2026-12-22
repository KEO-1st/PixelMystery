-- Live client check for the new round sequence (run in Client DataModel during Play).
-- Waits for RoleReveal, samples the rolouette reel, then samples Preparation and the
-- start of Round. Returns a text report.
local Players = game:GetService("Players")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local hud = playerGui:WaitForChild("PM_Hud")

local function text(name)
	local d = hud:FindFirstChild(name, true)
	if d and d:IsA("TextLabel") then
		return d.Text
	end
	return "nil"
end

local function readRoulette()
	local panel = hud:FindFirstChild("RoleRoulette")
	if not panel then
		return false, 0, "nil", 0
	end
	local visible = panel.Visible == true
	local window = panel:FindFirstChild("ReelWindow")
	local strip = window and window:FindFirstChild("ReelStrip")
	if not strip then
		return visible, 0, "nil", 0
	end
	local y = strip.Position.Y.Offset
	local index = math.floor((47 - y) / 56 + 0.5) + 1
	local labels = {}
	for _, child in ipairs(strip:GetChildren()) do
		if child:IsA("TextLabel") then
			table.insert(labels, child.Text)
		end
	end
	local item = labels[math.clamp(index, 1, math.max(1, #labels))] or "nil"
	return visible, y, item, #labels
end

local function countTools()
	local character = player.Character
	local list = {}
	if character then
		for _, d in ipairs(character:GetChildren()) do
			if d:IsA("Tool") then
				table.insert(list, d.Name)
			end
		end
	end
	return #list, table.concat(list, ",")
end

local timeout = os.clock() + 150
while text("StateLabel") ~= "ROLE REVEAL" do
	if os.clock() > timeout then
		return "TIMEOUT waiting for ROLE REVEAL, state=" .. text("StateLabel")
	end
	task.wait(0.05)
end
local revealAt = os.clock()
local out = {}

task.wait(0.25)
table.insert(out, "revealStart roleLabel=" .. text("RoleLabel") .. " | hint=" .. text("RoleHint"))

local firstVisibleAt = nil
local lastVisibleAt = nil
local samples = {}
local labelsSeen = {}
local finalItem = nil
local maxY = 0
local minY = 0
while text("StateLabel") == "ROLE REVEAL" and os.clock() - revealAt < 9 do
	local visible, y, item, count = readRoulette()
	if visible then
		local now = os.clock()
		if not firstVisibleAt then
			firstVisibleAt = now
		end
		lastVisibleAt = now
		finalItem = item
		labelsSeen[item] = true
		if y < minY then
			minY = y
		end
		if y > maxY then
			maxY = y
		end
		local last = samples[#samples]
		if not last or now - last.t >= 0.35 then
			table.insert(samples, { t = now - revealAt, y = y, item = item, count = count })
		end
	end
	task.wait(0.03)
end
local revealDuration = os.clock() - revealAt
table.insert(out, string.format("revealDuration=%.2f", revealDuration))
if firstVisibleAt then
	table.insert(out, string.format("rouletteVisible=%.2f..%.2f (%.2f s)", firstVisibleAt - revealAt, lastVisibleAt - revealAt, lastVisibleAt - firstVisibleAt))
else
	table.insert(out, "rouletteVisible=NEVER")
end
table.insert(out, string.format("reelMinY=%.0f reelMaxY=%.0f finalItem=%s", minY, maxY, tostring(finalItem)))
local seenList = {}
for label, _ in pairs(labelsSeen) do
	table.insert(seenList, label)
end
table.sort(seenList)
table.insert(out, "reelLabelsSeen=" .. table.concat(seenList, ","))
local sampleText = {}
for i, sample in ipairs(samples) do
	if i > 10 then
		table.insert(sampleText, "...")
		break
	end
	table.insert(sampleText, string.format("%.2fs:%s", sample.t, sample.item))
end
table.insert(out, "reelSamples=" .. table.concat(sampleText, " "))

-- Preparation phase.
local prepAt = os.clock()
local prepSamples = {}
local lastPrep = nil
while text("StateLabel") == "PREPARATION" and os.clock() - prepAt < 16 do
	local now = os.clock()
	if not lastPrep or now - lastPrep >= 1.0 then
		lastPrep = now
		local toolsCount, _ = countTools()
		local character = player.Character
		table.insert(prepSamples, string.format(
			"%.1fs timer=%s role=%s hint=[%s] status=[%s] tools=%d attrE=%s",
			now - prepAt,
			text("TimerLabel"),
			text("RoleLabel"),
			text("RoleHint"),
			text("AttackHintLabel"),
			toolsCount,
			tostring(character and character:GetAttribute("PM_WeaponEquipped"))
		))
	end
	task.wait(0.05)
end
local prepDuration = os.clock() - prepAt
table.insert(out, string.format("prepDuration=%.2f", prepDuration))
for _, line in ipairs(prepSamples) do
	table.insert(out, "prep " .. line)
end

-- Start of the combat phase.
task.wait(0.4)
local toolsCount, toolsNames = countTools()
local character = player.Character
table.insert(out, string.format(
	"roundStart state=%s timer=%s role=%s hint=[%s] status=[%s] tools=%d(%s) attrE=%s attrW=%s",
	text("StateLabel"),
	text("TimerLabel"),
	text("RoleLabel"),
	text("RoleHint"),
	text("AttackHintLabel"),
	toolsCount,
	toolsNames,
	tostring(character and character:GetAttribute("PM_WeaponEquipped")),
	tostring(character and character:GetAttribute("PM_Weapon"))
))
table.insert(out, "banner=" .. text("BannerTitle"))
return table.concat(out, "\n")
