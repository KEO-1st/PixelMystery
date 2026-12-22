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
	Round = "Round",
	PostRound = "PostRound",
}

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
