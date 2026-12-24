--!strict
-- Town buildings: Maple Heights school, Goldcrest's old square and city hall.
-- Local space: -Z is the road side.

local Kit = require(script.Parent.LandmarkKit)

type Pen = Kit.Pen

local M = Enum.Material
local rgb = Color3.fromRGB
local PI = math.pi

local Civic = {}

local WHITE = rgb(246, 242, 232)
local MARBLE = rgb(238, 232, 220)
local GOLD = rgb(232, 190, 70)
local DARK = rgb(52, 50, 62)
local SLATE = rgb(70, 82, 130)
local GLASS = rgb(150, 200, 232)
local HEDGE = rgb(52, 124, 68)
local WATER = rgb(96, 190, 236)
local WARM = rgb(255, 220, 150)
local BRICK = rgb(190, 96, 74)

-- A pointed gable facing the road, from two wedges.
local function pediment(pen: Pen, x: number, y: number, z: number, wide: number, rise: number, deep: number, color: Color3, material: Enum.Material)
	Kit.wedge(pen, "Pediment", x - wide / 4, y, z, deep, rise, wide / 2, PI / 2, color, material, true)
	Kit.wedge(pen, "Pediment", x + wide / 4, y, z, deep, rise, wide / 2, -PI / 2, color, material, true)
end

-- A pitched roof with its ridge running left to right.
local function ridge(pen: Pen, x0: number, x1: number, y: number, z0: number, z1: number, rise: number, color: Color3)
	local run = (z1 - z0) / 2
	Kit.wedge(pen, "Roof", (x0 + x1) / 2, y, z0 + run / 2, x1 - x0, rise, run, 0, color, M.RoofShingles, true)
	Kit.wedge(pen, "Roof", (x0 + x1) / 2, y, z1 - run / 2, x1 - x0, rise, run, PI, color, M.RoofShingles, true)
end

local function flag(pen: Pen, x: number, y: number, z: number, high: number, color: Color3)
	Kit.drum(pen, "Flagpole", x, y, y + high, z, 0.5, WHITE, M.Metal, true)
	Kit.box(pen, "Flag", x + 0.25, x + 5.6, y + high - 3.6, y + high - 0.4, z - 0.1, z + 0.1, color, M.Fabric)
	Kit.ball(pen, "FlagKnob", x, y + high + 0.3, z, 0.9, GOLD, M.Metal)
end

