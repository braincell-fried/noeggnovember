--!strict
-- THE MAP: roads, river, lake, sea, city borders and hills, in MAP studs (as on docs/maps).
-- World studs are X = map x - 760, Z = map y - 2900. Edit the numbers, then run build.sh.
-- Becomes src/shared/RegionData.luau and RoadData.luau.

local Pack = require("./Pack")

type Point = { x: number, z: number }
type Road = { id: string, kind: string, half: number, city: string, points: { Point } }

local OX, OZ = 760, 2900

local function pt(mx: number, my: number): Point
	return { x = mx - OX, z = my - OZ }
end

-- A flat list of map numbers {x1, y1, x2, y2, ...} as world points.
local function pts(list: { number }): { Point }
	local out: { Point } = {}
	for i = 1, #list, 2 do
		table.insert(out, pt(list[i], list[i + 1]))
	end
	return out
end

local function dist(a: Point, b: Point): number
	local dx, dz = a.x - b.x, a.z - b.z
	return math.sqrt(dx * dx + dz * dz)
end

-- Smooth curve through the points (Catmull-Rom), n samples between two points.
local function spline(P: { Point }, closed: boolean, n: number): { Point }
	local count = #P
	local function get(i: number): Point
		if closed then
			return P[(i - 1) % count + 1]
		elseif i < 1 then
			return { x = 2 * P[1].x - P[2].x, z = 2 * P[1].z - P[2].z }
		elseif i > count then
			return { x = 2 * P[count].x - P[count - 1].x, z = 2 * P[count].z - P[count - 1].z }
		end
		return P[i]
	end
	local out: { Point } = {}
	for i = 1, if closed then count else count - 1 do
		local a, b, c, e = get(i - 1), get(i), get(i + 1), get(i + 2)
		for k = 0, n - 1 do
			local t = k / n
			local t2, t3 = t * t, t * t * t
			table.insert(out, {
				x = 0.5 * (2 * b.x + (c.x - a.x) * t + (2 * a.x - 5 * b.x + 4 * c.x - e.x) * t2 + (3 * b.x - a.x - 3 * c.x + e.x) * t3),
				z = 0.5 * (2 * b.z + (c.z - a.z) * t + (2 * a.z - 5 * b.z + 4 * c.z - e.z) * t2 + (3 * b.z - a.z - 3 * c.z + e.z) * t3),
			})
		end
	end
	table.insert(out, if closed then table.clone(out[1]) else table.clone(P[count]))
	return out
end

local function length(L: { Point }): number
	local total = 0
	for i = 2, #L do
		total += dist(L[i - 1], L[i])
	end
	return total
end

