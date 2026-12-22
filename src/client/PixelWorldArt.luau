-- PixelWorldArt: original code-generated pixel art for the 2.5D world pass.
--
-- This module builds the placeholder pixel tiles and prop sprites at runtime
-- (EditableImage buffers, no uploads, $0). It uses the SAME pixel density as the
-- characters (PixelArtData.PIXEL_STUDS = 0.16 studs per art pixel), so world tiles and
-- characters sit on one pixel grid.
--
-- External artwork (Google Flow / Nano Banana) can replace the placeholders without
-- changing the rendering code. Approved images go through the free asset pipeline
-- (node tools/asset-pipeline.mjs; see assets/README.md) and the generated mapping
-- module PixelWorldAssets.luau holds the Roblox image ids. This module copies that
-- mapping into the hooks below:
--   ExternalFloorTiles[kind] = { image = "rbxassetid://...", tilePx = 16 }
--       -> seamless floor tile image (16x16 art px)
--   ExternalWallTiles[kind] = { image = "rbxassetid://...", tilePx = 16 }
--       -> seamless wall brick/plaster tile image (16x16 art px)
--   ExternalPropsAtlas = "rbxassetid://..."
--       -> sprite sheet with the exact rect layout in PixelWorldArt.PROP_RECTS
--   ExternalPropsAtlasScale = 4 (uploaded atlas is 4x nearest-neighbor; rects are 1x art px)
-- A missing/nil image falls back to the code-generated placeholder art below, so the
-- game never depends on artwork being uploaded.
--
-- Tile/sprite export notes: keep hard pixels (no anti-aliasing or blur). Export at
-- 4x or 8x with nearest-neighbor, or at 1x; the renderer uses Pixelated resampling.
local PixelWorldArt = {}
local PixelWorldAssets = require(script.Parent.PixelWorldAssets)

PixelWorldArt.PIXEL_STUDS = 0.16

-- External art hooks. Empty/nil = use the code-generated placeholder art below.
PixelWorldArt.ExternalFloorTiles = {}
PixelWorldArt.ExternalWallTiles = {}
PixelWorldArt.ExternalPropsAtlas = nil
PixelWorldArt.ExternalPropsAtlasScale = 1

local function loadExternalAssets()
	for kind, entry in pairs(PixelWorldAssets.FloorTiles or {}) do
		if entry.image and entry.image ~= "" then
			PixelWorldArt.ExternalFloorTiles[kind] = { image = entry.image, tilePx = entry.tilePx or 16 }
		end
	end
	for kind, entry in pairs(PixelWorldAssets.WallTiles or {}) do
		if entry.image and entry.image ~= "" then
			PixelWorldArt.ExternalWallTiles[kind] = { image = entry.image, tilePx = entry.tilePx or 16 }
		end
	end
	local atlas = PixelWorldAssets.PropsAtlas
	if atlas and atlas.image and atlas.image ~= "" then
		PixelWorldArt.ExternalPropsAtlas = atlas.image
		PixelWorldArt.ExternalPropsAtlasScale = atlas.scale or 1
	end
end

loadExternalAssets()

-- Prop sprite sheet layout (pixels). Keep this layout if you supply an external sheet.
PixelWorldArt.PROP_RECTS = {
	Fountain = { offset = Vector2.new(0, 0), size = Vector2.new(40, 36) },
	Column = { offset = Vector2.new(40, 0), size = Vector2.new(18, 56) },
	Plant = { offset = Vector2.new(58, 0), size = Vector2.new(24, 32) },
	Lantern = { offset = Vector2.new(82, 0), size = Vector2.new(12, 36) },
	Bench = { offset = Vector2.new(94, 0), size = Vector2.new(40, 22) },
	Banner = { offset = Vector2.new(134, 0), size = Vector2.new(16, 36) },
}
PixelWorldArt.PROPS_ATLAS_W = 160
PixelWorldArt.PROPS_ATLAS_H = 56

-- Keep PROP_RECTS in sync with tools/assets/rules.mjs (quick check enforces it).

