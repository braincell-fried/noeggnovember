--!strict
-- Places the landmarks (MAP studs), the towers, the houses, the flats, and through MapGreens the
-- lamps and trees. Edit the numbers, then run build.sh. Becomes src/shared/CityData.luau.

local Region = require("./Region")
local Ground = require("./RegionGround")
local Shapes = require("./PlanShapes")
local Lots = require("./RegionLots")
local Pack = require("./Pack")

type Building = {
	style: string,
	x: number, y: number, z: number, yaw: number,
	w: number, d: number, h: number,
	city: string,
	seed: number,
}
type Tree = { x: number, y: number, z: number, scale: number, style: string, seed: number }
type Landmark = { id: string, kind: string, pose: Lots.Pose, w: number, d: number }

-- Every piece of ground that gets levelled, for GroundData.
local padRows: { string } = {}

local CityPlan = {}

local seed = 4711
local function random(a: number, b: number): number
	seed = (seed * 48271) % 2147483647
	return a + (b - a) * seed / 2147483647
end

local buildings: { Building } = {}
local towers: { Building } = {}
local trees: { Tree } = {}
local lamps: { Lots.Pose } = {}
local landmarks: { Landmark } = {}
CityPlan.buildings = buildings
CityPlan.towers = towers
CityPlan.trees = trees
CityPlan.lamps = lamps
CityPlan.landmarks = landmarks
-- the middle of Neon Bay's downtown, where the towers are tallest
CityPlan.downtown = { x = 2760 - 760, z = 2990 - 2900 }

local solid = Shapes.newIndex() -- lots, landmarks, buildings
local greens = Shapes.newIndex() -- parks: no buildings, but trees
for _, a in Lots.areas do
	Shapes.add(solid, a.rect)
end

local function footprint(x: number, z: number, yaw: number, w: number, d: number): Shapes.Rect
	return Shapes.area(x, z, yaw, -w / 2, w / 2, -d / 2, d / 2)
end

local function level(x: number, z: number, yaw: number, w: number, d: number, y: number)
	table.insert(padRows, Pack.row(x, z, yaw, w / 2 + 1, -d / 2 - 1, d / 2 + 1, y))
	Ground.level(x, z, yaw, w / 2 + 1, -d / 2 - 1, d / 2 + 1, y)
end

local function poseOf(x: number, y: number, z: number, yaw: number): Lots.Pose
	local p: Lots.Pose = { x = x, y = y, z = z, yaw = yaw }
	return p
end

-- The yaw that turns the front of something at (x, z) to the nearest road, and that road's height.
local function faceRoad(x: number, z: number, reach: number): (number, number?)
	local road, s = Region.nearestRoad(x, z, reach)
	if not road then
		return 0, nil
	end
	local px, pz, dx, dz = Region.at(road, s)
	local nx, nz = -dz, dx
	if nx * (x - px) + nz * (z - pz) < 0 then
		nx, nz = -nx, -nz
	end
	return math.atan2(nx, nz), Ground.roadHeight(road, s)
end

-- May a w x d footprint stand here at height y? `gap` is the space wanted around it.
local function free(x: number, z: number, yaw: number, w: number, d: number, y: number, gap: number): boolean
	local r = footprint(x, z, yaw, w + gap * 2, d + gap * 2)
	local bare = footprint(x, z, yaw, w, d)
	if not Shapes.offRoad(bare, 1) or Shapes.hits(solid, r) or Shapes.hits(greens, bare) or not Shapes.dry(r, 14) then
		return false
	end
	for i = -1, 1 do
		for j = -1, 1 do
			local px, pz = Shapes.point(bare, bare.hw * i, bare.hd * j)
			local road, s, off = Region.nearestRoad(px, pz, 40)
			if road and off < road.half + 20 and math.abs(Ground.roadHeight(road, s) - y) > 2 then
				return false
			end
			if math.abs(Ground.height(px, pz) - y) > 9 then
				return false
			end
		end
	end
	return true
end

----------------------------------------------------------------------- landmarks

