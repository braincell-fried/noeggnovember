--!strict
-- The filler of the region: houses, flats, towers and trees from CityPlan, out of a few parts
-- each. Looks only, outside only. Walls, roofs and trunks can be bumped into; windows, doors and
-- trim cannot. The same seed always builds the same thing.
--
-- A building is drawn in its own space: the middle of its footprint on the ground, -Z faces the
-- street, X is -w/2..w/2 and Z is -d/2..d/2. Nothing sticks out of that footprint.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CityPlan = require(Shared.CityPlan)
local Region = require(Shared.Region)
local TreeShape = require(Shared.TreeShape)

type Building = CityPlan.Building

local NEAR = 600 -- built before build() returns, with all of Rustwood
local SLICE = 0.002 -- seconds of work per frame for the rest
local CELL = 64 -- studs per Model, for streaming

local rgb = Color3.fromRGB
local M = Enum.Material
local PI = math.pi

local CityBuilder = {}

----------------------------------------------------------------------- parts

local function finishPart(p: BasePart, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, solid: boolean, parent: Instance)
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = solid
	p.CanQuery = solid
	p.CanTouch = false
	p.CastShadow = math.max(size.X, size.Y, size.Z) >= 10
	p.Parent = parent
end

-- Draws in the space of one building or tree.
type Pen = { model: Model, base: CFrame }

-- A box given by its edges.
local function box(pen: Pen, name: string, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, color: Color3, material: Enum.Material, solid: boolean?)
	local at = pen.base * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
	finishPart(Instance.new("Part"), name, Vector3.new(x1 - x0, y1 - y0, z1 - z0), at, color, material, solid == true, pen.model)
end

-- A wedge sitting on y0, `run` long towards its high side. turn 0: high towards +Z, PI: towards -Z,
-- PI/2: towards +X, -PI/2: towards -X. `along` is its other length.
local function wedge(pen: Pen, name: string, x: number, y0: number, z: number, along: number, rise: number, run: number, turn: number, color: Color3, material: Enum.Material, solid: boolean?)
	local at = pen.base * CFrame.new(x, y0 + rise / 2, z) * CFrame.Angles(0, turn, 0)
	finishPart(Instance.new("WedgePart"), name, Vector3.new(along, rise, run), at, color, material, solid == true, pen.model)
end

-- An upright cylinder.
local function pillar(pen: Pen, name: string, x: number, y0: number, y1: number, z: number, across: number, color: Color3, material: Enum.Material, solid: boolean?)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	local at = pen.base * CFrame.new(x, (y0 + y1) / 2, z) * CFrame.Angles(0, 0, PI / 2)
	finishPart(p, name, Vector3.new(y1 - y0, across, across), at, color, material, solid == true, pen.model)
end

