--!strict
-- Where passing traffic and passers-by go on the region's curved roads, how many there are,
-- how a car brakes, where fish swim and which city's light you are in.
-- Numbers and tables only (no engine calls), so it can be tested outside Studio.

local Region = require("./Region")
local RegionGround = require("./RegionGround")

export type Junction = {
	s: number, -- where on this road
	other: Region.Road,
	otherS: number, -- where on the other one
}

export type RoutePoint = { x: number, y: number, z: number, d: number, road: Region.Road }

-- A car's way ahead: a line of points in its lane, made longer as it drives.
export type Route = {
	points: { RoutePoint },
	road: Region.Road, -- the road at the far end of the line
	s: number,
	dir: number, -- 1 = towards growing s, -1 = back
	done: boolean, -- the road ran out: nothing more will be added
	roll: () -> number,
}

export type Spot = { road: Region.Road, s: number }
export type Point3 = { x: number, y: number, z: number }
export type FishLoop = { x: number, z: number, radius: number, water: "river" | "lake" | "sea" }

type Town = {
	busy: number, -- 0 to 1: how much is going on by day
	night: number, -- what is left of that after dark
	speed: number, -- cruising speed of cars in its streets, studs per second
	kinds: { string }, -- car kinds (see CarShapes), repeated ones are more common
}

local TOWNS: { [string]: Town } = {
	rustwood = { busy = 0.55, night = 0.5, speed = 14, kinds = { "pickup", "classic", "hatchback" } },
	maple = { busy = 0.7, night = 0.4, speed = 17, kinds = { "sedan", "suv", "hatchback", "pickup" } },
	neon = { busy = 1, night = 0.8, speed = 22, kinds = { "sports", "hatchback", "suv", "sedan", "sports" } },
	goldcrest = { busy = 0.6, night = 0.6, speed = 12, kinds = { "limousine", "classic", "limousine", "sedan", "sports" } },
	-- the roads between the cities
	country = { busy = 0.6, night = 0.5, speed = 18, kinds = { "pickup", "sedan", "suv", "hatchback", "classic" } },
}

local STOP_AT = 6 -- a braking car aims to stop this far before what is ahead
local NEVER_NEARER = 5 -- and never drives closer than this
local BRAKE = 22 -- studs per second, per second
local PULL_AWAY = 9
local CRUISE = 18
local MAIN_SPEED, RING_SPEED = 25, 30

local STEP = 4 -- studs between route points
local TURN_CHANCE = 0.35 -- at a crossing where the car could also drive on
local WALK_IN, WALK_OUT = 0.95, 3.15 -- the two walking lines, studs outside the carriageway
local CURB = 0.2 -- pavement above the road

for _, town in TOWNS do
	table.freeze(town.kinds)
	table.freeze(town)
end
table.freeze(TOWNS)

local NO_KINDS: { string } = {}
table.freeze(NO_KINDS :: any)

local TownRoutes = {}
TownRoutes.WALK_NEAR = WALK_IN
TownRoutes.WALK_FAR = WALK_OUT