function Civic.school(pen: Pen)
	Kit.box(pen, "Lawn", -50, 50, -1, 0.2, -30, 30, rgb(112, 170, 92), M.Grass, true)
	Kit.box(pen, "Court", -48, -16, 0.2, 0.3, -27, -5, rgb(196, 112, 88), M.Asphalt, true)
	Kit.box(pen, "Walk", -5, 5, 0.2, 0.32, -30, 2, rgb(214, 208, 196), M.Pavement, true)
	-- the main building, two floors, with a wing at each end
	Kit.box(pen, "School", -32, 32, 0.2, 22, 4, 27, BRICK, M.Brick, true)
	ridge(pen, -33.5, 33.5, 22, 2.5, 28.5, 9, rgb(70, 140, 108))
	Kit.box(pen, "Band", -32.3, 32.3, 11, 12.4, 3.7, 27.3, WHITE, M.Concrete)
	for _, s in { -1, 1 } do
		local x0, x1 = math.min(s * 32, s * 48), math.max(s * 32, s * 48)
		Kit.box(pen, "Wing", x0, x1, 0.2, 14, -2, 27, rgb(236, 208, 150), M.Brick, true)
		Kit.box(pen, "WingRoof", x0 - 0.6, x1 + 0.6, 14, 15.4, -2.6, 27.6, rgb(70, 140, 108), M.RoofShingles, true)
		Kit.box(pen, "Window", s * 40 - 6, s * 40 + 6, 4, 10, -2.3, -1.9, GLASS, M.Glass)
		Kit.box(pen, "WindowBar", s * 40 - 0.3, s * 40 + 0.3, 4, 10, -2.5, -2.3, WHITE)
		for _, x in { 13, 20.5, 28 } do
			for _, y in { 3.6, 14.6 } do
				Kit.box(pen, "Window", s * x - 2.4, s * x + 2.4, y, y + 5, 3.7, 4.1, GLASS, M.Glass)
			end
		end
	end
	-- the porch and the clock tower over it
	Kit.box(pen, "Steps", -10, 10, 0.2, 0.9, -1, 4, MARBLE, M.Concrete, true)
	for _, x in { -7.5, 7.5 } do
		Kit.drum(pen, "Column", x, 0.9, 11, 0.6, 1.6, WHITE, M.Marble, true)
	end
	Kit.box(pen, "PorchRoof", -9.4, 9.4, 11, 12.6, -1, 4, WHITE, M.Concrete, true)
	Kit.box(pen, "Door", -4.5, 4.5, 0.9, 9.6, 3.6, 4, rgb(80, 56, 44), M.Wood)
	Kit.sign(pen, "MAPLE HEIGHTS SCHOOL", -9.2, 9.2, 12.8, 15.6, -0.9, -0.5, rgb(40, 74, 60), WHITE)
	Kit.box(pen, "ClockTower", -7, 7, 22, 40, 3.4, 15, BRICK, M.Brick, true)
	Kit.box(pen, "TowerCap", -8, 8, 40, 41.4, 2.6, 15.8, WHITE, M.Concrete, true)
	Kit.roller(pen, "ClockFace", 0, 33, 3.3, 0.4, 8, DARK)
	Kit.roller(pen, "ClockFace", 0, 33, 3.1, 0.3, 7, WHITE)
	Kit.box(pen, "Hand", -0.25, 0.25, 33, 36, 2.8, 3, DARK)
	Kit.box(pen, "Hand", 0, 2.4, 32.75, 33.25, 2.8, 3, DARK)
	pediment(pen, 0, 41.4, 9.2, 16, 8, 13, rgb(70, 140, 108), M.RoofShingles)
	flag(pen, 0, 47, 9.2, 8, rgb(204, 72, 60))
	-- the playground: hoops, hopscotch, a slide
	for _, x in { -46, -18 } do
		local s = if x < -32 then 1 else -1
		Kit.drum(pen, "HoopPole", x, 0.3, 9, -16, 0.6, DARK, M.Metal, true)
		Kit.box(pen, "Backboard", x - 0.2, x + 0.2, 7.4, 11, -18.4, -13.6, WHITE)
		Kit.box(pen, "Hoop", x + s * 0.2, x + s * 2.4, 7.6, 7.9, -17.1, -14.9, rgb(232, 120, 50), M.Metal)
	end
	Kit.drum(pen, "CourtCircle", -32, 0.3, 0.34, -16, 9, WHITE)
	Kit.drum(pen, "CourtMiddle", -32, 0.3, 0.36, -16, 8, rgb(196, 112, 88), M.Asphalt)
	for i = 0, 4 do
		local x = if i % 2 == 0 then 14 else 16.6
		Kit.box(pen, "Hopscotch", x - 1.2, x + 1.2, 0.2, 0.28, -24 + i * 2.8, -21.6 + i * 2.8, ({ WHITE, GOLD, WATER })[i % 3 + 1])
	end
	Kit.box(pen, "SlideTower", 34, 39, 0.2, 5, -20, -15, rgb(70, 130, 210), M.SmoothPlastic, true)
	Kit.wedge(pen, "Slide", 43.5, 0.2, -17.5, 3, 4.8, 9, -PI / 2, rgb(255, 200, 60), M.SmoothPlastic, true)
	Kit.box(pen, "SlideRoof", 33.6, 39.4, 8, 8.8, -20.4, -14.6, rgb(222, 80, 70))
	for _, x in { 34.4, 38.6 } do
		Kit.box(pen, "SlidePost", x - 0.2, x + 0.2, 5, 8, -19.6, -19.2, DARK)
	end
	Kit.bench(pen, 24, -10, 0)
	Kit.bench(pen, -10, -12, PI / 2)
	-- the fence along the road, open at the walk
	for _, s in { -1, 1 } do
		local x0, x1 = math.min(s * 7, s * 49), math.max(s * 7, s * 49)
		Kit.box(pen, "Fence", x0, x1, 2.4, 2.8, -29.8, -29.4, WHITE, M.Wood, true)
		for i = 0, 3 do
			local x = x0 + i * 14
			Kit.box(pen, "FencePost", x - 0.3, x + 0.3, 0.2, 3.2, -29.9, -29.3, WHITE, M.Wood, true)
		end
		Kit.box(pen, "GatePost", s * 6.6 - 1, s * 6.6 + 1, 0.2, 6, -30, -28, BRICK, M.Brick, true)
		Kit.ball(pen, "GateBall", s * 6.6, 6.8, -29, 1.8, WHITE, M.Marble)
	end
end

