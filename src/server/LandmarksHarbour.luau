--!strict
-- Neon Bay's waterfront: the pier, the marina and the big wheel.
-- Pier and marina start on the shore (-Z) and run into the sea (+Z). The sea lies about 5 studs
-- under their origin and the seabed about 11 under it.

local Kit = require(script.Parent.LandmarkKit)

type Pen = Kit.Pen

local M = Enum.Material
local rgb = Color3.fromRGB
local PI = math.pi

local Harbour = {}

local PLANK = rgb(176, 130, 86)
local POST = rgb(104, 76, 56)
local WHITE = rgb(246, 244, 238)
local DARK = rgb(46, 46, 62)
local PINK = rgb(255, 80, 180)
local CYAN = rgb(70, 225, 255)
local PURPLE = rgb(170, 105, 255)
local YELLOW = rgb(255, 212, 80)
local WARM = rgb(255, 214, 140)
local NEONS = { PINK, CYAN, PURPLE, YELLOW }
local DEEP = -12 -- bottom of the posts

-- A striped umbrella over a little round table.
local function parasol(pen: Pen, x: number, y: number, z: number, color: Color3)
	Kit.drum(pen, "Pole", x, y, y + 6, z, 0.3, WHITE, M.Metal, true)
	Kit.drum(pen, "Umbrella", x, y + 5.8, y + 6.3, z, 6, color)
	Kit.drum(pen, "UmbrellaTop", x, y + 6.3, y + 6.8, z, 3, WHITE)
	Kit.drum(pen, "Table", x, y + 2.2, y + 2.6, z, 2.8, color, M.SmoothPlastic, true)
end

function Harbour.pier(pen: Pen)
	local y = 1.5 -- top of the deck
	-- a ramp up from the beach, then boards all the way out, wider at the far end
	Kit.wedge(pen, "Ramp", 0, -0.6, -71, 12, y + 0.6, 8, 0, PLANK, M.WoodPlanks, true)
	Kit.box(pen, "Deck", -6, 6, y - 0.8, y, -67, 40, PLANK, M.WoodPlanks, true)
	Kit.box(pen, "Deck", -12, 12, y - 0.8, y, 40, 75, PLANK, M.WoodPlanks, true)
	for z = -58, 70, 16 do
		local half = if z > 40 then 11 else 5
		for _, x in { -half, half } do
			Kit.drum(pen, "PierPost", x, DEEP, y - 0.8, z, 1.3, POST, M.Wood, true)
		end
	end
	-- white rails on both sides
	for _, s in { -1, 1 } do
		Kit.box(pen, "Rail", s * 5.8 - 0.15, s * 5.8 + 0.15, y + 2.8, y + 3.2, -66, 40, WHITE, M.Wood, true)
		Kit.box(pen, "Rail", s * 11.8 - 0.15, s * 11.8 + 0.15, y + 2.8, y + 3.2, 40, 75, WHITE, M.Wood, true)
		Kit.box(pen, "Rail", math.min(s * 6, s * 12), math.max(s * 6, s * 12), y + 2.8, y + 3.2, 40, 40.3, WHITE, M.Wood, true)
		for z = -66, 26, 23 do
			Kit.box(pen, "RailPost", s * 5.8 - 0.2, s * 5.8 + 0.2, y, y + 2.8, z - 0.2, z + 0.2, WHITE)
		end
		for _, z in { 40.2, 57, 74.6 } do
			Kit.box(pen, "RailPost", s * 11.8 - 0.2, s * 11.8 + 0.2, y, y + 2.8, z - 0.2, z + 0.2, WHITE)
		end
	end
	Kit.box(pen, "Rail", -12, 12, y + 2.8, y + 3.2, 74.7, 75, WHITE, M.Wood, true)
	-- lamps down the walk, joined by little flags
	for i, z in { -42, -14, 14, 38 } do
		local x = if i % 2 == 0 then 5.6 else -5.6
		Kit.drum(pen, "LampPost", x, y, y + 7, z, 0.35, DARK, M.Metal, true)
		Kit.bulb(pen, x, y + 7.4, z, 1.3, WARM, if i % 2 == 1 then 22 else nil)
	end
	-- the arch at the start
	for _, x in { -6.6, 6.6 } do
		Kit.box(pen, "ArchPost", x - 0.6, x + 0.6, -1, 13, -66.6, -65.4, WHITE, M.Metal, true)
		Kit.ball(pen, "ArchKnob", x, 16.4, -66, 1.8, PINK, M.Neon)
	end
	Kit.sign(pen, "NEON PIER", -7.4, 7.4, 11.4, 15.2, -66.4, -65.6, DARK, CYAN, true)
	Kit.box(pen, "ArchGlow", -7.4, 7.4, 15.2, 15.6, -66.5, -65.5, PINK, M.Neon)
	-- the ice cream hut at the end
	Kit.box(pen, "Hut", -7, 7, y, y + 8, 62, 72, rgb(255, 150, 180), M.WoodPlanks, true)
	Kit.box(pen, "Hatch", -4.5, 4.5, y + 3, y + 6.2, 61.8, 62.1, rgb(70, 50, 80))
	Kit.box(pen, "Counter", -5, 5, y + 2.4, y + 3, 61, 62, WHITE, M.Wood, true)
	for i = 0, 5 do
		Kit.part(pen, "Awning", Vector3.new(1.8, 0.25, 2.6), CFrame.new(-4.5 + i * 1.8, y + 7, 61) * CFrame.Angles(-0.35, 0, 0), if i % 2 == 0 then WHITE else CYAN, M.Fabric)
	end
	Kit.sign(pen, "SCOOPS AHOY", -6, 6, y + 8, y + 10.4, 61.6, 62, DARK, YELLOW)
	for _, s in { -1, 1 } do
		Kit.wedge(pen, "Roof", s * 3.7, y + 10.4, 67, 11, 3.4, 7.4, -s * PI / 2, rgb(60, 196, 210), M.RoofShingles, true)
	end
	Kit.box(pen, "Attic", -7, 7, y + 8, y + 10.4, 62.2, 71.8, rgb(255, 150, 180), M.WoodPlanks)
	Kit.drum(pen, "Cone", 0, y + 13.4, y + 16, 67, 1.6, rgb(220, 160, 90), M.Wood)
	Kit.ball(pen, "Scoop", 0, y + 17, 67, 3, rgb(255, 130, 190))
	parasol(pen, -8, y, 49, PINK)
	parasol(pen, 8, y, 54, CYAN)
	local onDeck = Kit.at(pen, 0, y, 0, 0)
	Kit.bench(onDeck, -10, 62, PI / 2)
	Kit.bench(onDeck, 10, 45, -PI / 2)
