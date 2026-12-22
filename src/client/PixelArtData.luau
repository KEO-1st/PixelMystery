-- PixelArtData: original placeholder pixel art for the 2.5D character prototype.
-- All artwork is generated in code (no uploaded or external images).
-- One 24x32 chibi character has 4 facings, 2 idle frames and 4 walk frames.
-- Character frames live in one atlas. Character skins only swap palette colors, so
-- every skin shares the same animations and hand attachment points.
--
-- Rendering plan: a BillboardGui draws the atlas through a Pixelated ImageLabel and
-- an EditableImage made at runtime. Knife and Gun are separate sprites on their own
-- atlas, so equipping or hiding a weapon never redraws the character.
local PixelArtData = {}

PixelArtData.FRAME_W = 24
PixelArtData.FRAME_H = 32
PixelArtData.ATLAS_COLS = 4
PixelArtData.ATLAS_ROWS = 8

-- Stage is the BillboardGui canvas in art pixels. The character sits inside it with a
-- margin so weapon sprites can show beside the hand without being clipped.
PixelArtData.STAGE_W = 40
PixelArtData.STAGE_H = 40
PixelArtData.CHAR_OFFSET = Vector2.new(8, 4)
PixelArtData.PIXEL_STUDS = 0.16 -- world size of one art pixel (character is about 5.1 studs tall)
-- The stage is centered on the HumanoidRootPart. This small drop puts the boots on
-- the floor for the default R15 root height (about 3 studs above the ground).
PixelArtData.STAGE_OFFSET_STUDS = Vector3.new(0, -0.45, 0)

PixelArtData.WALK_FRAME_TIME = 0.12
PixelArtData.IDLE_FRAME_TIME = 0.7
PixelArtData.DEFAULT_SKIN = "Default"

-- Palette: one character per art pixel. '.' is transparent; 'o' is the auto outline.
PixelArtData.Palette = {
	o = Color3.fromRGB(26, 22, 42),
	h = Color3.fromRGB(96, 118, 196), -- hair
	H = Color3.fromRGB(150, 180, 245), -- hair highlight
	d = Color3.fromRGB(62, 78, 140), -- hair shade
	s = Color3.fromRGB(255, 222, 198), -- skin
	S = Color3.fromRGB(224, 172, 148), -- skin shade
	e = Color3.fromRGB(30, 28, 52), -- eye
	w = Color3.fromRGB(250, 250, 255), -- white / metal highlight
	p = Color3.fromRGB(255, 150, 164), -- blush
	c = Color3.fromRGB(246, 238, 218), -- coat
	C = Color3.fromRGB(206, 190, 160), -- coat shade
	r = Color3.fromRGB(226, 82, 104), -- scarf / ribbon
	R = Color3.fromRGB(255, 138, 148), -- scarf highlight
	b = Color3.fromRGB(70, 66, 104), -- belt / handle
	l = Color3.fromRGB(72, 86, 136), -- pants
	L = Color3.fromRGB(52, 62, 104), -- far pants (side view)
	k = Color3.fromRGB(48, 40, 64), -- boots
	m = Color3.fromRGB(210, 220, 238), -- blade
	M = Color3.fromRGB(120, 130, 160), -- dark metal
	g = Color3.fromRGB(90, 96, 120), -- gun body
	G = Color3.fromRGB(170, 180, 205), -- gun highlight
}

-- Skins are palette overrides only. Add a new entry to add a skin without new frames.
PixelArtData.Skins = {
	Default = {},
	Moonlight = {
		h = Color3.fromRGB(150, 160, 200),
		H = Color3.fromRGB(220, 230, 255),
		d = Color3.fromRGB(96, 104, 150),
		c = Color3.fromRGB(74, 72, 128),
		C = Color3.fromRGB(52, 50, 96),
		r = Color3.fromRGB(120, 230, 190),
		R = Color3.fromRGB(170, 250, 220),
		b = Color3.fromRGB(38, 36, 68),
	},
}

-- Hand anchor in stage pixels (after CHAR_OFFSET) for each facing.
PixelArtData.HAND_ANCHORS = {
	down = Vector2.new(8 + 19, 4 + 24),
	up = Vector2.new(8 + 19, 4 + 24),
	left = Vector2.new(8 + 10, 4 + 24),
	right = Vector2.new(8 + 13, 4 + 24),
}