local function mapPoint(mx: number, my: number): (number, number)
	return mx - 760, my - 2900
end

local function landmark(id: string, kind: string, mx: number, my: number, w: number, d: number)
	local tx, tz = mapPoint(mx, my)
	for ring = 0, 70 do
		local radius = ring * 8
		local steps = math.max(1, ring * 4)
		for k = 0, steps - 1 do
			local a = k / steps * 2 * math.pi
			local x, z = tx + radius * math.cos(a), tz + radius * math.sin(a)
			local yaw, roadY = faceRoad(x, z, 260)
			local y = roadY or math.max(0, Ground.height(x, z))
			if free(x, z, yaw, w, d, y, 3) and Shapes.offRoad(footprint(x, z, yaw, w + 4, d + 4), 1) then
				table.insert(landmarks, { id = id, kind = kind, pose = poseOf(x, y, z, yaw), w = w, d = d })
				local r = footprint(x, z, yaw, w, d)
				Shapes.add(if kind == "park" then greens else solid, r)
				if kind ~= "park" then
					level(x, z, yaw, w, d, y)
				end
				return
			end
		end
	end
	error("CityPlan: no room for " .. id)
end

-- The pier and the marina: walk out from a point on land until the sea starts.
local function seaside(id: string, kind: string, mx: number, my: number, w: number, d: number)
	local x, z = mapPoint(mx, my)
	while Region.waterDistance(x, z + 14) > 0 do
		z += 4
	end
	local zMiddle = z + d / 2
	table.insert(landmarks, { id = id, kind = kind, pose = poseOf(x, math.max(Ground.height(x, z), Region.WATER_Y + 3), zMiddle, 0), w = w, d = d })
	Shapes.add(solid, footprint(x, zMiddle, 0, w + 8, d + 8))
end

seaside("neon_pier", "pier", 2960, 3760, 24, 150)
seaside("neon_marina", "marina", 2250, 3870, 90, 70)
landmark("neon_wheel", "wheel", 3110, 3640, 70, 34)
landmark("neon_mall", "mall", 3240, 2900, 110, 76)
landmark("maple_mall", "mall", 1050, 1290, 130, 76)
landmark("goldcrest_mall", "mall", 3100, 1360, 130, 76)
landmark("goldcrest_square", "square", 3000, 1110, 84, 76)
landmark("goldcrest_hall", "hall", 2900, 1100, 70, 44)
landmark("neon_park", "park", 2915, 3000, 96, 90)
landmark("rustwood_park", "park", 330, 3150, 190, 150)
landmark("maple_park", "park", 900, 1100, 100, 90)
landmark("goldcrest_park", "park", 2560, 1330, 200, 160)
landmark("rustwood_factory", "factory", 560, 3570, 150, 74)
landmark("rustwood_market", "market", 700, 3240, 100, 40)
landmark("maple_school", "school", 520, 1010, 100, 60)
landmark("rail_yard", "railway", 1300, 3850, 260, 26)
landmark("neon_highway", "highway", 2860, 2500, 220, 30)

----------------------------------------------------------------------- buildings

local function put(list: { Building }, style: string, city: string, x: number, y: number, z: number, yaw: number, w: number, d: number, h: number)
	table.insert(list, { style = style, x = x, y = y, z = z, yaw = yaw, w = w, d = d, h = h, city = city, seed = math.floor(random(1, 100000)) })
	Shapes.add(solid, footprint(x, z, yaw, w, d))
	level(x, z, yaw, w, d, y)
end

-- A place beside a road: s along it, on one side, `back` studs from the kerb to the front.
type Slot = { road: Region.Road, s: number, side: number, rank: number }

