--!strict
-- The one connected region: roads, river, lake, sea, hills and city borders.
-- Plain numbers only (no engine calls), in WORLD studs: X = map x - 760, Z = map y - 2900.
-- The shapes are worked out by tools/region and stored in RegionData and RoadData; this module only reads
-- them and answers questions. To change the map see "Changing the map" in README.md.

local Unpack = require("./Unpack")

-- the generated tables, typed here so the checker does not work through every value
local Data: {
	riverHalf: number, river: string, lake: string, sea: string, beach: string, hills: string, bridges: string,
	hub: { x: number, z: number, r: number },
	cities: { [string]: { x: number, z: number, border: string } },
} = require("./RegionData") :: any
local RoadData: { { id: string, kind: string, half: number, city: string, points: string } } = require("./RoadData") :: any

export type Point = { x: number, z: number }
export type Road = {
	id: string,
	kind: "ring" | "main" | "street",
	half: number, -- half the carriageway; pavements add Region.PAVE on each side
	city: string?,
	points: { Point }, -- every 8 to 12 studs; a closed road repeats its first point at the end
	length: number,
}
export type Circle = { x: number, z: number, r: number, h: number }

local OX, OZ = 760, 2900

local Region = {}
Region.PAVE = 4 -- pavement width beside a road
Region.WATER_Y = -6 -- water surface
Region.bounds = { minX = -OX, maxX = 3600 - OX, minZ = -OZ, maxZ = 4300 - OZ }

-- A flat text of numbers "x1 z1 x2 z2 ..." as points.
local function points(text: string): { Point }
	local list = Unpack.numbers(text)
	local out: { Point } = {}
	for i = 1, #list, 2 do
		table.insert(out, { x = list[i], z = list[i + 1] })
	end
	return out
end

local function dist(a: Point, b: Point): number
	local dx, dz = a.x - b.x, a.z - b.z
	return math.sqrt(dx * dx + dz * dz)
end

----------------------------------------------------------------------- water

local RIVER_HALF: number = Data.riverHalf
local river = points(Data.river)
local lake = points(Data.lake)
local sea = points(Data.sea)

Region.water = { river = river, riverHalf = RIVER_HALF, lake = lake, sea = sea }

-- The sandy shore around the sea.
Region.beach = points(Data.beach)

----------------------------------------------------------------------- cities and hills

local cities: { [string]: { x: number, z: number, border: { Point } } } = {}
for id, city in Data.cities do
	cities[id] = { x = city.x, z = city.z, border = points(city.border) }
end
Region.cities = cities

-- Smooth round hills.
local hills: { Circle } = {}
for _, h in Unpack.rows(Data.hills) do
	table.insert(hills, { x = tonumber(h[1]) :: number, z = tonumber(h[2]) :: number, r = tonumber(h[3]) :: number, h = tonumber(h[4]) :: number })
end
Region.hills = hills

-- How high the hills make the open ground here.
function Region.hillHeight(x: number, z: number): number
	local total = 0
	for _, h in hills do
		local dx, dz = x - h.x, z - h.z
		local d2 = dx * dx + dz * dz
		if d2 < h.r * h.r then
			local bump = h.h * (0.5 + 0.5 * math.cos(math.pi * math.sqrt(d2) / h.r))
			-- overlapping hills join without piling up
			total = math.sqrt(total * total + bump * bump)
		end
	end
	return math.min(total, 62)
end

local function inPolygon(P: { Point }, x: number, z: number): boolean
	local inside = false
	local j = #P
	for i = 1, #P do
		local a, b = P[i], P[j]
		if (a.z > z) ~= (b.z > z) and x < (b.x - a.x) * (z - a.z) / (b.z - a.z) + a.x then
			inside = not inside
		end
		j = i
	end
	return inside
end
Region.inPolygon = inPolygon

local CITY_IDS = { "rustwood", "maple", "neon", "goldcrest" }