-- Separate weapon sprites. 'grip' is the pixel that lines up with the hand anchor.
PixelArtData.WeaponSprites = {
	Knife = { rect = { offset = Vector2.new(0, 0), size = Vector2.new(10, 14) }, grip = Vector2.new(4, 11) },
	Gun = { rect = { offset = Vector2.new(12, 0), size = Vector2.new(18, 12) }, grip = Vector2.new(5, 9) },
}
PixelArtData.WEAPON_ATLAS_W = 32
PixelArtData.WEAPON_ATLAS_H = 16

PixelArtData.DIRECTIONS = { "down", "up", "left", "right" }
PixelArtData.ANIMATIONS = { "idle", "walk" }
PixelArtData.FRAME_COUNTS = { idle = 2, walk = 4 }

-- Pixel canvas helpers -------------------------------------------------------

local function newCanvas(w, h)
	local rows = {}
	for y = 1, h do
		rows[y] = string.rep(".", w)
	end
	return { w = w, h = h, rows = rows }
end

local function setPx(canvas, x, y, ch)
	if x < 0 or x >= canvas.w or y < 0 or y >= canvas.h then
		return
	end
	local row = canvas.rows[y + 1]
	canvas.rows[y + 1] = string.sub(row, 1, x) .. ch .. string.sub(row, x + 2)
end

local function fill(canvas, x0, y0, x1, y1, ch)
	for y = y0, y1 do
		for x = x0, x1 do
			setPx(canvas, x, y, ch)
		end
	end
end

local function getPx(canvas, x, y)
	if x < 0 or x >= canvas.w or y < 0 or y >= canvas.h then
		return "."
	end
	return string.sub(canvas.rows[y + 1], x + 1, x + 1)
end

-- Adds a dark pixel outline around every filled shape (including limbs and gaps).
local function addOutline(canvas)
	local source = table.clone(canvas.rows)
	local w, h = canvas.w, canvas.h
	local function at(x, y)
		if x < 0 or x >= w or y < 0 or y >= h then
			return "."
		end
		return string.sub(source[y + 1], x + 1, x + 1)
	end
	for y = 0, h - 1 do
		for x = 0, w - 1 do
			if at(x, y) == "." and (at(x - 1, y) ~= "." or at(x + 1, y) ~= "." or at(x, y - 1) ~= "." or at(x, y + 1) ~= ".") then
				setPx(canvas, x, y, "o")
			end
		end
	end
end

local function mirrorCanvas(canvas)
	local rows = {}
	for y = 1, canvas.h do
		local row = canvas.rows[y]
		local out = {}
		for x = canvas.w, 1, -1 do
			table.insert(out, string.sub(row, x, x))
		end
		rows[y] = table.concat(out)
	end
	canvas.rows = rows
	return canvas
end

local function drawLeg(canvas, x, pantsChar, lift)
	local bottom = 29 - lift
	fill(canvas, x, 26, x + 2, bottom, pantsChar)
	-- Wider boot, lifted with the leg.
	fill(canvas, x - 1, bottom + 1, x + 2, bottom + 2, "k")
end

-- Front / back view ----------------------------------------------------------

