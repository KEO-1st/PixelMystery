-- Launches the automated multiplayer test (3 simulated players) and waits for the result.
-- Run in the Edit DataModel through execute_luau.
local StudioTestService = game:GetService("StudioTestService")

local result = StudioTestService:ExecuteMultiplayerTestAsync(3, { test = "PM_Prototype" })
return tostring(result)