local function closed(road: Region.Road): boolean
	local a, b = road.points[1], road.points[#road.points]
	return a.x == b.x and a.z == b.z
end
TownRoutes.closed = closed

-- How far right of the middle cars drive (towards where they are going).
function TownRoutes.offset(road: Region.Road): number
	if road.id == "roundabout" then
		return 2
	end
	return road.half / 2
end

-- The only way a road may be driven, or nil for both. The roundabout goes round one way.
function TownRoutes.oneWay(road: Region.Road): number?
	return if road.id == "roundabout" then -1 else nil
end

----------------------------------------------------------------------- the roads near a point

local CELL = 64
type Segment = { road: Region.Road, s: number, ax: number, az: number, dx: number, dz: number, len: number }
local segments: { [number]: { Segment } } = {}

for _, road in Region.roads do
	local sums = Region.distances(road)
	local reach = road.half + 8
	for i = 1, #road.points - 1 do
		local a, b = road.points[i], road.points[i + 1]
		local segment: Segment = {
			road = road, s = sums[i], ax = a.x, az = a.z, dx = b.x - a.x, dz = b.z - a.z,
			len = math.max(sums[i + 1] - sums[i], 1e-6),
		}
		for cx = math.floor((math.min(a.x, b.x) - reach) / CELL), math.floor((math.max(a.x, b.x) + reach) / CELL) do
			for cz = math.floor((math.min(a.z, b.z) - reach) / CELL), math.floor((math.max(a.z, b.z) + reach) / CELL) do
				local key = cx * 4096 + cz
				local list: { Segment } = segments[key] or {}
				table.insert(list, segment)
				segments[key] = list
			end
		end
	end
end

-- Is this point on the asphalt of any road but `skip`, at least `inside` studs from its edge?
function TownRoutes.onRoad(x: number, z: number, skip: Region.Road?, inside: number?): boolean
	local list = segments[math.floor(x / CELL) * 4096 + math.floor(z / CELL)]
	for _, seg in list or {} do
		if seg.road ~= skip then
			local t = math.clamp(((x - seg.ax) * seg.dx + (z - seg.az) * seg.dz) / (seg.len * seg.len), 0, 1)
			local ex, ez = x - seg.ax - seg.dx * t, z - seg.az - seg.dz * t
			if ex * ex + ez * ez < (seg.road.half - (inside or 0)) ^ 2 then
				return true
			end
		end
	end
	return false
end

----------------------------------------------------------------------- junctions

local joins: { [Region.Road]: { Junction } }? = nil

-- Every place where one road ends on another, or two of them cross.
local function findJunctions(): { [Region.Road]: { Junction } }
	local made: { [Region.Road]: { Junction } } = {}
	for _, road in Region.roads do
		made[road] = {}
	end
	local function add(road: Region.Road, s: number, other: Region.Road, otherS: number)
		for _, j in made[road] do
			if j.other == other and math.abs(j.s - s) < 30 then
				return
			end
		end
		table.insert(made[road], { s = s, other = other, otherS = otherS })
	end
	-- ends first, so they keep their exact place
	for _, road in Region.roads do
		if closed(road) then
			continue
		end
		for _, at in { { road.points[1], 0 }, { road.points[#road.points], road.length } } do
			local p, s = (at[1] :: any) :: Region.Point, (at[2] :: any) :: number
			-- the nearest point within 9 studs on each other road here
			local best: { [Region.Road]: number }, bestS: { [Region.Road]: number } = {}, {}
			for _, seg in segments[math.floor(p.x / CELL) * 4096 + math.floor(p.z / CELL)] or {} do
				if seg.road ~= road then
					local t = math.clamp(((p.x - seg.ax) * seg.dx + (p.z - seg.az) * seg.dz) / (seg.len * seg.len), 0, 1)
					local d = math.sqrt((p.x - seg.ax - seg.dx * t) ^ 2 + (p.z - seg.az - seg.dz * t) ^ 2)
					if d < (best[seg.road] or 9) then
						best[seg.road], bestS[seg.road] = d, seg.s + seg.len * t
					end
				end
			end
			for _, other in Region.roads do
				if bestS[other] then
					add(road, s, other, bestS[other])
					add(other, bestS[other], road, s)
				end
			end
		end
	end
	-- crossings in the middle
	for _, road in Region.roads do
		local sums = Region.distances(road)
		for i = 1, #road.points - 1 do
			local a, b = road.points[i], road.points[i + 1]
			local cx, cz = math.floor((a.x + b.x) / 2 / CELL), math.floor((a.z + b.z) / 2 / CELL)
			for _, seg in segments[cx * 4096 + cz] or {} do
				if seg.road ~= road then
					local ux, uz = b.x - a.x, b.z - a.z
					local cross = ux * seg.dz - uz * seg.dx
					if math.abs(cross) > 1e-6 then
						local t = ((seg.ax - a.x) * seg.dz - (seg.az - a.z) * seg.dx) / cross
						local v = ((seg.ax - a.x) * uz - (seg.az - a.z) * ux) / cross
						if t >= 0 and t <= 1 and v >= 0 and v <= 1 then
							local s = sums[i] + (sums[i + 1] - sums[i]) * t
							add(road, s, seg.road, seg.s + seg.len * v)
							add(seg.road, seg.s + seg.len * v, road, s)
						end
					end
				end
			end
		end
	end
	return made
end

function TownRoutes.junctions(road: Region.Road): { Junction }
	local made = joins or findJunctions()
	joins = made
	return made[road]
end

----------------------------------------------------------------------- routes

-- The middle of the lane at s, driving towards `dir`, and that direction.
local function lanePoint(road: Region.Road, s: number, dir: number): (number, number, number, number)
	local x, z, dx, dz = Region.at(road, if closed(road) then s else math.clamp(s, 0, road.length - 1e-6))
	local tx, tz = dx * dir, dz * dir
	local off = TownRoutes.offset(road)
	return x - tz * off, z + tx * off, tx, tz
end

local function roadY(road: Region.Road, s: number): number
	return RegionGround.roadHeight(road, if closed(road) then s else math.clamp(s, 0, road.length - 1e-6))
end

local function push(route: Route, x: number, y: number, z: number, road: Region.Road)
	local last = route.points[#route.points]
	local gap = math.sqrt((x - last.x) ^ 2 + (z - last.z) ^ 2)
	if gap > 0.3 then
		table.insert(route.points, { x = x, y = y, z = z, d = last.d + gap, road = road })
	end
end

-- Studs still to drive on this road before it ends (huge on a closed one).
local function left(road: Region.Road, s: number, dir: number): number
	if closed(road) then
		return math.huge
	end
	return if dir > 0 then road.length - s else s
end

-- A rounded corner from where the route is (`from` studs further along its road) onto another road.
-- Returns false if that turn would be too sharp or the other road is too short that way.
local function turn(route: Route, junction: Junction, dir: number, from: number): boolean
	local road, other = route.road, junction.other
	local out = math.max(road.half + 10, TownRoutes.offset(road) + 12)
	local newS = junction.otherS + dir * out
	if not closed(other) and (newS < 6 or newS > other.length - 6) then
		return false
	end
	local startS = route.s + route.dir * from
	local ax, az, ux, uz = lanePoint(road, startS, route.dir)
	local cx, cz, vx, vz = lanePoint(other, newS, dir)
	if ux * vx + uz * vz < -0.45 then
		return false -- that would be a U-turn
	end
	-- the corner point: where the two lanes would meet
	local mx, mz = (ax + cx) / 2, (az + cz) / 2
	local cross = ux * vz - uz * vx
	local span = math.sqrt((cx - ax) ^ 2 + (cz - az) ^ 2)
	if math.abs(cross) > 0.3 then
		local t = ((cx - ax) * vz - (cz - az) * vx) / cross
		local back = ((cx - ax) * uz - (cz - az) * ux) / cross
		if t > 0 and t < 1.6 * span and back > 0 and back < 1.6 * span then
			mx, mz = ax + ux * t, az + uz * t
		end
	end
	local ay, cy = roadY(road, startS), roadY(other, newS)
	local pieces = math.max(3, math.ceil(span / 3))
	-- check the corner is smooth before adding it
	local px, pz, hx, hz = ax, az, ux, uz
	local made: { { number } } = {}
	for k = 1, pieces + 1 do
		local t = math.min(k / pieces, 1)
		local x = (1 - t) ^ 2 * ax + 2 * (1 - t) * t * mx + t * t * cx
		local z = (1 - t) ^ 2 * az + 2 * (1 - t) * t * mz + t * t * cz
		if k > pieces then
			x, z = cx + vx * 2, cz + vz * 2
		end
		local sx, sz = x - px, z - pz
		local length = math.sqrt(sx * sx + sz * sz)
		if length > 0.3 then
			sx, sz = sx / length, sz / length
			if sx * hx + sz * hz < 0.72 or length > 6.5 or not TownRoutes.onRoad(x, z, nil, 0.7) then
				return false
			end
			px, pz, hx, hz = x, z, sx, sz
		end
		if k <= pieces then
			table.insert(made, { x, ay + (cy - ay) * t, z })
		end
	end
	if from > 0.3 then
		push(route, ax, ay, az, road)
	end
	for _, p in made do
		push(route, p[1], p[2], p[3], other)
	end
	route.road, route.s, route.dir = other, newS, dir
	return true
end

-- One step further: straight on, or round a corner at a crossing.
local function step(route: Route)
	local road, s, dir = route.road, route.s, route.dir
	local remaining = left(road, s, dir)
	local choices: { { junction: Junction, dir: number, from: number } } = {}
	local forced = false
	local enter = math.max(road.half + 10, TownRoutes.offset(road) + 12)
	for _, junction in TownRoutes.junctions(road) do
		local ahead = (junction.s - s) * dir
		if closed(road) then
			ahead %= road.length
		end
		local other = junction.other
		local out = math.max(other.half, road.half) + 8
		local atEnd = not closed(road) and left(road, junction.s, dir) < 30
		-- start turning this far before the crossing
		if ahead <= out and (ahead > out - STEP or atEnd) and ahead > -12 then
			local only = TownRoutes.oneWay(other)
			for _, way in { 1, -1 } do
				if only == nil or way == only then
					table.insert(choices, { junction = junction, dir = way, from = math.clamp(ahead - enter * 0.8, 0, STEP) })
				end
			end
			forced = forced or atEnd
		end
	end
	if #choices > 0 and (forced or route.roll() < TURN_CHANCE) then
		local first = math.floor(route.roll() * #choices)
		for k = 1, #choices do
			local choice = choices[(first + k) % #choices + 1]
			if turn(route, choice.junction, choice.dir, choice.from) then
				return
			end
		end
	end
	if remaining <= 0.5 then
		route.done = true
		return
	end
	local ds = math.min(STEP, remaining)
	route.s = s + dir * ds
	local x, z = lanePoint(road, route.s, dir)
	push(route, x, roadY(road, route.s), z, road)
end

function TownRoutes.route(road: Region.Road, s: number, dir: number, roll: () -> number): Route
	local way = TownRoutes.oneWay(road) or dir
	local x, z = lanePoint(road, s, way)
	return {
		points = { { x = x, y = roadY(road, s), z = z, d = 0, road = road } },
		road = road,
		s = s,
		dir = way,
		done = false,
		roll = roll,
	}
end

-- Makes the route reach at least `distance` studs from its start, if the roads do.
function TownRoutes.extend(route: Route, distance: number)
	local tries = 0
	while not route.done and route.points[#route.points].d < distance and tries < 2000 do
		tries += 1
		step(route)
	end
end

-- The point `distance` studs along the route (stopping at its two ends).
function TownRoutes.at(route: Route, distance: number): (number, number, number)
	local P = route.points
	local lo, hi = 1, #P
	while lo < hi do
		local mid = (lo + hi + 1) // 2
		if P[mid].d <= distance then
			lo = mid
		else
			hi = mid - 1
		end
	end
	local a, b = P[lo], P[lo + 1]
	if not b then
		return a.x, a.y, a.z
	end
	local t = math.clamp((distance - a.d) / math.max(b.d - a.d, 1e-9), 0, 1)
	return a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t
end

-- Forgets the part of the route before `distance`.
function TownRoutes.trim(route: Route, distance: number)
	local P = route.points
	local drop = 0
	while drop + 2 < #P and P[drop + 2].d <= distance do
		drop += 1
	end
	if drop > 0 then
		table.move(P, drop + 1, #P, 1)
		for i = #P, #P - drop + 1, -1 do
			P[i] = nil
		end
	end
end

----------------------------------------------------------------------- places on the roads

local SPOT_STEP, SPOT_CELL = 24, 128
local spotGrid: { [number]: { { road: Region.Road, s: number, x: number, z: number } } }? = nil

-- Spots on the middle of the roads between `least` and `most` studs from a point.
function TownRoutes.spots(x: number, z: number, least: number, most: number): { Spot }
	local grid = spotGrid
	if not grid then
		local made: { [number]: { { road: Region.Road, s: number, x: number, z: number } } } = {}
		for _, road in Region.roads do
			-- keep clear of the two ends, where there is no room to drive
			local margin = if closed(road) then 0 else 36
			for s = margin, road.length - margin, SPOT_STEP do
				local px, pz = Region.at(road, s)
				local key = math.floor(px / SPOT_CELL) * 4096 + math.floor(pz / SPOT_CELL)
				local list = made[key] or {}
				table.insert(list, { road = road, s = s, x = px, z = pz })
				made[key] = list
			end
		end
		grid, spotGrid = made, made
	end
	local found: { Spot } = {}
	for cx = math.floor((x - most) / SPOT_CELL), math.floor((x + most) / SPOT_CELL) do
		for cz = math.floor((z - most) / SPOT_CELL), math.floor((z + most) / SPOT_CELL) do
			for _, spot in (grid :: any)[cx * 4096 + cz] or {} do
				local d2 = (spot.x - x) ^ 2 + (spot.z - z) ^ 2
				if d2 >= least * least and d2 <= most * most then
					table.insert(found, spot)
				end
			end
		end
	end
	return found
end

----------------------------------------------------------------------- pavements

-- Where somebody walking beside the road is: `side` 1 is right of growing s, -1 left, `out`
-- studs outside the carriageway. Returns the feet and the road's direction.
function TownRoutes.walkPoint(road: Region.Road, s: number, side: number, out: number): (number, number, number, number, number)
	local x, z, dx, dz = Region.at(road, s)
	local off = side * (road.half + out)
	return x - dz * off, roadY(road, s) + CURB, z + dx * off, dx, dz
end

-- Is there a free pavement to walk on here? Only streets and city roads have one, and other
-- roads' asphalt interrupts it.
function TownRoutes.walkable(road: Region.Road, s: number, side: number, out: number): boolean
	if road.id == "roundabout" or (not closed(road) and (s < 1 or s > road.length - 1)) then
		return false
	end
	local x, z, dx, dz = Region.at(road, s)
	-- the same rule as RoadBuilder: streets and city roads are paved
	if road.kind ~= "street" and Region.cityAt(x, z) == nil then
		return false
	end
	local off = side * (road.half + out)
	local px, pz = x - dz * off, z + dx * off
	for _, at in { { 0, 0 }, { 0.8, 0 }, { -0.8, 0 }, { 0, 0.8 }, { 0, -0.8 } } do
		if TownRoutes.onRoad(px + at[1], pz + at[2], road) then
			return false
		end
	end
	return true
end

----------------------------------------------------------------------- water

local fishLoops: { FishLoop }? = nil

-- Circles where fish may swim: along the river, round the lake and off the beach.
function TownRoutes.fishLoops(): { FishLoop }
	local made = fishLoops
	if made then
		return made
	end
	local list: { FishLoop } = {}
	local function try(x: number, z: number, radius: number, water: "river" | "lake" | "sea")
		local b = Region.bounds
		if x < b.minX or x > b.maxX or z < b.minZ or z > b.maxZ then
			return
		end
		if Region.waterDistance(x, z) > -(radius + 6) then
			return
		end
		table.insert(list, { x = x, z = z, radius = radius, water = water })
	end
	local river = Region.water.river
	for i = 4, #river, 7 do
		try(river[i].x, river[i].z, 10 + (i % 3) * 5, "river")
	end
	-- the middle of the lake
	local lx, lz = 0, 0
	for _, p in Region.water.lake do
		lx += p.x
		lz += p.z
	end
	lx, lz = lx / #Region.water.lake, lz / #Region.water.lake
	for i = 0, 3 do
		local a = i * math.pi / 2
		try(lx + math.cos(a) * 28, lz + math.sin(a) * 28, 10 + i * 2, "lake")
	end
	-- a band of sea off the beach
	local sea = Region.water.sea
	for i = 1, #sea - 1 do
		local a, b = sea[i], sea[i + 1]
		local dx, dz = b.x - a.x, b.z - a.z
		local length = math.max(math.sqrt(dx * dx + dz * dz), 1e-9)
		for _, side in { 1, -1 } do
			local x, z = a.x - dz / length * 34 * side, a.z + dx / length * 34 * side
			if Region.inPolygon(sea, x, z) then
				try(x, z, 14, "sea")
			end
		end
	end
	fishLoops = list
	return list
end

----------------------------------------------------------------------- which city's light

local function distanceTo(border: { Region.Point }, x: number, z: number): number
	local best = math.huge
	local j = #border
	for i = 1, #border do
		local a, b = border[j], border[i]
		local dx, dz = b.x - a.x, b.z - a.z
		local t = math.clamp(((x - a.x) * dx + (z - a.z) * dz) / math.max(dx * dx + dz * dz, 1e-9), 0, 1)
		best = math.min(best, (x - a.x - dx * t) ^ 2 + (z - a.z - dz * t) ^ 2)
		j = i
	end
	return math.sqrt(best)
end

-- How much of each city's light falls here; the shares add up to 1. Inside a city it is all
-- that city's, between cities the nearest ones are mixed.
function TownRoutes.cityWeights(x: number, z: number): { [string]: number }
	local inside = Region.cityAt(x, z)
	if inside then
		return { [inside] = 1 }
	end
	local weights: { [string]: number } = {}
	local total = 0
	for id, city in Region.cities :: any do
		local w = 1 / math.max(distanceTo(city.border, x, z), 0.01) ^ 3
		weights[id] = w
		total += w
	end
	for id, w in weights do
		weights[id] = w / total
	end
	return weights
end

----------------------------------------------------------------------- how many, how fast

-- How busy a place is at this hour, 0 to 1. `city` is a city id or "country".
-- Dark hours are the same as DayCycle.isDark.
function TownRoutes.density(city: string, hour: number): number
	local town = TOWNS[city]
	if not town then
		return 0
	end
	local h = hour % 24
	if h >= 19 or h < 6 then
		return town.busy * town.night
	end
	return town.busy
end

-- How many of at most `most` things are out at this density.
function TownRoutes.count(most: number, density: number): number
	if density <= 0 then
		return 0
	end
	return math.clamp(math.floor(most * density + 0.5), 1, most)
end

function TownRoutes.kinds(city: string): { string }
	local town = TOWNS[city]
	return if town then town.kinds else NO_KINDS
end

-- Cruising speed: each city's own in its streets, faster on the big roads.
function TownRoutes.speed(city: string, kind: string?): number
	if kind == "ring" then
		return RING_SPEED
	elseif kind == "main" then
		return MAIN_SPEED
	end
	local town = TOWNS[city]
	return if town then town.speed else CRUISE
end

-- A car's speed after dt seconds. gap = free road in studs from its front bumper to the next
-- thing ahead (math.huge when clear).
function TownRoutes.nextSpeed(speed: number, gap: number, dt: number, cruise: number?): number
	if gap ~= gap or dt <= 0 then
		return 0
	end
	local safe = math.sqrt(2 * BRAKE * math.max(0, gap - STOP_AT))
	local nextOne = math.min(cruise or CRUISE, speed + PULL_AWAY * dt, safe)
	-- however long the frame was, the step stops short of the line
	nextOne = math.min(nextOne, math.max(0, gap - NEVER_NEARER) / dt)
	return math.max(0, nextOne)
end

return table.freeze(TownRoutes)