end

-- A small boat, bow towards +Z. `sail` gives it a mast and sail.
local function boat(pen: Pen, x: number, z: number, hull: Color3, sail: Color3?)
	local water = -5
	Kit.box(pen, "Hull", x - 3, x + 3, water - 1, water + 1.6, z - 6, z + 4, hull, M.SmoothPlastic, true)
	-- the pointed bow: two wedges on their sides, meeting in the middle
	for _, s in { -1, 1 } do
		local turn = CFrame.Angles(0, PI, 0) * CFrame.Angles(0, 0, s * PI / 2)
		local bow = Instance.new("WedgePart")
		bow.Name = "Bow"
		bow.Size = Vector3.new(2.6, 3, 5)
		bow.CFrame = pen.base * CFrame.new(x + s * 1.5, water + 0.3, z + 6.5) * turn
		bow.Color = hull
		bow.Material = M.SmoothPlastic
		bow.Anchored, bow.CanCollide, bow.CanQuery, bow.CanTouch = true, false, false, false
		bow.Parent = pen.model
	end
	Kit.box(pen, "Deck", x - 2.6, x + 2.6, water + 1.6, water + 1.9, z - 5.6, z + 3.6, PLANK, M.WoodPlanks, true)
	if sail then
		Kit.drum(pen, "Mast", x, water + 1.9, water + 18, z, 0.45, WHITE, M.Metal)
		Kit.wedge(pen, "Sail", x, water + 4, z - 3.1, 0.25, 13, 5.8, 0, sail, M.Fabric)
		Kit.box(pen, "Boom", x - 0.15, x + 0.15, water + 3.5, water + 3.9, z - 6, z, POST, M.Wood)
	else
		Kit.box(pen, "Cabin", x - 2, x + 2, water + 1.9, water + 4.4, z - 2.5, z + 1.5, WHITE)
		Kit.box(pen, "CabinGlass", x - 2.1, x + 2.1, water + 3, water + 3.9, z - 2, z + 1, rgb(90, 150, 200), M.Glass)
		Kit.box(pen, "CabinRoof", x - 2.3, x + 2.3, water + 4.4, water + 4.8, z - 2.8, z + 1.8, hull)
	end