-- Shared palette (r, g, b) for the prop sprites and character-like outline.
local PALETTE = {
	o = { 26, 22, 42 },
	s = { 240, 232, 214 },
	S = { 196, 184, 168 },
	d = { 132, 120, 122 },
	g = { 86, 156, 104 },
	G = { 146, 206, 120 },
	D = { 56, 110, 86 },
	p = { 196, 108, 84 },
	P = { 232, 150, 116 },
	b = { 144, 96, 72 },
	B = { 192, 142, 100 },
	k = { 96, 64, 56 },
	r = { 196, 72, 92 },
	R = { 244, 128, 140 },
	y = { 244, 200, 110 },
	Y = { 196, 144, 72 },
	l = { 255, 236, 160 },
	w = { 106, 176, 214 },
	W = { 186, 228, 242 },
}

-- Floor styles -----------------------------------------------------------------
local FLOOR_STYLES = {
	Plaza = {
		tile = 16,
		bond = true,
		colors = {
			b = { 240, 224, 188 }, -- base flagstone
			l = { 250, 238, 208 }, -- light flagstone
			s = { 214, 194, 158 }, -- shade
			m = { 168, 146, 124 }, -- grout
			c = { 214, 186, 150 }, -- trim band
			C = { 250, 238, 208 }, -- trim accent
			k = { 128, 108, 106 }, -- outer edge
			a = { 196, 92, 108 }, -- medallion primary
			A = { 232, 140, 140 }, -- medallion light
			x = { 84, 128, 160 }, -- medallion secondary
			X = { 138, 180, 204 }, -- medallion secondary light
		},
	},
	Lobby = {
		tile = 12,
		bond = false,
		colors = {
			b = { 234, 208, 230 }, -- marble base
			l = { 248, 230, 244 }, -- marble light
			s = { 206, 178, 214 }, -- marble shade
			m = { 150, 120, 164 }, -- grout
			c = { 176, 146, 200 }, -- trim band
			C = { 246, 226, 196 }, -- trim accent
			k = { 108, 82, 136 }, -- outer edge
			a = { 196, 140, 196 },
			A = { 236, 196, 228 },
			x = { 140, 108, 172 },
			X = { 190, 160, 216 },
		},
	},
}

-- Wall styles ------------------------------------------------------------------
local WALL_STYLES = {
	Plaza = {
		panel = 20,
		brick = true,
		colors = {
			b = { 232, 214, 178 },
			l = { 250, 238, 208 },
			s = { 204, 182, 148 },
			m = { 170, 148, 128 },
			c = { 250, 242, 222 },
			C = { 196, 176, 158 },
			k = { 150, 130, 124 },
			u = { 140, 116, 112 },
			U = { 190, 168, 150 },
			V = { 110, 92, 96 },
			r = { 196, 72, 92 },
			R = { 244, 128, 140 },
			y = { 244, 200, 110 },
			Y = { 196, 144, 72 },
			e = { 255, 246, 220 },
		},
	},
	Lobby = {
		panel = 24,
		brick = false,
		colors = {
			b = { 152, 120, 178 },
			l = { 182, 154, 206 },
			s = { 120, 92, 150 },
			m = { 94, 70, 124 },
			c = { 246, 226, 196 },
			C = { 196, 170, 160 },
			k = { 112, 86, 138 },
			u = { 126, 88, 70 },
			U = { 170, 124, 96 },
			V = { 92, 62, 56 },
			r = { 196, 72, 92 },
			R = { 244, 128, 140 },
			y = { 244, 200, 110 },
			Y = { 196, 144, 72 },
			e = { 255, 246, 220 },
		},
	},
}

-- Pixel canvas helpers ---------------------------------------------------------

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

local function getPx(canvas, x, y)
	if x < 0 or x >= canvas.w or y < 0 or y >= canvas.h then
		return "."
	end
	return string.sub(canvas.rows[y + 1], x + 1, x + 1)
end

local function fill(canvas, x0, y0, x1, y1, ch)
	for y = y0, y1 do
		for x = x0, x1 do
			setPx(canvas, x, y, ch)
		end
	end
end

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

-- Deterministic per-pixel noise so tiles look varied but never change between runs.
local function hash2(x, y)
	local n = (x * 374761393 + y * 668265263) % 2147483647
	n = (n * 1274126177) % 2147483647
	return math.floor(n / 7)
end

