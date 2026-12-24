--!strict
-- The filler houses of the four cities: six shapes and a set of colours for each, at most 9 parts
-- (Goldcrest's villas 16, with their front gardens).
-- A house is drawn in its own space: the middle of its footprint on the ground, -Z faces the
-- street. Windows are single panes that go right through, so one part shows on two walls.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CityPlan = require(Shared.CityPlan)
local CityPen = require(script.Parent.CityPen)

type Pen = CityPen.Pen
local box, wedge, pillar, ball = CityPen.box, CityPen.wedge, CityPen.pillar, CityPen.ball

local rgb = Color3.fromRGB
local M = Enum.Material
local PI = math.pi

local CityHouses = {}

----------------------------------------------------------------------- house styles

type Looks = {
	walls: { Color3 }, roofs: { Color3 }, trims: { Color3 }, doors: { Color3 },
	wall: { Enum.Material }, roof: { Enum.Material },
}

local DOOR = rgb(120, 78, 50)

local LOOKS: { [string]: Looks } = {
	rust = {
		walls = { rgb(196, 128, 108), rgb(158, 186, 208), rgb(168, 196, 156), rgb(222, 192, 148), rgb(200, 164, 190), rgb(222, 214, 196) },
		roofs = { rgb(182, 88, 52), rgb(116, 118, 126), rgb(132, 92, 68), rgb(168, 136, 84) },
		trims = { rgb(150, 112, 78), rgb(120, 100, 84), rgb(96, 128, 130) },
		doors = { DOOR, rgb(96, 124, 118), rgb(150, 76, 60) },
		wall = { M.Brick, M.WoodPlanks },
		roof = { M.RoofShingles, M.CorrodedMetal },
	},
	maple = {
		walls = { rgb(244, 242, 236), rgb(252, 232, 168), rgb(188, 218, 244), rgb(244, 198, 204), rgb(194, 236, 208), rgb(214, 200, 238) },
		roofs = { rgb(44, 152, 108), rgb(204, 70, 58), rgb(52, 102, 192), rgb(96, 92, 112) },
		trims = { rgb(250, 250, 246) },
		doors = { DOOR, rgb(200, 66, 70), rgb(48, 110, 170), rgb(52, 130, 96) },
		wall = { M.WoodPlanks, M.Plaster },
		roof = { M.RoofShingles, M.ClayRoofTiles },
	},
	neon = {
		walls = { rgb(228, 226, 244), rgb(84, 188, 214), rgb(112, 62, 146), rgb(62, 52, 110), rgb(236, 128, 182) },
		roofs = { rgb(70, 56, 116), rgb(52, 44, 90), rgb(96, 70, 140) },
		trims = { rgb(255, 80, 190), rgb(70, 232, 255), rgb(184, 112, 255), rgb(255, 216, 112) },
		doors = { DOOR },
		wall = { M.Plaster, M.Concrete },
		roof = { M.Concrete },
	},
	gold = {
		walls = { rgb(246, 240, 226), rgb(236, 196, 214), rgb(240, 220, 180), rgb(210, 224, 240) },
		roofs = { rgb(110, 76, 148), rgb(58, 132, 92), rgb(196, 80, 60), rgb(78, 104, 164) },
		trims = { rgb(252, 248, 238) },
		doors = { rgb(96, 58, 44), rgb(52, 60, 96), rgb(112, 40, 56) },
		wall = { M.Marble, M.Limestone },
		roof = { M.ClayRoofTiles, M.RoofShingles },
	},
}

local GLASS = rgb(104, 152, 188)
local LIT = rgb(255, 224, 156)
local GOLD = rgb(232, 190, 66)

-- Everything a shape needs to know about its house.
type House = {
	pen: Pen,
	hw: number, hd: number, -- half sizes of the usable footprint
	high: number, rise: number, -- wall height and roof height
	wall: Color3, wallMat: Enum.Material,
	roof: Color3, roofMat: Enum.Material,
	trim: Color3, glass: Color3, glassMat: Enum.Material, door: Color3,
	flip: number, -- 1 or -1: mirrors the shape left to right
}

-- The main walls. x is mirrored by the house's flip.
local function body(o: House, x0: number, x1: number, y1: number, z0: number, z1: number, color: Color3?, y0: number?)
	local a, b = x0 * o.flip, x1 * o.flip
	box(o.pen, "Walls", math.min(a, b), math.max(a, b), y0 or -0.8, y1, z0, z1, color or o.wall, o.wallMat, true)
end

local function trimBox(o: House, name: string, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, color: Color3, material: Enum.Material?)
	local a, b = x0 * o.flip, x1 * o.flip
	box(o.pen, name, math.min(a, b), math.max(a, b), y0, y1, z0, z1, color, material or M.SmoothPlastic)
end

local function door(o: House, x: number, z: number)
	trimBox(o, "Door", x - 1.6, x + 1.6, -0.2, 6.4, z - 0.18, z + 0.1, o.door, M.Wood)
end

-- One pane that goes right through: it shows on the front and on the back.
local function windows(o: House, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number)
	trimBox(o, "Window", x0, x1, y0, y1, z0 - 0.12, z1 + 0.12, o.glass, o.glassMat)
end

-- The same, showing on both sides of the house.
local function sideWindows(o: House, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number)
	trimBox(o, "Window", x0 - 0.12, x1 + 0.12, y0, y1, z0, z1, o.glass, o.glassMat)
end

-- A roof with its ridge left to right. `ridge` is where the two slopes meet.
local function gableX(o: House, x0: number, x1: number, y: number, z0: number, z1: number, rise: number, ridge: number?)
	local a, b = x0 * o.flip, x1 * o.flip
	local x, along = (a + b) / 2, math.abs(b - a) + 0.8
	local mid = ridge or (z0 + z1) / 2
	local front, back = mid - (z0 - 0.4), z1 + 0.4 - mid
	wedge(o.pen, "Roof", x, y, mid - front / 2, along, rise, front, 0, o.roof, o.roofMat, true)
	wedge(o.pen, "Roof", x, y, mid + back / 2, along, rise, back, PI, o.roof, o.roofMat, true)
end

-- A roof with its ridge front to back. Unless `plain`, the street side shows a triangle of wall.
local function gableZ(o: House, x0: number, x1: number, y: number, z0: number, z1: number, rise: number, plain: boolean?)
	local x, half = (x0 + x1) / 2 * o.flip, math.abs(x1 - x0) / 2
	local run, along, z = half + 0.4, z1 - z0 + 0.8, (z0 + z1) / 2
	wedge(o.pen, "Roof", x - run / 2, y, z, along, rise, run, PI / 2, o.roof, o.roofMat, true)
	wedge(o.pen, "Roof", x + run / 2, y, z, along, rise, run, -PI / 2, o.roof, o.roofMat, true)
	if plain then
		return
	end
	-- the two halves of the gable, as one flat pair just in front of the roof's end
	local low = rise * half / run - 0.15
	wedge(o.pen, "Gable", x - half / 2, y, z0 - 0.42, 0.12, low, half, PI / 2, o.wall, o.wallMat)
	wedge(o.pen, "Gable", x + half / 2, y, z0 - 0.42, 0.12, low, half, -PI / 2, o.wall, o.wallMat)
end

local function chimney(o: House, x: number, z: number, y1: number)
	trimBox(o, "Chimney", x - 1, x + 1, o.high - 0.2, y1, z - 1, z + 1, rgb(164, 90, 70), M.Brick)
end

type Shape = (House) -> ()

----------------------------------------------------------------------- Rustwood: patched up and lived in

local RUST: { Shape } = {
	function(o) -- porch with one crooked post
		local f, H = -o.hd + 3.4, o.high
		body(o, -o.hw, o.hw, H, f, o.hd)
		gableX(o, -o.hw, o.hw, H, f, o.hd, o.rise)
		door(o, -o.hw * 0.45, f)
		windows(o, o.hw * 0.2, o.hw * 0.7, 3, 6.2, f, o.hd)
		sideWindows(o, -o.hw, o.hw, 3, 6.2, 0, 3.6)
		trimBox(o, "Porch", -o.hw - 0.2, o.hw * 0.05, 6.8, 7.3, -o.hd, f, o.trim, M.WoodPlanks)
		trimBox(o, "Post", -o.hw + 0.2, -o.hw + 0.8, -0.2, 6.9, -o.hd + 0.3, -o.hd + 0.9, o.trim, M.Wood)
		chimney(o, o.hw * 0.6, f + 4, H + o.rise + 0.8)
	end,
	function(o) -- narrow gable to the street, with a lean-to
		local f, H, x1 = -o.hd + 1, o.high, o.hw * 0.5
		body(o, -o.hw, x1, H, f, o.hd)
		gableZ(o, -o.hw, x1, H, f, o.hd, o.rise + 0.8)
		door(o, -o.hw * 0.65, f)
		windows(o, -o.hw * 0.25, o.hw * 0.25, 3, 6.2, f, o.hd)
		body(o, x1, o.hw, H * 0.65, f + 3, o.hd, o.roof)
		sideWindows(o, -o.hw, o.hw, 2.4, 4.6, 1, 4)
	end,
	function(o) -- shed roof of rusty sheet, boarded window, a barrel
		local f, H = -o.hd + 1.8, o.high - 0.8
		body(o, -o.hw, o.hw, H, f, o.hd)
		wedge(o.pen, "Roof", 0, H, (f + o.hd) / 2, o.hw * 2 + 0.8, o.rise * 0.8, o.hd - f + 0.8, 0, o.roof, M.CorrodedMetal, true)
		door(o, o.hw * 0.4 * o.flip, f)
		windows(o, -o.hw * 0.65, -o.hw * 0.15, 3, 6, f, o.hd)
		trimBox(o, "Plank", -o.hw * 0.72, -o.hw * 0.08, 4.2, 4.9, f - 0.3, f - 0.1, o.trim, M.Wood)
		sideWindows(o, -o.hw, o.hw, 3, 6, 0, 3)
		trimBox(o, "Awning", o.hw * 0.15, o.hw * 0.65, 6.8, 7.2, -o.hd, f, o.trim, M.CorrodedMetal)
		pillar(o.pen, "Barrel", -o.hw * 0.85 * o.flip, -0.2, 3, -o.hd + 0.9, 1.8, rgb(88, 116, 128), M.CorrodedMetal)
	end,
	function(o) -- flat roof with a water tank
		local f, H = -o.hd + 1.6, o.high - 0.4
		body(o, -o.hw, o.hw, H, f, o.hd)
		trimBox(o, "Cap", -o.hw - 0.4, o.hw + 0.4, H, H + 0.8, f - 0.4, o.hd + 0.4, o.roof, M.Concrete)
		door(o, 0, f)
		windows(o, o.hw * 0.35, o.hw * 0.75, 3, 6.2, f, o.hd)
		windows(o, -o.hw * 0.75, -o.hw * 0.35, 3, 6.2, f, o.hd)
		sideWindows(o, -o.hw, o.hw, 3, 6.2, -1, 2.4)
		pillar(o.pen, "Tank", o.hw * 0.5 * o.flip, H + 0.7, H + 4.4, o.hd * 0.3, 4.4, rgb(140, 130, 112), M.CorrodedMetal)
		trimBox(o, "Awning", -2.6, 2.6, 6.8, 7.2, -o.hd, f, o.trim, M.Wood)
	end,
	function(o) -- two floors and a chimney
		local f, H = -o.hd + 1.8, o.high + 5
		body(o, -o.hw * 0.85, o.hw * 0.85, H, f, o.hd)
		gableX(o, -o.hw * 0.85, o.hw * 0.85, H, f, o.hd, o.rise)
		door(o, -o.hw * 0.45, f)
		windows(o, o.hw * 0.1, o.hw * 0.6, 2.8, 6, f, o.hd)
		windows(o, -o.hw * 0.6, o.hw * 0.6, 8.8, 11.4, f, o.hd)
		sideWindows(o, -o.hw * 0.85, o.hw * 0.85, 8.8, 11.4, -1, 2)
		trimBox(o, "Awning", -o.hw * 0.85, o.hw * 0.85, 6.9, 7.5, -o.hd, f, o.trim, M.WoodPlanks)
		chimney(o, -o.hw * 0.55, 2, H + o.rise + 0.8)
	end,
	function(o) -- house with a tin garage
		local f, H, x1 = -o.hd + 1, o.high, o.hw * 0.15
		body(o, -o.hw, x1, H, f + 1.5, o.hd)
		gableX(o, -o.hw, x1, H, f + 1.5, o.hd, o.rise)
		body(o, x1, o.hw, 6.8, f, o.hd - 2, o.trim)
		trimBox(o, "Cap", x1 - 0.3, o.hw + 0.4, 6.8, 7.4, f - 0.4, o.hd - 1.6, o.roof, M.CorrodedMetal)
		trimBox(o, "GarageDoor", x1 + 1, o.hw - 0.8, -0.2, 5.6, f - 0.15, f + 0.1, rgb(150, 152, 158), M.CorrodedMetal)
		door(o, -o.hw * 0.65, f + 1.5)
		windows(o, -o.hw * 0.35, -o.hw * 0.02, 3, 6.2, f + 1.5, o.hd)
		sideWindows(o, -o.hw, x1, 3, 6.2, 1, 4)
	end,
}

----------------------------------------------------------------------- Maple Heights: tidy and bright

local MAPLE: { Shape } = {
	function(o) -- wide gable with a porch on two white posts
		local f, H = -o.hd + 3.4, o.high
		body(o, -o.hw, o.hw, H, f, o.hd)
		gableX(o, -o.hw, o.hw, H, f, o.hd, o.rise)
		door(o, 0, f)
		windows(o, -o.hw * 0.75, -o.hw * 0.35, 2.8, 6.4, f, o.hd)
		sideWindows(o, -o.hw, o.hw, 2.8, 6.4, -0.4, 3.4)
		trimBox(o, "Porch", -o.hw * 0.4, o.hw + 0.2, 7, 7.7, -o.hd, f + 0.1, o.roof, M.RoofShingles)
		trimBox(o, "Post", o.hw - 0.8, o.hw - 0.2, -0.2, 7.1, -o.hd + 0.3, -o.hd + 0.9, o.trim)
		trimBox(o, "Post", o.hw * 0.3, o.hw * 0.3 + 0.6, -0.2, 7.1, -o.hd + 0.3, -o.hd + 0.9, o.trim)
	end,
	function(o) -- two floors, gable to the street, bay window
		local f, H, x1 = -o.hd + 2.4, o.high + 4.5, o.hw * 0.8
		body(o, -x1, x1, H, f, o.hd)
		gableZ(o, -x1, x1, H, f, o.hd, o.rise + 1)
		door(o, -x1 * 0.6, f)
		windows(o, -x1 * 0.55, x1 * 0.55, 8.6, 11.4, f, o.hd)
		trimBox(o, "Bay", x1 * 0.08, x1 * 0.86, 0, 6.8, -o.hd + 0.2, f + 0.2, o.trim)
		trimBox(o, "Window", x1 * 0.16, x1 * 0.78, 2.6, 5.8, -o.hd + 0.05, -o.hd + 0.4, o.glass, o.glassMat)
	end,
	function(o) -- house with a garage beside it
		local f, H, x1 = -o.hd + 1.6, o.high, o.hw * 0.2
		body(o, -o.hw, x1, H + 1, f, o.hd)
		gableX(o, -o.hw, x1, H + 1, f, o.hd, o.rise)
		body(o, x1, o.hw, 7, f - 0.9, o.hd - 3, o.trim)
		gableX(o, x1, o.hw - 0.4, 7, f - 0.5, o.hd - 3.4, 2.6)
		trimBox(o, "GarageDoor", x1 + 1, o.hw - 1, -0.2, 5.8, f - 1.05, f - 0.8, rgb(198, 204, 214))
		door(o, -o.hw * 0.62, f)
		windows(o, -o.hw * 0.3, o.hw * 0.02, 3, 6.4, f, o.hd)
	end,
	function(o) -- a dormer in the roof
		local f, H, rise = -o.hd + 1.2, o.high, o.rise + 1.6
		body(o, -o.hw, o.hw, H, f, o.hd)
		gableX(o, -o.hw, o.hw, H, f, o.hd, rise)
		door(o, o.hw * 0.05, f)
		windows(o, -o.hw * 0.7, -o.hw * 0.3, 2.8, 6.4, f, o.hd)
		windows(o, o.hw * 0.4, o.hw * 0.75, 2.8, 6.4, f, o.hd)
		trimBox(o, "Dormer", -2.6, 2.6, H + 0.8, H + 4.6, f + 0.6, 0, o.wall, o.wallMat)
		trimBox(o, "DormerGlass", -1.6, 1.6, H + 1.8, H + 3.6, f + 0.45, f + 0.7, o.glass, o.glassMat)
		trimBox(o, "DormerRoof", -3.1, 3.1, H + 4.6, H + 5.2, f + 0.1, 0.5, o.roof, M.RoofShingles)
	end,
	function(o) -- L shape: a front wing with its gable to the street
		local f, H = -o.hd + 0.6, o.high
		body(o, -o.hw, o.hw, H + 0.6, -1, o.hd)
		gableX(o, -o.hw, o.hw, H + 0.6, -1, o.hd, o.rise)
		body(o, -o.hw, -o.hw * 0.05, H, f, -0.9)
		gableZ(o, -o.hw, -o.hw * 0.05, H, f, 3, o.rise, true)
		door(o, o.hw * 0.35, -1)
		windows(o, -o.hw * 0.75, -o.hw * 0.3, 2.8, 6.4, f, o.hd)
		sideWindows(o, -o.hw, o.hw, 2.8, 6.4, 1, 5)
	end,
	function(o) -- cottage: the back slope runs long and low
		local f, H = -o.hd + 1.4, o.high - 0.6
		body(o, -o.hw, o.hw, H, f, o.hd)
		gableX(o, -o.hw, o.hw, H, f, o.hd, o.rise + 2, f + (o.hd - f) * 0.28)
		door(o, -o.hw * 0.1, f)
		windows(o, o.hw * 0.3, o.hw * 0.75, 3, 6, f, o.hd)
		windows(o, -o.hw * 0.75, -o.hw * 0.42, 3, 6, f, o.hd)
		sideWindows(o, -o.hw, o.hw, 3, 6, -1.5, 1.8)
		trimBox(o, "FlowerBox", o.hw * 0.26, o.hw * 0.79, 2.3, 3, f - 0.7, f + 0.05, rgb(214, 80, 96), M.Wood)
		chimney(o, o.hw * 0.62, o.hd * 0.3, H + o.rise + 2.6)
	end,
}

----------------------------------------------------------------------- Neon Bay: flat roofs and light

local function neonBox(o: House, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number)
	trimBox(o, "Neon", x0, x1, y0, y1, z0, z1, o.trim, M.Neon)
end

local NEON: { Shape } = {
	function(o) -- two steps
		local f, H = -o.hd + 1.6, o.high
		body(o, -o.hw, o.hw, H - 1.5, f, o.hd)
		body(o, -o.hw + 0.2, o.hw * 0.15, H + 4, f + 2.5, o.hd - 0.5, o.roof, H - 1.5)
		neonBox(o, -o.hw - 0.3, o.hw + 0.3, H - 1.5, H - 0.9, f - 0.3, o.hd + 0.3)
		neonBox(o, -o.hw - 0.3, o.hw * 0.15 + 0.3, H + 4, H + 4.6, f + 2.2, o.hd - 0.2)
		door(o, -o.hw * 0.5, f)
		windows(o, -o.hw * 0.1, o.hw * 0.75, 2.6, 6.4, f, o.hd)
		sideWindows(o, -o.hw, o.hw * 0.15, H + 0.4, H + 2.8, f + 4, f + 9)
		trimBox(o, "Awning", -o.hw * 0.8, -o.hw * 0.2, 6.8, 7.3, -o.hd, f, o.trim)
	end,
	function(o) -- rounded corner
		local f, H, r = -o.hd + 0.8, o.high + 1, 4.5
		body(o, -o.hw, o.hw - r, H, f, o.hd)
		body(o, o.hw - r, o.hw, H, f + r, o.hd)
		local x = (o.hw - r) * o.flip
		pillar(o.pen, "Walls", x, -0.8, H, f + r, r * 2, o.wall, o.wallMat, true)
		pillar(o.pen, "Neon", x, H, H + 0.6, f + r, r * 2 + 0.6, o.trim, M.Neon)
		neonBox(o, -o.hw - 0.3, o.hw - r, H, H + 0.6, f - 0.3, o.hd + 0.3)
		pillar(o.pen, "Window", x, 3, 6.4, f + r, r * 2 + 0.24, o.glass, o.glassMat)
		door(o, -o.hw * 0.45, f)
		windows(o, -o.hw * 0.1, o.hw - r - 0.5, 3, 6.4, f, o.hd)
	end,
	function(o) -- tall fin with a sign
		local f, H = -o.hd + 1.4, o.high
		body(o, -o.hw, o.hw, H, f, o.hd)
		neonBox(o, -o.hw - 0.3, o.hw + 0.3, H, H + 0.6, f - 0.3, o.hd + 0.3)
		trimBox(o, "Fin", -o.hw * 0.62, -o.hw * 0.42, -0.2, H + 6.5, f - 1.2, f + 1, o.roof, M.Concrete)
		neonBox(o, -o.hw * 0.55, -o.hw * 0.49, 3, H + 6, f - 1.4, f - 1.1)
		door(o, 0, f)
		windows(o, o.hw * 0.3, o.hw * 0.8, 3, 6.6, f, o.hd)
		sideWindows(o, -o.hw, o.hw, 3, 6.6, -1, 4)
		trimBox(o, "Canopy", -2.6, 2.6, 6.9, 7.4, -o.hd, f, o.trim)
	end,
	function(o) -- the upper floor hangs out over a pillar
		local f, H = -o.hd + 0.6, o.high + 3.5
		body(o, -o.hw, o.hw * 0.4, 7.4, f + 3, o.hd)
		body(o, -o.hw, o.hw, H, f, o.hd, nil, 7.2)
		pillar(o.pen, "Pillar", (o.hw - 1.4) * o.flip, -0.6, 7.4, f + 1.4, 1.2, rgb(240, 240, 250), M.Metal, true)
		neonBox(o, -o.hw - 0.3, o.hw + 0.3, 7.05, 7.8, f - 0.3, o.hd + 0.3)
		door(o, -o.hw * 0.4, f + 3)
		windows(o, -o.hw * 0.7, o.hw * 0.7, 9.4, H - 1.4, f, o.hd)
		sideWindows(o, -o.hw, o.hw, 9.4, H - 1.4, 1, 4)
		trimBox(o, "Cap", -o.hw * 0.5, o.hw * 0.2, H, H + 1.4, -2, 3, o.roof, M.Concrete)
	end,
	function(o) -- shop with a glass front and a roof sign
		local f, H = -o.hd + 2.6, o.high - 0.5
		body(o, -o.hw, o.hw, H, f, o.hd)
		trimBox(o, "Window", -o.hw * 0.2, o.hw * 0.85, 1, 6.4, f - 0.15, f + 0.1, o.glass, o.glassMat)
		neonBox(o, -o.hw - 0.2, o.hw + 0.2, 6.9, 7.5, -o.hd, f + 0.2)
		trimBox(o, "Sign", -o.hw * 0.6, o.hw * 0.6, H, H + 3.6, f, f + 0.8, o.roof, M.Concrete)
		neonBox(o, -o.hw * 0.45, o.hw * 0.45, H + 1.3, H + 2.3, f - 0.15, f + 0.05)
		door(o, -o.hw * 0.6, f)
		sideWindows(o, -o.hw, o.hw, 3, 6.2, 1, 4)
	end,
	function(o) -- butterfly roof: two slopes rising away from the middle
		local f, H = -o.hd + 1.2, o.high
		body(o, -o.hw, o.hw, H, f, o.hd)
		local half, mid = (o.hd - f) / 2 + 0.4, (f + o.hd) / 2
		wedge(o.pen, "Roof", 0, H, mid - half / 2, o.hw * 2 + 0.8, o.rise * 0.7, half, PI, o.roof, o.roofMat, true)
		wedge(o.pen, "Roof", 0, H, mid + half / 2, o.hw * 2 + 0.8, o.rise * 0.7, half, 0, o.roof, o.roofMat, true)
		neonBox(o, -o.hw - 0.5, o.hw + 0.5, H + o.rise * 0.7 - 0.2, H + o.rise * 0.7 + 0.3, f - 0.6, f - 0.1)
		door(o, o.hw * 0.45, f)
		windows(o, -o.hw * 0.75, o.hw * 0.1, 2.4, 6.6, f, o.hd)
		sideWindows(o, -o.hw, o.hw, 2.4, 6.6, -1, 2)
	end,
}

----------------------------------------------------------------------- Goldcrest: villas

local function cornice(o: House, x0: number, x1: number, y: number, z0: number, z1: number)
	trimBox(o, "Cornice", x0 - 0.4, x1 + 0.4, y, y + 0.9, z0 - 0.4, z1 + 0.4, o.trim, M.Marble)
end

local function column(o: House, x: number, z: number, y1: number)
	pillar(o.pen, "Column", x * o.flip, -0.3, y1, z, 1.5, o.trim, M.Marble)
end

-- What every villa has: a paved path between clipped hedges, with a gold ball at each end.
local function grounds(o: House)
	trimBox(o, "Path", -2, 2, -1.6, 0.12, -o.hd - 6, -o.hd + 1.4, rgb(232, 220, 194), M.Limestone)
	for _, side in { -1, 1 } do
		trimBox(o, "Hedge", math.min(side * 3, side * o.hw), math.max(side * 3, side * o.hw), -2, 2.2, -o.hd - 5.6, -o.hd - 4.2, rgb(62, 126, 66), M.LeafyGrass)
		ball(o.pen, "GateBall", side * 3.4, 2.9, -o.hd - 4.9, 1.5, GOLD, M.Foil)
	end
end

-- A row of windows on the upper floor.
local function upstairs(o: House, x0: number, x1: number, y1: number, z0: number)
	windows(o, x0, x1, 9.8, y1 - 1, z0, o.hd)
end

local GOLDEN: { Shape } = {
	function(o) -- portico with columns and a pediment
		local f, H = -o.hd + 4, o.high
		body(o, -o.hw, o.hw, H, f, o.hd)
		cornice(o, -o.hw, o.hw, H, f, o.hd)
		column(o, -6, -o.hd + 1, H - 1.2)
		column(o, 6, -o.hd + 1, H - 1.2)
		trimBox(o, "Entablature", -7.2, 7.2, H - 1.4, H + 0.2, -o.hd + 0.1, f, o.trim, M.Marble)
		wedge(o.pen, "Pediment", -3.6, H + 0.2, -o.hd + 1.1, 2, 3.8, 7.2, PI / 2, o.roof, o.roofMat)
		wedge(o.pen, "Pediment", 3.6, H + 0.2, -o.hd + 1.1, 2, 3.8, 7.2, -PI / 2, o.roof, o.roofMat)
		door(o, 0, f)
		windows(o, o.hw * 0.55, o.hw * 0.85, 3, 7.6, f, o.hd)
		windows(o, -o.hw * 0.85, -o.hw * 0.55, 3, 7.6, f, o.hd)
		upstairs(o, -o.hw * 0.85, o.hw * 0.85, H, f)
	end,
	function(o) -- a dome on a drum
		local f, H = -o.hd + 1.6, o.high
		body(o, -o.hw, o.hw, H, f, o.hd)
		cornice(o, -o.hw, o.hw, H, f, o.hd)
		local across = math.min(o.hd * 1.1, 11)
		pillar(o.pen, "Drum", 0, H + 0.8, H + 3, 0.5, across + 1, o.trim, M.Marble)
		ball(o.pen, "Dome", 0, H + 3, 0.5, across, o.roof, M.SmoothPlastic)
		ball(o.pen, "Finial", 0, H + 3 + across / 2 + 0.4, 0.5, 1.4, GOLD, M.Foil)
		door(o, 0, f)
		trimBox(o, "Canopy", -2.8, 2.8, 6.6, 7.4, -o.hd, f, GOLD, M.Metal)
		windows(o, -o.hw * 0.75, -o.hw * 0.4, 3, 7.6, f, o.hd)
		upstairs(o, -o.hw * 0.75, o.hw * 0.75, H, f)
		sideWindows(o, -o.hw, o.hw, 3, 7.6, -2, 2)
	end,
	function(o) -- two floors under a big tiled roof
		local f, H = -o.hd + 1.2, o.high + 3
		body(o, -o.hw, o.hw, H, f, o.hd)
		gableX(o, -o.hw, o.hw, H, f, o.hd, o.rise)
		local mid = (f + o.hd) / 2
		sideWindows(o, -o.hw, o.hw, 2.8, 6.8, mid - 2.5, mid + 2.5)
		trimBox(o, "Band", -o.hw - 0.2, o.hw + 0.2, 8.4, 9.2, f - 0.2, o.hd + 0.2, o.trim, M.Marble)
		door(o, 0, f)
		windows(o, o.hw * 0.35, o.hw * 0.75, 2.8, 6.8, f, o.hd)
		windows(o, -o.hw * 0.75, -o.hw * 0.35, 2.8, 6.8, f, o.hd)
		windows(o, -o.hw * 0.6, o.hw * 0.6, 10.6, H - 1.6, f, o.hd)
	end,
	function(o) -- a tall middle between two lower wings
		local f, H, mx = -o.hd + 1.2, o.high, o.hw * 0.38
		body(o, -o.hw, o.hw, H - 3, f + 2, o.hd, o.trim)
		body(o, -mx, mx, H + 4, f, o.hd - 1)
		gableZ(o, -mx, mx, H + 4, f, o.hd - 1, 4.5)
		door(o, 0, f)
		windows(o, -mx * 0.6, mx * 0.6, H - 2.5, H + 2, f, o.hd - 1)
		windows(o, -o.hw * 0.86, o.hw * 0.86, 2.8, 6.6, f + 2, o.hd)
	end,
	function(o) -- flat roof with a gold rail and an urn
		local f, H = -o.hd + 1.4, o.high + 1.5
		body(o, -o.hw, o.hw, H, f, o.hd)
		cornice(o, -o.hw, o.hw, H, f, o.hd)
		trimBox(o, "Rail", -o.hw + 0.4, o.hw - 0.4, H + 0.9, H + 2.1, f + 0.2, f + 0.6, GOLD, M.Metal)
		for _, x in { -1, 1 } do
			trimBox(o, "Pilaster", x * o.hw * 0.3 - 0.6, x * o.hw * 0.3 + 0.6, -0.2, H, f - 0.5, f + 0.1, o.trim, M.Marble)
		end
		ball(o.pen, "Urn", 0, H + 2.8, f + 0.4, 2, GOLD, M.Foil)
		sideWindows(o, -o.hw, o.hw, 3, 8.4, -1.5, 3)
		door(o, 0, f)
		windows(o, -o.hw * 0.82, o.hw * 0.82, 3, 7.6, f, o.hd)
		upstairs(o, -o.hw * 0.82, o.hw * 0.82, H, f)
	end,
	function(o) -- mansard roof
		local f, H, rise = -o.hd + 1.2, o.high, o.rise + 0.6
		body(o, -o.hw, o.hw, H, f, o.hd)
		cornice(o, -o.hw, o.hw, H, f, o.hd)
		local y, run = H + 0.9, 3
		local x1 = o.hw * 2
		wedge(o.pen, "Roof", 0, y, f + run / 2, x1, rise, run, 0, o.roof, o.roofMat, true)
		wedge(o.pen, "Roof", 0, y, o.hd - run / 2, x1, rise, run, PI, o.roof, o.roofMat, true)
		box(o.pen, "Roof", -o.hw, o.hw, y, y + rise, f + run, o.hd - run, o.roof, o.roofMat, true)
		door(o, -o.hw * 0.4, f)
		windows(o, o.hw * 0.05, o.hw * 0.75, 3, 7.6, f, o.hd)
		upstairs(o, -o.hw * 0.75, o.hw * 0.75, H, f)
		sideWindows(o, -o.hw, o.hw, 3, 8, -1.5, 2.5)
		ball(o.pen, "Finial", 0, y + rise + 0.6, 0, 1.6, GOLD, M.Foil)
	end,
}

local SHAPES: { [string]: { Shape } } = { rust = RUST, maple = MAPLE, neon = NEON, gold = GOLDEN }

-- Is this one of the house styles ("rust", "maple", "neon", "gold")?
function CityHouses.has(style: string): boolean
	return LOOKS[style] ~= nil
end

-- Draws the house with `pen`; `roll` is the building's own random numbers.
function CityHouses.draw(pen: Pen, b: CityPlan.Building, roll: () -> number)
	local looks = LOOKS[b.style]
	local shapes = SHAPES[b.style]
	local function pick<T>(list: { T }): T
		return list[math.floor(roll() * #list) % #list + 1]
	end
	local lit = b.style == "neon" and roll() < 0.75
	local house: House = {
		pen = pen,
		hw = b.w / 2 - 0.5,
		hd = b.d / 2 - 0.5,
		high = if b.style == "gold" then math.clamp(b.h * 0.95, 12.5, 16) else math.clamp(b.h * 0.85, 8.4, 12),
		rise = math.clamp(b.d * 0.28, 3.5, 6),
		wall = pick(looks.walls),
		wallMat = pick(looks.wall),
		roof = pick(looks.roofs),
		roofMat = pick(looks.roof),
		trim = pick(looks.trims),
		glass = if lit then LIT else GLASS,
		glassMat = if lit then M.Neon else M.Glass,
		door = if b.style == "neon" then rgb(44, 34, 74) else pick(looks.doors),
		flip = if roll() < 0.5 then -1 else 1,
	}
	shapes[b.seed % #shapes + 1](house)
	if b.style == "gold" then
		grounds(house)
	end
end

return CityHouses
