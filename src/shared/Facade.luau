--!strict
-- A small "shape grammar" for the outsides of houses. A wall is split into bands (base, floors,
-- cornice) and into bays; each bay is a symbol (corner, window, door, blank) and each symbol is
-- replaced by boxes in the city's own style. Numbers and tables only, so it runs outside Roblox.
--
-- House coordinates: -z faces the street and the outside of the front wall is at z = 14.
-- Nothing may cross the door, the name plate or the window glass.

export type Style = "rust" | "maple" | "neon" | "gold"
export type Kind = "client" | "refuser" | "pawn"

export type Spec = {
	half: number, -- half the width
	height: number, -- the walls
	depth: number,
	kind: Kind,
	index: number, -- 1, 2, 3... picks colours and which windows are lit
}

export type Colour = { r: number, g: number, b: number } -- 0 to 255

export type Box = {
	name: string,
	x0: number,
	x1: number,
	y0: number,
	y1: number,
	z0: number,
	z1: number,
	color: Colour,
	material: string, -- the name of an Enum.Material
	glow: boolean?, -- a window with a light on behind it
}

local Facade = {}

Facade.MAX_BOXES = 22 -- on the front
Facade.MAX_SIDE_BOXES = 7 -- on both side walls together
Facade.FRONT_Z = 14

-- What must stay clear on the front wall, as seen from the street.
local KEEP = {
	{ x0 = -6.5, x1 = -1.5, y0 = 0, y1 = 8 }, -- door
	{ x0 = -7, x1 = -1, y0 = 8.4, y1 = 9.6 }, -- name plate
	{ x0 = 0.5, x1 = 6.5, y0 = 3, y1 = 7 }, -- front glass
}

local function rgb(r: number, g: number, b: number): Colour
	return { r = r, g = g, b = b }
end