local function drawFront(isBack, f)
	local c = newCanvas(PixelArtData.FRAME_W, PixelArtData.FRAME_H)
	local bob = f.bob or 0
	local liftL = f.liftL or 0
	local liftR = f.liftR or 0

	-- Legs do not bob, so the boots stay on the ground.
	drawLeg(c, 8, "l", liftL)
	drawLeg(c, 13, "l", liftR)

	-- Arms and hands.
	fill(c, 3, 19 + bob, 5, 24 + bob, "c")
	fill(c, 3, 24 + bob, 5, 25 + bob, "s")
	fill(c, 18, 19 + bob, 20, 24 + bob, "c")
	fill(c, 18, 24 + bob, 20, 25 + bob, "s")

	-- Coat body.
	fill(c, 6, 19 + bob, 17, 25 + bob, "c")
	fill(c, 6, 19 + bob, 6, 25 + bob, "C")
	fill(c, 17, 19 + bob, 17, 25 + bob, "C")
	if isBack then
		-- Back emblem.
		fill(c, 11, 21 + bob, 12, 22 + bob, "r")
		fill(c, 11, 22 + bob, 12, 22 + bob, "R")
	else
		-- Pockets.
		setPx(c, 8, 22 + bob, "C")
		setPx(c, 9, 22 + bob, "C")
		setPx(c, 14, 22 + bob, "C")
		setPx(c, 15, 22 + bob, "C")
	end
	fill(c, 6, 25 + bob, 17, 25 + bob, "b")

	-- Scarf around the neck with a hanging tail.
	fill(c, 7, 16 + bob, 16, 18 + bob, "r")
	fill(c, 8, 17 + bob, 15, 17 + bob, "R")
	local tailX = isBack and 15 or 6
	fill(c, tailX, 18 + bob, tailX + 1, 21 + bob, "r")
	setPx(c, tailX, 19 + bob, "R")

	-- Hair mass.
	fill(c, 5, 2 + bob, 18, 15 + bob, "h")
	setPx(c, 5, 2 + bob, ".")
	setPx(c, 18, 2 + bob, ".")
	setPx(c, 5, 3 + bob, ".")
	setPx(c, 18, 3 + bob, ".")
	fill(c, 8, 3 + bob, 12, 4 + bob, "H")
	fill(c, 7, 5 + bob, 9, 5 + bob, "H")
	fill(c, 5, 10 + bob, 6, 15 + bob, "d")
	fill(c, 17, 10 + bob, 18, 15 + bob, "d")
	-- Red hair bow.
	setPx(c, 16, 4 + bob, "r")
	setPx(c, 17, 4 + bob, "r")
	setPx(c, 16, 5 + bob, "R")

	if isBack then
		-- Back of the head: hair only, with strand lines.
		fill(c, 8, 6 + bob, 8, 14 + bob, "d")
		fill(c, 14, 6 + bob, 14, 14 + bob, "d")
		fill(c, 11, 9 + bob, 11, 15 + bob, "d")
	else
		-- Face.
		fill(c, 7, 10 + bob, 16, 15 + bob, "s")
		-- Bangs over the forehead.
		fill(c, 7, 10 + bob, 8, 10 + bob, "h")
		fill(c, 11, 10 + bob, 12, 10 + bob, "h")
		fill(c, 15, 10 + bob, 16, 10 + bob, "h")
		fill(c, 7, 11 + bob, 7, 15 + bob, "S")
		fill(c, 16, 11 + bob, 16, 15 + bob, "S")
		-- Big anime eyes.
		setPx(c, 9, 11 + bob, "w")
		setPx(c, 10, 11 + bob, "e")
		setPx(c, 9, 12 + bob, "e")
		setPx(c, 10, 12 + bob, "e")
		setPx(c, 9, 13 + bob, "e")
		setPx(c, 10, 13 + bob, "e")
		setPx(c, 13, 11 + bob, "w")
		setPx(c, 14, 11 + bob, "e")
		setPx(c, 13, 12 + bob, "e")
		setPx(c, 14, 12 + bob, "e")
		setPx(c, 13, 13 + bob, "e")
		setPx(c, 14, 13 + bob, "e")
		-- Blush and small mouth.
		setPx(c, 8, 14 + bob, "p")
		setPx(c, 15, 14 + bob, "p")
		setPx(c, 11, 14 + bob, "o")
		setPx(c, 12, 14 + bob, "o")
		setPx(c, 11, 15 + bob, "S")
		setPx(c, 12, 15 + bob, "S")
	end

	addOutline(c)
	return c
end

-- Side view (facing left; right is a mirror) ---------------------------------

