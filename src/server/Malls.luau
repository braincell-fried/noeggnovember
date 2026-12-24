--!strict
-- The three malls: an open ground floor with a wide entrance, shop fronts with funny names, a
-- fountain, a food court, and an escalator up to a balcony. Walls, floors and stairs collide.
-- Local space: -Z is the road side. z -38..-22 is the forecourt, -22..37.5 the building.

local Kit = require(script.Parent.LandmarkKit)

type Pen = Kit.Pen

local M = Enum.Material
local rgb = Color3.fromRGB
local PI = math.pi

local Malls = {}

local FLOOR = 0.35 -- top of the tiles
local BALCONY = 13.4 -- top of the upper floor
local TALL = 24 -- top of the walls
local FRONT = -22 -- z of the front wall
local BACK = 36 -- z of the back wall's inside face
local DOOR = 18 -- half the width of the entrance

type Theme = {
	name: string,
	wall: Color3, wallMat: Enum.Material,
	trim: Color3, roof: Color3,
	tile: Color3, inlay: Color3, plaza: Color3,
	accent: Color3, glow: Color3,
	signBoard: Color3, signInk: Color3,
	shops: { string }, -- back row first, then the sides
}

local THEMES: { [string]: Theme } = {
	maple_mall = {
		name = "MAPLE LEAF GALLERIA",
		wall = rgb(238, 214, 176), wallMat = M.Brick,
		trim = rgb(250, 248, 240), roof = rgb(70, 140, 108),
		tile = rgb(232, 226, 212), inlay = rgb(200, 96, 74), plaza = rgb(206, 190, 172),
		accent = rgb(204, 72, 60), glow = rgb(255, 224, 170),
		signBoard = rgb(60, 110, 84), signInk = rgb(255, 250, 235),
		shops = { "Sock It To Me", "Crumb & Get It", "The Tidy Teapot", "Hat Trick", "Pet Rock Depot", "Bean There", "Noodle Doodle", "Lace Case" },
	},
	neon_mall = {
		name = "THE GLOWPLEX",
		wall = rgb(96, 70, 150), wallMat = M.Plaster,
		trim = rgb(70, 232, 255), roof = rgb(58, 46, 96),
		tile = rgb(188, 184, 214), inlay = rgb(255, 80, 190), plaza = rgb(120, 110, 150),
		accent = rgb(255, 80, 190), glow = rgb(214, 190, 255),
		signBoard = rgb(36, 28, 64), signInk = rgb(120, 240, 255),
		shops = { "Disco Pickle", "Wobbly Waffle", "Byte Me", "Glow Stick Shack", "Flip Flop Stop", "Moonlit Mango", "Surf's Snacks" },
	},
	goldcrest_mall = {
		name = "GOLDCREST ARCADE",
		wall = rgb(240, 234, 222), wallMat = M.Marble,
		trim = rgb(232, 190, 70), roof = rgb(72, 82, 130),
		tile = rgb(244, 240, 232), inlay = rgb(70, 82, 130), plaza = rgb(222, 214, 198),
		accent = rgb(132, 62, 90), glow = rgb(255, 232, 180),
		signBoard = rgb(46, 40, 72), signInk = rgb(240, 200, 90),
		shops = { "Fancy Pants", "Le Posh Pudding", "The Gilded Spoon", "Monocle Mart", "Caviar & Crayons", "Sir Soaps-a-Lot", "Tiny Dog Couture", "Wallet Drainers" },
	},
}

local AWNINGS = { rgb(222, 70, 70), rgb(46, 150, 190), rgb(240, 170, 46), rgb(80, 160, 100), rgb(160, 96, 190), rgb(232, 100, 140), rgb(60, 120, 200), rgb(200, 110, 60) }
local GOODS = { rgb(255, 205, 70), rgb(240, 90, 110), rgb(90, 190, 230), rgb(150, 220, 120), rgb(200, 140, 240) }
local GLASS = rgb(170, 214, 240)
local DARK = rgb(52, 50, 62)
local WATER = rgb(96, 190, 236)
local LEAF = rgb(62, 140, 80)

