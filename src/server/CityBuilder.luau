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
local CityPen = require(script.Parent.CityPen)
local CityHouses = require(script.Parent.CityHouses)
local Pace = require(script.Parent.Pace)

type Building = CityPlan.Building
type Pen = CityPen.Pen
local box, wedge, pillar, ball = CityPen.box, CityPen.wedge, CityPen.pillar, CityPen.ball

local NEAR = 600 -- this and all of Rustwood is built before build() returns
local FIRST_SLICE = 0.004 -- seconds of work per frame for that
local SLICE = 0.0015 -- and for the rest
local CELL = 64 -- studs per Model, for streaming

local rgb = Color3.fromRGB
local M = Enum.Material
local PI = math.pi

local CityBuilder = {}

local DOOR = rgb(120, 78, 50)
local GLASS = rgb(104, 152, 188)
local GOLD = rgb(232, 190, 66)
local DARK = rgb(70, 70, 80)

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

----------------------------------------------------------------------- barns: a big red one with a silo and hay

local function barn(pen: Pen, b: Building, roll: () -> number)
	local walls = { rgb(178, 62, 50), rgb(156, 74, 58), rgb(196, 176, 148) }
	local wall = walls[math.floor(roll() * #walls) % #walls + 1]
	local white, roof = rgb(244, 238, 226), rgb(104, 100, 112)
	local x1, hd, H = b.w / 2 - 9, b.d / 2 - 1, 10
	local x0 = -b.w / 2 + 0.5
	local middle, half = (x0 + x1) / 2, (x1 - x0) / 2 + 0.6
	box(pen, "Walls", x0, x1, -0.8, H, -hd, hd, wall, M.WoodPlanks, true)
	-- the ridge runs front to back, so the road sees the pointed end
	wedge(pen, "Roof", middle - half / 2, H, 0, hd * 2 + 1.4, 7, half, PI / 2, roof, M.CorrodedMetal, true)
	wedge(pen, "Roof", middle + half / 2, H, 0, hd * 2 + 1.4, 7, half, -PI / 2, roof, M.CorrodedMetal, true)
	box(pen, "Door", middle - 4, middle + 4, -0.2, 7.6, -hd - 0.3, -hd + 0.1, white, M.WoodPlanks)
	box(pen, "Loft", middle - 1.6, middle + 1.6, 10.4, 13.4, -hd - 0.9, -hd + 0.1, white, M.WoodPlanks)
	pillar(pen, "Silo", b.w / 2 - 4.4, -0.8, 17, 1, 7, rgb(206, 208, 212), M.Metal, true)
	ball(pen, "SiloTop", b.w / 2 - 4.4, 17, 1, 7, rgb(170, 174, 182), M.Metal)
	for _, z in { -hd + 1, -hd + 4 } do
		box(pen, "Hay", x1 + 0.6, x1 + 4.2, -0.2, 2.6, z - 1.2, z + 1.2, rgb(222, 186, 92), M.Fabric, true)
	end
end

----------------------------------------------------------------------- towers

type Tower = {
	pen: Pen,
	hw: number, hd: number, h: number,
	shaft: Color3, shaftMat: Enum.Material,
	glow: Color3, glowMat: Enum.Material, thick: number, -- the bands
	shop: Color3, shopMat: Enum.Material, -- the windows of the ground floor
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

-- The ground floor: lit shop windows all the way round, a dark door and a glowing canopy.
-- Only along the front if there is no back wall `z1`.
local function lobby(t: Tower, x0: number, x1: number, z: number, z1: number?)
	local middle, half = (x0 + x1) / 2, (x1 - x0) / 2
	if z1 then
		box(t.pen, "Shop", x0 - 0.25, x1 + 0.25, 1.2, 8, z - 0.25, z1 + 0.25, t.shop, t.shopMat)
	else
		box(t.pen, "Shop", x0 + 1, x1 - 1, 1.2, 8, z - 0.25, z + 0.3, t.shop, t.shopMat)
	end
	box(t.pen, "Door", middle - 2.6, middle + 2.6, -0.2, 7.4, z - 0.5, z + 0.1, DARK, M.Metal)
	box(t.pen, "Canopy", middle - half * 0.6, middle + half * 0.6, 8.2, 9.4, z - 0.8, z + 0.1, t.glow, t.glowMat)
end

local TOWERS: { (Tower) -> () } = {
	function(t) -- setbacks
		local w, d, h = t.hw, t.hd, t.h
		shaft(t, -w, w, -0.8, h * 0.5, -d, d)
		shaft(t, -w * 0.74, w * 0.74, h * 0.5, h * 0.8, -d * 0.74, d * 0.74)
		shaft(t, -w * 0.48, w * 0.48, h * 0.8, h, -d * 0.48, d * 0.48)
		bands(t, -w, w, 8, h * 0.5 + 1, -d, d, 2)
		bands(t, -w * 0.74, w * 0.74, h * 0.5, h * 0.8 + 1, -d * 0.74, d * 0.74, 2)
		bands(t, -w * 0.48, w * 0.48, h * 0.8, h + 1, -d * 0.48, d * 0.48, 1)
		box(t.pen, "Cap", -w * 0.2, w * 0.2, h, h + 4, -d * 0.2, d * 0.2, t.glow, t.glowMat)
		lobby(t, -t.hw, t.hw, -t.hd, t.hd)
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
		lobby(t, -t.hw, t.hw, -t.hd, t.hd)
	end,
	function(t) -- antenna and beacon
		local w, d, h = t.hw, t.hd, t.h
		shaft(t, -w, w, -0.8, h, -d, d)
		bands(t, -w, w, 8, h, -d, d, 5)
		box(t.pen, "Cap", -w * 0.55, w * 0.55, h, h + 3, -d * 0.55, d * 0.55, t.shaft, t.shaftMat, true)
		pillar(t.pen, "Antenna", 0, h + 3, h * 1.12 + 6, 0, 1, rgb(200, 205, 220), M.Metal)
		ball(t.pen, "Beacon", 0, h * 1.12 + 6, 0, 2.2, rgb(255, 70, 80), M.Neon)
		lobby(t, -t.hw, t.hw, -t.hd, t.hd)
	end,
	function(t) -- one end is round
		local w, d, h = t.hw, t.hd, t.h
		local r = math.min(d, w * 0.8)
		local x = w - r
		shaft(t, -w, x, -0.8, h, -r, r)
		pillar(t.pen, "Walls", x, -0.8, h, 0, r * 2, t.shaft, t.shaftMat, true)
		for i = 1, 3 do
			local y = 8 + (h - 8) * i / 3.5
			box(t.pen, "Band", -w - 0.2, x, y, y + t.thick, -r - 0.2, r + 0.2, t.glow, t.glowMat)
			pillar(t.pen, "Band", x, y, y + t.thick, 0, r * 2 + 0.4, t.glow, t.glowMat)
		end
		pillar(t.pen, "Cap", x, h, h + 2.5, 0, r * 1.3, t.glow, t.glowMat)
		lobby(t, -w, x, -r)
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
		lobby(t, -w, w, -d)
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
		lobby(t, -t.hw, t.hw, -t.hd, t.hd)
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
		shop = if gold
			then rgb(120, 168, 196)
			else pick({ rgb(206, 150, 92), rgb(96, 170, 190), rgb(190, 112, 166), rgb(204, 176, 120) }),
		shopMat = if gold then M.Glass else M.Neon,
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
	if CityHouses.has(b.style) then
		CityHouses.draw(pen, b, roll)
	elseif b.style == "flats" then
		flats(pen, b, roll, b.seed % 3)
	elseif b.style == "barn" then
		barn(pen, b, roll)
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
	-- a fir: three tiers, each smaller and a little lighter than the one below
	pine = function(pen, s, roll)
		local leaf = PINES[math.floor(roll() * #PINES) % #PINES + 1]
		pillar(pen, "Trunk", 0, -0.6, 3 * s, 0, 1.3 * s, BARK, M.Wood, true)
		for i, tier in { { 2, 5.6, 6.8 }, { 5.2, 8.6, 4.9 }, { 8.2, 11.8, 2.8 } } do
			pillar(pen, "Leaves", 0, tier[1] * s, tier[2] * s, 0, tier[3] * s, leaf:Lerp(rgb(150, 200, 120), (i - 1) * 0.12), LEAVES)
		end
	end,
	-- a clump of trees grown into one another
	thicket = function(pen, s, roll)
		local leaf = GREENS[math.floor(roll() * 3) % 3 + 1]
		pillar(pen, "Trunk", 0, -0.6, 7 * s, 0, 2 * s, BARK, M.Wood, true)
		ball(pen, "Leaves", -4.6 * s, 6.6 * s, 1.4 * s, 12 * s, leaf, LEAVES)
		ball(pen, "Leaves", 4.4 * s, 7.8 * s, 2 * s, 13 * s, leaf:Lerp(rgb(30, 90, 60), 0.25), LEAVES)
		ball(pen, "Leaves", 0.6 * s, 5.6 * s, -5 * s, 10 * s, leaf:Lerp(rgb(220, 230, 110), 0.18), LEAVES)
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

-- Builds what is within 600 studs of `near`, and all of Rustwood, then returns; the rest follows.
-- Nearest first, and always a little per frame.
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

	local breathe = Pace.new(FIRST_SLICE)
	for _, entry in first do
		entry.run()
		breathe()
	end
	task.spawn(function()
		task.wait()
		local pause = Pace.new(SLICE)
		for _, entry in later do
			entry.run()
			pause()
		end
	end)
end

return CityBuilder