local function canvasToTexture(canvas, colorMap)
	local width, height = canvas.w, canvas.h
	local buf = buffer.create(width * height * 4)
	for y = 0, height - 1 do
		local row = canvas.rows[y + 1]
		for x = 0, width - 1 do
			local ch = string.sub(row, x + 1, x + 1)
			if ch ~= "." then
				local col = (colorMap and colorMap[ch]) or PALETTE[ch] or PALETTE.o
				local i = (y * width + x) * 4
				buffer.writeu8(buf, i, col[1])
				buffer.writeu8(buf, i + 1, col[2])
				buffer.writeu8(buf, i + 2, col[3])
				buffer.writeu8(buf, i + 3, 255)
			end
		end
	end
	return { width = width, height = height, buffer = buf }
end

-- Floors -----------------------------------------------------------------------

local function paintMedallion(c)
	local cx, cy = (c.w - 1) / 2, (c.h - 1) / 2
	local radius = math.min(c.w, c.h) * 0.33
	for y = 0, c.h - 1 do
		for x = 0, c.w - 1 do
			local dx, dy = x - cx, y - cy
			local d = math.sqrt(dx * dx + dy * dy)
			if d <= radius then
				local ang = math.atan2(dy, dx)
				local star = 0.5 + 0.5 * math.cos(ang * 4) -- 8-point compass star
				local edge = radius - 5
				local ch
				if d >= radius - 1.5 then
					ch = "m"
				elseif d >= radius - 4 then
					ch = "C"
				elseif d <= 2.5 then
					ch = "a"
				elseif d <= 4.5 then
					ch = "A"
				else
					local u = d / edge
					if u < 0.30 + 0.44 * star then
						ch = "a"
					elseif u < 0.42 + 0.44 * star then
						ch = "A"
					elseif u < 0.62 + 0.38 * star then
						ch = "x"
					elseif u < 0.70 + 0.40 * star then
						ch = "X"
					end
				end
				if ch then
					setPx(c, x, y, ch)
				end
			end
		end
	end
end

-- Builds a full pixel-art floor texture for a floor surface (w x h art pixels).
function PixelWorldArt.buildFloorTexture(kind, w, h, withMedallion)
	local style = FLOOR_STYLES[kind] or FLOOR_STYLES.Plaza
	local colors = style.colors
	local c = newCanvas(w, h)
	local tile = style.tile
	for y = 0, h - 1 do
		local row = math.floor(y / tile)
		local xoff = style.bond and ((row % 2) * math.floor(tile / 2)) or 0
		for x = 0, w - 1 do
			local tx = x + xoff
			local col = math.floor(tx / tile)
			local lx = tx % tile
			local ly = y % tile
			local ch
			if ly == 0 or lx == 0 then
				ch = "m"
			elseif style.bond then
				local n = hash2(col, row)
				if lx == 1 or ly == 1 then
					ch = "l"
				elseif lx == tile - 1 or ly == tile - 1 then
					ch = "s"
				else
					local r = n % 9
					ch = (r == 0) and "s" or ((r <= 3) and "l" or "b")
				end
			else
				local parity = (col + row) % 2
				if lx == 1 or ly == 1 then
					ch = (parity == 0) and "l" or "b"
				elseif lx >= tile - 2 or ly >= tile - 2 then
					ch = "s"
				else
					ch = (parity == 0) and "b" or "l"
				end
			end
			setPx(c, x, y, ch)
		end
	end
	-- Border trim around the floor piece.
	local band = 5
	for y = 0, h - 1 do
		for x = 0, w - 1 do
			local edge = math.min(x, y, w - 1 - x, h - 1 - y)
			if edge == 0 then
				setPx(c, x, y, "k")
			elseif edge < band - 1 then
				setPx(c, x, y, "c")
			elseif edge == band - 1 then
				setPx(c, x, y, "C")
			end
		end
	end
	if withMedallion then
		paintMedallion(c)
	end
	return canvasToTexture(c, colors)
end

-- Walls ------------------------------------------------------------------------