end

function Harbour.marina(pen: Pen)
	local y = 1.8 -- top of the quay
	-- the stone quay with a ramp from the land, and three wooden jetties
	Kit.wedge(pen, "Ramp", -14, -0.6, -33, 24, y + 0.6, 4, 0, rgb(190, 184, 176), M.Concrete, true)
	Kit.box(pen, "Quay", -44, 44, DEEP, y, -31, -19, rgb(190, 184, 176), M.Concrete, true)
	Kit.box(pen, "QuayEdge", -44, 44, y, y + 0.3, -19.6, -19, YELLOW)
	for _, x in { -28, 0, 28 } do
		Kit.box(pen, "Jetty", x - 3, x + 3, y - 1, y - 0.4, -19, 30, PLANK, M.WoodPlanks, true)
		for _, z in { -4, 13, 29 } do
			for _, dx in { -2.7, 2.7 } do
				Kit.drum(pen, "PierPost", x + dx, DEEP, y, z, 1, POST, M.Wood, true)
			end
		end
		Kit.bulb(pen, x, y + 1.6, 29.5, 1, CYAN)
	end
	for _, x in { -40, -14, 14, 40 } do
		Kit.drum(pen, "Bollard", x, y, y + 1.4, -20.5, 1.4, DARK, M.Metal, true)
	end
	boat(pen, -36, 2, rgb(236, 80, 90), WHITE)
	boat(pen, -19, 17, WHITE, YELLOW)
	boat(pen, -10, -1, rgb(70, 130, 210), nil)
	boat(pen, 10, 12, rgb(70, 190, 160), PINK)
	boat(pen, 19, -2, WHITE, nil)
	boat(pen, 37, 14, PURPLE, WHITE)
	-- the harbour office
	Kit.box(pen, "Office", 20, 36, y, y + 10, -30, -22, rgb(120, 200, 220), M.WoodPlanks, true)
	Kit.box(pen, "OfficeRoof", 19, 37, y + 10, y + 11.2, -31, -21, rgb(226, 80, 90), M.RoofShingles, true)
	Kit.box(pen, "Door", 22.5, 26, y, y + 7, -30.2, -29.9, POST, M.Wood)
	Kit.box(pen, "Window", 28, 34, y + 3, y + 7, -30.2, -29.9, rgb(170, 220, 245), M.Glass)
	Kit.sign(pen, "PADDLE & PRAY MARINA", 19.5, 36.5, y + 11.2, y + 14, -30.8, -30.2, DARK, YELLOW)
	Kit.drum(pen, "Flagpole", -40, y, y + 14, -27, 0.4, WHITE, M.Metal, true)
	Kit.box(pen, "Flag", -39.8, -34.8, y + 10.6, y + 13.8, -27.1, -26.9, PINK, M.Fabric)
	-- crates, a lifebuoy stand and a bench
	for i, spot in { { -30, -28 }, { -26.6, -28.4 }, { -29, -25 } } do
		Kit.box(pen, "Crate", spot[1] - 1.4, spot[1] + 1.4, y, y + 2.8 - (i % 2) * 0.6, spot[2] - 1.4, spot[2] + 1.4, rgb(178, 134, 80), M.WoodPlanks, true)
	end
	for _, x in { -6, 8 } do
		Kit.box(pen, "BuoyPost", x - 0.2, x + 0.2, y, y + 3, -21.4, -21, WHITE, M.Metal)
		Kit.roller(pen, "Buoy", x, y + 3.4, -21.2, 0.5, 2.2, rgb(240, 90, 60))
		Kit.roller(pen, "BuoyHole", x, y + 3.4, -21.2, 0.6, 0.9, WHITE)
	end
	local onQuay = Kit.at(pen, 0, y, 0, 0)
	Kit.bench(onQuay, -2, -28, PI)
	Kit.lamp(onQuay, 14, -27, WARM, true)
