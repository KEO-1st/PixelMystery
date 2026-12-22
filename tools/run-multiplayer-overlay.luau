-- Launches the 3-client visual overlay test (death overlay + result banner).
local StudioTestService = game:GetService("StudioTestService")
local result = StudioTestService:ExecuteMultiplayerTestAsync(3, { test = "PM_Overlay" })
return tostring(result)
