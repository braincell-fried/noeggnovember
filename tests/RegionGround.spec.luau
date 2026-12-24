--!strict
-- Tests for RegionGround. Plain Luau, no test framework.

local Region = require("../src/shared/Region")
local Ground = require("../src/shared/RegionGround")

local passed = 0
local failed = 0

local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. name)
	end
end

local seed = 1
local function random(): number
	seed = (seed * 48271) % 2147483647
	return seed / 2147483647
end

local bounds = Region.bounds
local function anywhere(): (number, number)
	return bounds.minX + random() * 3598, bounds.minZ + random() * 4298
end

local started = os.clock()
Ground.height(0, 0)
local first = os.clock() - started
check(string.format("first call is quick enough (%.2f s)", first), first < 1.5)

-- the fastest of 8 goes counts, so that a busy computer does not fail this
local took = math.huge
for _ = 1, 8 do
	started = os.clock()
	for _ = 1, 25000 do
		Ground.height(anywhere())
	end
	took = math.min(took, (os.clock() - started) * 8)
end
check(string.format("200,000 heights under 1 s (%.2f s)", took), took < 1)

local function onBridge(road: Region.Road, s: number, spare: number): boolean
	for _, b in Region.bridges do
		if b.road == road.id and s >= b.from - spare and s <= b.to + spare then
			return true
		end
	end
	return false
end

-- roads: slope, ground just below them, what feet stand on
local steepest, poke, gap, deck = 0, -math.huge, 0, math.huge
local pokeAt = ""
local stands = true
for _, road in Region.roads do
	local before: number? = nil
	for k = 0, math.floor(road.length / 2) do
		local s = k * 2
		local x, z = Region.at(road, s)
		local y = Ground.roadHeight(road, s)
		if before then
			steepest = math.max(steepest, math.abs(y - before) / 2)
		end
		before = y
		local ground = Ground.height(x, z)
		if ground - y > poke then
			poke, pokeAt = ground - y, road.id .. " " .. s
		end
		if not onBridge(road, s, 12) then
			gap = math.max(gap, math.abs(ground - (y - 0.3)))
		end
		if Region.isWater(x, z) then
			deck = math.min(deck, y - Region.WATER_Y)
		end
		stands = stands and math.abs(Ground.standing(x, z) - y) < 0.6
	end
end
check(string.format("no road steeper than 12%% (%.3f)", steepest), steepest <= 0.12)
check(string.format("ground never above a road (%.3f %s)", poke, pokeAt), poke < -0.05)
check(string.format("ground 0.3 under roads off bridges (off by %.2f)", gap), gap < 0.35)
check(string.format("bridges at least 4 above water (%.1f)", deck), deck >= 4)
check("standing on a road is the road", stands)

-- Rustwood is flat at 0
local flat = true
for x = -360, 260, 10 do
	for z = -300, 300, 10 do
		if Region.waterDistance(x, z) > 14 then
			local y = Ground.height(x, z)
			flat = flat and y <= 0.001 and y >= -0.31
		end
	end
end
check("Rustwood is flat", flat)

-- pavement
local x, z, dx, dz = Region.at(Region.byId.rustwood_1, 100)
local street = Region.byId.rustwood_1
local side = street.half + 2
check("pavement is a little above the road", math.abs(Ground.standing(x - dz * side, z + dx * side) - 0.2) < 0.05)

-- no jumps anywhere. A few spots between two buildings' pads are steeper (Goldcrest towers and
-- Maple back gardens): the test counts them, so that there are never more.
local worst, wx, wz = 0, 0, 0
local steps = 0
local function jump(px: number, pz: number)
	local y = Ground.height(px, pz)
	local d = math.max(math.abs(y - Ground.height(px + 1, pz)), math.abs(y - Ground.height(px, pz + 1)))
	if d > 1.2 then
		steps += 1
	end
	if d > worst then
		worst, wx, wz = d, px, pz
	end
end
for _ = 1, 300000 do
	jump(anywhere())
end
for _, road in Region.roads do
	for k = 0, math.floor(road.length / 7) do
		local px, pz, ux, uz = Region.at(road, k * 7)
		for off = -road.half - 16, road.half + 16, 2 do
			jump(px - uz * off, pz + ux * off)
		end
	end
end
check(string.format("ground steps more than 1.2 per stud only between pads (%d samples)", steps), steps <= 40)
check(string.format("and never more than 2.8 (%.2f at %.0f, %.0f)", worst, wx, wz), worst <= 2.8)

-- the grid can be built in slices, and gives the same ground
local started_ = os.clock()
check("prepare is true once the grid is there", Ground.prepare(0) and os.clock() - started_ < 0.01)

local high = 0
for _ = 1, 20000 do
	high = math.max(high, Ground.height(anywhere()))
end
check(string.format("there are hills, none above 62 (%.0f)", high), high > 40 and high <= 62)