-- The same line with evenly spaced points, about `step` apart.
local function resample(L: { Point }, step: number): { Point }
	local total = length(L)
	local n = math.max(1, math.floor(total / step + 0.5))
	local out: { Point } = { table.clone(L[1]) }
	local i, before = 2, 0
	for k = 1, n - 1 do
		local want = total * k / n
		while i < #L and before + dist(L[i - 1], L[i]) < want do
			before += dist(L[i - 1], L[i])
			i += 1
		end
		local a, b = L[i - 1], L[i]
		local len = dist(a, b)
		local t = if len > 0 then (want - before) / len else 0
		table.insert(out, { x = a.x + (b.x - a.x) * t, z = a.z + (b.z - a.z) * t })
	end
	table.insert(out, table.clone(L[#L]))
	return out
end

-- Irons out bends that are tighter than `radius`. The two ends stay where they are.
local function relax(L: { Point }, radius: number, closed: boolean)
	local n = if closed then #L - 1 else #L
	local span = 2
	local function at(i: number): Point?
		if closed then
			return L[(i - 1) % n + 1]
		end
		return L[i]
	end
	local minSin = 5 / radius -- half the 10 stud chord over the radius
	for _ = 1, 4000 do
		local bad: { number } = {}
		for i = 1, n do
			local a, b, c = at(i - span), L[i], at(i + span)
			if a and c then
				local ux, uz, vx, vz = b.x - a.x, b.z - a.z, c.x - b.x, c.z - b.z
				local lu, lv = math.sqrt(ux * ux + uz * uz), math.sqrt(vx * vx + vz * vz)
				local turn = math.abs(math.atan2(ux * vz - uz * vx, ux * vx + uz * vz))
				if turn > (lu + lv) / 2 * minSin / 5 then
					table.insert(bad, i)
				end
			end
		end
		if #bad == 0 then
			return
		end
		for _, i in bad do
			for j = i - 3, i + 3 do
				local a, c = at(j - 1), at(j + 1)
				local b = at(j)
				if a and b and c and (closed or (j > 1 and j < n)) then
					b.x += ((a.x + c.x) / 2 - b.x) * 0.5
					b.z += ((a.z + c.z) / 2 - b.z) * 0.5
				end
			end
		end
		if closed then
			L[n + 1] = table.clone(L[1])
		end
	end
end

----------------------------------------------------------------------- water

local RIVER_HALF = 56
local river = resample(spline(pts({
	2060, -60, 2000, 200, 2150, 460, 2080, 760, 2300, 1000, 2280, 1260, 2020, 1420, 1700, 1360, 1500, 1560, 1640, 1820,
	1500, 2060, 1160, 2100, 1010, 2290, 1140, 2540, 1090, 2800, 1210, 3030, 1460, 3040, 1600, 2780, 1840, 2700, 2060, 2860,
	2300, 2900, 2500, 3120, 2480, 3420, 2560, 3700, 2560, 3960,
}), false, 20), 10)

local function blob(x: number, y: number, rx: number, ry: number, s: number): { Point }
	local raw: { number } = {}
	for t = 0, 11 do
		local a = t / 12 * 6.283
		table.insert(raw, x + rx * math.cos(a) * (1 + 0.13 * math.sin(t * 2.1 + s)))
		table.insert(raw, y + ry * math.sin(a) * (1 + 0.12 * math.cos(t * 1.7 + s)))
	end
	return resample(spline(pts(raw), true, 8), 16)
end

local lake = blob(738, 1062, 80, 66, 0)
local sea = resample(spline(pts({
	1640, 4500, 1720, 4170, 2040, 3985, 2420, 3880, 2830, 3905, 3220, 3710, 3490, 3360, 3590, 3060, 3900, 2950, 3900, 4600,
}), true, 12), 24)

-- The sandy shore around the sea.
local beach = resample(spline(pts({
	1560, 4500, 1640, 4080, 2000, 3900, 2400, 3800, 2800, 3830, 3150, 3640, 3420, 3300, 3500, 3000, 3800, 2850, 3900, 4600,
}), true, 12), 24)

-- Middle of each city (world studs) and its border (map studs).
local cities = {
	rustwood = { x = 0, z = 0, border = blob(760, 2900, 640, 600, 3) },
	maple = { x = 10, z = -2000, border = blob(770, 900, 640, 590, 1) },
	neon = { x = 1940, z = 150, border = blob(2700, 3050, 690, 640, 4) },
	goldcrest = { x = 2070, z = -1960, border = blob(2830, 940, 640, 600, 2) },
}

local function hill(mx: number, my: number, r: number, h: number)
	return { x = mx - OX, z = my - OZ, r = r * 1.15, h = h }
end

-- Smooth round hills (map circle, height).
local hills = {
	hill(360, 680, 240, 40), hill(760, 480, 200, 30), hill(1180, 760, 220, 44), hill(420, 1200, 220, 36),
	hill(1750, 560, 260, 60), -- the woods
	hill(2600, 760, 300, 52), hill(3150, 560, 240, 58),
}

----------------------------------------------------------------------- roads

local function closest(p: Point, a: Point, b: Point): (number, number)
	local dx, dz = b.x - a.x, b.z - a.z
	local t = math.clamp(((p.x - a.x) * dx + (p.z - a.z) * dz) / math.max(dx * dx + dz * dz, 1e-9), 0, 1)
	local ex, ez = p.x - a.x - dx * t, p.z - a.z - dz * t
	return t, math.sqrt(ex * ex + ez * ez)
end

local roads: { Road } = {}

-- The nearest point of the roads built so far: distance, x, z.
local function snapPoint(p: Point, reach: number): Point?
	local best, found = reach, nil :: Point?
	for _, road in roads do
		for i = 1, #road.points - 1 do
			local a, b = road.points[i], road.points[i + 1]
			local t, d = closest(p, a, b)
			if d < best then
				best, found = d, { x = a.x + (b.x - a.x) * t, z = a.z + (b.z - a.z) * t }
			end
		end
	end
	return found
end

-- Builds one road from its drawn points. An end that is close to an older road is joined to it.
local function add(id: string, kind: "ring" | "main" | "street", half: number, city: string?, P: { Point }, closed: boolean?)
	local shut = closed == true
	if not shut then
		for _, i in { 1, #P } do
			local hit = snapPoint(P[i], if kind == "street" then 75 else 90)
			if hit then
				P[i] = hit
			end
		end
	end
	local line = resample(spline(P, shut, 20), 5)
	relax(line, if kind == "street" then 24 else 48, shut)
	line = resample(line, 10)
	table.insert(roads, { id = id, kind = kind, half = half, city = city or "", points = line })
end

add("ring", "ring", 23, nil, pts({
	330, 190, 1000, 130, 1700, 200, 2400, 150, 3100, 190, 3440, 600, 3400, 1300, 3440, 2000, 3330, 2480, 3010, 2300, 2600, 2420,
	2250, 2380, 1900, 2420, 1500, 2520, 1340, 2950, 1180, 3500, 700, 3640, 220, 3480, 120, 2700, 200, 2000, 120, 1300, 130, 600,
}), true)

-- The central roundabout: the four main roads end on it.
local HUB = pt(1870, 1650)
local HUB_R = 52
local hub = { x = HUB.x, z = HUB.z, r = HUB_R }
local circle: { Point } = {}
for i = 0, 23 do
	local a = i / 24 * 2 * math.pi
	table.insert(circle, { x = HUB.x + HUB_R * math.cos(a), z = HUB.z + HUB_R * math.sin(a) })
end
add("roundabout", "main", 15, nil, circle, true)

local function main(id: string, list: { number })
	add(id, "main", 17, nil, pts(list))
end
-- The four big junctions come first so that the others can join them.
main("hub_maple", { 760, 880, 1000, 1180, 1220, 1480, 1560, 1700, 1822, 1656 })
main("hub_goldcrest", { 1918, 1636, 2150, 1560, 2460, 1480, 2700, 1240, 2830, 980 })
main("hub_rustwood", { 1836, 1686, 1700, 1950, 1330, 2250, 1060, 2430, 850, 2720 })
main("hub_neon", { 1906, 1685, 2060, 1960, 2300, 2220, 2520, 2560, 2700, 2900 })
main("maple_west", { 760, 880, 500, 1000, 260, 1100, 130, 1200 })
main("maple_north", { 760, 880, 740, 560, 820, 300, 760, 150 })
main("goldcrest_east", { 2830, 980, 3100, 1000, 3410, 1120 })
main("goldcrest_north", { 2830, 980, 2820, 620, 2740, 360, 2760, 160 })
main("rustwood_west", { 850, 2720, 560, 2700, 300, 2640, 120, 2700 })
main("rustwood_south", { 850, 2720, 760, 3060, 800, 3380, 820, 3630 })
main("neon_rustwood", { 2700, 2900, 2300, 3060, 1900, 3180, 1560, 3260, 1240, 3330 })

local function streets(city: string, half: number, list: { { number } }, ox: number, oy: number, s: number)
	for i, numbers in list do
		local P: { Point } = {}
		for k = 1, #numbers, 2 do
			table.insert(P, pt(ox + numbers[k] * s, oy + numbers[k + 1] * s))
		end
		add(city .. "_" .. i, "street", half, city, P)
	end
end

streets("maple", 10, {
	{ 230, 470, 330, 400, 500, 380, 690, 400, 800, 330, 860, 200, 920, 300, 1000, 450, 960, 620 },
	{ 230, 470, 180, 380, 230, 300, 160, 220, 60, 240, -20, 250, -91, 238 },
	{ 330, 400, 340, 300, 430, 260, 440, 180, 560, 170, 600, 260, 500, 380 },
	{ 690, 400, 760, 440, 760, 560, 840, 640, 960, 620 },
	{ 230, 470, 290, 560, 250, 660, 130, 700, 90, 800, 180, 880, 260, 870, 300, 790 },
	{ 840, 640, 800, 760, 690, 800, 520, 790, 400, 820, 300, 790, 250, 660 },
}, 230, 340, 1.1)

streets("rustwood", 10, {
	{ 40, 470, 330, 430, 520, 470, 700, 430, 960, 470, 900, 590, 760, 660 },
	{ 330, 430, 360, 330, 300, 240, 380, 180, 520, 200, 560, 300, 520, 470 },
	{ 560, 300, 680, 280, 720, 200, 840, 190, 900, 280, 860, 380, 700, 430 },
	{ 520, 470, 560, 560, 520, 640, 620, 690, 760, 660, 800, 560, 700, 430 },
	{ 20, 950, 150, 940, 330, 900, 480, 850, 600, 790, 690, 690 },
}, 130, 2500, 0.93)

streets("goldcrest", 10, {
	{ 360, 560, 250, 590, 170, 540, 260, 500, 330, 440, 200, 430, 90, 470, 60, 380, 190, 350, 320, 350, 350, 270, 220, 250, 110, 260, 100, 170, 230, 150, 340, 130, 440, 150 },
	{ 360, 560, 470, 480, 590, 440, 720, 440, 860, 420 },
	{ 470, 480, 540, 390, 520, 310, 560, 230, 640, 200, 690, 270, 640, 350, 540, 390 },
	{ 720, 440, 760, 560, 860, 620, 1000, 600 },
	{ 860, 420, 870, 520, 860, 620, 880, 780 },
	{ 760, 560, 750, 700, 780, 820, 880, 780 },
}, 2380, 420, 1)

-- Neon Bay: a loose grid. The second north-south street would run along the river, so it is a short stub.
-- Map y of east-west street i where it passes map x (close enough to end the other streets on it).
local function ewY(i: number, x: number): number
	local mid = 2600 + i * 160
	if x < 2700 then
		return mid + 17 * math.clamp((2700 - x) / 370, 0, 1)
	end
	return mid + (2562 + i * 150 - mid) * math.clamp((x - 2700) / (465 + 4 * i), 0, 1)
end
for i = 0, 5 do
	local x = 2330 + i * 165
	local list = if i == 0
		then { x, ewY(0, x), x + 15, 3060, x + 25, 3500, 2374, 3712 } -- runs on to the coast road
		elseif i == 1 then { x, ewY(0, x), x + 5, ewY(1, x + 5) }
		else { x, ewY(0, x), x + 15, 3060, x + 20, ewY(5, x + 20) }
	add("neon_ns" .. (i + 1), "street", 12, "neon", pts(list))
end
for i = 0, 5 do
	local y = 2620 + i * 160
	add("neon_ew" .. (i + 1), "street", 12, "neon", pts({ 2334 + i, y - 3, 2700, y - 20, 3165 + i * 4, 2562 + i * 150 }))
end
add("coast", "street", 12, nil, pts({
	1130, 3560, 1420, 3800, 1760, 3860, 2100, 3790, 2450, 3690, 2820, 3720, 3120, 3530, 3330, 3200, 3320, 3000, 3190, 2860,
}))

----------------------------------------------------------------------- packed

local packedCities: { [string]: { x: number, z: number, border: string } } = {}
for id, city in cities do
	packedCities[id] = { x = city.x, z = city.z, border = Pack.points(city.border) }
end
local hillRows: { string } = {}
for _, h in hills do
	table.insert(hillRows, Pack.row(h.x, h.z, h.r, h.h))
end
local packedRoads: { { id: string, kind: string, half: number, city: string, points: string } } = {}
for _, road in roads do
	table.insert(packedRoads, { id = road.id, kind = road.kind, half = road.half, city = road.city, points = Pack.points(road.points) })
end

return {
	riverHalf = RIVER_HALF,
	river = Pack.points(river),
	lake = Pack.points(lake),
	sea = Pack.points(sea),
	beach = Pack.points(beach),
	cities = packedCities,
	hills = table.concat(hillRows, "\n"),
	hub = hub,
	roads = packedRoads,
	bridges = "", -- found by MapGround (it needs the roads and the water)
}