local function drawBanner(c, x0, y0)
	-- Rod.
	fill(c, x0, y0, x0 + 15, y0, "Y")
	fill(c, x0 + 1, y0 + 1, x0 + 14, y0 + 1, "y")
	-- Cloth with a pointed bottom.
	for y = 0, 27 do
		local inset = 0
		if y >= 24 then
			inset = math.floor((y - 23) / 2) + 1
		end
		for x = inset, 15 - inset do
			local ch = "r"
			if x == inset or x == 15 - inset then
				ch = "R"
			elseif y % 6 == 2 then
				ch = "R"
			end
			setPx(c, x0 + x, y0 + 2 + y, ch)
		end
	end
	-- Gold emblem diamond.
	local mx, my = x0 + 7, y0 + 13
	for dy = -3, 3 do
		for dx = -3, 3 do
			if math.abs(dx) + math.abs(dy) <= 3 then
				setPx(c, mx + dx, my + dy, (math.abs(dx) + math.abs(dy) <= 1) and "e" or "y")
			end
		end
	end
end

-- Builds a full pixel-art wall-face texture (w x h art pixels). The texture includes
-- the wall cap, the brick/plaster body and the base trim, in one editable image.
function PixelWorldArt.buildWallTexture(kind, w, h, withBanner)
	local style = WALL_STYLES[kind] or WALL_STYLES.Plaza
	local colors = style.colors
	local c = newCanvas(w, h)
	local capH = math.min(6, math.max(3, math.floor(h * 0.14)))
	local trimH = math.min(8, math.max(3, math.floor(h * 0.12)))

	-- Top cap (roof edge).
	for y = 0, capH - 1 do
		for x = 0, w - 1 do
			local slab = math.floor(x / 20)
			local joint = (x % 20) == 0
			local ch
			if y == 0 or y == capH - 1 then
				ch = "C"
			elseif joint then
				ch = "k"
			else
				ch = ((hash2(slab, y) % 5) == 0) and "C" or "c"
			end
			setPx(c, x, y, ch)
		end
	end
	-- Cap shadow line.
	for x = 0, w - 1 do
		setPx(c, x, capH, "k")
	end

	local bodyTop = capH + 1
	local bodyBottom = h - 1 - trimH

	if style.brick then
		local brickW, brickH = 20, 8
		for y = bodyTop, bodyBottom do
			local by = y - bodyTop
			local row = math.floor(by / brickH)
			local xoff = (row % 2) * math.floor(brickW / 2)
			local ly = by % brickH
			for x = 0, w - 1 do
				local tx = x + xoff
				local col = math.floor(tx / brickW)
				local lx = tx % brickW
				local ch
				if ly == 0 or lx == 0 then
					ch = "m"
				elseif ly == 1 then
					ch = "l"
				elseif ly == brickH - 1 or lx == brickW - 1 then
					ch = "s"
				else
					local r = hash2(col, row) % 11
					ch = (r == 0) and "s" or "b"
				end
				setPx(c, x, y, ch)
			end
		end
	else
		local panel = style.panel
		for y = bodyTop, bodyBottom do
			for x = 0, w - 1 do
				local ch
				if (x % panel) == 0 then
					ch = "s"
				elseif y == bodyTop then
					ch = "l"
				elseif (hash2(math.floor(x / panel), math.floor(y / 8)) % 13) == 0 then
					ch = "l"
				else
					ch = "b"
				end
				setPx(c, x, y, ch)
			end
		end
		-- Decorative inlay line under the cap.
		for x = 0, w - 1 do
			setPx(c, x, bodyTop + 2, "s")
		end
	end

	-- Base trim / wainscot.
	local trimTop = h - trimH
	for x = 0, w - 1 do
		setPx(c, x, trimTop, "k")
		setPx(c, x, trimTop + 1, "U")
		for y = trimTop + 2, h - 1 do
			local ch
			if style.brick then
				ch = (y == h - 1) and "V" or "u"
			else
				local plank = math.floor(x / 8)
				if (x % 8) == 0 then
					ch = "V"
				elseif (hash2(plank, y) % 7) == 0 then
					ch = "U"
				else
					ch = "u"
				end
			end
			setPx(c, x, y, ch)
		end
	end

	if withBanner and w >= 46 and h >= 36 then
		drawBanner(c, math.floor((w - 16) / 2), capH + 3)
	end

	return canvasToTexture(c, colors)
end

