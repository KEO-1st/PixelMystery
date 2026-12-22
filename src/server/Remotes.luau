-- Remotes: references to the RemoteEvents stored in ReplicatedStorage.PM_Remotes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local folder = ReplicatedStorage:WaitForChild("PM_Remotes")

local Remotes = {
	-- Server -> client: full personal game state snapshot.
	StateUpdate = folder:WaitForChild("StateUpdate"),
	-- Client -> server: ask for a state snapshot (on join).
	RequestState = folder:WaitForChild("RequestState"),
	-- Server -> client: a short message to display in the HUD.
	Notify = folder:WaitForChild("Notify"),
	-- Client -> server: attack request with an aim point on the player's plane.
	Attack = folder:WaitForChild("Attack"),
	-- Client -> server: toggle equip/unequip of the player's own weapon (Q key).
	-- Takes no arguments; the server decides if the request is valid.
	Equip = folder:WaitForChild("Equip"),
	-- Server -> all clients: visual effect events (tracers, slashes).
	CombatFeedback = folder:WaitForChild("CombatFeedback"),
}

return Remotes