function Region.cityAt(x: number, z: number): string?
	for _, id in CITY_IDS do
		local city = Region.cities[id]
		local dx, dz = x - city.x, z - city.z
		if dx * dx + dz * dz < 900 * 900 and inPolygon(city.border, x, z) then
			return id
		end
	end
	return nil
end

----------------------------------------------------------------------- segment grid

local CELL = 64
type Seg = { road: number, i: number, ax: number, az: number, dx: number, dz: number, len2: number }

local function cellKey(cx: number, cz: number): number
	return cx * 4096 + cz
end

local function addSeg(grid: { [number]: { Seg } }, seg: Seg, reach: number)
	local x0, x1 = math.min(seg.ax, seg.ax + seg.dx) - reach, math.max(seg.ax, seg.ax + seg.dx) + reach
	local z0, z1 = math.min(seg.az, seg.az + seg.dz) - reach, math.max(seg.az, seg.az + seg.dz) + reach
	for cx = math.floor(x0 / CELL), math.floor(x1 / CELL) do
		for cz = math.floor(z0 / CELL), math.floor(z1 / CELL) do
			local key = cellKey(cx, cz)
			local list = grid[key]
			if not list then
				list = {}
				grid[key] = list
			end
			table.insert(list :: { Seg }, seg)
		end
	end
end

local function segOf(road: number, i: number, a: Point, b: Point): Seg
	local dx, dz = b.x - a.x, b.z - a.z
	return { road = road, i = i, ax = a.x, az = a.z, dx = dx, dz = dz, len2 = math.max(dx * dx + dz * dz, 1e-9) }
end

-- How far along the segment (0..1) the closest point is, and how far away it is.
local function closest(seg: Seg, x: number, z: number): (number, number)
	local t = math.clamp(((x - seg.ax) * seg.dx + (z - seg.az) * seg.dz) / seg.len2, 0, 1)
	local ex, ez = x - seg.ax - seg.dx * t, z - seg.az - seg.dz * t
	return t, math.sqrt(ex * ex + ez * ez)
end

local riverGrid: { [number]: { Seg } } = {}
for i = 1, #river - 1 do
	addSeg(riverGrid, segOf(0, i, river[i], river[i + 1]), RIVER_HALF + 70)
end

function Region.isWater(x: number, z: number): boolean
	local list = riverGrid[cellKey(math.floor(x / CELL), math.floor(z / CELL))]
	if list then
		for _, seg in list do
			local _, d = closest(seg, x, z)
			if d < RIVER_HALF then
				return true
			end
		end
	end
	if z > -200 and inPolygon(sea, x, z) then
		return true
	end
	return math.abs(x - 15) < 140 and math.abs(z + 1860) < 120 and inPolygon(lake, x, z)
end

-- Studs to the nearest water edge: negative in the water, capped at 120 on land.
function Region.waterDistance(x: number, z: number): number
	local best = 120
	local list = riverGrid[cellKey(math.floor(x / CELL), math.floor(z / CELL))]
	if list then
		for _, seg in list do
			local _, d = closest(seg, x, z)
			best = math.min(best, d - RIVER_HALF)
		end
	end
	local function polygon(P: { Point })
		local near = 14400 -- squared
		for i = 1, #P - 1 do
			local a, b = P[i], P[i + 1]
			local dx, dz = b.x - a.x, b.z - a.z
			local t = math.clamp(((x - a.x) * dx + (z - a.z) * dz) / math.max(dx * dx + dz * dz, 1e-9), 0, 1)
			local ex, ez = x - a.x - dx * t, z - a.z - dz * t
			near = math.min(near, ex * ex + ez * ez)
		end
		near = math.sqrt(near)
		if inPolygon(P, x, z) then
			best = math.min(best, -near)
		else
			best = math.min(best, near)
		end
	end
	if z > -300 then
		polygon(sea)
	end
	if math.abs(x - 15) < 240 and math.abs(z + 1860) < 220 then
		polygon(lake)
	end
	return best