local function slots(accept: (Region.Road, number, number) -> boolean, step: number, rank: (number, number) -> number): { Slot }
	local out: { Slot } = {}
	for _, road in Region.roads do
		if road.id == "roundabout" then
			continue
		end
		for k = 0, math.floor(road.length / step) do
			local s = k * step + 3
			local x, z = Region.at(road, s)
			if accept(road, x, z) then
				for _, side in { 1, -1 } do
					table.insert(out, { road = road, s = s, side = side, rank = rank(x, z) + random(0, 1) })
				end
			end
		end
	end
	table.sort(out, function(a: Slot, b: Slot)
		return a.rank < b.rank
	end)
	return out
end

local function tryBeside(list: { Building }, style: string, city: string?, slot: Slot, back: number, w: number, d: number, h: number, gap: number): boolean
	local road, s = slot.road, slot.s
	local x, z, dx, dz = Region.at(road, s)
	local nx, nz = -dz * slot.side, dx * slot.side
	local off = road.half + Region.PAVE + back + d / 2
	local cx, cz = x + nx * off, z + nz * off
	if Region.cityAt(cx, cz) ~= city then
		return false
	end
	local y = Ground.roadHeight(road, s)
	local yaw = math.atan2(nx, nz)
	if not free(cx, cz, yaw, w, d, y, gap) then
		return false
	end
	put(list, style, city or "country", cx, y, cz, yaw, w, d, h)
	return true
end

local function inCity(city: string): (Region.Road, number, number) -> boolean
	return function(road, x, z)
		return road.kind ~= "ring" and Region.cityAt(x, z) == city
	end
end

-- Flats go first: ten tall blocks in Rustwood, around its edges.
do
	local n = 0
	for _, slot in slots(inCity("rustwood"), 22, function(x, z)
		return -math.sqrt(x * x + z * z)
	end) do
		if n >= 10 then
			break
		end
		if tryBeside(buildings, "flats", "rustwood", slot, 6, 44, 20, math.floor(random(34, 50)), 4) then
			n += 1
		end
	end
end

-- Neon Bay's towers: along the streets from the middle out, then filling the blocks.
local function towerHeight(x: number, z: number): number
	local d = math.sqrt((x - CityPlan.downtown.x) ^ 2 + (z - CityPlan.downtown.z) ^ 2)
	local rise = math.max(0, 1 - d / 520)
	return math.clamp(math.floor(48 + 148 * rise ^ 1.3 + random(-12, 14)), 40, 190)
end

local function neonTowers()
	local mx, mz = CityPlan.downtown.x, CityPlan.downtown.z
	local function near(x: number, z: number): number
		return math.sqrt((x - mx) ^ 2 + (z - mz) ^ 2)
	end
	local list = slots(inCity("neon"), 8, near)
	for _, pass in { { 3, 34, 44 }, { 30, 28, 38 }, { 48, 26, 34 } } do
		for _, slot in list do
			if #towers >= 150 then
				return
			end
			local x, z = Region.at(slot.road, slot.s)
			-- the grid and the blocks just around it are downtown
			if near(x, z) < 560 then
				local w, d = math.floor(random(pass[2], pass[3])), math.floor(random(pass[2] - 4, pass[3] - 6))
				tryBeside(towers, "tower_neon", "neon", slot, pass[1], w, d, towerHeight(x, z), 2)
			end
		end
	end
end
neonTowers()

-- Goldcrest's little financial quarter, south of the old town.
do
	local mx, mz = mapPoint(2930, 1180)
	local function near(x: number, z: number): number
		return math.sqrt((x - mx) ^ 2 + (z - mz) ^ 2)
	end
	local list = slots(inCity("goldcrest"), 10, near)
	local n = 0
	for _, back in { 6, 40, 74 } do
		for _, slot in list do
			local x, z = Region.at(slot.road, slot.s)
			if n < 26 and near(x, z) < 420 then
				local w = math.floor(random(28, 36))
				local h = math.floor(math.max(44, 112 - near(x, z) / 5 + random(-14, 14)))
				if tryBeside(towers, "tower_gold", "goldcrest", slot, back, w, w - 6, h, 4) then
					n += 1
				end
			end
		end
	end
end

-- Filler houses: a front row along every street, then more rows behind until there are enough.
type House = { city: string, style: string, want: number, w: { number }, d: { number }, h: { number }, back: number, gap: number }

