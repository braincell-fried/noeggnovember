--!strict
-- Tests for TownRoutes on the connected region. Plain Luau, no test framework.
-- Run this file with a Luau runner that supports require-by-string.

local Region = require("../src/shared/Region")
local RegionGround = require("../src/shared/RegionGround")
local TownRoutes = require("../src/shared/TownRoutes")
local DayCycle = require("../src/shared/DayCycle")

local passed = 0
local failed = 0

-- Records one result and prints the name of any failed check (only the first few of a kind).
local seen: { [string]: number } = {}
local function check(name: string, cond: boolean, extra: any?)
	if cond then
		passed += 1
	else
		failed += 1
		seen[name] = (seen[name] or 0) + 1
		if seen[name] <= 4 then
			print("FAIL: " .. name .. (if extra ~= nil then "  [" .. tostring(extra) .. "]" else ""))
		end
	end
end

local state = 12345
local function roll(): number
	state = (state * 16807) % 2147483647
	return state / 2147483647
end

local function open(road: Region.Road): boolean
	local a, b = road.points[1], road.points[#road.points]
	return a.x ~= b.x or a.z ~= b.z
end

-- distance from the nearest road's asphalt edge (negative = on a road)
local function offAsphalt(x: number, z: number, skip: Region.Road?): number
	local best = math.huge
	for _, road in Region.roads do
		if road ~= skip then
			local P = road.points
			for i = 1, #P - 1 do
				local a, b = P[i], P[i + 1]
				if math.abs(a.x - x) < 60 and math.abs(a.z - z) < 60 then
					local dx, dz = b.x - a.x, b.z - a.z
					local t = math.clamp(((x - a.x) * dx + (z - a.z) * dz) / (dx * dx + dz * dz), 0, 1)
					best = math.min(best, math.sqrt((x - a.x - dx * t) ^ 2 + (z - a.z - dz * t) ^ 2) - road.half)
				end
			end
		end
	end
	return best
end

-- Junctions ----------------------------------------------------------------------
local onHub = 0
for _, road in Region.roads do
	local list = TownRoutes.junctions(road)
	for _, j in list do
		check("junction inside its road", j.s >= -0.01 and j.s <= road.length + 0.01, road.id)
		check("junction inside the other road", j.otherS >= -0.01 and j.otherS <= j.other.length + 0.01)
		check("junction is not the road itself", j.other ~= road)
		local x, z = Region.at(road, math.min(j.s, road.length - 0.001))
		local x2, z2 = Region.at(j.other, math.min(j.otherS, j.other.length - 0.001))
		check("junction joins the same place", math.sqrt((x - x2) ^ 2 + (z - z2) ^ 2) < 14, road.id .. " " .. j.other.id)
	end
	if road.id == "roundabout" then
		onHub = #list
	end
end
check("four main roads meet the roundabout", onHub >= 4, onHub)

-- Lanes --------------------------------------------------------------------------
for _, road in Region.roads do
	local lane = TownRoutes.offset(road)
	check("a lane fits on its road", lane + 3.6 <= road.half + 0.01 and (road.id == "roundabout" or lane >= 4), road.id .. " " .. lane)
end
check("the roundabout is one way", TownRoutes.oneWay(Region.byId.roundabout) == -1)

-- Routes -------------------------------------------------------------------------
local total, turns, short = 0, 0, 0
for k = 1, 500 do
	local road = Region.roads[(k - 1) % #Region.roads + 1]
	local dir = TownRoutes.oneWay(road) or (if k % 2 == 0 then 1 else -1)
	local s = road.length * (0.3 + 0.4 * roll())
	local route = TownRoutes.route(road, s, dir, roll)
	TownRoutes.extend(route, 900)
	local P = route.points
	total += 1
	if P[#P].d < 300 then
		short += 1
	end
	-- it starts on the right hand side of its road
	local x, z, dx, dz = Region.at(road, s)
	local rx, rz = -dz * dir, dx * dir
	check("starts right of the middle", math.abs((P[1].x - x) * rx + (P[1].z - z) * rz - TownRoutes.offset(road)) < 0.1, road.id)
	local lastRoad = road
	for i = 2, #P do
		local a, b = P[i - 1], P[i]
		local gap = math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
		check("no jumps in a route", gap < 7, gap)
		check("distances add up", math.abs(b.d - a.d - gap) < 0.01)
		check("no steep steps", math.abs(b.y - a.y) <= 0.16 * gap + 0.25, math.abs(b.y - a.y) / math.max(gap, 0.1))
		if i % 3 == 0 then
			check("the car stays on the asphalt", offAsphalt(b.x, b.z, nil) < -0.5, string.format("%s %.0f,%.0f", road.id, b.x, b.z))
		end
		if i > 2 and gap > 1.5 then
			local o = P[i - 2]
			local ux, uz, vx, vz = a.x - o.x, a.z - o.z, b.x - a.x, b.z - a.z
			local lu, lv = math.sqrt(ux * ux + uz * uz), math.sqrt(vx * vx + vz * vz)
			if lu > 1.5 then
				local turn = math.deg(math.acos(math.clamp((ux * vx + uz * vz) / (lu * lv), -1, 1)))
				check("no kinks", turn < 50, string.format("%s %.0f at %.0f,%.0f", road.id, turn, a.x, a.z))
			end
		end
		if b.road ~= lastRoad then
			lastRoad = b.road
			turns += 1
		end
	end
	for _, p in P do
		check("height follows the road", math.abs(p.y - RegionGround.standing(p.x, p.z)) < 1.2, math.abs(p.y - RegionGround.standing(p.x, p.z)))
	end
	-- at() walks the same line
	local mx, my, mz = TownRoutes.at(route, P[#P].d / 2)
	check("at() is on the route", offAsphalt(mx, mz, nil) < 0 and my == my)
end
check("cars turn at crossings", turns > 200, turns)
check("few routes end quickly", short < total * 0.12, short)

-- trimming keeps the car's own stretch
do
	local route = TownRoutes.route(Region.byId.ring, 100, 1, roll)
	TownRoutes.extend(route, 400)
	local x, y, z = TownRoutes.at(route, 200)
	TownRoutes.trim(route, 180)
	local x2, y2, z2 = TownRoutes.at(route, 200)
	check("trim does not move anything", x == x2 and y == y2 and z == z2)
	check("trim drops what is behind", route.points[1].d > 160 and route.points[1].d <= 180)
end

-- Where to put things -------------------------------------------------------------
for _, city in { "rustwood", "maple", "neon", "goldcrest" } do
	local middle = (Region.cities :: any)[city]
	local spots = TownRoutes.spots(middle.x, middle.z, 70, 220)
	check(city .. " has roads to drive on", #spots >= 5, #spots)
	for _, spot in spots do
		local x, z = Region.at(spot.road, spot.s)
		local d = math.sqrt((x - middle.x) ^ 2 + (z - middle.z) ^ 2)
		check("spot in range", d >= 70 and d <= 220, d)
	end
end

-- Pavements -----------------------------------------------------------------------
local walkable, blocked = 0, 0
for _, road in Region.roads do
	for s = 0, math.floor(road.length), 9 do
		for _, side in { -1, 1 } do
			local out = TownRoutes.WALK_NEAR
			if TownRoutes.walkable(road, s, side, out) then
				walkable += 1
				local x, y, z = TownRoutes.walkPoint(road, s, side, out)
				check("walkers stay off every road", offAsphalt(x, z, road) > -0.1, road.id)
				check("walkers stand on what is there", math.abs(y - RegionGround.standing(x, z)) < 0.9, road.id .. " " .. math.abs(y - RegionGround.standing(x, z)))
			else
				blocked += 1
			end
		end
	end
end
check("most city pavements can be walked", walkable > 1500, walkable)
check("crossings block the pavement", blocked > 100, blocked)

-- Fish ------------------------------------------------------------------------------
local where = { river = 0, lake = 0, sea = 0 }
for _, loop in TownRoutes.fishLoops() do
	where[loop.water] += 1
	for i = 0, 11 do
		local a = i / 12 * 2 * math.pi
		local x, z = loop.x + math.cos(a) * loop.radius, loop.z + math.sin(a) * loop.radius
		check("fish circle stays in the water", Region.waterDistance(x, z) < -1, loop.water)
		check("fish do not swim in the ground", RegionGround.height(x, z) < Region.WATER_Y - 1.5, loop.water .. " " .. RegionGround.height(x, z))
	end
end
check("fish in river, lake and sea", where.river >= 20 and where.lake >= 2 and where.sea >= 8, where.river .. " " .. where.lake .. " " .. where.sea)

-- Which city's light --------------------------------------------------------------
for id, city in Region.cities :: any do
	local w = TownRoutes.cityWeights(city.x, city.z)
	check("inside a city only that city", w[id] == 1, id)
end
do
	local function sum(w: { [string]: number }): number
		local t = 0
		for _, v in w do
			t += v
		end
		return t
	end
	local a, b = Region.cities.rustwood, Region.cities.maple
	local last = TownRoutes.cityWeights(a.x, a.z)
	local mixed = false
	for i = 1, 500 do
		local w = TownRoutes.cityWeights(a.x + (b.x - a.x) * i / 500, a.z + (b.z - a.z) * i / 500)
		check("weights add to 1", math.abs(sum(w) - 1) < 1e-6)
		for _, id in { "rustwood", "maple", "neon", "goldcrest" } do
			check("light never jumps", math.abs((w[id] or 0) - (last[id] or 0)) < 0.12, math.abs((w[id] or 0) - (last[id] or 0)))
		end
		if (w.rustwood or 0) > 0.2 and (w.maple or 0) > 0.2 then
			mixed = true
		end
		last = w
	end
	check("the two cities blend on the way", mixed)
end

-- How many, how fast ----------------------------------------------------------------
for _, city in { "rustwood", "maple", "neon", "goldcrest", "country" } do
	for hour = 0, 23 do
		local d = TownRoutes.density(city, hour)
		check(city .. ": density in range", d > 0 and d <= 1)
		check(city .. ": quieter exactly when dark", (d < TownRoutes.density(city, 12)) == DayCycle.isDark(hour), hour)
	end
	check(city .. ": has kinds", #TownRoutes.kinds(city) > 0)
end
check("Rustwood is quiet", TownRoutes.density("rustwood", 12) < TownRoutes.density("maple", 12))
check("Neon Bay is busiest", TownRoutes.density("neon", 12) > TownRoutes.density("maple", 12))
check("nothing drives nowhere", TownRoutes.density("", 12) == 0 and #TownRoutes.kinds("") == 0)
check("count: none", TownRoutes.count(5, 0) == 0)
check("count: all", TownRoutes.count(5, 1) == 5)
check("count: at least one", TownRoutes.count(3, 0.05) == 1)
check("the ring road is the fastest", TownRoutes.speed("", "ring") > TownRoutes.speed("", "main"))

check("speeds up when clear", TownRoutes.nextSpeed(0, math.huge, 0.1, 20) > 0)
check("stops at 5 studs", TownRoutes.nextSpeed(20, 5, 0.1, 20) == 0)
check("never moves past the line", TownRoutes.nextSpeed(20, 5.5, 0.1, 20) * 0.1 <= 0.5 + 1e-9)
check("bad input stops", TownRoutes.nextSpeed(10, 0 / 0, 0.1, 20) == 0)
do
	local speed, gap = 30, 80
	for _ = 1, 600 do
		speed = TownRoutes.nextSpeed(speed, gap, 1 / 30, 30)
		gap -= speed / 30
	end
	check("brakes from the fastest speed and stops short", speed < 0.1 and gap >= 5, gap)
end

print(`{passed} passed, {failed} failed`)