end

----------------------------------------------------------------------- roads

local roads: { Road } = {}
Region.roads = roads
local cumulative: { [Road]: { number } } = {}
local byId: { [string]: Road } = {}
Region.byId = byId
Region.hub = { x = Data.hub.x, z = Data.hub.z, r = Data.hub.r }

for _, stored in RoadData do
	local line = points(stored.points)
	local sums = table.create(#line, 0)
	for i = 2, #line do
		sums[i] = sums[i - 1] + dist(line[i - 1], line[i])
	end
	local city: string? = if stored.city == "" then nil else stored.city
	local road: Road = { id = stored.id, kind = stored.kind :: any, half = stored.half, city = city, points = line, length = sums[#line] }
	table.insert(roads, road)
	cumulative[road] = sums
	byId[road.id] = road
end

local roadGrid: { [number]: { Seg } } = {}
for r, road in roads do
	for i = 1, #road.points - 1 do
		addSeg(roadGrid, segOf(r, i, road.points[i], road.points[i + 1]), 0)
	end
end

-- The road nearest to a point: the road, how far along it, and how far from its middle.
function Region.nearestRoad(x: number, z: number, maxDistance: number): (Road?, number, number)
	local best, bestSeg, bestT = maxDistance, nil :: Seg?, 0
	local cx, cz = math.floor(x / CELL), math.floor(z / CELL)
	local rings = math.ceil(math.min(maxDistance, 6000) / CELL) + 1
	for ring = 0, rings do
		-- anything in this ring of cells is at least (ring - 1) cells away
		if (ring - 1) * CELL > best then
			break
		end
		for gx = cx - ring, cx + ring do
			local step = if gx == cx - ring or gx == cx + ring then 1 else math.max(1, 2 * ring)
			for gz = cz - ring, cz + ring, step do
				local list = roadGrid[cellKey(gx, gz)]
				if list then
					for _, seg in list do
						local t, d = closest(seg, x, z)
						if d <= best then
							best, bestSeg, bestT = d, seg, t
						end
					end
				end
			end
		end
	end
	if not bestSeg then
		return nil, 0, math.huge
	end
	local road = roads[bestSeg.road]
	local sums = cumulative[road]
	return road, sums[bestSeg.i] + (sums[bestSeg.i + 1] - sums[bestSeg.i]) * bestT, best
end

-- Point and direction at distance s along a road. Closed roads wrap, others stop at their ends.
function Region.at(road: Road, s: number): (number, number, number, number)
	local P, sums = road.points, cumulative[road]
	local first, last = P[1], P[#P]
	if first.x == last.x and first.z == last.z then
		s %= road.length
	else
		s = math.clamp(s, 0, road.length)
	end
	local lo, hi = 1, #P - 1
	while lo < hi do
		local mid = (lo + hi + 1) // 2
		if sums[mid] <= s then
			lo = mid
		else
			hi = mid - 1
		end
	end
	local a, b = P[lo], P[lo + 1]
	local len = math.max(sums[lo + 1] - sums[lo], 1e-9)
	local t = (s - sums[lo]) / len
	return a.x + (b.x - a.x) * t, a.z + (b.z - a.z) * t, (b.x - a.x) / len, (b.z - a.z) / len
end

-- Distance along the road of each of its points (read only).
function Region.distances(road: Road): { number }
	return cumulative[road]
end

----------------------------------------------------------------------- bridges

-- A road is on a bridge wherever water (or its bank) reaches under its full width.
local bridges: { { road: string, from: number, to: number } } = {}
Region.bridges = bridges
for _, b in Unpack.rows(Data.bridges) do
	table.insert(bridges, { road = b[1], from = tonumber(b[2]) :: number, to = tonumber(b[3]) :: number })
end

return Region