local function ball(pen: Pen, name: string, x: number, y: number, z: number, across: number, color: Color3, material: Enum.Material)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	finishPart(p, name, Vector3.new(across, across, across), pen.base * CFrame.new(x, y, z), color, material, false, pen.model)
end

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
local DARK = rgb(70, 70, 80)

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
		trimBox(o, "Porch", -o.hw, o.hw * 0.05, 6.8, 7.3, -o.hd, f, o.trim, M.WoodPlanks)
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
		trimBox(o, "Porch", -o.hw * 0.4, o.hw, 7, 7.7, -o.hd, f + 0.1, o.roof, M.RoofShingles)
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
		body(o, -o.hw, o.hw * 0.15, H + 4, f + 2.5, o.hd - 0.5, o.roof, H - 2)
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
		windows(o, -o.hw * 0.1, o.hw - r, 3, 6.4, f, o.hd)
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
		neonBox(o, -o.hw - 0.3, o.hw + 0.3, 7.2, 7.8, f - 0.3, o.hd + 0.3)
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
		windows(o, o.hw * 0.55, o.hw * 0.85, 3, 8, f, o.hd)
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
		windows(o, -o.hw * 0.75, -o.hw * 0.4, 3, 8, f, o.hd)
		sideWindows(o, -o.hw, o.hw, 3, 8, -2, 2)
	end,
	function(o) -- two floors under a big tiled roof with a gold ridge
		local f, H = -o.hd + 1.2, o.high + 3
		body(o, -o.hw, o.hw, H, f, o.hd)
		gableX(o, -o.hw, o.hw, H, f, o.hd, o.rise)
		local mid = (f + o.hd) / 2
		trimBox(o, "Ridge", -o.hw - 0.4, o.hw + 0.4, H + o.rise - 0.3, H + o.rise + 0.3, mid - 0.3, mid + 0.3, GOLD, M.Metal)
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
	function(o) -- flat roof with a gold rail and urns
		local f, H = -o.hd + 1.4, o.high + 1.5
		body(o, -o.hw, o.hw, H, f, o.hd)
		cornice(o, -o.hw, o.hw, H, f, o.hd)
		trimBox(o, "Rail", -o.hw + 0.4, o.hw - 0.4, H + 0.9, H + 2.1, f + 0.2, f + 0.6, GOLD, M.Metal)
		for _, x in { -1, 1 } do
			trimBox(o, "Pilaster", x * o.hw * 0.3 - 0.6, x * o.hw * 0.3 + 0.6, -0.2, H, f - 0.5, f + 0.1, o.trim, M.Marble)
			ball(o.pen, "Urn", x * (o.hw - 0.8), H + 1.9, f + 0.6, 2, GOLD, M.Foil)
		end
		door(o, 0, f)
		windows(o, -o.hw * 0.82, o.hw * 0.82, 3, 8.4, f, o.hd)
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
		windows(o, o.hw * 0.05, o.hw * 0.75, 3, 8, f, o.hd)
		sideWindows(o, -o.hw, o.hw, 3, 8, -1.5, 2.5)
		ball(o.pen, "Finial", 0, y + rise + 0.6, 0, 1.6, GOLD, M.Foil)
	end,
}

local SHAPES: { [string]: { Shape } } = { rust = RUST, maple = MAPLE, neon = NEON, gold = GOLDEN }

----------------------------------------------------------------------- flats: brick blocks with rows of windows

