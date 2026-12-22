-- Launches a solo Play session in PM_Visual test mode and waits until the session ends.
local StudioTestService = game:GetService("StudioTestService")
local result = StudioTestService:ExecutePlayModeAsync({ test = "PM_Visual" })
return "play session ended: " .. tostring(result)
