-- RoleService: stores secret roles for the current round.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Types = require(ReplicatedStorage:WaitForChild("PM_Shared"):WaitForChild("Types"))

local RoleService = {}
local roles = {}

-- Randomly gives one Killer, one Sheriff (when there are at least two players)
-- and Innocent to everyone else.
function RoleService.assign(players)
	table.clear(roles)
	local pool = table.clone(players)
	for i = #pool, 2, -1 do
		local j = math.random(1, i)
		pool[i], pool[j] = pool[j], pool[i]
	end
	if #pool >= 1 then
		roles[pool[1]] = Types.Role.Killer
	end
	if #pool >= 2 then
		roles[pool[2]] = Types.Role.Sheriff
	end
	for i = 3, #pool do
		roles[pool[i]] = Types.Role.Innocent
	end
end

function RoleService.getRole(player)
	return roles[player]
end

function RoleService.setRole(player, role)
	roles[player] = role
end

function RoleService.clearPlayer(player)
	roles[player] = nil
end

function RoleService.clear()
	table.clear(roles)
end

function RoleService.getKiller()
	for player, role in pairs(roles) do
		if role == Types.Role.Killer and player.Parent then
			return player
		end
	end
	return nil
end

function RoleService.getPlayersWithRole(role)
	local list = {}
	for player, playerRole in pairs(roles) do
		if playerRole == role and player.Parent then
			table.insert(list, player)
		end
	end
	return list
end

return RoleService
