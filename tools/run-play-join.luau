-- Launches a solo Play session in PM_LiveJoin test mode (round 1 solo, bot joins mid-round).
local StudioTestService = game:GetService("StudioTestService")
local result = StudioTestService:ExecutePlayModeAsync({ test = "PM_LiveJoin" })
return "play session ended: " .. tostring(result)
