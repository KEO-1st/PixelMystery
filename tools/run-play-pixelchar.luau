-- Launches a solo Play session in PM_PixelChar test mode (pixel-art character prototype).
local StudioTestService = game:GetService("StudioTestService")
local result = StudioTestService:ExecutePlayModeAsync({ test = "PM_PixelChar" })
return "play session ended: " .. tostring(result)
