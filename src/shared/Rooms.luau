--!strict
-- Furniture for the homes, in house coordinates (the same frame as Facade.luau). The look is
-- cartoon: chunky shapes in smooth, clear colours.
-- -z faces the street, the floor top is at y 0.2, and the room runs from z 15 to the back wall.
-- First the walls are finished (ceiling, wallpaper, curtains), so no outside paint shows. Then the
-- furniture is placed, most important first, at the nearest spot that keeps clear of the door, the
-- windows, the owner's walking lines and the other things, until the home has its number of parts.
-- Pure: numbers and tables only, so it runs in the plain luau command line.

export type Colour = { r: number, g: number, b: number } -- 0 to 255

-- x0..z1 is the part before turning (its size and centre); rx, ry, rz turn it about its centre,
-- in degrees, like CFrame.Angles. A Cylinder lies along x, a Ball needs three equal sides, and a
-- Wedge has its upright face at +z.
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
	shape: string?, -- "Block" (the default), "Cylinder", "Ball" or "Wedge"
	rx: number?,
	ry: number?,
	rz: number?,
	glow: boolean?, -- a lamp that gets a light and the "CityGlow" tag
}

export type Spec = {
	half: number, -- half the width
	height: number, -- the walls
	depth: number,
	id: string, -- the lot id: picks the owner's things
	index: number, -- 1, 2, 3...
	kind: string?, -- "client" (the default), "refuser" for fewer things, "pawn" for none
}

export type Zone = { x0: number, x1: number, z0: number, z1: number, y0: number, y1: number }
export type Lane = { ax: number, az: number, bx: number, bz: number }
export type Clearance = {
	L: number, -- inside of the left wall
	R: number, -- inside of the right wall
	F: number, -- inside of the front wall
	B: number, -- inside of the back wall
	top: number, -- the height of the walls
	zones: { Zone },
	lanes: { Lane },
}

local Rooms = {}

Rooms.MAX_CLIENT = 28 -- parts in a client's home
Rooms.MAX_MANSION = 40 -- parts in a home 40 studs wide or wider
Rooms.MAX_REFUSER = 12 -- parts in a refuser's home
Rooms.MAX_ALL = 800 -- parts in all homes together
Rooms.MANSION_WIDTH = 40
Rooms.FLOOR = 0.2 -- top of the floor slab
Rooms.PANEL = 0.1 -- thickness of the ceiling and wallpaper panels
Rooms.LANE_RADIUS = 1.6 -- clear floor on each side of a walking line
Rooms.LANE_HEIGHT = 6 -- walking lines only need to be kept clear up to this height

-- The wall finishes. They lie flat on the walls, so the furniture rules do not apply to them.
Rooms.STRUCTURE = table.freeze({ Ceiling = true, Wallpaper = true, Curtain = true, CurtainRod = true })

local EPS = 1e-6
local SEARCH = 24 -- how far a piece may move from its best spot (studs)

-- Distance from a point to a segment on the floor.
local function pointSegment(px: number, pz: number, lane: Lane): number
	local dx, dz = lane.bx - lane.ax, lane.bz - lane.az
	local len2 = dx * dx + dz * dz
	local t = 0
	if len2 > 0 then
		t = math.clamp(((px - lane.ax) * dx + (pz - lane.az) * dz) / len2, 0, 1)
	end
	local qx, qz = lane.ax + dx * t, lane.az + dz * t
	return math.sqrt((px - qx) ^ 2 + (pz - qz) ^ 2)
end

-- Distance from a point to a rectangle on the floor (0 when inside).
local function pointRect(px: number, pz: number, x0: number, x1: number, z0: number, z1: number): number
	local dx = math.max(x0 - px, 0, px - x1)
	local dz = math.max(z0 - pz, 0, pz - z1)
	return math.sqrt(dx * dx + dz * dz)
end

local function side(ax: number, az: number, bx: number, bz: number, px: number, pz: number): number
	return (bx - ax) * (pz - az) - (bz - az) * (px - ax)
end

-- True when a floor segment properly crosses the walking line.
local function crosses(lane: Lane, ax: number, az: number, bx: number, bz: number): boolean
	local d1 = side(lane.ax, lane.az, lane.bx, lane.bz, ax, az)
	local d2 = side(lane.ax, lane.az, lane.bx, lane.bz, bx, bz)
	local d3 = side(ax, az, bx, bz, lane.ax, lane.az)
	local d4 = side(ax, az, bx, bz, lane.bx, lane.bz)
	return d1 * d2 < 0 and d3 * d4 < 0
end

-- Shortest distance between a floor rectangle and a walking line (0 when they touch).
local function rectLaneDistance(x0: number, x1: number, z0: number, z1: number, lane: Lane): number
	if pointRect(lane.ax, lane.az, x0, x1, z0, z1) == 0 or pointRect(lane.bx, lane.bz, x0, x1, z0, z1) == 0 then
		return 0
	end
	local corners = { { x0, z0 }, { x1, z0 }, { x1, z1 }, { x0, z1 } }
	for i = 1, 4 do
		local a, b = corners[i], corners[i % 4 + 1]
		if crosses(lane, a[1], a[2], b[1], b[2]) then
			return 0
		end
	end
	local best = math.min(pointRect(lane.ax, lane.az, x0, x1, z0, z1), pointRect(lane.bx, lane.bz, x0, x1, z0, z1))
	for _, c in corners do
		best = math.min(best, pointSegment(c[1], c[2], lane))
	end
	return best
end