-- Builds the top surface of a wall (the stone cap seen from above).
function PixelWorldArt.buildCapTexture(kind, w, d)
	local style = WALL_STYLES[kind] or WALL_STYLES.Plaza
	local colors = style.colors
	local c = newCanvas(w, d)
	for y = 0, d - 1 do
		for x = 0, w - 1 do
			local slab = math.floor(x / 20)
			local ch
			if y == 0 or y == d - 1 or x == 0 or x == w - 1 then
				ch = "C"
			elseif (x % 20) == 0 or (d > 8 and y == math.floor(d / 2)) then
				ch = "k"
			else
				ch = ((hash2(slab, y) % 6) == 0) and "C" or "c"
			end
			setPx(c, x, y, ch)
		end
	end
	return canvasToTexture(c, colors)
end

-- Prop sprites ----------------------------------------------------------------

local function ellipse(c, cx, cy, rx, ry, ch)
	for y = 0, c.h - 1 do
		for x = 0, c.w - 1 do
			local dx = (x - cx) / rx
			local dy = (y - cy) / ry
			if dx * dx + dy * dy <= 1 then
				setPx(c, x, y, ch)
			end
		end
	end
end

local function drawFountain()
	local c = newCanvas(40, 36)
	-- Lower basin.
	ellipse(c, 19.5, 28, 18, 7, "S")
	ellipse(c, 19.5, 27, 16.5, 5.5, "s")
	ellipse(c, 19.5, 27.5, 14, 4.2, "w")
	ellipse(c, 16.5, 26.5, 5, 1.8, "W")
	fill(c, 22, 27, 26, 28, "W")
	-- Stem.
	fill(c, 16, 13, 23, 24, "s")
	fill(c, 16, 13, 16, 24, "S")
	fill(c, 20, 14, 23, 24, "s")
	fill(c, 14, 24, 25, 25, "S")
	-- Top bowl.
	ellipse(c, 19.5, 10, 12, 4.5, "S")
	ellipse(c, 19.5, 9, 10.5, 3, "s")
	ellipse(c, 19.5, 9.5, 8.5, 2, "w")
	fill(c, 15, 8, 17, 9, "W")
	-- Spout and droplets.
	fill(c, 18, 1, 21, 7, "s")
	fill(c, 18, 1, 18, 7, "S")
	fill(c, 17, 0, 22, 1, "W")
	for _, drop in ipairs({ { 12, 4 }, { 14, 6 }, { 27, 4 }, { 25, 6 } }) do
		setPx(c, drop[1], drop[2], "W")
		setPx(c, drop[1], drop[2] + 1, "w")
	end
	addOutline(c)
	return c
end

local function drawColumn()
	local c = newCanvas(18, 56)
	-- Capital.
	fill(c, 1, 0, 16, 0, "P")
	fill(c, 0, 1, 17, 2, "s")
	fill(c, 1, 3, 16, 3, "S")
	fill(c, 2, 4, 15, 5, "s")
	-- Fluted shaft.
	for y = 6, 48 do
		for x = 2, 15 do
			local ch
			if (x - 2) % 3 == 0 then
				ch = "S"
			elseif x == 3 then
				ch = "P"
			elseif x == 15 then
				ch = "S"
			else
				ch = "s"
			end
			setPx(c, x, y, ch)
		end
	end
	-- Base.
	fill(c, 1, 49, 16, 49, "S")
	fill(c, 0, 50, 17, 51, "s")
	fill(c, 1, 52, 16, 52, "P")
	fill(c, 1, 53, 16, 54, "s")
	fill(c, 2, 55, 15, 55, "S")
	addOutline(c)
	return c
end

