-- Types: shared string constants for roles, game states and effects.
local Types = {}

Types.Role = {
	Innocent = "Innocent",
	Sheriff = "Sheriff",
	Killer = "Killer",
}

-- Role -> weapon name. Innocents have no weapon.
Types.RoleWeapon = {
	Killer = "Knife",
	Sheriff = "Gun",
}

Types.State = {
	Intermission = "Intermission",
	-- Private client-side role roulette animation. Roles are already assigned.
	RoleReveal = "RoleReveal",
	-- Ten-second positioning period before weapons are distributed.
	Preparation = "Preparation",
	-- Active combat phase. The round timer runs only in this state.
	Round = "Round",
	PostRound = "PostRound",
}

-- Order used by the client role roulette animation.
Types.RouletteOrder = { "Innocent", "Sheriff", "Killer" }

Types.Winner = {
	Innocents = "Innocents",
	Killer = "Killer",
}

Types.Feedback = {
	GunShot = "GunShot",
	KnifeSwing = "KnifeSwing",
	KnifeHit = "KnifeHit",
}

return Types