-- The room, the spots that must stay clear, and the walking lines of the owner.
function Rooms.clearance(half: number, height: number, depth: number, id: string): Clearance
	local back = 14 + depth -- outside of the back wall
	local zones: { Zone } = {
		{ x0 = -7, x1 = -1, z0 = 15, z1 = 18.5, y0 = 0, y1 = 9 }, -- the door and how it swings
		{ x0 = 0.5, x1 = 6.5, z0 = 15, z1 = 18, y0 = 0, y1 = 9 }, -- front glass
		{ x0 = half - 3.5, x1 = half, z0 = 15.5, z1 = 22.5, y0 = 0, y1 = 9 }, -- side window
		{ x0 = -7, x1 = -3, z0 = back - 6, z1 = back - 2, y0 = 0, y1 = 9 }, -- the pedestal
	}
	if id == "victor" then
		table.insert(zones, { x0 = 5.5, x1 = 10.5, z0 = back - 2.2, z1 = back, y0 = 3, y1 = 9.5 }) -- painting
		table.insert(zones, { x0 = half - 4.6, x1 = half - 1.4, z0 = back - 4.6, z1 = back - 1.4, y0 = 0, y1 = 4.2 }) -- safe
		table.insert(zones, { x0 = -half + 0.8, x1 = -half + 3.6, z0 = 26.5, z1 = 33.5, y0 = 2.5, y1 = 7.5 }) -- alarm
	end
	local lanes: { Lane } = {
		{ ax = -4, az = 17.5, bx = -2, bz = 21 }, -- from the door to the sofa corner
		{ ax = -4, az = 17.5, bx = half - 3, bz = 19 }, -- from the door to the side window
		{ ax = -4, az = 17.5, bx = 2, bz = back - 4 }, -- from the door towards the back
		{ ax = -4, az = 15.5, bx = -5, bz = back - 4 }, -- from the door to the pedestal
		{ ax = 2, az = back - 4, bx = -5, bz = back - 4 }, -- along the back
	}
	return {
		L = -half + 1,
		R = half - 1,
		F = 15,
		B = back - 1,
		top = height,
		zones = zones,
		lanes = lanes,
	}
end

-- The space a box really fills, after turning: x0, x1, y0, y1, z0, z1.
function Rooms.bounds(box: Box): (number, number, number, number, number, number)
	if not (box.rx or box.ry or box.rz) then
		return box.x0, box.x1, box.y0, box.y1, box.z0, box.z1
	end
	local rx, ry, rz = math.rad(box.rx or 0), math.rad(box.ry or 0), math.rad(box.rz or 0)
	local sx, cx = math.sin(rx), math.cos(rx)
	local sy, cy = math.sin(ry), math.cos(ry)
	local sz, cz = math.sin(rz), math.cos(rz)
	local hx, hy, hz = (box.x1 - box.x0) / 2, (box.y1 - box.y0) / 2, (box.z1 - box.z0) / 2
	local ex = math.abs(cy * cz) * hx + math.abs(cy * sz) * hy + math.abs(sy) * hz
	local ey = math.abs(cx * sz + sx * sy * cz) * hx + math.abs(cx * cz - sx * sy * sz) * hy + math.abs(sx * cy) * hz
	local ez = math.abs(sx * sz - cx * sy * cz) * hx + math.abs(sx * cz + cx * sy * sz) * hy + math.abs(cx * cy) * hz
	local mx, my, mz = (box.x0 + box.x1) / 2, (box.y0 + box.y1) / 2, (box.z0 + box.z1) / 2
	return mx - ex, mx + ex, my - ey, my + ey, mz - ez, mz + ez
end

-- Why a box cannot stand here (a short reason), or nil when it can. The rug is a flat floor
-- covering: nothing collides with it, so the walking lines do not apply to it.
function Rooms.problem(box: Box, clear: Clearance): string?
	local x0, x1, y0, y1, z0, z1 = Rooms.bounds(box)
	if x0 < clear.L - EPS or x1 > clear.R + EPS or z0 < clear.F - EPS or z1 > clear.B + EPS then
		return "outside the room"
	end
	if y0 < Rooms.FLOOR - EPS or y1 > clear.top - Rooms.PANEL + EPS then
		return "outside the room (height)"
	end
	for _, z in clear.zones do
		if x0 < z.x1 - EPS and z.x0 < x1 - EPS and z0 < z.z1 - EPS and z.z0 < z1 - EPS and y0 < z.y1 - EPS and z.y0 < y1 - EPS then
			return "in a spot that must stay clear"
		end
	end
	if box.name ~= "Rug" and y0 < Rooms.LANE_HEIGHT then
		for _, lane in clear.lanes do
			if rectLaneDistance(x0, x1, z0, z1, lane) < Rooms.LANE_RADIUS - EPS then
				return "on a walking line"
			end
		end
	end
	return nil
end

-- True when two boxes share some volume.
function Rooms.overlaps(a: Box, b: Box): boolean
	local ax0, ax1, ay0, ay1, az0, az1 = Rooms.bounds(a)
	local bx0, bx1, by0, by1, bz0, bz1 = Rooms.bounds(b)
	return ax0 < bx1 - EPS
		and bx0 < ax1 - EPS
		and ay0 < by1 - EPS
		and by0 < ay1 - EPS
		and az0 < bz1 - EPS
		and bz0 < az1 - EPS
end

-- Shapes -----------------------------------------------------------------------

local function rgb(r: number, g: number, b: number): Colour
	return { r = r, g = g, b = b }
end

local function bx(name: string, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, color: Colour, material: string?): Box
	return { name = name, x0 = x0, x1 = x1, y0 = y0, y1 = y1, z0 = z0, z1 = z1, color = color, material = material or "SmoothPlastic" }
end

-- An upright cylinder (table legs, pots, lamps): middle at (cx, cz), from y0 to y1.
local function post(name: string, cx: number, cz: number, y0: number, y1: number, d: number, color: Colour, material: string?): Box
	local h, my = (y1 - y0) / 2, (y0 + y1) / 2
	local box = bx(name, cx - h, cx + h, my - d / 2, my + d / 2, cz - d / 2, cz + d / 2, color, material)
	box.shape, box.rz = "Cylinder", 90
	return box
end

-- A lying cylinder, along x (from a to b, middle at y, z = c) or along z (from a to b, x = c).
local function rod(name: string, along: string, a: number, b: number, y: number, c: number, d: number, color: Colour, material: string?): Box
	local h, m = (b - a) / 2, (a + b) / 2
	local box
	if along == "x" then
		box = bx(name, a, b, y - d / 2, y + d / 2, c - d / 2, c + d / 2, color, material)
	else
		box = bx(name, c - h, c + h, y - d / 2, y + d / 2, m - d / 2, m + d / 2, color, material)
		box.ry = 90
	end
	box.shape = "Cylinder"
	return box
