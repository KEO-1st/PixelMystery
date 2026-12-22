-- Launches a solo Play session in PM_LiveGun test mode (real player = Sheriff, bot = Killer).
local StudioTestService = game:GetService("StudioTestService")
local result = StudioTestService:ExecutePlayModeAsync({ test = "PM_LiveGun" })
return "play session ended: " .. tostring(result)
