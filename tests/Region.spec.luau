--!strict
-- Tests for Region. Plain Luau, no test framework.

local Region = require("../src/shared/Region")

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

local function segmentDistance(x: number, z: number, a: Region.Point, b: Region.Point): number
	local dx, dz = b.x - a.x, b.z - a.z
	local t = math.clamp(((x - a.x) * dx + (z - a.z) * dz) / math.max(dx * dx + dz * dz, 1e-9), 0, 1)
	return math.sqrt((x - a.x - dx * t) ^ 2 + (z - a.z - dz * t) ^ 2)
end

local function roadDistance(x: number, z: number, road: Region.Road): number
	local best = math.huge
	for i = 1, #road.points - 1 do
		best = math.min(best, segmentDistance(x, z, road.points[i], road.points[i + 1]))
	end
	return best
end

local function closed(road: Region.Road): boolean
	local a, b = road.points[1], road.points[#road.points]
	return a.x == b.x and a.z == b.z
end

local roads = Region.roads
check("there are roads", #roads > 30)

-- shape of each road
local bounds = Region.bounds
for _, road in roads do
	local spacing, inside = true, true
	for i = 2, #road.points do
		local a, b = road.points[i - 1], road.points[i]
		local d = math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
		spacing = spacing and d >= 8 and d <= 12
	end
	for _, p in road.points do
		inside = inside and p.x > bounds.minX and p.x < bounds.maxX and p.z > bounds.minZ and p.z < bounds.maxZ
	end
	check(road.id .. ": points every 8 to 12 studs", spacing)
	check(road.id .. ": stays in the region", inside)
	local widths = { ring = road.half == 23, main = road.half >= 15 and road.half <= 17, street = road.half >= 10 and road.half <= 12 }
	check(road.id .. ": width fits its kind", widths[road.kind])

	-- curve radius over three neighbouring points
	local P = road.points
	local smallest = math.huge
	local n = if closed(road) then #P - 1 else #P
	for i = 1, n do
		local a, b, c = P[i - 1], P[i], P[i + 1]
		if closed(road) then
			a = P[(i - 2) % n + 1]
			c = P[i % n + 1]
		end
		if a and c then
			local la = math.sqrt((b.x - c.x) ^ 2 + (b.z - c.z) ^ 2)
			local lb = math.sqrt((a.x - c.x) ^ 2 + (a.z - c.z) ^ 2)
			local lc = math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
			local area = math.abs((b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)) / 2
			if area > 1e-9 then
				smallest = math.min(smallest, la * lb * lc / (4 * area))
			end
		end
	end
	local need = if road.kind == "street" then 18 else 40
	check(string.format("%s: bends no tighter than %d (%.1f)", road.id, need, smallest), smallest >= need)

	-- no dead ends
	if not closed(road) then
		for which, p in { P[1], P[#P] } do
			local joined = false
			for _, other in roads do
				if other ~= road and roadDistance(p.x, p.z, other) <= other.half + 1 then
					joined = true
				end
			end
			-- a closing loop may end on its own road
			for i = 1, #P - 1 do
				local far = if which == 1 then i > 8 else i < #P - 8
				if far and segmentDistance(p.x, p.z, P[i], P[i + 1]) <= road.half then
					joined = true
				end
			end
			check(road.id .. ": end " .. which .. " joins a road", joined)
		end
	end
end

-- every road can be reached from the ring road
local reached: { [Region.Road]: boolean } = { [Region.byId.ring] = true }
local queue = { Region.byId.ring }
while #queue > 0 do
	local road = table.remove(queue) :: Region.Road
	for _, other in roads do
		if not reached[other] then
			local touch = false
			for _, p in other.points do
				if roadDistance(p.x, p.z, road) <= road.half + other.half then
					touch = true
					break
				end
			end
			if touch then
				reached[other] = true
				table.insert(queue, other)
			end
		end
	end
end
for _, road in roads do
	check(road.id .. ": reaches the ring road", reached[road] == true)
end

-- at and nearestRoad
for _, road in roads do
	local good = true
	for k = 0, 10 do
		local s = road.length * (k / 10) * 0.999
		local x, z, dx, dz = Region.at(road, s)
		local found, along, d = Region.nearestRoad(x, z, 50)
		good = good and math.abs(dx * dx + dz * dz - 1) < 1e-6 and found ~= nil and d < 0.01
		if found == road then
			local ax, az = Region.at(road, along)
			good = good and math.abs(ax - x) + math.abs(az - z) < 0.1
		end
	end
	check(road.id .. ": at and nearestRoad agree", good)
end
local none, _, far = Region.nearestRoad(bounds.minX, bounds.minZ, 5)
check("nearestRoad: nil when nothing is close", none == nil and far == math.huge)
local any = Region.nearestRoad(bounds.minX, bounds.minZ, 100000)
check("nearestRoad: a huge reach still answers", any ~= nil)

-- water and bridges
local function onBridge(road: Region.Road, s: number): boolean
	for _, b in Region.bridges do
		if b.road == road.id and s >= b.from and s <= b.to then
			return true
		end
	end
	return false
end
for _, road in roads do
	local dry = true
	for k = 0, math.floor(road.length / 3) do
		local s = k * 3
		local x, z, dx, dz = Region.at(road, s)
		for _, side in { -1, 0, 1 } do
			local w = side * road.half
			if Region.isWater(x - dz * w, z + dx * w) and not onBridge(road, s) then
				dry = false
			end
		end
	end
	check(road.id .. ": water under it only on a bridge", dry)
end
local longest, count = 0, 0
for _, b in Region.bridges do
	count += 1
	if b.road ~= "hub_rustwood" then
		longest = math.max(longest, b.to - b.from)
	end
end
check("bridges exist", count >= 6)
check(string.format("no bridge runs on and on (%.0f)", longest), longest < 300)
check("the river is water", Region.isWater(Region.water.river[100].x, Region.water.river[100].z))
check("the sea is water", Region.isWater(1900, 1380))
check("the lake is water", Region.isWater(738 - 760, 1062 - 2900))
check("the city centres of Rustwood are dry", not Region.isWater(0, 0))
check("waterDistance is negative in water", Region.waterDistance(1900, 1380) < 0)
check("waterDistance is positive on land", Region.waterDistance(0, 0) > 50)

-- cities
for id, city in Region.cities do
	check(id .. ": cityAt in the middle", Region.cityAt(city.x, city.z) == id)
end
check("cityAt: nil at the roundabout", Region.cityAt(Region.hub.x, Region.hub.z) == nil)
check("cityAt: nil far outside", Region.cityAt(99999, 99999) == nil)

print(string.format("Region tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d Region test(s) failed", failed))
end