local function obelisk(pen: Pen, x: number, z: number, high: number)
	Kit.box(pen, "ObeliskBase", x - 2, x + 2, 0.3, 2.3, z - 2, z + 2, MARBLE, M.Marble, true)
	Kit.box(pen, "Obelisk", x - 1, x + 1, 2.3, high, z - 1, z + 1, MARBLE, M.Marble, true)
	Kit.ball(pen, "ObeliskTop", x, high + 1.2, z, 2.6, GOLD, M.Foil)
end

local function statue(pen: Pen, x: number, z: number)
	Kit.box(pen, "StatueBase", x - 3, x + 3, 0.3, 4, z - 3, z + 3, MARBLE, M.Marble, true)
	Kit.box(pen, "StatueLegs", x - 1, x + 1, 4, 7.2, z - 0.6, z + 0.6, GOLD, M.Metal, true)
	Kit.box(pen, "StatueBody", x - 1.5, x + 1.5, 7.2, 10.8, z - 0.9, z + 0.9, GOLD, M.Metal, true)
	Kit.ball(pen, "StatueHead", x, 11.9, z, 2.2, GOLD, M.Metal)
	-- one arm raised, holding up a very important sponge
	Kit.barX(pen, "StatueArm", x + 1.2, 10, x + 3.6, 13.4, z - 0.4, z + 0.4, 0.8, GOLD, M.Metal)
	Kit.box(pen, "Sponge", x + 2.8, x + 5, 13.4, 14.8, z - 0.8, z + 0.8, rgb(246, 214, 90))
	Kit.sign(pen, "SIR SCRUBS-A-LOT", x - 2.8, x + 2.8, 1.4, 3.2, z - 3.2, z - 3, DARK, GOLD)
end

function Civic.square(pen: Pen)
	Kit.box(pen, "Paving", -42, 42, -1, 0.3, -38, 38, rgb(214, 204, 186), M.Cobblestone, true)
	Kit.drum(pen, "Ring", 0, 0.3, 0.34, 2, 46, MARBLE, M.Marble)
	Kit.drum(pen, "Ring", 0, 0.3, 0.36, 2, 38, rgb(182, 150, 120), M.Cobblestone)
	-- a fountain in three tiers
	for i = 0, 11 do
		local a = i * PI / 6
		Kit.part(pen, "Rim", Vector3.new(6, 1.8, 1.4), CFrame.new(0, 1.2, 2) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -10.6), MARBLE, M.Marble, true)
	end
	Kit.drum(pen, "Water", 0, 0.3, 1.6, 2, 21, WATER, M.Glass).Transparency = 0.3
	Kit.drum(pen, "Stem", 0, 0.3, 7, 2, 2.4, MARBLE, M.Marble, true)
	Kit.drum(pen, "Bowl", 0, 5, 5.8, 2, 10, MARBLE, M.Marble)
	Kit.drum(pen, "BowlWater", 0, 5.7, 6.1, 2, 9, WATER, M.Glass)
	Kit.drum(pen, "Bowl", 0, 9.4, 10, 2, 5, MARBLE, M.Marble)
	Kit.drum(pen, "Stem", 0, 7, 9.4, 2, 1.4, MARBLE, M.Marble)
	Kit.drum(pen, "BowlWater", 0, 9.9, 10.3, 2, 4.4, WATER, M.Glass)
	Kit.drum(pen, "Jet", 0, 10, 14, 2, 0.8, rgb(210, 238, 255), M.Glass).Transparency = 0.35
	Kit.ball(pen, "Spray", 0, 14.4, 2, 2.4, rgb(224, 244, 255), M.Glass).Transparency = 0.3
	-- the marble arch at the way in
	for _, x in { -13, 13 } do
		Kit.box(pen, "ArchLeg", x - 3, x + 3, 0.3, 22, -36, -30, MARBLE, M.Marble, true)
		Kit.box(pen, "ArchFoot", x - 3.5, x + 3.5, 0.3, 2.4, -36.5, -29.5, rgb(200, 190, 172), M.Marble, true)
	end
	Kit.box(pen, "ArchTop", -17, 17, 22, 28, -36.2, -29.8, MARBLE, M.Marble, true)
	Kit.box(pen, "ArchGold", -18, 18, 28, 29.4, -36.6, -29.4, GOLD, M.Metal)
	Kit.sign(pen, "OLD SQUARE", -10, 10, 23, 27, -36.5, -36.2, SLATE, GOLD)
	Kit.ball(pen, "ArchOrb", 0, 31.6, -33, 4.4, GOLD, M.Foil)
	obelisk(pen, -32, 30, 18)
	obelisk(pen, 32, 30, 18)
	statue(pen, 0, 29)
	for _, s in { -1, 1 } do
		Kit.bench(pen, s * 20, 2, s * PI / 2, MARBLE)
		Kit.bench(pen, s * 14, 19, s * PI / 4, MARBLE)
		Kit.flowers(pen, s * 30, -14, 14, MARBLE, rgb(240, 90, 110), rgb(255, 205, 70))
		Kit.flowers(pen, s * 30, 16, 14, MARBLE, rgb(190, 120, 230), rgb(255, 150, 190))
		for _, z in { -26, 0 } do
			Kit.drum(pen, "Urn", s * 38, 0.3, 2.2, z, 3, MARBLE, M.Marble, true)
			Kit.ball(pen, "Topiary", s * 38, 3.6, z, 3.4, HEDGE, M.LeafyGrass)
			Kit.ball(pen, "Topiary", s * 38, 5.8, z, 2.2, HEDGE, M.LeafyGrass)
		end
		Kit.lamp(pen, s * 24, -22, WARM, true)
		Kit.lamp(pen, s * 24, 30, WARM)
	end
