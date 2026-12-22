-- Reads the pixel-art world render layer on the client (run in Client DataModel).
local Workspace = game:GetService("Workspace")

local folder = Workspace:FindFirstChild("PM_PixelWorld")
if not folder then
	return "PM_PixelWorld folder: NOT FOUND"
end

local out = {}
table.insert(
	out,
	string.format(
		"PM_PixelWorld zones=%s floors=%s walls=%s props=%s replacedProps=%s",
		tostring(folder:GetAttribute("PM_Zones")),
		tostring(folder:GetAttribute("PM_Floors")),
		tostring(folder:GetAttribute("PM_Walls")),
		tostring(folder:GetAttribute("PM_Props")),
		tostring(folder:GetAttribute("PM_ReplacedProps"))
	)
)

local billboards = 0
local sample = nil
for _, child in ipairs(folder:GetChildren()) do
	for _, d in ipairs(child:GetDescendants()) do
		if d:IsA("BillboardGui") and d.Name == "PM_PixelProp" then
			billboards += 1
			if not sample or child.Name == "PM_Prop_Plant" then
				sample = string.format(
					"sampleProp=%s anchored=%s pos=(%.1f,%.1f,%.1f) size=(%.2f,%.2f) alwaysOnTop=%s",
					child.Name,
					tostring(child.Anchored),
					child.Position.X,
					child.Position.Y,
					child.Position.Z,
					d.Size.X.Scale,
					d.Size.Y.Scale,
					tostring(d.AlwaysOnTop)
				)
			end
		end
	end
end
table.insert(out, "propBillboards=" .. tostring(billboards))
if sample then
	table.insert(out, sample)
end

local map = Workspace:FindFirstChild("PM_Map")
local floorSurfaces = 0
local wallSurfaces = 0
local floorImage = nil
local wallImage = nil
if map then
	for _, part in ipairs(map:GetDescendants()) do
		if part:IsA("SurfaceGui") and part.Name == "PM_PixelSurface" then
			local img = part:FindFirstChild("Tile")
			if img then
				local text = string.format(
					"%s face=%s canvas=(%d,%d) scaleType=%s pixelated=%s content=%s",
					part.Parent and part.Parent.Parent and part.Parent.Parent.Name or "?",
					tostring(part.Face),
					part.CanvasSize.X,
					part.CanvasSize.Y,
					tostring(img.ScaleType),
					tostring(img.ResampleMode),
					img.ImageContent and tostring(img.ImageContent) or ("Image=" .. tostring(img.Image))
				)
				if part.Parent and part.Parent.Parent and part.Parent.Parent.Name == "Floors" then
					floorSurfaces += 1
					floorImage = floorImage or text
				else
					wallSurfaces += 1
					wallImage = wallImage or text
				end
			end
		end
	end
end
table.insert(out, "floorSurfaces=" .. tostring(floorSurfaces) .. " wallSurfaces=" .. tostring(wallSurfaces))
if floorImage then
	table.insert(out, "floorSample: " .. floorImage)
end
if wallImage then
	table.insert(out, "wallSample: " .. wallImage)
end
return table.concat(out, "\n")
