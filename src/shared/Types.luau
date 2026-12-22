-- Types: shared string constants for roles, game states and effects.
local Types = {}

Types.Role = {
	Innocent = "Innocent",
	Sheriff = "Sheriff",
	Killer = "Killer",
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
