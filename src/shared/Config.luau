-- Config: central tuning values for the Pixel Mystery prototype.
local Config = {}

-- Round flow (seconds)
Config.IntermissionTime = 15
Config.RoundTime = 120
Config.PostRoundTime = 6
Config.MinPlayers = 2

-- Role reveal / preparation (seconds). After the intermission, roles are assigned
-- and the client shows a private role roulette for RoleRevealTime. Then players
-- get PreparationTime to move into position before weapons are distributed and
-- the round timer starts.
Config.RoleRevealTime = 5
Config.PreparationTime = 10

-- Character
Config.WalkSpeed = 18

-- Time (seconds) before a dead body is removed from the arena.
Config.DeathFadeTime = 1.5

-- Minimum time (seconds) between equip/unequip toggles for one player.
Config.EquipCooldown = 0.3

-- Weapons. The server owns all damage, range and cooldown checks.
Config.Weapons = {
	Knife = {
		Cooldown = 0.7,
		Range = 7,
		ArcDot = 0.1,
		Damage = 100,
	},
	Gun = {
		Cooldown = 1.0,
		Range = 250,
		Damage = 100,
		Ammo = 3,
	},
}

-- Camera offsets (studs), used only by the client camera module.
Config.Camera = {
	Offset = Vector3.new(0, 34, 18),
	LookHeight = 1.5,
	Smoothing = 14,
	OverviewOffset = Vector3.new(0, 76, 40),
	OverviewLookAt = Vector3.new(0, 0, 0),
}

return Config