-- shores: from 4 studs out in the water anybody can walk up onto land, every 60 studs
local function shores(line: { Region.Point }, offset: number): (number, number)
	local tried, steep = 0, 0
	local run = 60
	for i = 2, #line do
		local a, b = line[i - 1], line[i]
		local len = math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
		run += len
		if run >= 60 and len > 0 then
			run = 0
			local ux, uz = (b.x - a.x) / len, (b.z - a.z) / len
			for _, s in { -1, 1 } do
				local function point(out: number): (number, number)
					return a.x - uz * s * (offset + out), a.z + ux * s * (offset + out)
				end
				local sx, sz = point(-4)
				local ex, ez = point(4)
				local inside = sx > bounds.minX and sx < bounds.maxX and sz > bounds.minZ and sz < bounds.maxZ
				if inside and Region.isWater(sx, sz) and not Region.isWater(ex, ez) then
					tried += 1
					local prev = Ground.height(sx, sz)
					local ok = prev < Region.WATER_Y
					for out = -3, 20 do
						local y = Ground.height(point(out))
						ok = ok and y - prev <= 1.2
						prev = y
					end
					if not ok or prev < Region.WATER_Y then
						steep += 1
					end
				end
			end
		end
	end
	return tried, steep
end
for name, shore in {
	river = { Region.water.river, Region.water.riverHalf },
	lake = { Region.water.lake, 0 },
	sea = { Region.water.sea, 0 },
} do
	local tried, steep = shores(shore[1] :: { Region.Point }, shore[2] :: number)
	check(string.format("%s: walk out every 60 studs (%d places, %d bad)", name, tried, steep), tried > 4 and steep == 0)
end

-- surfaces
local kinds: { [string]: number } = {}
for x = -340, 240, 20 do
	for z = -280, 280, 20 do
		if Region.waterDistance(x, z) > 14 then
			local kind = Ground.surface(x, z)
			kinds[kind] = (kinds[kind] or 0) + 1
		end
	end
end
check("Rustwood is a mix of mud, straw and grass", (kinds.mud or 0) > 150 and (kinds.dry or 0) > 80 and (kinds.grass or 0) > 80 and kinds.sand == nil and kinds.rock == nil)
check("sand in Neon Bay", Ground.surface(1900, 500) == "sand")
check("grass between the cities", Ground.surface(1110, -700) == "grass")
check("sand on the river bank", Ground.surface(Region.water.river[100].x, Region.water.river[100].z) == "sand")

-- the patchwork: fields, hedges and tracks only in the open country, and never against a road
do
	local grows: { [string]: number } = {}
	local tallest, wrong, close = 0, 0, 0
	for _ = 1, 60000 do
		local x, z = anywhere()
		local y, surface, outside = Ground.column(x, z)
		local rise = y - Ground.height(x, z)
		if rise > 0.01 then
			grows[surface] = (grows[surface] or 0) + 1
			tallest = math.max(tallest, rise)
			if Region.cityAt(x, z) or Region.isWater(x, z) then
				wrong += 1
			end
			if outside < 8 then
				close += 1
			end
		end
	end
	check("crops, hedges and wheat grow", (grows.leaf or 0) > 500 and (grows.dry or 0) > 500)
	check(string.format("never higher than a hedge (%.1f)", tallest), tallest <= 4.01)
	check("nothing grows in a city or in the water", wrong == 0)
	check("nothing grows within 8 studs of a road", close == 0)
	local px, pz = Region.at(Region.byId.ring, 900)
	local onRoad = Ground.column(px, pz)
	check("a road column is the ground under the road", math.abs(onRoad - Ground.height(px, pz)) < 1e-9)
end

-- level pads
local px, pz = -400, -2420 -- on a Maple hill
while select(3, Region.nearestRoad(px, pz, 1000)) < 65 do
	px -= 4
end
local _, _, pd = Region.nearestRoad(px, pz, 1000)
local before = Ground.height(px, pz)
local yaw = math.rad(30)
Ground.level(px, pz, yaw, 12, 0, 30, before + 5)
local cx, cz = px + math.sin(yaw) * 15, pz + math.cos(yaw) * 15
check("pad test point is away from roads", pd > 60)
check("a pad is level", math.abs(Ground.height(cx, cz) - (before + 5)) < 0.01)
check("a pad is level at its corner", math.abs(Ground.height(px + math.cos(yaw) * 11.5 + math.sin(yaw) * 29, pz - math.sin(yaw) * 11.5 + math.cos(yaw) * 29) - (before + 5)) < 0.01)
check("feet stand on a pad", math.abs(Ground.standing(cx, cz) - (before + 5)) < 0.01)
local function local2world(lx: number, lz: number): (number, number)
	return px + math.cos(yaw) * lx + math.sin(yaw) * lz, pz - math.sin(yaw) * lx + math.cos(yaw) * lz
end
local nx, nz = local2world(28, 0) -- a second pad 4 studs from the first, 4 higher
Ground.level(nx, nz, yaw, 12, 0, 30, before + 9)
check("a neighbour does not tilt a pad", math.abs(Ground.height(local2world(11.9, 15)) - (before + 5)) < 0.01)
local rise = 0
for lx = 11, 17, 0.5 do
	local a1, b1 = local2world(lx, 15)
	local a2, b2 = local2world(lx + 0.5, 15)
	rise = math.max(rise, math.abs(Ground.height(a2, b2) - Ground.height(a1, b1)))
end
check(string.format("between two pads the ground ramps, no cliff (%.2f per half stud)", rise), rise < 1.6)
local rx, rz = Region.at(street, 100)
local roadBefore = Ground.height(rx, rz)
Ground.level(rx, rz, 0, 20, -20, 20, 9)
check("a pad never moves a road", math.abs(Ground.height(rx, rz) - roadBefore) < 1e-6)

print(string.format("RegionGround tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d RegionGround test(s) failed", failed))
end