local function pick<T>(list: { T }, i: number): T
	return list[(i - 1) % #list + 1]
end

-- True if the box would cover the door, the plate or either pane of glass.
function Facade.blocked(box: Box, half: number): boolean
	if box.z0 < Facade.FRONT_Z + 0.9 then
		for _, keep in KEEP do
			if box.x0 < keep.x1 and box.x1 > keep.x0 and box.y0 < keep.y1 and box.y1 > keep.y0 then
				return true
			end
		end
	end
	-- The side glass, on the right-hand wall.
	return box.x1 > half - 1 and box.z0 < 22 and box.z1 > 16 and box.y0 < 7 and box.y1 > 3
end

type Wall = {
	spec: Spec,
	boxes: { Box },
	most: number,
}

local function add(
	wall: Wall,
	name: string,
	x0: number,
	x1: number,
	y0: number,
	y1: number,
	z0: number,
	z1: number,
	color: Colour,
	material: string,
	glow: boolean?
)
	if x1 - x0 < 0.05 or y1 - y0 < 0.05 then
		return
	end
	local box: Box = {
		name = name,
		x0 = x0,
		x1 = x1,
		y0 = y0,
		y1 = y1,
		z0 = z0,
		z1 = z1,
		color = color,
		material = material,
		glow = glow,
	}
	if #wall.boxes < wall.most and not Facade.blocked(box, wall.spec.half) then
		table.insert(wall.boxes, box)
	end
end

-- The split ------------------------------------------------------------------------

type Bay = { x0: number, x1: number }

type Window = {
	x0: number,
	x1: number,
	y0: number,
	y1: number,
	slot: number, -- 1 and 2 are downstairs, 3 to 6 upstairs
}

-- The two plain bays beside the door and the front glass (with its shutters).
local function sideBays(half: number): { Bay }
	return { { x0 = -half + 1, x1 = -8 }, { x0 = 8.2, x1 = half - 1 } }
end

-- Where this house's own windows go: one in each side bay, and a row upstairs if it is tall.
local function windows(spec: Spec): { Window }
	local list: { Window } = {}
	if spec.kind == "pawn" then
		return list
	end
	local centres: { number } = {}
	for slot, bay in sideBays(spec.half) do
		local width = math.min(bay.x1 - bay.x0 - 0.4, 3.2)
		local mid = (bay.x0 + bay.x1) / 2
		table.insert(centres, mid)
		if width >= 1.2 then
			table.insert(list, { x0 = mid - width / 2, x1 = mid + width / 2, y0 = 3.3, y1 = 6.8, slot = slot })
		end
	end
	if spec.height >= 14 then
		local top = math.min(spec.height - 2.2, 13.8)
		for n, mid in { centres[1], -4, 3.5, centres[2] } do
			table.insert(list, { x0 = mid - 1.3, x1 = mid + 1.3, y0 = 10.6, y1 = top, slot = n + 2 })
		end
	end
	return list
end

local function lit(spec: Spec, slot: number): boolean
	return (spec.index + slot) % 3 ~= 0
end

local function pane(wall: Wall, w: Window, warm: Colour, dark: Colour, z0: number)
	local on = lit(wall.spec, w.slot)
	add(wall, "Window", w.x0, w.x1, w.y0, w.y1, z0, 14, if on then warm else dark, "Glass", if on then true else nil)
end

-- Rustwood: boards, a drainpipe, odd bricks and a broken shutter ------------------

local function rust(wall: Wall)
	local spec = wall.spec
	local half, h = spec.half, spec.height
	local own = windows(spec)
	for _, w in own do
		pane(wall, w, rgb(240, 196, 120), rgb(105, 130, 150), 13.82)
	end
	-- A shutter that lost a hinge: half of it has slipped down.
	local first = own[1]
	if first then
		local paint = pick({ rgb(120, 150, 140), rgb(175, 110, 85), rgb(140, 150, 105) }, spec.index)
		add(wall, "Shutter", first.x0 - 0.7, first.x0 - 0.05, first.y0, first.y1, 13.72, 13.9, paint, "WoodPlanks")
		add(wall, "BrokenShutter", first.x1 + 0.05, first.x1 + 0.6, first.y0 - 1.1, first.y0 + 1, 13.7, 13.86, paint, "WoodPlanks")
	end
	-- A drainpipe down the right-hand corner.
	add(wall, "Drainpipe", half - 0.75, half - 0.4, 0, h - 0.4, 13.5, 13.85, rgb(105, 100, 95), "CorrodedMetal")
	add(wall, "DrainHead", half - 1, half - 0.15, h - 0.9, h - 0.3, 13.4, 13.95, rgb(120, 95, 80), "CorrodedMetal")
	-- Odd bricks poking out at the corners.
	local reds = { rgb(175, 105, 85), rgb(155, 120, 100), rgb(190, 130, 95) }
	for n, spot in { { -half - 0.1, 1.2 }, { -half - 0.1, 5.6 }, { half - 1.2, 2.6 }, { half - 1.2, 7.8 } } do
		add(wall, "OddBrick", spot[1], spot[1] + 1.3, spot[2], spot[2] + 0.6, 13.76, 14.2, pick(reds, spec.index + n), "Brick")
	end
	-- Board strips nailed on where the wall gave up.
	local woods = { rgb(165, 130, 95), rgb(140, 112, 84), rgb(178, 150, 112) }
	if spec.kind == "pawn" then
		for n, x in { -half + 1.4, half - 1.7 } do
			add(wall, "Board", x, x + 0.3, 0.4, h - 1.5, 13.88, 14, pick(woods, n), "WoodPlanks")
		end
		return
	end
	local n = 0
	for _, bay in sideBays(half) do
		for i = 0, 2 do
			n += 1
			local x = bay.x0 + (bay.x1 - bay.x0 - 0.3) * i / 2
			local top = h - 0.6 - ((spec.index + n) % 3) * 0.7
			add(wall, "Board", x, x + 0.3, 0.2 + (n % 2) * 0.4, top, 13.9, 14, pick(woods, n + spec.index), "WoodPlanks")
		end
	end
end

-- Maple Heights: white corner boards, a stone plinth, window bars and a gutter ----

local function maple(wall: Wall)
	local spec = wall.spec
	local half, h = spec.half, spec.height
	local white = rgb(248, 246, 238)
	for _, x in { -half - 0.15, half - 0.55 } do
		add(wall, "CornerBoard", x, x + 0.7, 0, h - 0.45, 13.72, 14.25, white, "WoodPlanks")
	end
	local stone = rgb(185, 180, 170)
	add(wall, "Plinth", -half, -6.6, 0, 1.1, 13.66, 14, stone, "Slate")
	add(wall, "Plinth", -1.4, half, 0, 1.1, 13.66, 14, stone, "Slate")
	add(wall, "Gutter", -half - 0.3, half + 0.3, math.max(h - 0.45, 9.62), h - 0.05, 13.35, 13.75, rgb(175, 180, 188), "Metal")
	add(wall, "DownPipe", half - 0.95, half - 0.7, 1.1, h - 0.45, 13.55, 13.8, rgb(175, 180, 188), "Metal")
	for _, w in windows(spec) do
		pane(wall, w, rgb(255, 226, 160), rgb(160, 205, 235), 13.84)
		local mid, level = (w.x0 + w.x1) / 2, (w.y0 + w.y1) / 2
		add(wall, "WindowBar", mid - 0.09, mid + 0.09, w.y0, w.y1, 13.74, 13.84, white, "SmoothPlastic")
		add(wall, "WindowBar", w.x0, w.x1, level - 0.09, level + 0.09, 13.76, 13.84, white, "SmoothPlastic")
		add(wall, "WindowSill", w.x0 - 0.25, w.x1 + 0.25, w.y0 - 0.35, w.y0, 13.55, 14, white, "WoodPlanks")
	end
end

-- Neon Bay: upright light fins and panel lines -------------------------------------

local NEONS = { rgb(255, 70, 180), rgb(60, 230, 255), rgb(170, 100, 255), rgb(255, 210, 60) }

local function neon(wall: Wall)
	local spec = wall.spec
	local half, h = spec.half, spec.height
	local seam = rgb(95, 90, 120)
	for _, w in windows(spec) do
		pane(wall, w, rgb(255, 214, 140), rgb(90, 130, 175), 13.84)
	end
	local n = 0
	for _, bay in sideBays(half) do
		for _, x in { bay.x0 - 0.3, bay.x1 } do
			n += 1
			add(wall, "Fin", x, x + 0.25, 1.4, h - 0.6 - (n % 2) * 1.2, 13.35, 14, pick(NEONS, spec.index + n), "Neon")
		end
	end
	add(wall, "PanelLine", -half, -7.2, 7.7, 7.85, 13.9, 14, seam, "Metal")
	add(wall, "PanelLine", 8, half, 7.7, 7.85, 13.9, 14, seam, "Metal")
	add(wall, "PanelLine", -half, half, 9.75, 9.9, 13.9, 14, seam, "Metal")
	add(wall, "PanelLine", -half, -7.2, 1.1, 1.25, 13.9, 14, seam, "Metal")
	add(wall, "PanelLine", 8, half, 1.1, 1.25, 13.9, 14, seam, "Metal")
end

-- Goldcrest: quoins, dentils and keystones -----------------------------------------

local function gold(wall: Wall)
	local spec = wall.spec
	local half, h = spec.half, spec.height
	local stone, trim = rgb(246, 241, 230), rgb(232, 190, 70)
	local own = windows(spec)
	for _, w in own do
		pane(wall, w, rgb(255, 208, 125), rgb(120, 150, 195), 13.82)
	end
	-- Keystones over the door, the front window and the two downstairs windows.
	add(wall, "Keystone", -4.55, -3.45, 8, 8.4, 13.55, 14, trim, "Foil")
	add(wall, "Keystone", 2.9, 4.1, 7.5, 8.3, 13.55, 14, stone, "Marble")
	for _, w in own do
		if w.slot <= 2 then
			local mid = (w.x0 + w.x1) / 2
			add(wall, "Keystone", mid - 0.45, mid + 0.45, w.y1, w.y1 + 0.75, 13.58, 14, stone, "Marble")
		end
	end
	-- Quoins: corner stones, long and short in turn.
	for i = 0, 2 do
		local wide = if i % 2 == 0 then 1.7 else 1.1
		local y = 0.3 + i * (h - 2.6) / 3
		add(wall, "Quoin", -half - 0.15, -half + wide, y, y + 1.5, 13.68, 14.25, stone, "Limestone")
		add(wall, "Quoin", half - wide, half + 0.15, y, y + 1.5, 13.68, 14.25, stone, "Limestone")
	end
	-- A row of little teeth under the front of the marble beam.
	for i = 1, 6 do
		local x = -half + i * (half * 2) / 7
		add(wall, "Dentil", x - 0.4, x + 0.4, h - 1.2, h - 0.7, 11.65, 12.2, stone, "Marble")
	end
end

local RULES: { [Style]: (wall: Wall) -> () } = { rust = rust, maple = maple, neon = neon, gold = gold }

function Facade.build(style: Style, spec: Spec): { Box }
	local wall: Wall = { spec = spec, boxes = {}, most = Facade.MAX_BOXES }
	RULES[style](wall)
	return wall.boxes
end

-- The side walls --------------------------------------------------------------------
-- HouseFronts already puts one window in the middle of the left-hand wall. The right-hand wall
-- faces the car, so there everything stays behind the real window (z over 24) or lies flat.

-- A box on a side wall, sticking out from `from` to `to` studs (negative is inside the wall).
local function onSide(wall: Wall, name: string, right: boolean, from: number, to: number, y0: number, y1: number, z0: number, z1: number, color: Colour, material: string, glow: boolean?)
	local half = wall.spec.half
	if right then
		add(wall, name, half + from, half + to, y0, y1, z0, z1, color, material, glow)
	else
		add(wall, name, -half - to, -half - from, y0, y1, z0, z1, color, material, glow)
	end
end

local SIDES: { [Style]: (wall: Wall, back: number, mid: number) -> () } = {
	-- Boarded up, patched and dripping.
	rust = function(wall, back, mid)
		local i = wall.spec.index
		local wood = pick({ rgb(165, 130, 95), rgb(140, 112, 84), rgb(178, 150, 112) }, i)
		onSide(wall, "SideSill", false, -0.05, 0.45, 2.75, 3.15, mid - 3.3, mid + 3.3, wood, "WoodPlanks")
		onSide(wall, "SideBoard", false, 0.18, 0.32, 4.5, 5.2, mid - 3.6, mid + 3.4, wood, "WoodPlanks")
		onSide(wall, "SidePipe", false, -0.05, 0.4, 0, wall.spec.height - 0.3, back - 1.7, back - 1.25, rgb(115, 95, 80), "CorrodedMetal")
		onSide(wall, "SidePatch", false, -0.05, 0.1, 1 + i % 2, 3.4 + i % 2, 15.2, 18.4, rgb(140, 122, 110), "Cobblestone")
		onSide(wall, "SideWindow", true, -0.05, 0.12, 3.4, 6.6, 25, 29, rgb(105, 130, 150), "Glass")
		onSide(wall, "SideBoard", true, 0.1, 0.24, 4.7, 5.4, 24.6, 29.4, wood, "WoodPlanks")
		onSide(wall, "AirBox", true, -0.05, 1, 6.2, 7.7, 30.2, 32.4, rgb(190, 188, 180), "Metal")
	end,
	-- White bars, a flower box or ivy, and a second window.
	maple = function(wall, back, mid)
		local white = rgb(248, 246, 238)
		onSide(wall, "WindowBar", false, 0.1, 0.28, 3.25, 6.75, mid - 0.1, mid + 0.1, white, "SmoothPlastic")
		onSide(wall, "WindowBar", false, 0.1, 0.26, 4.9, 5.1, mid - 2.95, mid + 2.95, white, "SmoothPlastic")
		if wall.spec.index % 2 == 1 then
			local petals = pick({ rgb(240, 90, 110), rgb(255, 205, 70), rgb(190, 120, 230) }, wall.spec.index)
			onSide(wall, "WindowBox", false, -0.05, 0.9, 2.1, 2.8, mid - 3, mid + 3, rgb(150, 105, 75), "WoodPlanks")
			onSide(wall, "WindowFlowers", false, 0.15, 0.8, 2.8, 3.5, mid - 2.7, mid + 2.7, petals, "LeafyGrass")
		else
			local ivy = rgb(70, 135, 75)
			onSide(wall, "Ivy", false, -0.05, 0.3, 0, wall.spec.height * 0.8, back - 2.9, back - 0.5, ivy, "LeafyGrass")
			onSide(wall, "Ivy", false, -0.05, 0.22, 0, wall.spec.height * 0.45, back - 4.6, back - 2.9, ivy, "LeafyGrass")
		end
		onSide(wall, "SideFrame", true, -0.05, 0.12, 3.05, 6.95, 25.1, 30.3, white, "WoodPlanks")
		onSide(wall, "SideWindow", true, 0.05, 0.2, 3.4, 6.6, 25.5, 29.9, rgb(255, 226, 160), "Glass", true)
		onSide(wall, "WindowBar", true, 0.15, 0.3, 3.45, 6.55, 27.6, 27.8, white, "SmoothPlastic")
	end,
	-- Light strips, a panel line, a lit window and the machine that keeps it all cool.
	neon = function(wall, back, mid)
		local i = wall.spec.index
		onSide(wall, "SideGlow", false, -0.05, 0.3, 2.6, 2.85, mid - 3.4, mid + 3.4, pick(NEONS, i), "Neon")
		onSide(wall, "SideGlow", false, -0.05, 0.3, 7.15, 7.4, mid - 3.4, mid + 3.4, pick(NEONS, i), "Neon")
		onSide(wall, "SideFin", false, -0.05, 0.4, 1, wall.spec.height - 0.8, back - 1.3, back - 1, pick(NEONS, i + 1), "Neon")
		onSide(wall, "PanelLine", false, -0.05, 0.1, 9, 9.15, 14.4, back - 1.4, rgb(95, 90, 120), "Metal")
		onSide(wall, "SideWindow", true, -0.05, 0.15, 3.6, 6.4, 25, 29, rgb(255, 214, 140), "Glass", true)
		onSide(wall, "SideGlow", true, -0.05, 0.3, 3.1, 3.35, 24.7, 29.3, pick(NEONS, i + 2), "Neon")
		onSide(wall, "AirBox", true, -0.05, 1, 6.8, 8.4, 30.6, 33, rgb(150, 150, 175), "Metal")
	end,
	-- A stone band and foot, windows upstairs and a framed one below.
	gold = function(wall, back, mid)
		local stone, trim = rgb(246, 241, 230), rgb(232, 190, 70)
		for _, right in { false, true } do
			onSide(wall, "StoneBand", right, -0.05, 0.25, 8.3, 8.95, 14.3, back - 0.1, stone, "Limestone")
		end
		onSide(wall, "StoneFoot", false, -0.05, 0.25, 0, 1.2, 14.3, back - 0.1, stone, "Limestone")
		if wall.spec.height >= 14 then
			for n, z in { mid - 6, mid + 6 } do
				onSide(wall, "SideWindow", false, -0.05, 0.15, 10.6, 13.4, z - 1.4, z + 1.4, rgb(255, 208, 125), "Glass", if n == wall.spec.index % 2 + 1 then true else nil)
			end
		end
		onSide(wall, "SideFrame", true, -0.05, 0.12, 2.9, 7.1, 25, 30.4, trim, "Foil")
		onSide(wall, "SideWindow", true, 0.05, 0.2, 3.3, 6.7, 25.4, 30, rgb(255, 208, 125), "Glass", true)
	end,
}

function Facade.sides(style: Style, spec: Spec): { Box }
	local wall: Wall = { spec = spec, boxes = {}, most = Facade.MAX_SIDE_BOXES }
	SIDES[style](wall, Facade.FRONT_Z + spec.depth, Facade.FRONT_Z + spec.depth / 2)
	return wall.boxes
end

return Facade