local function houses(k: House, accept: (Region.Road, number, number) -> boolean, cx: number, cz: number)
	local list = slots(accept, 7, function(x, z)
		return math.sqrt((x - cx) ^ 2 + (z - cz) ^ 2) / 90
	end)
	local n = 0
	-- rows: studs further back than the front row, and which side streets they use
	for _, row in { 0, 30, 58, 88, 118 } do
		for _, slot in list do
			if n >= k.want then
				return
			end
			local w = math.floor(random(k.w[1], k.w[2] + 1))
			local d = math.floor(random(k.d[1], k.d[2] + 1))
			local h = math.floor(random(k.h[1], k.h[2] + 1))
			local back = k.back + row + random(0, 3)
			if tryBeside(buildings, k.style, k.city, slot, back, w, d, h, k.gap) then
				n += 1
			end
		end
	end
end

houses({ city = "rustwood", style = "rust", want = 170, w = { 17, 23 }, d = { 14, 18 }, h = { 9, 13 }, back = 4, gap = 2 }, inCity("rustwood"), 0, 0)
houses({ city = "maple", style = "maple", want = 150, w = { 18, 25 }, d = { 15, 19 }, h = { 10, 14 }, back = 7, gap = 3 }, inCity("maple"), 10, -2000)
houses({ city = "neon", style = "neon", want = 60, w = { 20, 28 }, d = { 16, 20 }, h = { 10, 18 }, back = 5, gap = 3 }, function(road, x, z)
	-- outside the tower grid: the coast road, the way in and the edge streets
	local mx, my = x + 760, z + 2900
	return road.kind ~= "ring" and Region.cityAt(x, z) == "neon" and (mx < 2420 or mx > 3080 or my > 3360 or my < 2660)
end, CityPlan.downtown.x, CityPlan.downtown.z)
houses({ city = "goldcrest", style = "gold", want = 70, w = { 26, 34 }, d = { 20, 24 }, h = { 13, 18 }, back = 9, gap = 6 }, inCity("goldcrest"), 2070, -1960)

-- Farms along the open roads: a barn every now and then, a little way back.
do
	local barns = {}
	for _, slot in slots(function(road, x, z)
		return road.id ~= "roundabout" and Region.cityAt(x, z) == nil
	end, 40, function()
		return 0
	end) do
		local x, z = Region.at(slot.road, slot.s)
		local alone = #barns < 16
		for _, b in barns do
			alone = alone and (b.x - x) ^ 2 + (b.z - z) ^ 2 > 420 * 420
		end
		if alone and tryBeside(buildings, "barn", nil, slot, random(24, 40), 34, 22, 14, 6) then
			table.insert(barns, { x = x, z = z })
		end
	end
end

require("./MapGreens")(CityPlan, solid, random)

----------------------------------------------------------------------- packed

local function buildingRows(list: { Building }): string
	local out: { string } = {}
	for _, b in list do
		table.insert(out, Pack.row(b.style, b.city, b.x, b.y, b.z, b.yaw, b.w, b.d, b.h, b.seed))
	end
	return table.concat(out, "\n")
end

local marks: { string } = {}
for _, l in landmarks do
	local p = l.pose
	table.insert(marks, Pack.row(l.id, l.kind, p.x, p.y, p.z, p.yaw, l.w, l.d))
end
local treeRows: { string } = {}
for _, t in trees do
	table.insert(treeRows, Pack.row(t.style, t.x, t.y, t.z, t.scale, t.seed))
end
local lampRows: { string } = {}
for _, p in lamps do
	table.insert(lampRows, Pack.pose(p))
end

return {
	downtown = CityPlan.downtown,
	buildings = buildingRows(buildings),
	towers = buildingRows(towers),
	landmarks = table.concat(marks, "\n"),
	trees = table.concat(treeRows, "\n"),
	lamps = table.concat(lampRows, "\n"),
	pads = table.concat(padRows, "\n"), -- goes into GroundData
}