local function flats(pen: Pen, b: Building, roll: () -> number, kind: number)
	local walls = { rgb(188, 118, 96), rgb(206, 180, 146), rgb(160, 150, 162), rgb(150, 170, 176) }
	local wall = walls[math.floor(roll() * #walls) % #walls + 1]
	local pale = wall:Lerp(rgb(255, 250, 240), 0.45)
	local hw, hd = b.w / 2 - 0.5, b.d / 2 - 1.2
	box(pen, "Walls", -hw, hw, -0.8, b.h, -hd, hd, wall, M.Brick, true)
	box(pen, "Cap", -hw - 0.4, hw + 0.4, b.h, b.h + 1.2, -hd - 0.4, hd + 0.4, pale, M.Concrete, true)
	local floors = 4
	local step = (b.h - 9) / floors
	for i = 0, floors - 1 do
		local y = 9.4 + i * step
		box(pen, "Window", -hw + 2, hw - 2, y, y + math.min(3.6, step - 2), -hd - 0.12, hd + 0.12, GLASS, M.Glass)
	end
	box(pen, "Door", -2.4, 2.4, -0.2, 7, -hd - 0.2, -hd + 0.1, DOOR, M.Wood)
	if kind == 0 then -- pilasters split the rows into windows
		for _, x in { -hw / 3, hw / 3 } do
			box(pen, "Pilaster", x - 1.4, x + 1.4, -0.2, b.h, -hd - 0.4, hd + 0.4, wall, M.Brick)
		end
		pillar(pen, "Tank", hw * 0.55, b.h + 1.1, b.h + 6, 0, 6, rgb(130, 118, 100), M.CorrodedMetal)
	elseif kind == 1 then -- long balconies
		for _, i in { 1, 3 } do
			local y = 8.6 + i * step
			box(pen, "Balcony", -hw + 1, hw - 1, y, y + 0.8, -hd - 1.1, -hd + 0.2, pale, M.Concrete)
		end
		box(pen, "Hut", -hw * 0.6, -hw * 0.2, b.h + 1.1, b.h + 5, -3, 3, wall, M.Brick)
	else -- a stair tower up the front
		box(pen, "Stair", 4, 11, -0.6, b.h + 4, -hd - 1, -hd + 2, pale, M.Plaster, true)
		box(pen, "Window", 6.4, 8.6, 9, b.h, -hd - 1.15, -hd, GLASS, M.Glass)
		box(pen, "Hut", -hw * 0.8, -hw * 0.45, b.h + 1.1, b.h + 3.8, -2, 3, DARK, M.Metal)
	end
end

----------------------------------------------------------------------- towers

type Tower = {
	pen: Pen,
	hw: number, hd: number, h: number,
	shaft: Color3, shaftMat: Enum.Material,
	glow: Color3, glowMat: Enum.Material, thick: number, -- the bands
}

local function shaft(t: Tower, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number)
	box(t.pen, "Walls", x0, x1, y0, y1, z0, z1, t.shaft, t.shaftMat, true)
end

local function band(t: Tower, x0: number, x1: number, y: number, z0: number, z1: number)
	box(t.pen, "Band", x0 - 0.2, x1 + 0.2, y, y + t.thick, z0 - 0.2, z1 + 0.2, t.glow, t.glowMat)
end

-- `count` bands spread between y0 and y1.
local function bands(t: Tower, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, count: number)
	for i = 1, count do
		band(t, x0, x1, y0 + (y1 - y0) * i / (count + 0.5), z0, z1)
	end
end

local function lobby(t: Tower, x: number)
	box(t.pen, "Door", x - 3, x + 3, -0.2, 7, -t.hd - 0.2, -t.hd + 0.1, LIT, M.Glass)
end

local TOWERS: { (Tower) -> () } = {
	function(t) -- setbacks
		local w, d, h = t.hw, t.hd, t.h
		shaft(t, -w, w, -0.8, h * 0.5, -d, d)
		shaft(t, -w * 0.74, w * 0.74, h * 0.5, h * 0.8, -d * 0.74, d * 0.74)
		shaft(t, -w * 0.48, w * 0.48, h * 0.8, h, -d * 0.48, d * 0.48)
		bands(t, -w, w, 6, h * 0.5 + 1, -d, d, 3)
		bands(t, -w * 0.74, w * 0.74, h * 0.5, h * 0.8 + 1, -d * 0.74, d * 0.74, 2)
		bands(t, -w * 0.48, w * 0.48, h * 0.8, h + 1, -d * 0.48, d * 0.48, 1)
		box(t.pen, "Cap", -w * 0.2, w * 0.2, h, h + 4, -d * 0.2, d * 0.2, t.glow, t.glowMat)
		lobby(t, 0)
	end,
	function(t) -- a crown of four fins
		local w, d, h = t.hw, t.hd, t.h
		shaft(t, -w, w, -0.8, h * 0.9, -d, d)
		bands(t, -w, w, 6, h * 0.9, -d, d, 4)
		box(t.pen, "Crown", -w * 0.7, w * 0.7, h * 0.9, h * 0.96, -d * 0.7, d * 0.7, t.glow, t.glowMat)
		for _, x in { -1, 1 } do
			for _, z in { -1, 1 } do
				box(t.pen, "Fin", x * w - 1.4, x * w + 1.4, h * 0.84, h + 5, z * d - 1.4, z * d + 1.4, t.shaft:Lerp(t.glow, 0.35), M.Metal)
			end
		end
		lobby(t, 0)
	end,
	function(t) -- antenna and beacon
		local w, d, h = t.hw, t.hd, t.h
		shaft(t, -w, w, -0.8, h, -d, d)
		bands(t, -w, w, 6, h, -d, d, 6)
		box(t.pen, "Cap", -w * 0.55, w * 0.55, h, h + 3, -d * 0.55, d * 0.55, t.shaft, t.shaftMat, true)
		pillar(t.pen, "Antenna", 0, h + 3, h * 1.12 + 6, 0, 1, rgb(200, 205, 220), M.Metal)
		ball(t.pen, "Beacon", 0, h * 1.12 + 6, 0, 2.2, rgb(255, 70, 80), M.Neon)
		lobby(t, 0)
	end,
	function(t) -- one end is round
		local w, d, h = t.hw, t.hd, t.h
		local r = math.min(d, w * 0.8)
		local x = w - r
		shaft(t, -w, x, -0.8, h, -r, r)
		pillar(t.pen, "Walls", x, -0.8, h, 0, r * 2, t.shaft, t.shaftMat, true)
		for i = 1, 4 do
			local y = 6 + (h - 6) * i / 4.5
			box(t.pen, "Band", -w - 0.2, x, y, y + t.thick, -r - 0.2, r + 0.2, t.glow, t.glowMat)
			pillar(t.pen, "Band", x, y, y + t.thick, 0, r * 2 + 0.4, t.glow, t.glowMat)
		end
		pillar(t.pen, "Cap", x, h, h + 2.5, 0, r * 1.3, t.glow, t.glowMat)
		box(t.pen, "Door", -w * 0.6 - 2, -w * 0.6 + 2, -0.2, 7, -r - 0.2, -r + 0.1, LIT, M.Glass)
	end,
	function(t) -- twins with a skybridge
		local w, d, h = t.hw, t.hd * 0.85, t.h
		local gap = w * 0.16
		for i, side in { { -w, -gap }, { gap, w } } do
			local top = if i == 1 then h else h * 0.84
			shaft(t, side[1], side[2], -0.8, top, -d, d)
			bands(t, side[1], side[2], 6, top, -d, d, 3)
			box(t.pen, "Cap", side[1] + 2, side[2] - 2, top, top + 2.5, -d + 2, d - 2, t.glow, t.glowMat)
		end
		box(t.pen, "Bridge", -gap - 0.5, gap + 0.5, h * 0.55, h * 0.55 + 5, -d * 0.45, d * 0.45, t.glow, t.glowMat)
		box(t.pen, "Door", -w * 0.6 - 2, -w * 0.6 + 2, -0.2, 7, -d - 0.2, -d + 0.1, LIT, M.Glass)
	end,
	function(t) -- a thin glass slab with upright fins on a podium
		local w, d, h = t.hw, t.hd, t.h
		local z = d * 0.5
		shaft(t, -w, w, -0.8, 10, -d, d)
		box(t.pen, "Walls", -w * 0.92, w * 0.92, 10, h, -z, z, t.shaft:Lerp(GLASS, 0.5), M.Glass, true)
		for i = 0, 3 do
			local x = -w * 0.92 + i * w * 1.84 / 3
			box(t.pen, "Fin", x - 0.5, x + 0.5, 10, h + 2, -z - 0.9, z + 0.9, t.glow, t.glowMat)
		end
		bands(t, -w * 0.92, w * 0.92, 10, h, -z, z, 3)
		box(t.pen, "Sign", -w * 0.5, w * 0.5, h, h + 6, -0.6, 0.6, t.glow, t.glowMat)
		lobby(t, 0)
	end,
}

local function tower(pen: Pen, b: Building, roll: () -> number, shape: number)
	local function pick(list: { Color3 }): Color3
		return list[math.floor(roll() * #list) % #list + 1]
	end
	local gold = b.style == "tower_gold"
	TOWERS[shape]({
		pen = pen,
		hw = b.w / 2 - 0.8,
		hd = b.d / 2 - 0.8,
		h = b.h,
		shaft = if gold
			then pick({ rgb(240, 230, 206), rgb(214, 196, 176), rgb(196, 214, 232), rgb(232, 204, 212) })
			else pick({ rgb(62, 54, 118), rgb(46, 84, 146), rgb(108, 60, 146), rgb(40, 108, 148), rgb(124, 68, 122) }),
		shaftMat = if gold then M.Limestone else M.SmoothPlastic,
		glow = if gold
			then pick({ rgb(92, 134, 176), rgb(64, 116, 130), GOLD })
			else pick({ rgb(255, 88, 196), rgb(76, 228, 255), rgb(184, 116, 255), rgb(255, 212, 116) }),
		glowMat = if gold then M.Glass else M.Neon,
		thick = if gold then 2.6 else 1,
	})
end

----------------------------------------------------------------------- one building

local function frameOf(x: number, y: number, z: number, yaw: number): CFrame
	return CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0)
end

function CityBuilder.make(parent: Instance, b: CityPlan.Building): Model
	local model = Instance.new("Model")
	model.Name = b.style
	model:SetAttribute("Kind", b.style)
	local pen: Pen = { model = model, base = frameOf(b.x, b.y, b.z, b.yaw) }
	local roll = TreeShape.random(b.seed)
	local looks = LOOKS[b.style]
	if looks then
		local shapes = SHAPES[b.style]
		local function pick<T>(list: { T }): T
			return list[math.floor(roll() * #list) % #list + 1]
		end
		local lit = b.style == "neon" and roll() < 0.75
		shapes[b.seed % #shapes + 1]({
			pen = pen,
			hw = b.w / 2 - 0.5,
			hd = b.d / 2 - 0.5,
			high = math.clamp(b.h * 0.85, 8.4, 12),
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
		})
	elseif b.style == "flats" then
		flats(pen, b, roll, b.seed % 3)
	else
		tower(pen, b, roll, b.seed % #TOWERS + 1)
	end
	model.Parent = parent
	return model
end

----------------------------------------------------------------------- trees: at most 4 parts

local BARK = rgb(132, 94, 64)
local GREENS = { rgb(86, 170, 76), rgb(110, 190, 80), rgb(68, 148, 86), rgb(138, 186, 72) }
local PINKS = { rgb(246, 166, 196), rgb(255, 196, 216), rgb(232, 138, 176) }
local PINES = { rgb(46, 120, 84), rgb(58, 136, 80), rgb(40, 106, 90) }
local DRY = { rgb(160, 144, 74), rgb(140, 132, 82), rgb(178, 140, 70) }
local PALMS = { rgb(56, 172, 112), rgb(84, 186, 96) }
local LEAVES = M.LeafyGrass

local TREES: { [string]: (Pen, number, () -> number) -> () } = {
	round = function(pen, s, roll)
		local leaf = GREENS[math.floor(roll() * #GREENS) % #GREENS + 1]
		pillar(pen, "Trunk", 0, -0.6, 6 * s, 0, 1.2 * s, BARK, M.Wood, true)
		ball(pen, "Leaves", 0, 8.4 * s, 0, 6.4 * s, leaf, LEAVES)
		ball(pen, "Leaves", 2.1 * s, 6.8 * s, 0.7 * s, 4.4 * s, leaf:Lerp(rgb(30, 90, 60), 0.2), LEAVES)
		ball(pen, "Leaves", -1.8 * s, 7.2 * s, -1 * s, 4.8 * s, leaf:Lerp(rgb(220, 230, 110), 0.2), LEAVES)
	end,
	blossom = function(pen, s, roll)
		local i = math.floor(roll() * #PINKS) % #PINKS
		pillar(pen, "Trunk", 0, -0.6, 6 * s, 0, 1.1 * s, rgb(112, 72, 60), M.Wood, true)
		ball(pen, "Leaves", 0, 8.2 * s, 0, 6 * s, PINKS[i + 1], M.Grass)
		ball(pen, "Leaves", 2.6 * s, 6.8 * s, -0.8 * s, 4.2 * s, PINKS[(i + 1) % 3 + 1], M.Grass)
		ball(pen, "Leaves", -2.4 * s, 7 * s, 0.9 * s, 4.6 * s, PINKS[(i + 2) % 3 + 1], M.Grass)
	end,
	-- a fir: two crossed points, so it looks like a triangle from every side
	pine = function(pen, s, roll)
		local leaf = PINES[math.floor(roll() * #PINES) % #PINES + 1]
		local half, tall = 3.2 * s, 11.5 * s
		wedge(pen, "Leaves", -half / 2, -0.4, 0, 1.6 * s, tall, half, PI / 2, leaf, LEAVES)
		wedge(pen, "Leaves", half / 2, -0.4, 0, 1.6 * s, tall, half, -PI / 2, leaf, LEAVES)
		local other = leaf:Lerp(rgb(20, 50, 40), 0.18)
		wedge(pen, "Leaves", 0, -0.4, -half / 2, 1.6 * s, tall * 0.92, half, 0, other, LEAVES)
		wedge(pen, "Leaves", 0, -0.4, half / 2, 1.6 * s, tall * 0.92, half, PI, other, LEAVES)
	end,
	dry = function(pen, s, roll)
		pillar(pen, "Trunk", 0, -0.6, 7 * s, 0, 1 * s, rgb(126, 104, 82), M.Wood, true)
		local leaf = DRY[math.floor(roll() * #DRY) % #DRY + 1]
		local branch = { model = pen.model, base = pen.base * CFrame.new(0, 4.4 * s, 0) * CFrame.Angles(0, 0, -0.75) }
		pillar(branch, "Branch", 0, 0, 3.8 * s, 0, 0.55 * s, rgb(126, 104, 82), M.Wood)
		ball(pen, "Leaves", -0.3 * s, 8.2 * s, 0, 4.4 * s, leaf, LEAVES)
		ball(pen, "Leaves", 2.8 * s, 7.4 * s, 0, 2.8 * s, leaf:Lerp(BARK, 0.2), LEAVES)
	end,
	palm = function(pen, s, roll)
		local leaf = PALMS[math.floor(roll() * #PALMS) % #PALMS + 1]
		local trunk = { model = pen.model, base = pen.base * CFrame.new(0, -0.6, 0) * CFrame.Angles(0, 0, -0.1) }
		pillar(trunk, "Trunk", 0, 0, 11 * s, 0, 1 * s, rgb(168, 130, 90), M.Wood, true)
		local top = trunk.base:PointToWorldSpace(Vector3.new(0, 11 * s, 0))
		-- three fat leaves that point out and down
		for i = 0, 2 do
			local out = CFrame.new(top) * CFrame.Angles(0, i * PI * 2 / 3, 0) * CFrame.Angles(0.3, 0, 0)
			local frond = { model = pen.model, base = out }
			wedge(frond, "Leaves", 0, -1.3 * s, 2.9 * s, 2.6 * s, 2 * s, 6.4 * s, PI, leaf:Lerp(rgb(30, 100, 80), i * 0.14), LEAVES)
		end
	end,
	topiary = function(pen, s, roll)
		local leaf = rgb(52, 128, 76):Lerp(rgb(104, 170, 80), roll())
		pillar(pen, "Trunk", 0, -0.6, 1.6 * s, 0, 2.4 * s, rgb(236, 232, 222), M.Marble, true)
		ball(pen, "Leaves", 0, 2.9 * s, 0, 3.6 * s, leaf, LEAVES)
		ball(pen, "Leaves", 0, 5.6 * s, 0, 2.8 * s, leaf, LEAVES)
		ball(pen, "Leaves", 0, 7.6 * s, 0, 1.8 * s, leaf, LEAVES)
	end,
}

local function plant(parent: Instance, t: CityPlan.Tree)
	local model = Instance.new("Model")
	model.Name = "Tree"
	model:SetAttribute("Kind", "tree")
	local roll = TreeShape.random(t.seed)
	local pen: Pen = { model = model, base = frameOf(t.x, t.y, t.z, roll() * PI * 2) };
	(TREES[t.style] or TREES.round)(pen, t.scale, roll)
	model.Parent = parent
end

----------------------------------------------------------------------- everything

local started = false

-- Builds what is within 600 studs of `near`, and all of Rustwood, before returning. The rest
-- follows in small slices, nearest first.
function CityBuilder.build(parent: Instance, near: Vector3)
	if started then
		return
	end
	started = true

	local folder = Instance.new("Folder")
	folder.Name = "City"
	folder.Parent = parent
	local cells: { [number]: Model } = {}
	local function cellAt(x: number, z: number): Model
		local cx, cz = math.floor(x / CELL), math.floor(z / CELL)
		local key = cx * 4096 + cz
		local model = cells[key]
		if not model then
			model = Instance.new("Model")
			model.Name = "C" .. cx .. "_" .. cz
			model.Parent = folder
			cells[key] = model
		end
		return model
	end

	type Job = { far: number, run: () -> () }
	local first: { Job } = {}
	local later: { Job } = {}
	local function job(x: number, z: number, city: string?, run: () -> ())
		local far = math.sqrt((x - near.X) ^ 2 + (z - near.Z) ^ 2)
		table.insert(if far < NEAR or city == "rustwood" then first else later, { far = far, run = run })
	end
	for _, list in { CityPlan.buildings, CityPlan.towers } do
		for _, b in list do
			job(b.x, b.z, b.city, function()
				CityBuilder.make(cellAt(b.x, b.z), b)
			end)
		end
	end
	for _, t in CityPlan.trees do
		job(t.x, t.z, Region.cityAt(t.x, t.z), function()
			plant(cellAt(t.x, t.z), t)
		end)
	end
	local function nearer(a: Job, b: Job): boolean
		return a.far < b.far
	end
	table.sort(first, nearer)
	table.sort(later, nearer)

	for _, entry in first do
		entry.run()
	end
	task.spawn(function()
		task.wait()
		local slice = os.clock()
		for _, entry in later do
			if os.clock() - slice > SLICE then
				task.wait()
				slice = os.clock()
			end
			entry.run()
		end
	end)
end

return CityBuilder