local function drawSide(f)
	local c = newCanvas(PixelArtData.FRAME_W, PixelArtData.FRAME_H)
	local bob = f.bob or 0
	local liftF = f.liftF or 0
	local liftB = f.liftB or 0
	local dxF = f.dxF or 0
	local dxB = f.dxB or 0
	local armDx = f.armDx or 0

	-- Far leg first, then the near leg.
	drawLeg(c, 12 + dxB, "L", liftB)
	drawLeg(c, 8 + dxF, "l", liftF)

	-- Arm and hand.
	fill(c, 9 + armDx, 19 + bob, 12 + armDx, 23 + bob, "c")
	fill(c, 9 + armDx, 24 + bob, 11 + armDx, 25 + bob, "s")

	-- Scarf tail behind the body.
	fill(c, 14, 18 + bob, 16, 22 + bob, "r")
	setPx(c, 15, 19 + bob, "R")

	-- Coat body.
	fill(c, 7, 19 + bob, 16, 25 + bob, "c")
	fill(c, 7, 19 + bob, 7, 25 + bob, "C")
	fill(c, 15, 19 + bob, 16, 25 + bob, "C")
	fill(c, 7, 25 + bob, 16, 25 + bob, "b")

	-- Scarf neck.
	fill(c, 7, 16 + bob, 15, 18 + bob, "r")
	fill(c, 8, 17 + bob, 14, 17 + bob, "R")

	-- Head: hair mass from behind, face in front (left).
	fill(c, 6, 2 + bob, 19, 15 + bob, "h")
	setPx(c, 6, 2 + bob, ".")
	setPx(c, 19, 2 + bob, ".")
	setPx(c, 6, 3 + bob, ".")
	setPx(c, 19, 3 + bob, ".")
	fill(c, 10, 3 + bob, 14, 4 + bob, "H")
	fill(c, 8, 5 + bob, 10, 5 + bob, "H")
	fill(c, 17, 8 + bob, 19, 15 + bob, "d")
	fill(c, 18, 6 + bob, 19, 15 + bob, "d")
	-- Red hair bow.
	setPx(c, 15, 4 + bob, "r")
	setPx(c, 16, 4 + bob, "r")
	setPx(c, 15, 5 + bob, "R")

	-- Face and nose profile.
	fill(c, 4, 10 + bob, 11, 15 + bob, "s")
	fill(c, 3, 12 + bob, 3, 13 + bob, "s")
	-- Bangs over the forehead.
	fill(c, 4, 8 + bob, 13, 9 + bob, "h")
	fill(c, 4, 10 + bob, 5, 10 + bob, "h")
	fill(c, 9, 10 + bob, 10, 10 + bob, "h")
	-- Shading.
	fill(c, 11, 11 + bob, 11, 14 + bob, "S")
	fill(c, 5, 15 + bob, 7, 15 + bob, "S")
	-- One eye and blush.
	setPx(c, 6, 11 + bob, "w")
	setPx(c, 7, 11 + bob, "e")
	setPx(c, 6, 12 + bob, "e")
	setPx(c, 7, 12 + bob, "e")
	setPx(c, 6, 13 + bob, "e")
	setPx(c, 7, 13 + bob, "e")
	setPx(c, 5, 14 + bob, "p")
	setPx(c, 4, 14 + bob, "S")

	addOutline(c)
	return c
end

-- Frame generation -----------------------------------------------------------

local function buildFrames(direction, animation)
	local frames = {}
	if animation == "idle" then
		local maps = { { bob = 0 }, { bob = 1 } }
		for _, def in ipairs(maps) do
			local canvas
			if direction == "left" or direction == "right" then
				canvas = drawSide(def)
				if direction == "right" then
					canvas = mirrorCanvas(canvas)
				end
			else
				canvas = drawFront(direction == "up", def)
			end
			table.insert(frames, canvas)
		end
	else
		local defs
		if direction == "left" or direction == "right" then
			defs = {
				{ bob = 0, dxF = -2, dxB = 1, liftB = 2, liftF = 0, armDx = 1 },
				{ bob = 1, dxF = 0, dxB = 0, liftB = 0, liftF = 0, armDx = 0 },
				{ bob = 0, dxF = 1, dxB = -1, liftB = 0, liftF = 2, armDx = -1 },
				{ bob = 1, dxF = 0, dxB = 0, liftB = 0, liftF = 0, armDx = 0 },
			}
		else
			defs = {
				{ bob = 0, liftL = 0, liftR = 2 },
				{ bob = 1, liftL = 0, liftR = 0 },
				{ bob = 0, liftL = 2, liftR = 0 },
				{ bob = 1, liftL = 0, liftR = 0 },
			}
		end
		for _, def in ipairs(defs) do
			local canvas
			if direction == "left" or direction == "right" then
				canvas = drawSide(def)
				if direction == "right" then
					canvas = mirrorCanvas(canvas)
				end
			else
				canvas = drawFront(direction == "up", def)
			end
			table.insert(frames, canvas)
		end
	end
	return frames
end