end

local function ball(name: string, cx: number, cy: number, cz: number, d: number, color: Colour, material: string?): Box
	local r = d / 2
	local box = bx(name, cx - r, cx + r, cy - r, cy + r, cz - r, cz + r, color, material)
	box.shape = "Ball"
	return box
end

-- Colours ----------------------------------------------------------------------

type Palette = { [string]: Colour }

local WHITE = rgb(242, 240, 234)
local DARK = rgb(34, 34, 40)
local STEEL = rgb(150, 155, 162)

local function palette(style: string, h: number): Palette
	local function pick(list: { Colour }, k: number): Colour
		return list[(h + k) % #list + 1]
	end
	if style == "maple" then
		return {
			sofa = pick({ rgb(176, 108, 72), rgb(96, 130, 96), rgb(70, 100, 150) }, 1),
			accent = pick({ rgb(235, 190, 70), rgb(225, 215, 195) }, 2),
			wood = rgb(165, 115, 70),
			rug = pick({ rgb(160, 62, 55), rgb(64, 96, 120) }, 3),
			curtain = pick({ rgb(190, 90, 70), rgb(90, 125, 90), rgb(210, 160, 80) }, 4),
			shade = rgb(255, 214, 160),
			pot = rgb(180, 95, 60),
			leaves = rgb(62, 125, 60),
			counter = rgb(110, 150, 140),
			worktop = rgb(120, 85, 55),
			frame = rgb(110, 75, 45),
			sky = rgb(150, 195, 230),
			hill = rgb(80, 135, 70),
			sun = rgb(250, 200, 70),
			ceiling = rgb(245, 238, 225),
			paper = pick({ rgb(232, 212, 180), rgb(186, 204, 180), rgb(226, 190, 170) }, 5),
		}
	elseif style == "neon" then
		return {
			sofa = pick({ rgb(205, 45, 150), rgb(35, 150, 190), rgb(235, 120, 35) }, 1),
			accent = rgb(250, 228, 70),
			wood = rgb(72, 58, 90),
			rug = pick({ rgb(60, 36, 92), rgb(24, 76, 90) }, 3),
			curtain = pick({ rgb(240, 80, 140), rgb(70, 200, 200), rgb(130, 80, 200) }, 4),
			shade = rgb(230, 190, 255),
			pot = rgb(40, 40, 50),
			leaves = rgb(35, 150, 90),
			counter = rgb(62, 70, 110),
			worktop = rgb(220, 222, 232),
			frame = rgb(34, 34, 44),
			sky = rgb(240, 120, 150),
			hill = rgb(50, 60, 130),
			sun = rgb(255, 220, 90),
			ceiling = rgb(240, 236, 246),
			paper = pick({ rgb(70, 130, 140), rgb(120, 92, 150), rgb(214, 130, 150) }, 5),
		}
	elseif style == "goldcrest" then
		return {
			sofa = pick({ rgb(130, 30, 48), rgb(36, 62, 108), rgb(30, 92, 76) }, 1),
			accent = rgb(214, 172, 80),
			wood = rgb(104, 62, 36),
			rug = pick({ rgb(122, 32, 44), rgb(30, 76, 66) }, 3),
			curtain = pick({ rgb(120, 26, 46), rgb(40, 60, 100), rgb(160, 120, 50) }, 4),
			shade = rgb(255, 232, 180),
			pot = rgb(214, 172, 80),
			leaves = rgb(52, 108, 56),
			counter = rgb(235, 230, 225),
			worktop = rgb(120, 110, 105),
			frame = rgb(205, 165, 70),
			sky = rgb(150, 185, 215),
			hill = rgb(70, 110, 80),
			sun = rgb(240, 175, 70),
			ceiling = rgb(248, 244, 234),
			paper = pick({ rgb(232, 214, 176), rgb(190, 202, 192), rgb(214, 186, 176) }, 5),
		}
	end
	-- rustwood (and any unknown city, which then gets this plain set)
	return {
		sofa = pick({ rgb(120, 82, 58), rgb(88, 108, 90), rgb(78, 94, 118) }, 1),
		accent = rgb(200, 150, 80),
		wood = rgb(128, 90, 56),
		rug = pick({ rgb(146, 68, 52), rgb(88, 110, 76) }, 3),
		curtain = pick({ rgb(150, 80, 60), rgb(100, 115, 80), rgb(90, 105, 140) }, 4),
		shade = rgb(255, 226, 170),
		pot = rgb(160, 90, 60),
		leaves = rgb(70, 112, 58),
		counter = rgb(150, 160, 130),
		worktop = rgb(112, 84, 62),
		frame = rgb(96, 66, 42),
		sky = rgb(160, 185, 205),
		hill = rgb(110, 120, 70),
		sun = rgb(235, 170, 80),
		ceiling = rgb(240, 232, 216),
		paper = pick({ rgb(214, 192, 152), rgb(184, 190, 160), rgb(204, 170, 140) }, 5),
	}
end

-- The walls --------------------------------------------------------------------

-- Ceiling and wallpaper. The front wall goes round the door and the glass, with a curtain on each
-- side of the window; the right wall goes round the side window. Refusers never open their door,
-- so only the walls you see through their windows are papered.
local function panels(clear: Clearance, P: Palette, whole: boolean, mansion: boolean): { Box }
	local top, F, B, L, R = clear.top, clear.F, clear.B, clear.L, clear.R
	local t, floor = Rooms.PANEL, Rooms.FLOOR
	local high = top - t
	local paper = P.paper
	local out = {
		bx("Ceiling", L, R, high, top, F, B, P.ceiling),
		bx("Wallpaper", L, L + t, floor, high, F, B, paper),
		bx("Wallpaper", L + t, R, floor, high, B - t, B, paper),
	}
	if not whole then
		return out
	end
	local front = {
		bx("Wallpaper", L + t, -6.5, floor, high, F, F + t, paper), -- left of the door
		bx("Wallpaper", -6.5, R, 8, high, F, F + t, paper), -- above the door and the window
		bx("Wallpaper", -1.5, R, floor, 3, F, F + t, paper), -- under the window
		bx("Curtain", -1.5, 0.5, 3, 8, F, F + 0.3, P.curtain),
		bx("Wallpaper", 0.5, 6.5, 7, 8, F, F + t, paper), -- above the glass
		bx("Curtain", 6.5, 8.5, 3, 8, F, F + 0.3, P.curtain),
		bx("Wallpaper", 8.5, R, 3, 8, F, F + t, paper),
		bx("Wallpaper", R - t, R, floor, high, F + t, 16, paper), -- right wall, before the window
		bx("Wallpaper", R - t, R, floor, 3, 16, 22, paper),
		bx("Wallpaper", R - t, R, 7, high, 16, 22, paper),
		bx("Wallpaper", R - t, R, floor, high, 22, B - t, paper),
	}
	for _, box in front do
		table.insert(out, box)
	end
	if mansion then
		table.insert(out, rod("CurtainRod", "x", -2, 9, 8.2, F + 0.3, 0.4, rgb(196, 160, 70), "Metal"))
	end
	return out
end

-- Furniture --------------------------------------------------------------------
-- Each takes its lowest corner (x, z) and gives its boxes.

-- A small home's lamp is a glowing globe on the ceiling; a mansion's hangs on a rod.
local function ceilingLamp(x: number, z: number, top: number, shade: Colour, big: boolean): { Box }
	local roof = top - Rooms.PANEL
	local lamp
	if not big then
		lamp = ball("CeilingLamp", x + 0.8, roof - 0.8, z + 0.8, 1.6, shade, "Neon")
		lamp.glow = true
		return { lamp }
	end
	lamp = post("CeilingLamp", x + 2, z + 2, roof - 3, roof - 1.8, 4, shade, "Neon")
	lamp.glow = true
	return { lamp, post("LampRod", x + 2, z + 2, roof - 1.8, roof, 0.3, rgb(190, 160, 80), "Metal") }
end

-- Against the left wall, facing into the room: back, seat and two round arms.
local function sofa(x: number, z: number, n: number, color: Colour): { Box }
	return {
		bx("SofaBack", x, x + 0.8, 0.2, 3.5, z, z + n, color),
		bx("SofaSeat", x + 0.8, x + 2.9, 0.2, 1.5, z, z + n, color),
		rod("SofaArm", "x", x + 0.8, x + 3.0, 2.0, z + 0.5, 1.0, color),
		rod("SofaArm", "x", x + 0.8, x + 3.0, 2.0, z + n - 0.5, 1.0, color),
	}
end

-- A round drum table in front of the sofa.
local function coffeeTable(x: number, z: number, wood: Colour): { Box }
	return { post("TableTop", x + 1.5, z + 1.5, 0.2, 1.7, 3, wood) }
end

-- A TV on a low stand against the right wall.
local function tvSet(x: number, z: number, wood: Colour): { Box }
	return {
		bx("TvStand", x, x + 1.5, 0.2, 1.8, z, z + 5, wood),
		bx("TvScreen", x + 0.8, x + 1.05, 1.8, 4.8, z + 0.4, z + 4.6, DARK, "Glass"),
	}
end

-- Worktop on cupboards, a sink with its tap and a hob, against the left wall.
local function kitchen(x: number, z: number, n: number, P: Palette): { Box }
	return {
		bx("Cupboards", x, x + 2.4, 0.2, 3.0, z, z + n, P.counter),
		bx("Worktop", x, x + 2.7, 3.0, 3.35, z, z + n, P.worktop),
		bx("Sink", x + 0.6, x + 2.2, 3.35, 3.45, z + 0.7, z + 2.4, STEEL, "Metal"),
		bx("Hob", x + 0.5, x + 2.3, 3.35, 3.45, z + n - 2.5, z + n - 0.5, DARK, "Glass"),
		post("Tap", x + 0.35, z + 1.55, 3.35, 4.3, 0.3, STEEL, "Metal"),
	}
end

local function fridge(x: number, z: number, color: Colour): { Box }
	return { bx("Fridge", x, x + 2.5, 0.2, 6.2, z, z + 2.4, color, "Metal") }
end

-- A table on two plank legs.
local function plankTable(x: number, z: number, wood: Colour): { Box }
	return {
		bx("TableTop", x, x + 3.6, 2.4, 2.7, z, z + 4.8, wood),
		bx("TableLeg", x + 0.4, x + 3.2, 0.2, 2.4, z + 0.5, z + 0.8, wood),
		bx("TableLeg", x + 0.4, x + 3.2, 0.2, 2.4, z + 4.0, z + 4.3, wood),
	}
end

-- A long table on four turned legs (mansions).
local function legTable(x: number, z: number, top: Colour, wood: Colour): { Box }
	local out = { bx("TableTop", x, x + 4, 2.4, 2.75, z, z + 6.5, top) }
	for _, c in { { 0.5, 0.5 }, { 3.5, 0.5 }, { 0.5, 6 }, { 3.5, 6 } } do
		table.insert(out, post("TableLeg", x + c[1], z + c[2], 0.2, 2.4, 0.4, wood))
	end
	return out
end

-- A chair with its back on the low-x side (or the high-x side).
local function chair(x: number, z: number, color: Colour, high: boolean): { Box }
	local back = if high then x + 1.3 else x
	return {
		bx("ChairSeat", x, x + 1.6, 0.2, 1.6, z, z + 1.6, color),
		bx("ChairBack", back, back + 0.3, 1.6, 3.8, z, z + 1.6, color),
	}
end

local function stool(x: number, z: number, wood: Colour): { Box }
	return { post("Stool", x + 0.6, z + 0.6, 0.2, 1.8, 1.2, wood) }
end

-- The headboard touches the back wall. A pillow and a turned-down blanket.
local function bed(x: number, z: number, w: number, P: Palette): { Box }
	return {
		bx("BedBase", x, x + w, 0.2, 1.3, z, z + 6.4, P.wood),
		bx("BedHead", x, x + w, 0.2, 4.4, z + 6.4, z + 6.8, P.wood),
		bx("BedMattress", x + 0.2, x + w - 0.2, 1.3, 2.0, z + 0.2, z + 6.4, WHITE),
		bx("BedBlanket", x + 0.1, x + w - 0.1, 2.0, 2.3, z + 0.1, z + 4.4, P.sofa),
		rod("BedPillow", "x", x + 0.6, x + w - 0.6, 2.4, z + 5.5, 0.8, WHITE),
	}
end

local function nightstand(x: number, z: number, wood: Colour, shade: Colour): { Box }
	return {
		bx("Nightstand", x, x + 1.4, 0.2, 2.2, z, z + 1.4, wood),
		post("BedLamp", x + 0.7, z + 0.7, 2.2, 3.4, 1.2, shade, "Neon"),
	}
end

local function plant(x: number, z: number, P: Palette): { Box }
	return {
		post("PlantPot", x + 1, z + 1, 0.2, 1.6, 1.3, P.pot),
		ball("PlantLeaves", x + 1, 2.6, z + 1, 2.0, P.leaves),
	}
end

local function floorLamp(x: number, z: number, shade: Colour): { Box }
	return {
		post("FloorLampPole", x + 0.8, z + 0.8, 0.2, 4.4, 0.25, DARK, "Metal"),
		post("FloorLampShade", x + 0.8, z + 0.8, 4.4, 5.6, 1.6, shade, "Neon"),
	}
end

-- A bookcase against the back wall with two rows of bright books.
local function bookcase(x: number, z: number, P: Palette): { Box }
	return {
		bx("Bookcase", x, x + 3.8, 0.2, 6.6, z + 0.4, z + 1.6, P.wood),
		bx("Books", x + 0.3, x + 3.2, 4.4, 5.6, z + 0.2, z + 0.4, P.curtain),
		bx("Books", x + 0.6, x + 3.5, 2.4, 3.6, z + 0.2, z + 0.4, P.accent),
	}
end

local function rug(x: number, z: number, w: number, d: number, color: Colour): { Box }
	return { bx("Rug", x, x + w, 0.2, 0.27, z, z + d, color) }
end

local function roundRug(x: number, z: number, d: number, color: Colour): { Box }
	return { post("Rug", x + d / 2, z + d / 2, 0.2, 0.27, d, color) }
end

-- A piano against the right wall with its keyboard and a bench.
local function piano(x: number, z: number, body: Colour, seat: Colour): { Box }
	return {
		bx("Piano", x, x + 1.6, 0.2, 4.4, z, z + 5.4, body),
		bx("PianoKeys", x - 0.8, x, 2.4, 2.7, z + 0.3, z + 5.1, WHITE),
		bx("PianoBlackKeys", x - 0.45, x, 2.7, 2.8, z + 0.6, z + 4.8, DARK),
		bx("PianoBench", x - 2.4, x - 1.2, 0.2, 1.7, z + 1.4, z + 4.0, seat),
	}
end

local function column(x: number, z: number, top: number): { Box }
	return { post("Column", x + 0.7, z + 0.7, 0.2, top - Rooms.PANEL, 1.4, rgb(240, 236, 228)) }
end

-- Things on a wall ------------------------------------------------------------
-- "u" runs along the wall and "d" comes out of it, so one drawing fits all three walls.

local function hung(name: string, wall: string, face: number, u0: number, u1: number, y0: number, y1: number, d0: number, d1: number, color: Colour, material: string?): Box
	if wall == "back" then
		return bx(name, u0, u1, y0, y1, face - d1, face - d0, color, material)
	elseif wall == "left" then
		return bx(name, face + d0, face + d1, y0, y1, u0, u1, color, material)
	end
	return bx(name, face - d1, face - d0, y0, y1, u0, u1, color, material)
end

-- A round, flat shape on a wall.
local function disc(name: string, wall: string, face: number, u: number, y: number, d: number, d0: number, d1: number, color: Colour): Box
	if wall == "back" then
		return rod(name, "z", face - d1, face - d0, y, u, d, color)
	elseif wall == "left" then
		return rod(name, "x", face + d0, face + d1, y, u, d, color)
	end
	return rod(name, "x", face - d1, face - d0, y, u, d, color)
end

-- A hill: a wedge whose slope you see from the room.
local function hill(wall: string, face: number, u0: number, u1: number, y0: number, y1: number, d0: number, d1: number, color: Colour): Box
	local um, ym, dm = (u0 + u1) / 2, (y0 + y1) / 2, (d0 + d1) / 2
	local t, w, h = d1 - d0, u1 - u0, y1 - y0
	local cx, cz = um, face - dm
	if wall == "left" then
		cx, cz = face + dm, um
	elseif wall == "right" then
		cx, cz = face - dm, um
	end
	local box = bx("PictureMotif", cx - t / 2, cx + t / 2, ym - h / 2, ym + h / 2, cz - w / 2, cz + w / 2, color)
	box.shape = "Wedge"
	if wall == "back" then
		box.ry = 90
	end
	return box
end

-- A framed picture 3.6 wide at eye height: sky, then hills and a sun, or two bold stripes.
local function picture(gilt: boolean, wall: string, face: number, u: number, look: number, P: Palette): { Box }
	local frame = hung(if gilt then "GiltFrame" else "Picture", wall, face, u, u + 3.6, 5.2, 7.8, 0, 0.2, P.frame, if gilt then "Foil" else nil)
	local canvas = hung("PictureCanvas", wall, face, u + 0.3, u + 3.3, 5.5, 7.5, 0.2, 0.26, P.sky)
	if look % 3 == 0 then
		return {
			frame,
			canvas,
			hill(wall, face, u + 0.3, u + 3.3, 5.5, 6.7, 0.26, 0.32, P.hill),
		}
	elseif look % 3 == 1 then
		return { frame, canvas, disc("PictureMotif", wall, face, u + 1.8, 6.5, 1.3, 0.26, 0.32, P.sun) }
	end
	return { frame, canvas, hung("PictureMotif", wall, face, u + 0.3, u + 3.3, 5.5, 6.3, 0.26, 0.32, P.hill) }
end

local function wallClock(wall: string, face: number, u: number): { Box }
	return {
		disc("Clock", wall, face, u + 1, 6.6, 2.0, 0, 0.3, DARK),
		disc("ClockFace", wall, face, u + 1, 6.6, 1.6, 0.3, 0.36, WHITE),
		hung("ClockHand", wall, face, u + 0.93, u + 1.07, 6.55, 7.25, 0.36, 0.42, DARK),
	}
end

-- The owner's own things -------------------------------------------------------

-- From their lines in Clients. Small homes get two parts, mansions up to three. Never the same
-- thing as the valuable on the pedestal, so a thief is not fooled.
local function personal(id: string, x: number, z: number, B: number): { Box }
	if id == "dave" then
		return {
			bx("PersonalWeightBench", x, x + 1.8, 0.2, 1.5, z, z + 4, DARK),
			rod("PersonalDumbbell", "x", x - 0.2, x + 2.0, 1.9, z + 2, 0.8, STEEL, "Metal"),
		}
	elseif id == "rosa" then
		return {
			post("PersonalBiscuitTin", x + 0.9, z + 0.9, 0.2, 1.7, 1.8, rgb(205, 165, 62), "Foil"),
			ball("PersonalYarn", x + 0.9, 2.3, z + 0.9, 1.2, rgb(230, 115, 160)),
		}
	elseif id == "tanya" then
		return {
			bx("PersonalToyChest", x, x + 2.8, 0.2, 1.7, z, z + 1.6, rgb(70, 140, 205)),
			ball("PersonalToyBall", x + 0.9, 2.3, z + 0.8, 1.2, rgb(225, 70, 60)),
		}
	elseif id == "victor" then
		return {
			bx("PersonalTrophyPlinth", x, x + 1.4, 0.2, 2.2, z, z + 1.4, rgb(235, 230, 225)),
			ball("PersonalCrystal", x + 0.7, 2.9, z + 0.7, 1.4, rgb(160, 230, 255), "Glass"),
		}
	elseif id == "maple_linda" then
		return {
			bx("PersonalSewingBox", x, x + 2.2, 0.2, 1.6, z, z + 1.4, rgb(200, 110, 130)),
			ball("PersonalPinCushion", x + 1.1, 2.1, z + 0.7, 1.0, rgb(215, 60, 60)),
		}
	elseif id == "maple_bob" then
		return {
			post("PersonalWateringCan", x + 0.8, z + 0.8, 0.2, 1.7, 1.6, rgb(80, 150, 90), "Metal"),
			rod("PersonalSpout", "x", x + 1.6, x + 2.8, 1.3, z + 0.8, 0.35, rgb(80, 150, 90), "Metal"),
		}
	elseif id == "maple_gus" then
		return {
			bx("PersonalGrandfatherClock", x, x + 1.6, 0.2, 6.6, z, z + 1.2, rgb(110, 66, 36)),
			rod("PersonalClockFace", "z", z - 0.08, z, 5.5, x + 0.8, 1.2, WHITE),
		}
	elseif id == "maple_hector" then
		return {
			bx("PersonalHippoBody", x, x + 2.6, 0.2, 2.2, z, z + 1.8, rgb(150, 125, 165)),
			ball("PersonalHippoHead", x + 2.6 + 0.8, 1.9, z + 0.9, 1.6, rgb(150, 125, 165)),
		}
	elseif id == "maple_bea" then
		return {
			bx("PersonalToolbox", x, x + 2.4, 0.2, 1.4, z, z + 1.2, rgb(200, 45, 40), "Metal"),
			rod("PersonalSpareTyre", "z", z + 1.2, z + 1.9, 1.3, x + 1.2, 2.2, DARK),
		}
	elseif id == "neon_dj" then
		return {
			bx("PersonalDeck", x, x + 3.6, 0.2, 2.8, z, z + 1.8, DARK),
			post("PersonalRecord", x + 1.0, z + 0.9, 2.8, 2.95, 1.6, rgb(230, 60, 180)),
		}
	elseif id == "neon_coral" then
		local nose = bx("PersonalSurfTip", x + 0.65, x + 0.95, 4.4, 5.8, z - 0.65, z + 0.95, rgb(230, 90, 70))
		nose.shape, nose.ry = "Wedge", 90
		return { bx("PersonalSurfboard", x, x + 1.6, 0.2, 4.4, z, z + 0.3, rgb(245, 205, 70)), nose }
	elseif id == "neon_marco" then
		return {
			bx("PersonalFreezer", x, x + 3, 0.2, 2.6, z, z + 1.8, WHITE, "Metal"),
			bx("PersonalFreezerLid", x, x + 3, 2.6, 2.9, z, z + 1.8, rgb(240, 120, 170)),
		}
	elseif id == "neon_vera" then
		return {
			post("PersonalHeadStand", x + 0.8, z + 0.8, 0.2, 3.2, 0.5, STEEL, "Metal"),
			ball("PersonalModelHead", x + 0.8, 3.9, z + 0.8, 1.4, rgb(235, 200, 180)),
		}
	elseif id == "neon_ray" then
		return {
			post("PersonalPerch", x + 0.6, z + 0.6, 0.2, 3.8, 0.35, rgb(120, 80, 50)),
			ball("PersonalParrot", x + 0.6, 4.35, z + 0.6, 1.1, rgb(60, 185, 90)),
		}
	elseif id == "gold_baron" then
		return {
			bx("PersonalPlinth", x, x + 1.8, 0.2, 2.6, z, z + 1.8, rgb(235, 230, 225)),
			ball("PersonalUrn", x + 0.9, 3.4, z + 0.9, 1.6, rgb(60, 90, 160), "Glass"),
		}
	elseif id == "gold_ophelia" then
		local sheet = bx("PersonalSheetMusic", x, x + 1.8, 3.6, 4.8, z + 0.55, z + 0.67, WHITE)
		sheet.rx = 20
		return { post("PersonalMusicStand", x + 0.9, z + 0.6, 0.2, 3.6, 0.3, DARK, "Metal"), sheet }
	elseif id == "gold_max" then
		return {
			bx("PersonalArcade", x, x + 2.4, 0.2, 5.4, z, z + 2, rgb(90, 40, 140)),
			bx("PersonalArcadeScreen", x + 0.3, x + 2.1, 3.2, 4.8, z - 0.1, z, rgb(90, 240, 200), "Neon"),
		}
	elseif id == "gold_duchess" then
		return {
			ball("PersonalSwanBody", x + 1.2, 1.4, z + 1.2, 2.4, WHITE),
			post("PersonalSwanNeck", x + 1.2, z + 1.2, 2.6, 4.2, 0.45, WHITE),
			ball("PersonalSwanHead", x + 1.2, 4.6, z + 1.2, 0.8, rgb(250, 200, 80)),
		}
	elseif id == "gold_mortimer" then
		return {
			post("PersonalOrbStand", x + 0.9, z + 0.9, 0.2, 2.4, 1.2, rgb(110, 70, 40)),
			ball("PersonalCrystalBall", x + 0.9, 3.2, z + 0.9, 1.6, rgb(190, 150, 255), "Neon"),
		}
	elseif id == "door1" then
		return { post("PersonalMudTrophy", x + 0.6, z + 0.6, 0.2, 1.6, 1.2, rgb(115, 82, 50)) }
	elseif id == "door2" then
		return { rod("PersonalPillowHeap", "x", x, x + 3, 0.85, z + 0.65, 1.3, rgb(95, 125, 200)) }
	elseif id == "door3" then
		return { post("PersonalPeriscope", x + 0.4, z + 0.4, 0.2, 5.4, 0.7, rgb(60, 70, 60), "Metal") }
	elseif id == "maple_karl" then
		return { bx("PersonalForms", x, x + 1.8, 0.2, 2.0, z, z + 1.4, rgb(245, 240, 225)) }
	elseif id == "neon_mime" then
		return { bx("PersonalSign", x, x + 3.5, 4.4, 6.4, B - 0.2, B, WHITE) }
	elseif id == "gold_butler" then
		return { bx("PersonalTeaTrolley", x, x + 2.2, 0.2, 2.6, z, z + 1.4, STEEL, "Metal") }
	end
	return {}
end

-- What the small homes are mostly about; the rest get a lounge.
local THEMES: { [string]: string } = {
	rosa = "kitchen",
	maple_linda = "kitchen",
	neon_marco = "kitchen",
	maple_bob = "bedroom",
	maple_bea = "bedroom",
	neon_coral = "bedroom",
	neon_vera = "bedroom",
}

-- Placing ----------------------------------------------------------------------

-- A small number that is the same for the same text (so each home is always the same).
local function hashOf(text: string): number
	local h = 7
	for i = 1, #text do
		h = (h * 31 + string.byte(text, i)) % 1000003
	end
	return h
end

type Make = (number, number) -> { Box }
type Step = { mode: string, tx: number, tz: number, make: Make }

local function fits(clear: Clearance, placed: { Box }, boxes: { Box }): boolean
	for _, box in boxes do
		if Rooms.problem(box, clear) then
			return false
		end
		if box.name ~= "Rug" then
			for _, other in placed do
				if other.name ~= "Rug" and Rooms.overlaps(box, other) then
					return false
				end
			end
		end
	end
	return true
end

-- Slides a piece until it touches a wall: the back wall first (right-hand end first), then the
-- right wall (from the back), then the left.
local function againstWall(clear: Clearance, placed: { Box }, step: Step): { Box }?
	local t = Rooms.PANEL
	local L, R, F, B = clear.L + t, clear.R - t, clear.F + t, clear.B - t
	local x0: number, x1: number, z0: number, z1: number = math.huge, -math.huge, math.huge, -math.huge
	for _, box in step.make(0, 0) do
		local a, b, _, _, c, d = Rooms.bounds(box)
		x0, x1, z0, z1 = math.min(x0, a), math.max(x1, b), math.min(z0, c), math.max(z1, d)
	end
	-- How far the piece has to slide to touch each wall.
	local toRight: number = R - (x1 :: number)
	local toLeft: number = L - (x0 :: number)
	local toBack: number = B - (z1 :: number)
	local function try(dx: number, dz: number): { Box }?
		local boxes = step.make(0, 0)
		for _, box in boxes do
			box.x0 += dx
			box.x1 += dx
			box.z0 += dz
			box.z1 += dz
		end
		return if fits(clear, placed, boxes) then boxes else nil
	end
	for i = 0, math.floor(R - L) do
		local found = try(toRight - i, toBack)
		if found then
			return found
		end
	end
	for _, dx in { toRight, toLeft } do
		for i = 0, math.floor(B - F) do
			local found = try(dx, toBack - i)
			if found then
				return found
			end
		end
	end
	return nil
end

-- Tries spots nearest to the piece's target, closest first. "x" moves only along x, "z" only along z.
local function search(clear: Clearance, placed: { Box }, step: Step): { Box }?
	if step.mode == "wall" then
		return againstWall(clear, placed, step)
	end
	if step.mode == "on sofa" then
		for _, seat in placed do
			if seat.name == "SofaSeat" then
				local boxes = step.make(0, seat.z0 + 1.3)
				return if fits(clear, placed, boxes) then boxes else nil
			end
		end
		return nil
	end
	for r = 0, SEARCH do
		for i = -r, r do
			for j = -r, r do
				local ring = math.abs(i) == r or math.abs(j) == r
				local moves = (step.mode ~= "x" or j == 0) and (step.mode ~= "z" or i == 0)
				if ring and moves then
					local boxes = step.make(step.tx + i, step.tz + j)
					if fits(clear, placed, boxes) then
						return boxes
					end
				end
			end
		end
	end
	return nil
end

-- The pieces for one home, most important first. A piece that does not fit, or would take the
-- home over its number of parts, is left out.
local function stepsFor(clear: Clearance, P: Palette, h: number, id: string, refuser: boolean, mansion: boolean): { Step }
	local t = Rooms.PANEL
	local L, R, F, B = clear.L + t, clear.R - t, clear.F + t, clear.B - t
	local mid = math.floor((F + B) / 2)
	local top = clear.top
	local gilt = mansion
	local list: { Step } = {}
	local function add(mode: string, tx: number, tz: number, make: Make)
		table.insert(list, { mode = mode, tx = tx, tz = tz, make = make })
	end
	local function onBack(u: number, look: number)
		add("x", u, B, function(x, _)
			return picture(gilt, "back", B, x, look, P)
		end)
	end
	local function onLeft(u: number, look: number)
		add("z", L, u, function(_, z)
			return picture(gilt, "left", L, z, look, P)
		end)
	end
	local function onRight(u: number, look: number)
		add("z", R, u, function(_, z)
			return picture(gilt, "right", R, z, look, P)
		end)
	end
	local function lamp()
		local d = if mansion then 4 else 1.6
		add("xz", -d / 2, mid - d / 2, function(x, z)
			return ceilingLamp(x, z, top, P.shade, mansion)
		end)
	end
	local function own()
		add("wall", 0, 0, function(x, z)
			local things = personal(id, x, z, B)
			if refuser or THEMES[id] == "kitchen" then
				return { things[1] }
			end
			return things
		end)
	end
	local function sofaAt(u: number, n: number)
		add("z", L, u, function(x, z)
			return sofa(x, z, n, P.sofa)
		end)
	end
	-- A cushion on the sofa's seat, against its back (the sofa may have moved, so look for it).
	local function cushions()
		table.insert(list, { mode = "on sofa", tx = 0, tz = 0, make = function(_, z)
			return { bx("SofaCushion", L + 0.8, L + 1.4, 1.5, 2.9, z, z + 1.8, P.accent) }
		end })
	end
	local function plantAt(x: number, z: number)
		add("xz", x, z, function(px, pz)
			return plant(px, pz, P)
		end)
	end

	lamp()
	if refuser then
		own()
		sofaAt(mid - 3, 6.5)
		onBack(2, h)
		add("xz", -1, mid - 3, function(x, z)
			return rug(x, z, 8, 6, P.rug)
		end)
		return list
	end

	local theme = if mansion then "grand" else (THEMES[id] or "lounge")
	if theme == "grand" then
		own()
		add("z", R - 1.6, mid - 1, function(x, z)
			return piano(x, z, if h % 2 == 0 then DARK else WHITE, P.sofa)
		end)
		sofaAt(mid - 5, 10)
		onBack(2, h)
		add("xz", 4, mid - 1, function(x, z)
			return legTable(x, z, rgb(238, 234, 228), P.wood)
		end)
		add("xz", 2, mid + 1, function(x, z)
			return chair(x, z, P.sofa, false)
		end)
		add("xz", 2, mid - 3, function(x, z)
			return roundRug(x, z, 10, P.rug)
		end)
		-- A pair of columns framing the painting.
		for _, sx in { -1, 7 } do
			add("x", sx, B - 1.4, function(x, z)
				return column(x, z, top)
			end)
		end
		plantAt(R - 2, F + 9)
		onLeft(mid + 7, h + 1)
		add("xz", 8.5, mid + 1, function(x, z)
			return chair(x, z, P.sofa, true)
		end)
		onRight(F + 9, h + 2)
		cushions()
	elseif theme == "kitchen" then
		add("z", L, mid - 3, function(x, z)
			return kitchen(x, z, 7, P)
		end)
		add("z", L, mid + 4, function(x, z)
			return fridge(x, z, WHITE)
		end)
		add("xz", 3, mid, function(x, z)
			return plankTable(x, z, P.wood)
		end)
		onBack(3, h)
		own()
		add("xz", 1.5, mid + 1, function(x, z)
			return stool(x, z, P.wood)
		end)
		add("z", R, mid + 2, function(_, z)
			return wallClock("right", R, z)
		end)
	elseif theme == "bedroom" then
		add("x", R - 4.8, B - 6.8, function(x, z)
			return bed(x, z, 4.6, P)
		end)
		add("xz", R - 6.6, B - 1.6, function(x, z)
			return nightstand(x, z, P.wood, P.shade)
		end)
		add("xz", 1, mid - 2, function(x, z)
			return roundRug(x, z, 7, P.rug)
		end)
		onLeft(mid - 2, h)
		own()
		add("x", L + 0.5, B - 1.6, function(x, z)
			return bookcase(x, z, P)
		end)
		add("z", L, mid + 2, function(x, z)
			return chair(x, z, P.sofa, false)
		end)
	else
		sofaAt(mid - 3, 6.8)
		add("z", R - 1.5, mid + 1, function(x, z)
			return tvSet(x, z, P.wood)
		end)
		add("xz", 3, mid + 2, function(x, z)
			return coffeeTable(x, z, P.wood)
		end)
		add("xz", 0, mid - 1, function(x, z)
			return rug(x, z, 8, 7, P.rug)
		end)
		onBack(2, h + 1)
		own()
		cushions()
		plantAt(R - 2, F + 9)
	end

	-- Small things that fill a home that still has room for them.
	plantAt(L, F)
	add("z", L, mid + 8, function(x, z)
		return floorLamp(x, z, P.shade)
	end)
	add("z", R, F + 8, function(_, z)
		return wallClock("right", R, z)
	end)
	onLeft(F + 1, h + 2)
	onBack(6, h + 2)
	add("xz", 4, mid - 4, function(x, z)
		return stool(x, z, P.wood)
	end)
	return list
end

-- The boxes of one home. Empty for the pawn shop. An unknown city gets the plain colours.
function Rooms.furnish(style: string, spec: Spec): { Box }
	local out: { Box } = {}
	local kind = spec.kind or "client"
	if kind == "pawn" then
		return out
	end
	local refuser = kind == "refuser"
	local mansion = not refuser and spec.half * 2 >= Rooms.MANSION_WIDTH
	local cap = if refuser then Rooms.MAX_REFUSER elseif mansion then Rooms.MAX_MANSION else Rooms.MAX_CLIENT
	local clear = Rooms.clearance(spec.half, spec.height, spec.depth, spec.id)
	local h = hashOf(spec.id)
	local P = palette(style, h)

	-- The walls come first, so nothing is placed on top of them.
	for _, box in panels(clear, P, not refuser, mansion) do
		table.insert(out, box)
	end
	for _, step in stepsFor(clear, P, h, spec.id, refuser, mansion) do
		local boxes = search(clear, out, step)
		if boxes and #out + #boxes <= cap then
			for _, box in boxes do
				table.insert(out, box)
			end
		end
	end
	return out
end

return Rooms