-- One shop front in its own space: -Z looks into the mall, x -half..half, 10 deep. The right half
-- of the front is an open doorway.
local function shop(pen: Pen, t: Theme, half: number, name: string, i: number, last: boolean)
	local color = AWNINGS[(i - 1) % #AWNINGS + 1]
	local wall = t.wall:Lerp(color, 0.55)
	Kit.box(pen, "ShopBack", -half, half, FLOOR, 12.6, 9.2, 9.8, wall, M.Plaster, true)
	Kit.box(pen, "ShopSide", -half, -half + 0.6, FLOOR, 12.6, 0, 9.2, t.wall, M.Plaster, true)
	if last then
		Kit.box(pen, "ShopSide", half - 0.6, half, FLOOR, 12.6, 0, 9.2, t.wall, M.Plaster, true)
	end
	Kit.box(pen, "Sill", -half + 0.6, -0.8, FLOOR, 1.6, 0, 0.8, t.trim, M.SmoothPlastic, true)
	Kit.glass(pen, "ShopGlass", -half + 0.6, -0.8, 1.6, 8, 0.2, 0.5, GLASS, 0.78, true)
	Kit.sign(pen, name, -half + 0.6, half - 0.3, 8.9, 11.9, -0.3, 0.3, color:Lerp(DARK, 0.45), rgb(255, 250, 230))
	Kit.part(pen, "Awning", Vector3.new(half * 2 - 1, 0.25, 2.4), CFrame.new(0, 8.4, -1) * CFrame.Angles(-0.3, 0, 0), color)
	-- the counter, a shelf and things to buy
	Kit.box(pen, "Counter", 1, half - 1.4, FLOOR, 3.6, 5.4, 7, t.accent, M.WoodPlanks, true)
	Kit.box(pen, "Shelf", -half + 1.4, half - 1.4, 5.2, 5.6, 8.2, 9.2, t.trim)
	for k = 0, 1 do
		local x = -half + 3.4 + k * (half * 2 - 6.8)
		local tall = 1.4 + (i + k) % 3 * 0.5
		Kit.box(pen, "Goods", x - 1, x + 1, 5.6, 5.6 + tall, 8.3, 9.1, GOODS[(i + k) % #GOODS + 1])
	end
	Kit.ball(pen, "Goods", -half / 2 - 0.4, 2.8, 2.5, 2.6, GOODS[i % #GOODS + 1])
end

local function floor(pen: Pen, t: Theme, hw: number)
	Kit.box(pen, "Plaza", -hw, hw, -1, 0.25, -38, FRONT, t.plaza, M.Pavement, true)
	Kit.box(pen, "Floor", -hw + 0.1, hw - 0.1, -1, FLOOR, FRONT, 37.4, t.tile, M.Marble, true)
	-- a path of colour from the doors to the fountain
	Kit.box(pen, "Inlay", -5, 5, FLOOR, FLOOR + 0.04, FRONT, -10, t.inlay, M.SmoothPlastic)
	Kit.drum(pen, "Inlay", 0, FLOOR, FLOOR + 0.05, 0, 22, t.inlay, M.SmoothPlastic)
	Kit.box(pen, "Mat", -10, 10, 0.25, 0.3, -30, FRONT, t.accent, M.Fabric)
end

local function shell(pen: Pen, t: Theme, hw: number)
	Kit.box(pen, "Wall", -hw, hw, -1, TALL, BACK, 37.5, t.wall, t.wallMat, true)
	for _, s in { -1, 1 } do
		local x0, x1 = math.min(s * hw, s * (hw - 1.2)), math.max(s * hw, s * (hw - 1.2))
		Kit.box(pen, "Wall", x0, x1, -1, TALL, FRONT, BACK, t.wall, t.wallMat, true)
		local out = s * (hw + 0.1)
		for k = 0, 1 do
			local z = FRONT + 10 + k * 26
			Kit.box(pen, "Window", out - 0.15, out + 0.15, 4, 11, z, z + 16, GLASS, M.Glass)
			Kit.box(pen, "Window", out - 0.15, out + 0.15, 15, 21, z, z + 16, GLASS, M.Glass)
		end
		Kit.box(pen, "Band", out - 0.2, out + 0.2, 12, 13.4, FRONT + 0.1, 37.4, t.trim, M.SmoothPlastic)
	end

	-- the front: two wings with display windows, open in the middle
	for _, s in { -1, 1 } do
		local function xs(a: number, b: number): (number, number)
			return math.min(s * a, s * b), math.max(s * a, s * b)
		end
		local a, b = xs(DOOR, hw - 1.2)
		Kit.box(pen, "Plinth", a, b, -1, 1.6, FRONT, FRONT + 1, t.trim, M.Concrete, true)
		Kit.glass(pen, "FrontGlass", a, b, 1.6, 11, FRONT + 0.3, FRONT + 0.7, GLASS, 0.6, true)
		Kit.box(pen, "Upper", a, b, 11, TALL, FRONT, FRONT + 1, t.wall, t.wallMat, true)
		for k = 0, 2 do
			if k > 0 then
				local x0, x1 = xs(DOOR + (hw - DOOR) * k / 3, DOOR + (hw - DOOR) * k / 3 + 1.4)
				Kit.box(pen, "Pillar", x0, x1, -1, 12, FRONT - 0.5, FRONT + 1.1, t.trim, M.Concrete, true)
			end
			local w0, w1 = xs(DOOR + (hw - DOOR) * k / 3 + 3, DOOR + (hw - DOOR) * (k + 1) / 3 - 2)
			Kit.box(pen, "Window", w0, w1, 15, 21, FRONT - 0.15, FRONT + 0.1, GLASS, M.Glass)
		end
		Kit.part(pen, "Awning", Vector3.new(b - a - 2, 0.3, 4), CFrame.new((a + b) / 2, 11.6, FRONT - 1.8) * CFrame.Angles(-0.3, 0, 0), t.accent, M.Fabric)
		local e0, e1 = xs(DOOR - 0.1, DOOR + 1.6)
		Kit.box(pen, "DoorPost", e0, e1, -1, TALL, FRONT - 0.7, FRONT + 1.2, t.trim, M.Concrete, true)
		Kit.drum(pen, "CanopyPost", s * (DOOR + 1), 0, 13, -28.4, 1, t.trim, M.Metal, true)
		Kit.planter(pen, s * (DOOR + 5), -31, 0.25, t.trim, LEAF)
		Kit.lamp(pen, s * (hw - 14), -34, t.glow)
	end

	-- over the entrance: a canopy, a tall window and the name
	Kit.box(pen, "Canopy", -DOOR - 2.5, DOOR + 2.5, 13, 14, -29, FRONT, t.accent, M.Metal, true)
	Kit.box(pen, "CanopyEdge", -DOOR - 2.7, DOOR + 2.7, 13.3, 13.7, -29.2, -28.8, t.trim, M.Neon)
	Kit.glass(pen, "AtriumGlass", -DOOR, DOOR, 14, 22, FRONT + 0.3, FRONT + 0.7, GLASS, 0.55, true)
	for _, x in { -6, 6 } do
		Kit.box(pen, "Mullion", x - 0.3, x + 0.3, 14.05, 21.95, FRONT + 0.1, FRONT + 0.9, t.trim)
	end
	Kit.box(pen, "Lintel", -DOOR, DOOR, 22, TALL, FRONT, FRONT + 1, t.wall, t.wallMat, true)
	Kit.box(pen, "Cornice", -hw - 0.5, hw + 0.5, TALL - 0.6, TALL + 0.8, FRONT - 0.8, FRONT + 1.2, t.trim, M.Concrete)
	Kit.sign(pen, t.name, -26, 26, TALL + 0.8, TALL + 7.8, FRONT - 0.6, FRONT + 0.2, t.signBoard, t.signInk)
	Kit.box(pen, "SignTop", -26.6, 26.6, TALL + 7.8, TALL + 8.6, FRONT - 0.8, FRONT + 0.4, t.trim, M.Neon)

	-- the roof, pale so it reads as a ceiling from inside, with a big skylight over the fountain
	local ceiling = t.roof:Lerp(rgb(255, 252, 244), 0.78)
	Kit.box(pen, "Roof", -hw, hw, TALL, TALL + 1, FRONT + 1, -12, ceiling, M.Concrete, true)
	Kit.box(pen, "Roof", -hw, hw, TALL, TALL + 1, 16, 37.5, ceiling, M.Concrete, true)
	for _, s in { -1, 1 } do
		Kit.box(pen, "Roof", math.min(s * 22, s * hw), math.max(s * 22, s * hw), TALL, TALL + 1, -12, 16, ceiling, M.Concrete, true)
		Kit.box(pen, "Parapet", math.min(s * hw, s * (hw - 1.2)), math.max(s * hw, s * (hw - 1.2)), TALL + 1, TALL + 2.4, FRONT + 1, 37.5, t.roof, M.Concrete)
		Kit.box(pen, "Plant", s * (hw - 14) - 4, s * (hw - 14) + 4, TALL + 1, TALL + 4, 22, 30, rgb(160, 164, 172), M.Metal)
	end
	Kit.glass(pen, "Skylight", -22, 22, TALL + 0.4, TALL + 0.7, -12, 16, GLASS, 0.75, true)
	for _, x in { -8, 8 } do
		Kit.box(pen, "Mullion", x - 0.25, x + 0.25, TALL + 0.1, TALL + 1.1, -12, 16, t.trim, M.Metal)
	end
end

-- The upper floor around three sides, with glass rails, and the escalator up to it.
local function upstairs(pen: Pen, t: Theme, hw: number)
	local side = hw - 14 -- inner edge of the side balconies
	local y0 = BALCONY - 0.8
	Kit.box(pen, "Balcony", -hw + 1.2, hw - 1.2, y0, BALCONY, 22, BACK, t.tile, M.Marble, true)
	Kit.box(pen, "BalconyEdge", -side + 0.3, side - 0.3, y0 - 0.2, BALCONY + 0.1, 21.6, 22, t.accent)
	for _, s in { -1, 1 } do
		Kit.box(pen, "Balcony", math.min(s * side, s * (hw - 1.2)), math.max(s * side, s * (hw - 1.2)), y0, BALCONY, -20, 22, t.tile, M.Marble, true)
		Kit.box(pen, "BalconyEdge", s * side - 0.2, s * side + 0.2, y0 - 0.2, BALCONY + 0.1, -19.9, 21.6, t.accent)
		Kit.glass(pen, "Rail", s * side - 0.1, s * side + 0.1, BALCONY, BALCONY + 3.4, -20, 22, GLASS, 0.6, true)
		Kit.box(pen, "HandRail", s * side - 0.3, s * side + 0.3, BALCONY + 3.4, BALCONY + 3.8, -20, 22, t.trim, M.Metal)
		Kit.glass(pen, "Rail", math.min(s * side, s * (hw - 1.2)), math.max(s * side, s * (hw - 1.2)), BALCONY, BALCONY + 3.4, -20.1, -19.9, GLASS, 0.6, true)
	end
	-- back rail, open where the escalator arrives (x 22..30)
	for _, span in { { -side, 22 }, { 30, side } } do
		Kit.glass(pen, "Rail", span[1], span[2], BALCONY, BALCONY + 3.4, 21.9, 22.1, GLASS, 0.6, true)
		Kit.box(pen, "HandRail", span[1], span[2], BALCONY + 3.4, BALCONY + 3.8, 21.7, 22.3, t.trim, M.Metal)
	end
	-- upstairs windows along the back
	local wide = (hw * 2 - 8) / 4
	for i = 0, 3 do
		local x = -hw + 4 + i * wide
		Kit.box(pen, "UpperWindow", x + 2, x + wide - 2, BALCONY, BALCONY + 6.4, BACK - 0.3, BACK, GOODS[i % #GOODS + 1]:Lerp(GLASS, 0.6), M.Glass)
		Kit.box(pen, "UpperAwning", x + 1.4, x + wide - 1.4, BALCONY + 6.4, BALCONY + 7.6, BACK - 2, BACK, AWNINGS[(i + 3) % #AWNINGS + 1])
	end

	-- the escalator: two lanes from z = 0 up to the balcony at z = 22
	local rise = BALCONY - FLOOR
	Kit.wedge(pen, "Escalator", 26, FLOOR, 11, 8, rise, 22, 0, rgb(96, 98, 112), M.Metal, true)
	local slope = math.atan2(rise, 22)
	for i = 1, 6 do
		local f = i / 7
		Kit.part(pen, "Step", Vector3.new(7.4, 0.12, 0.5), CFrame.new(26, FLOOR + rise * f + 0.06, 22 * f) * CFrame.Angles(-slope, 0, 0), rgb(255, 208, 70))
	end
	for _, x in { 21.8, 30.2 } do
		Kit.barZ(pen, "EscalatorRail", 0, FLOOR + 2.8, 22, BALCONY + 2.8, x - 0.25, x + 0.25, 0.5, DARK)
		Kit.box(pen, "RailFoot", x - 0.2, x + 0.2, FLOOR, FLOOR + 2.8, -0.2, 0.2, DARK)
		Kit.barZ(pen, "EscalatorSide", 0, FLOOR + 0.5, 22, BALCONY + 0.5, x - 0.25, x + 0.25, 1, t.accent)
	end
end

local function fountain(pen: Pen, t: Theme)
	for i = 0, 7 do
		local a = i * PI / 4
		Kit.part(pen, "Rim", Vector3.new(5.6, 1.6, 1.2), CFrame.Angles(0, a, 0) * CFrame.new(0, FLOOR + 0.8, -6.6), t.trim, M.Marble, true)
	end
	Kit.drum(pen, "Water", 0, FLOOR, FLOOR + 1.1, 0, 13, WATER, M.Glass).Transparency = 0.3
	Kit.drum(pen, "Stem", 0, FLOOR, 5.4, 0, 1.6, t.trim, M.Marble, true)
	Kit.drum(pen, "Bowl", 0, 5.2, 5.9, 0, 6, t.trim, M.Marble)
	Kit.drum(pen, "BowlWater", 0, 5.8, 6.1, 0, 5.2, WATER, M.Glass)
	Kit.drum(pen, "Jet", 0, 6, 9.4, 0, 0.7, rgb(205, 236, 255), M.Glass).Transparency = 0.35
	Kit.ball(pen, "Spray", 0, 9.6, 0, 1.8, rgb(220, 242, 255), M.Glass).Transparency = 0.3
	for _, s in { -1, 1 } do
		Kit.bench(pen, s * 12, 0, s * PI / 2)
		Kit.bench(pen, s * 6, 13, 0)
		Kit.planter(pen, s * 12, 13, FLOOR, t.accent, LEAF)
		Kit.planter(pen, s * 14, -15, FLOOR, t.accent, LEAF)
	end
	-- the clock hangs above it
	Kit.box(pen, "ClockRod", -0.15, 0.15, 19.6, TALL, -0.15, 0.15, DARK, M.Metal)
	Kit.sign(pen, "12:00", -3.4, 3.4, 16.6, 19.6, -0.6, 0.6, DARK, t.signInk, true)
	Kit.box(pen, "ClockTrim", -3.8, 3.8, 19.6, 20, -0.9, 0.9, t.trim, M.Metal)
end

local function foodCourt(pen: Pen, t: Theme)
	for i, spot in { { -30, -12 }, { -36, 3 }, { -26, 12 } } do
		local x, z = spot[1], spot[2]
		Kit.drum(pen, "TableLeg", x, FLOOR, 2.6, z, 0.6, DARK, M.Metal, true)
		Kit.drum(pen, "TableTop", x, 2.6, 3, z, 4.6, AWNINGS[i], M.SmoothPlastic, true)
		for k = 0, 1 do
			local a = k * PI + i
			Kit.drum(pen, "Stool", x + math.cos(a) * 3.6, FLOOR, 2, z + math.sin(a) * 3.6, 1.8, t.trim, M.Wood, true)
		end
	end
	Kit.sign(pen, "FOOD COURT", -36, -22, 9.6, 12, -1, -0.6, t.signBoard, t.signInk, true)
	for _, x in { -35, -23 } do
		Kit.box(pen, "Hanger", x - 0.1, x + 0.1, 12, TALL, -0.9, -0.7, DARK)
	end
end

-- Builds the mall `id` into the pen; w is the footprint's width.
function Malls.build(pen: Pen, id: string, w: number)
	local t = THEMES[id] or THEMES.maple_mall
	local hw = w / 2 - 0.6
	floor(pen, t, hw)
	shell(pen, t, hw)
	upstairs(pen, t, hw)

	-- shops: the rest of the list along the back, two down each side
	local back = #t.shops - 4
	local half = (hw - 1.2) / back
	for i = 1, back do
		local x = -(hw - 1.2) + half * (2 * i - 1)
		shop(Kit.at(pen, x, 0, 26, 0), t, half, t.shops[i], i, i == back)
	end
	for k = 0, 3 do
		local s = if k < 2 then -1 else 1
		local z = if k % 2 == 0 then -10 else 11
		-- turned so the shop's -Z looks at the middle of the mall
		shop(Kit.at(pen, s * (hw - 11), 0, z, s * PI / 2), t, 10.4, t.shops[back + k + 1], back + k + 1, true)
	end

	fountain(pen, t)
	foodCourt(pen, t)
	for _, spot in { { -24, -16 }, { 24, -16 }, { -24, 18 }, { 24, 25 } } do
		Kit.bulb(pen, spot[1], 11.6, spot[2], 1.2, t.glow, 34)
	end
end

return Malls