end

function Harbour.wheel(pen: Pen)
	local R, hub = 26, 32
	local SEGMENTS = 16
	-- two neon rims with spokes, joined at every second corner
	for i = 0, SEGMENTS - 1 do
		local a, b = i / SEGMENTS * 2 * PI, (i + 1) / SEGMENTS * 2 * PI
		local x0, y0 = math.sin(a) * R, hub + math.cos(a) * R
		local x1, y1 = math.sin(b) * R, hub + math.cos(b) * R
		for _, z in { -2.6, 2.6 } do
			Kit.barX(pen, "WheelRim", x0, y0, x1, y1, z - 0.4, z + 0.4, 0.8, NEONS[i % #NEONS + 1], M.Neon)
		end
		if i % 2 == 0 then
			for _, z in { -2.6, 2.6 } do
				Kit.barX(pen, "WheelSpoke", 0, hub, x0, y0, z - 0.2, z + 0.2, 0.4, WHITE, M.Metal)
			end
			-- a cabin hanging from each of these corners
			local color = NEONS[(i // 2) % #NEONS + 1]
			Kit.roller(pen, "WheelPin", x0, y0, 0, 6, 0.5, DARK, M.Metal)
			Kit.box(pen, "WheelCabin", x0 - 2, x0 + 2, y0 - 4.8, y0 - 3, -2, 2, color, M.SmoothPlastic, true)
			Kit.glass(pen, "CabinGlass", x0 - 1.9, x0 + 1.9, y0 - 3, y0 - 1.3, -1.9, 1.9, rgb(190, 230, 255), 0.5)
			Kit.box(pen, "CabinRoof", x0 - 2.3, x0 + 2.3, y0 - 1.3, y0 - 0.6, -2.3, 2.3, color)
		end
	end
	Kit.roller(pen, "WheelAxle", 0, hub, 0, 16, 2.6, DARK, M.Metal)
	Kit.roller(pen, "Hub", 0, hub, 0, 7, 6, PINK, M.Neon)
	for _, z in { -7, 7 } do
		for _, x in { -17, 17 } do
			Kit.barX(pen, "WheelLeg", x, 0, 0, hub, z - 0.8, z + 0.8, 1.6, WHITE, M.Metal, true)
		end
	end
	-- boarding deck, fences, the ticket booth and the name
	Kit.box(pen, "Platform", -9, 9, 0, 0.9, -6, 6, rgb(120, 100, 150), M.Metal, true)
	Kit.box(pen, "Step", -6, 6, 0, 0.45, -8, -6, rgb(150, 130, 180), M.Metal, true)
	for _, s in { -1, 1 } do
		Kit.box(pen, "Fence", math.min(s * 8, s * 24), math.max(s * 8, s * 24), 2.2, 2.6, -11.2, -10.8, CYAN, M.Metal, true)
		for _, x in { 8, 16, 24 } do
			Kit.box(pen, "FencePost", s * x - 0.25, s * x + 0.25, 0, 2.2, -11.25, -10.75, DARK, M.Metal)
		end
		Kit.lamp(pen, s * 31, -12, WARM, s == -1)
		Kit.bench(pen, s * 28, 6, s * PI / 2)
	end
	Kit.box(pen, "Booth", 20, 28, 0, 8, -9, -3, rgb(255, 120, 170), M.WoodPlanks, true)
	Kit.box(pen, "BoothRoof", 19, 29, 8, 9, -10, -2, CYAN, M.SmoothPlastic, true)
	Kit.box(pen, "BoothHatch", 21.5, 26.5, 3, 6, -9.2, -8.9, DARK)
	Kit.sign(pen, "TICKETS", 20.5, 27.5, 9, 11, -9.6, -9.2, DARK, YELLOW)
	for _, x in { -30, -18 } do
		Kit.box(pen, "SignPost", x - 0.3, x + 0.3, 0, 8, -14.3, -13.7, DARK, M.Metal, true)
	end
	Kit.sign(pen, "THE BAY EYE", -31.5, -16.5, 6, 10, -14.6, -14, DARK, PINK, true)
end

return Harbour