-- Builds the character frame tracks once at module load.
local function buildTracks()
	local tracks = {}
	for _, direction in ipairs(PixelArtData.DIRECTIONS) do
		for _, animation in ipairs(PixelArtData.ANIMATIONS) do
			table.insert(tracks, {
				dir = direction,
				anim = animation,
				frames = buildFrames(direction, animation),
			})
		end
	end
	return tracks
end

local TRACKS = buildTracks()

-- Atlas builders -------------------------------------------------------------

local function colorToBytes(color)
	return math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5)
end

local function writeCanvas(buf, atlasW, x0, y0, canvas, resolveColor)
	for y = 0, canvas.h - 1 do
		local row = canvas.rows[y + 1]
		for x = 0, canvas.w - 1 do
			local ch = string.sub(row, x + 1, x + 1)
			if ch ~= "." then
				local color = resolveColor(ch)
				local r, g, b = colorToBytes(color)
				local i = ((y0 + y) * atlasW + (x0 + x)) * 4
				buffer.writeu8(buf, i, r)
				buffer.writeu8(buf, i + 1, g)
				buffer.writeu8(buf, i + 2, b)
				buffer.writeu8(buf, i + 3, 255)
			end
		end
	end
end

-- Returns { width, height, buffer, rects } where rects[dir][anim] lists frames.
function PixelArtData.buildCharacterAtlas(skinName)
	local skin = PixelArtData.Skins[skinName or PixelArtData.DEFAULT_SKIN] or {}
	local width = PixelArtData.FRAME_W * PixelArtData.ATLAS_COLS
	local height = PixelArtData.FRAME_H * PixelArtData.ATLAS_ROWS
	local buf = buffer.create(width * height * 4)
	local rects = {}
	local function resolveColor(ch)
		return skin[ch] or PixelArtData.Palette[ch] or PixelArtData.Palette.o
	end

	for rowIndex, track in ipairs(TRACKS) do
		local y0 = (rowIndex - 1) * PixelArtData.FRAME_H
		rects[track.dir] = rects[track.dir] or {}
		rects[track.dir][track.anim] = {}
		for frameIndex, canvas in ipairs(track.frames) do
			local x0 = (frameIndex - 1) * PixelArtData.FRAME_W
			table.insert(rects[track.dir][track.anim], {
				offset = Vector2.new(x0, y0),
				size = Vector2.new(PixelArtData.FRAME_W, PixelArtData.FRAME_H),
			})
			writeCanvas(buf, width, x0, y0, canvas, resolveColor)
		end
	end

	return { width = width, height = height, buffer = buf, rects = rects }
end

-- Builds the Knife (left) and Gun (right) atlas. Weapon sprites are separate from
-- the character atlas so hiding/showing a weapon never redraws the character.
function PixelArtData.buildWeaponAtlas()
	local width = PixelArtData.WEAPON_ATLAS_W
	local height = PixelArtData.WEAPON_ATLAS_H
	local buf = buffer.create(width * height * 4)

	-- Knife: 10x14, blade pointing up.
	local knife = newCanvas(10, 14)
	fill(knife, 3, 1, 5, 7, "m")
	fill(knife, 4, 0, 4, 6, "w")
	fill(knife, 2, 8, 6, 8, "M")
	fill(knife, 3, 9, 5, 13, "b")
	fill(knife, 3, 10, 5, 10, "r")
	setPx(knife, 4, 13, "M")
	addOutline(knife)

	-- Gun: 18x12, barrel pointing right.
	local gun = newCanvas(18, 12)
	fill(gun, 5, 4, 15, 6, "g")
	fill(gun, 6, 4, 14, 4, "G")
	fill(gun, 4, 3, 13, 3, "M")
	fill(gun, 15, 5, 16, 5, "M")
	fill(gun, 4, 7, 6, 11, "b")
	fill(gun, 5, 8, 5, 10, "M")
	fill(gun, 7, 7, 8, 8, "M")
	fill(gun, 9, 7, 11, 7, "g")
	addOutline(gun)

	local function resolveColor(ch)
		return PixelArtData.Palette[ch] or PixelArtData.Palette.o
	end
	writeCanvas(buf, width, 0, 0, knife, resolveColor)
	writeCanvas(buf, width, PixelArtData.WeaponSprites.Gun.rect.offset.X, PixelArtData.WeaponSprites.Gun.rect.offset.Y, gun, resolveColor)

	return { width = width, height = height, buffer = buf }
end

return PixelArtData