end

function Civic.hall(pen: Pen)
	Kit.box(pen, "Paving", -35, 35, -1, 0.3, -22, 22, rgb(222, 214, 198), M.Pavement, true)
	for i = 0, 2 do
		Kit.box(pen, "Steps", -18 + i, 18 - i, 0.3 + i * 0.7, 1 + i * 0.7, -14 + i * 2, 6, MARBLE, M.Marble, true)
	end
	-- the middle block with its wings
	Kit.box(pen, "Hall", -20, 20, 0.3, 24, -4, 20, MARBLE, M.Marble, true)
	for _, s in { -1, 1 } do
		local x0, x1 = math.min(s * 20, s * 33), math.max(s * 20, s * 33)
		Kit.box(pen, "Wing", x0, x1, 0.3, 17, 0, 18, rgb(232, 216, 190), M.Limestone, true)
		Kit.box(pen, "WingCap", x0 - 0.5, x1 + 0.5, 17, 18.4, -0.5, 18.5, GOLD, M.Metal, true)
		for _, x in { 23.5, 29.5 } do
			for _, y in { 3, 10 } do
				Kit.box(pen, "Window", s * x - 1.8, s * x + 1.8, y, y + 4.6, -0.3, 0.1, GLASS, M.Glass)
			end
		end
		Kit.box(pen, "Banner", s * 16.5 - 1.6, s * 16.5 + 1.6, 9, 19, -4.4, -4.1, rgb(132, 62, 90), M.Fabric)
		flag(pen, s * 28, 0.3, -16, 14, if s < 0 then rgb(132, 62, 90) else SLATE)
		Kit.lamp(pen, s * 22, -19, WARM)
		Kit.flowers(pen, s * 27, -7, 10, MARBLE, rgb(240, 90, 110), rgb(255, 205, 70))
	end
	for _, x in { -12, -7, 7, 12 } do
		Kit.drum(pen, "Column", x, 2.4, 19, -7.5, 2, WHITE, M.Marble, true)
	end
	Kit.box(pen, "Entablature", -15, 15, 19, 22.4, -9.4, -4, WHITE, M.Marble, true)
	Kit.sign(pen, "CITY HALL", -9, 9, 19.3, 22.1, -9.7, -9.4, SLATE, GOLD)
	pediment(pen, 0, 22.4, -6.7, 30, 7, 5.4, WHITE, M.Marble)
	Kit.roller(pen, "ClockFace", 0, 25, -9.6, 0.4, 3.6, GOLD, M.Metal)
	Kit.box(pen, "Door", -4, 4, 2.4, 12, -4.3, -3.9, rgb(96, 58, 44), M.Wood)
	Kit.box(pen, "Cornice", -20.6, 20.6, 24, 25.4, -4.6, 20.6, GOLD, M.Metal, true)
	-- the dome
	Kit.drum(pen, "Drum", 0, 25.4, 30, 8, 19, MARBLE, M.Marble, true)
	Kit.drum(pen, "DrumBand", 0, 30, 31, 8, 20, GOLD, M.Metal)
	Kit.ball(pen, "Dome", 0, 31, 8, 17, SLATE, M.SmoothPlastic)
	Kit.drum(pen, "Lantern", 0, 39, 42.5, 8, 4, MARBLE, M.Marble)
	Kit.ball(pen, "LanternCap", 0, 42.5, 8, 4.4, GOLD, M.Foil)
	Kit.drum(pen, "Spire", 0, 44, 49, 8, 0.5, GOLD, M.Metal)
end

return Civic