local function drawPlant()
	local c = newCanvas(24, 32)
	-- Pot (wider at the top).
	for y = 21, 31 do
		local inset = math.floor((y - 21) * 0.3)
		fill(c, 4 + inset, y, 19 - inset, y, "p")
		setPx(c, 4 + inset, y, "P")
		if y >= 29 then
			setPx(c, 5 + inset, y, "k")
			setPx(c, 18 - inset, y, "k")
		end
	end
	fill(c, 3, 20, 20, 20, "P")
	fill(c, 4, 21, 19, 21, "p")
	-- Bush.
	local leaves = {
		{ 12, 10, 7 },
		{ 6, 14, 5 },
		{ 17, 14, 5 },
		{ 9, 6, 4 },
		{ 15, 6, 4 },
		{ 12, 16, 4 },
	}
	for _, leaf in ipairs(leaves) do
		ellipse(c, leaf[1], leaf[2], leaf[3], leaf[3], "g")
	end
	for y = 2, 19 do
		for x = 1, 22 do
			if getPx(c, x, y) == "g" then
				local n = hash2(x, y) % 9
				if n == 0 then
					setPx(c, x, y, "G")
				elseif n <= 2 and y > 12 then
					setPx(c, x, y, "D")
				end
			end
		end
	end
	fill(c, 8, 5, 9, 5, "G")
	fill(c, 14, 8, 15, 8, "G")
	addOutline(c)
	return c
end

local function drawLantern()
	local c = newCanvas(12, 36)
	-- Post and foot.
	fill(c, 5, 20, 6, 33, "k")
	fill(c, 5, 20, 5, 33, "b")
	fill(c, 3, 34, 8, 35, "k")
	fill(c, 3, 34, 8, 34, "b")
	-- Arm.
	fill(c, 2, 3, 9, 3, "k")
	fill(c, 2, 4, 9, 4, "b")
	fill(c, 5, 1, 6, 2, "y")
	-- Lamp box.
	fill(c, 2, 5, 9, 15, "k")
	fill(c, 3, 6, 8, 14, "l")
	fill(c, 4, 7, 7, 13, "l")
	fill(c, 5, 9, 6, 11, "y")
	setPx(c, 3, 6, "y")
	setPx(c, 8, 6, "y")
	fill(c, 3, 15, 8, 15, "k")
	addOutline(c)
	return c
end

local function drawBench()
	local c = newCanvas(40, 22)
	-- Backrest.
	fill(c, 3, 0, 36, 0, "B")
	fill(c, 3, 1, 36, 2, "b")
	fill(c, 3, 3, 36, 3, "k")
	fill(c, 3, 4, 36, 5, "B")
	fill(c, 3, 6, 36, 6, "b")
	fill(c, 3, 7, 36, 8, "b")
	-- Posts.
	fill(c, 3, 0, 5, 12, "k")
	fill(c, 34, 0, 36, 12, "k")
	-- Seat.
	fill(c, 1, 9, 38, 9, "B")
	fill(c, 0, 10, 39, 12, "b")
	fill(c, 1, 13, 38, 13, "k")
	fill(c, 4, 10, 35, 10, "B")
	-- Legs.
	fill(c, 3, 14, 5, 21, "k")
	fill(c, 34, 14, 36, 21, "k")
	fill(c, 3, 14, 4, 21, "b")
	fill(c, 34, 14, 35, 21, "b")
	addOutline(c)
	return c
end

local function drawBannerSprite()
	local c = newCanvas(16, 36)
	drawBanner(c, 0, 1)
	fill(c, 0, 0, 15, 0, "Y")
	fill(c, 1, 1, 14, 1, "y")
	addOutline(c)
	return c
end

local PROP_DRAWERS = {
	Fountain = drawFountain,
	Column = drawColumn,
	Plant = drawPlant,
	Lantern = drawLantern,
	Bench = drawBench,
	Banner = drawBannerSprite,
}

local function blit(target, x0, y0, sprite)
	for y = 0, sprite.h - 1 do
		local row = sprite.rows[y + 1]
		for x = 0, sprite.w - 1 do
			local ch = string.sub(row, x + 1, x + 1)
			if ch ~= "." then
				setPx(target, x0 + x, y0 + y, ch)
			end
		end
	end
end

-- Builds the prop sprite sheet (Fountain, Column, Plant, Lantern, Bench, Banner).
function PixelWorldArt.buildPropsAtlas()
	local atlas = newCanvas(PixelWorldArt.PROPS_ATLAS_W, PixelWorldArt.PROPS_ATLAS_H)
	for name, rect in pairs(PixelWorldArt.PROP_RECTS) do
		local drawer = PROP_DRAWERS[name]
		if drawer then
			local sprite = drawer()
			blit(atlas, rect.offset.X, rect.offset.Y, sprite)
		end
	end
	return canvasToTexture(atlas, PALETTE)
end

return PixelWorldArt
