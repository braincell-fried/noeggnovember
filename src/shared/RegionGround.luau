--!strict
-- Ground height, road heights and surface of the region. Numbers only (no engine calls).
--   * Road heights follow the hills but never climb more than about 11 in 100, and crossings agree.
--   * The ground is cut down to the roads, sinks into the water with a walkable bank, and can be
--     levelled under a building with RegionGround.level (RegionLots and CityPlan do that).
-- The grid behind it is worked out on first use (a short pause), then every call is cheap.

local Region = require("./Region")

export type Surface = "grass" | "dry" | "sand" | "rock" | "mud"

local RegionGround = {}

local GRADE = 0.105 -- steepest road
local UNDER = 0.3 -- ground below the road surface
local CUT = 0.6 -- steepest cutting beside a road
local BLEND = 6 -- from the flat strip of a road to the open ground
local BANK = 0.45 -- slope of river, lake and sea banks
local CURB = 0.2 -- pavement above the road
local CELL = 10 -- grid spacing
local PAD_EDGE = 12

local bounds = Region.bounds
local MIN_X, MIN_Z = bounds.minX - 40, bounds.minZ - 40
local NX = (bounds.maxX - bounds.minX + 80) // CELL + 1
local NZ = (bounds.maxZ - bounds.minZ + 80) // CELL + 1

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

----------------------------------------------------------------------- hills

local function hills(x: number, z: number): number
	local total = 0
	for _, h in Region.hills do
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

----------------------------------------------------------------------- road heights

local heights: { [Region.Road]: { number } } = {}

local function solveRoads()
	local xs, zs, value, halves, road, along = {}, {}, {}, {}, {}, {}
	local links: { { number } } = {} -- flat list {node, cost, node, cost, ...}
	local buckets: { [number]: { number } } = {}
	local count = 0
	local function link(a: number, b: number, cost: number)
		table.insert(links[a], b)
		table.insert(links[a], cost)
		table.insert(links[b], a)
		table.insert(links[b], cost)
	end
	for r, rd in Region.roads do
		local sums = Region.distances(rd)
		local first = count + 1
		for i, p in rd.points do
			count += 1
			xs[count], zs[count], halves[count], road[count], along[count] = p.x, p.z, rd.half, r, sums[i]
			local wet = Region.waterDistance(p.x, p.z)
			value[count] = hills(p.x, p.z) * smooth((wet - 20) / 100)
			links[count] = {}
			if i > 1 then
				link(count - 1, count, GRADE * (sums[i] - sums[i - 1]))
			end
		end
		local a, b = rd.points[1], rd.points[#rd.points]
		if a.x == b.x and a.z == b.z then
			link(first, count, 0)
		end
	end
	-- roads that touch share their height
	for a = 1, count do
		local cx, cz = math.floor(xs[a] / 56), math.floor(zs[a] / 56)
		for gx = cx - 1, cx + 1 do
			for gz = cz - 1, cz + 1 do
				for _, b in buckets[gx * 4096 + gz] or {} do
					if road[a] ~= road[b] or math.abs(along[a] - along[b]) > 90 then
						local dx, dz = xs[a] - xs[b], zs[a] - zs[b]
						local d = math.sqrt(dx * dx + dz * dz)
						if d < halves[a] + halves[b] + 2 * Region.PAVE then
							link(a, b, GRADE * math.max(0, d - math.max(halves[a], halves[b])))
						end
					end
				end
			end
		end
		local key = cx * 4096 + cz
		local list = buckets[key]
		if not list then
			list = {}
			buckets[key] = list
		end
		table.insert(list :: { number }, a)
	end
	-- lowest first: every node ends at most `cost` above each neighbour (Dijkstra with a heap)
	local heap: { number } = {}
	for i = 1, count do
		heap[i] = i
	end
	table.sort(heap, function(a, b)
		return value[a] < value[b]
	end)
	local keys: { number } = {}
	for i, node in heap do
		keys[i] = value[node]
	end
	local function push(node: number, key: number)
		local i = #heap + 1
		while i > 1 and keys[i // 2] > key do
			heap[i], keys[i] = heap[i // 2], keys[i // 2]
			i //= 2
		end
		heap[i], keys[i] = node, key
	end
	local function pop(): (number, number)
		local node, key = heap[1], keys[1]
		local n = #heap
		local lastNode, lastKey = heap[n], keys[n]
		heap[n], keys[n] = nil, nil
		n -= 1
		if n > 0 then
			local i = 1
			while 2 * i <= n do
				local c = 2 * i
				if c < n and keys[c + 1] < keys[c] then
					c += 1
				end
				if keys[c] >= lastKey then
					break
				end
				heap[i], keys[i] = heap[c], keys[c]
				i = c
			end
			heap[i], keys[i] = lastNode, lastKey
		end
		return node, key
	end
	while #heap > 0 do
		local node, key = pop()
		if key <= value[node] then
			local list = links[node]
			for k = 1, #list, 2 do
				local other, through = list[k], key + list[k + 1]
				if through < value[other] - 1e-6 then
					value[other] = through
					push(other, through)
				end
			end
		end
	end
	local n = 0
	for _, rd in Region.roads do
		local own = {}
		for i = 1, #rd.points do
			n += 1
			own[i] = value[n]
		end
		heights[rd] = own
	end
end

solveRoads()

-- Height of the road surface at distance s along it.
function RegionGround.roadHeight(road: Region.Road, s: number): number
	local own, sums = heights[road], Region.distances(road)
	local a, b = road.points[1], road.points[#road.points]
	if a.x == b.x and a.z == b.z then
		s %= road.length
	end
	local lo, hi = 1, #sums - 1
	while lo < hi do
		local mid = (lo + hi + 1) // 2
		if sums[mid] <= s then
			lo = mid
		else
			hi = mid - 1
		end
	end
	local t = math.clamp((s - sums[lo]) / math.max(sums[lo + 1] - sums[lo], 1e-9), 0, 1)
	return own[lo] + (own[lo + 1] - own[lo]) * t
end

----------------------------------------------------------------------- road pieces near a point

type Piece = {
	ax: number, az: number, dx: number, dz: number, len2: number,
	y: number, dy: number,
	half: number, flat: number,
	bridge: boolean, walk: boolean,
}

local NEAR = 64
local near: { [number]: { Piece } } = {}
local pieces: { Piece } = {}

for _, rd in Region.roads do
	local sums, own = Region.distances(rd), heights[rd]
	for i = 1, #rd.points - 1 do
		local a, b = rd.points[i], rd.points[i + 1]
		local mid = (sums[i] + sums[i + 1]) / 2
		local bridge = false
		for _, span in Region.bridges do
			if span.road == rd.id and mid >= span.from and mid <= span.to then
				bridge = true
			end
		end
		local dx, dz = b.x - a.x, b.z - a.z
		local piece: Piece = {
			ax = a.x, az = a.z, dx = dx, dz = dz, len2 = math.max(dx * dx + dz * dz, 1e-9),
			y = own[i], dy = own[i + 1] - own[i],
			half = rd.half, flat = rd.half + Region.PAVE,
			bridge = bridge,
			walk = rd.kind == "street" or bridge or Region.cityAt((a.x + b.x) / 2, (a.z + b.z) / 2) ~= nil,
		}
		table.insert(pieces, piece)
		local reach = piece.flat + BLEND + 2
		for cx = math.floor((math.min(a.x, b.x) - reach) / NEAR), math.floor((math.max(a.x, b.x) + reach) / NEAR) do
			for cz = math.floor((math.min(a.z, b.z) - reach) / NEAR), math.floor((math.max(a.z, b.z) + reach) / NEAR) do
				local key = cx * 4096 + cz
				local list = near[key]
				if not list then
					list = {}
					near[key] = list
				end
				table.insert(list :: { Piece }, piece)
			end
		end
	end
end

-- Distance to a piece and the road height at its closest point.
local function measure(p: Piece, x: number, z: number): (number, number)
	local t = math.clamp(((x - p.ax) * p.dx + (z - p.az) * p.dz) / p.len2, 0, 1)
	local ex, ez = x - p.ax - p.dx * t, z - p.az - p.dz * t
	return math.sqrt(ex * ex + ez * ez), p.y + p.dy * t
end

-- Cuts or fills `open` ground to the roads here. Also returns how far outside the flat strips we are.
local function shape(x: number, z: number, open: number): (number, number)
	local list = near[math.floor(x / NEAR) * 4096 + math.floor(z / NEAR)]
	if not list then
		return open, math.huge
	end
	local best, cap = math.huge, math.huge
	for _, p in list do
		local d, y = measure(p, x, z)
		local e = d - p.flat
		if p.bridge then
			cap = math.min(cap, y - UNDER + CUT * math.max(0, e))
		else
			best = math.min(best, e)
			if e > 0 then
				-- a cutting beside one road never digs under another (the flat strips win below)
				open = math.min(open, y - UNDER + CUT * e)
			end
		end
	end
	local out = best
	if best < BLEND then
		-- the nearest pieces decide the height; close rivals are mixed so nothing jumps
		local sum, weight = 0, 0
		for _, p in list do
			if not p.bridge then
				local d, y = measure(p, x, z)
				local w = 1 - (d - p.flat - best) / 6
				if w > 0 then
					sum += y * w * w
					weight += w * w
				end
			end
		end
		local road = sum / weight - UNDER
		open = road + (open - road) * smooth(best / BLEND)
	end
	return math.min(open, cap), out
end

----------------------------------------------------------------------- the grid

local ground: buffer? = nil -- f32: ground height without pads
local water: buffer? = nil -- f32: signed distance to water
local flags: buffer? = nil -- u8: what the surface is made of

local SAND, MUD, DRY = 1, 2, 3

-- Calls fill(index) for every grid node inside the polygon.
local function scan(P: { Region.Point }, fill: (number) -> ())
	for iz = 0, NZ - 1 do
		local z = MIN_Z + iz * CELL
		local cross: { number } = {}
		local j = #P
		for i = 1, #P do
			local a, b = P[i], P[j]
			if (a.z > z) ~= (b.z > z) then
				table.insert(cross, a.x + (b.x - a.x) * (z - a.z) / (b.z - a.z))
			end
			j = i
		end
		table.sort(cross)
		for k = 1, #cross - 1, 2 do
			local from = math.max(0, math.ceil((cross[k] - MIN_X) / CELL))
			local to = math.min(NX - 1, math.floor((cross[k + 1] - MIN_X) / CELL))
			for ix = from, to do
				fill(iz * NX + ix)
			end
		end
	end
end

-- Lowers each node towards the distance from one line segment, up to `reach`.
local function stamp(field: buffer, a: Region.Point, b: Region.Point, reach: number, take: number)
	local dx, dz = b.x - a.x, b.z - a.z
	local len2 = math.max(dx * dx + dz * dz, 1e-9)
	local x0 = math.max(0, math.ceil((math.min(a.x, b.x) - reach - MIN_X) / CELL))
	local x1 = math.min(NX - 1, math.floor((math.max(a.x, b.x) + reach - MIN_X) / CELL))
	local z0 = math.max(0, math.ceil((math.min(a.z, b.z) - reach - MIN_Z) / CELL))
	local z1 = math.min(NZ - 1, math.floor((math.max(a.z, b.z) + reach - MIN_Z) / CELL))
	for iz = z0, z1 do
		local z = MIN_Z + iz * CELL
		for ix = x0, x1 do
			local x = MIN_X + ix * CELL
			local t = math.clamp(((x - a.x) * dx + (z - a.z) * dz) / len2, 0, 1)
			local ex, ez = x - a.x - dx * t, z - a.z - dz * t
			local d = math.sqrt(ex * ex + ez * ez) - take
			local at = (iz * NX + ix) * 4
			if d < buffer.readf32(field, at) then
				buffer.writef32(field, at, d)
			end
		end
	end
end

local function build(): (buffer, buffer, buffer)
	local nodes = NX * NZ
	local wet = buffer.create(nodes * 4)
	for i = 0, nodes - 1 do
		buffer.writef32(wet, i * 4, 120)
	end
	local W = Region.water
	for i = 1, #W.river - 1 do
		stamp(wet, W.river[i], W.river[i + 1], W.riverHalf + 120, W.riverHalf)
	end
	for _, shore in { { W.lake, 120 }, { W.sea, 40 } } do
		local P, reach = shore[1] :: { Region.Point }, shore[2] :: number
		local edge = buffer.create(nodes * 4)
		for i = 0, nodes - 1 do
			buffer.writef32(edge, i * 4, reach)
		end
		for i = 1, #P - 1 do
			stamp(edge, P[i], P[i + 1], reach, 0)
		end
		local inside = buffer.create(nodes)
		scan(P, function(i)
			buffer.writeu8(inside, i, 1)
		end)
		for i = 0, nodes - 1 do
			local d = buffer.readf32(edge, i * 4)
			if buffer.readu8(inside, i) == 1 then
				d = -d
			elseif d >= reach then
				continue
			end
			if d < buffer.readf32(wet, i * 4) then
				buffer.writef32(wet, i * 4, d)
			end
		end
	end

	-- hills, faded out towards water, and the banks
	local g = buffer.create(nodes * 4)
	for iz = 0, NZ - 1 do
		for ix = 0, NX - 1 do
			local i = iz * NX + ix
			local d = buffer.readf32(wet, i * 4)
			local y = hills(MIN_X + ix * CELL, MIN_Z + iz * CELL) * smooth((d - 20) / 100)
			local bank = if d >= 0 then Region.WATER_Y + BANK * d else Region.WATER_Y - math.min(6, -d * 0.4)
			buffer.writef32(g, i * 4, math.min(y, bank))
		end
	end

	-- cut down to the roads, then spread the cuttings outwards
	local done = buffer.create(nodes)
	for _, p in pieces do
		local reach = p.flat + CELL
		local x0 = math.max(0, math.ceil((math.min(p.ax, p.ax + p.dx) - reach - MIN_X) / CELL))
		local x1 = math.min(NX - 1, math.floor((math.max(p.ax, p.ax + p.dx) + reach - MIN_X) / CELL))
		local z0 = math.max(0, math.ceil((math.min(p.az, p.az + p.dz) - reach - MIN_Z) / CELL))
		local z1 = math.min(NZ - 1, math.floor((math.max(p.az, p.az + p.dz) + reach - MIN_Z) / CELL))
		for iz = z0, z1 do
			for ix = x0, x1 do
				local i = iz * NX + ix
				if buffer.readu8(done, i) == 0 then
					local x, z = MIN_X + ix * CELL, MIN_Z + iz * CELL
					local d = measure(p, x, z)
					if d <= reach then
						buffer.writeu8(done, i, 1)
						local y = shape(x, z, buffer.readf32(g, i * 4))
						buffer.writef32(g, i * 4, y)
					end
				end
			end
		end
	end
	local straight, slant = CUT * CELL, CUT * CELL * math.sqrt(2)
	local function lower(i: number, from: number, cost: number)
		local v = buffer.readf32(g, from * 4) + cost
		if v < buffer.readf32(g, i * 4) then
			buffer.writef32(g, i * 4, v)
		end
	end
	for _, step in { 1, -1 } do
		for k = 0, nodes - 1 do
			local i = if step == 1 then k else nodes - 1 - k
			local ix, iz = i % NX, i // NX
			local bx, bz = ix - step, iz - step
			if bx >= 0 and bx < NX then
				lower(i, i - step, straight)
			end
			if bz >= 0 and bz < NZ then
				lower(i, i - step * NX, straight)
				if bx >= 0 and bx < NX then
					lower(i, i - step * NX - step, slant)
				end
				if ix + step >= 0 and ix + step < NX then
					lower(i, i - step * NX + step, slant)
				end
			end
		end
	end

	-- surface materials
	local f = buffer.create(nodes)
	local function paint(kind: number): (number) -> ()
		return function(i)
			buffer.writeu8(f, i, kind)
		end
	end
	-- farm fields between the cities (map x, y, width, depth)
	for _, r in {
		{ 2510, 200, 200, 170 }, { 1220, 240, 160, 130 }, { 200, 360, 170, 130 }, { 1760, 300, 190, 140 },
		{ 1520, 1500, 210, 170 }, { 1760, 1190, 220, 180 }, { 1050, 1900, 280, 210 }, { 320, 2030, 290, 170 },
		{ 2740, 2010, 270, 160 }, { 3200, 2020, 170, 220 }, { 3440, 2050, 250, 180 }, { 1960, 2500, 190, 140 },
		{ 150, 3880, 230, 190 }, { 1050, 4050, 260, 210 }, { 1960, 3900, 210, 130 },
	} do
		local x, z, hw, hd = r[1] - 760, r[2] - 2900, r[3] / 2, r[4] / 2
		scan({ { x = x - hw, z = z - hd }, { x = x + hw, z = z - hd }, { x = x + hw, z = z + hd }, { x = x - hw, z = z + hd } }, paint(DRY))
	end
	scan(Region.cities.rustwood.border, paint(MUD))
	scan(Region.cities.neon.border, paint(SAND))
	scan(Region.beach, paint(SAND))

	return g, wet, f
end

local function ready(): (buffer, buffer, buffer)
	if not ground then
		ground, water, flags = build()
	end
	return ground :: buffer, water :: buffer, flags :: buffer
end

-- Smoothly reads a grid at a point.
local function sample(field: buffer, x: number, z: number): number
	local fx = math.clamp((x - MIN_X) / CELL, 0, NX - 1.001)
	local fz = math.clamp((z - MIN_Z) / CELL, 0, NZ - 1.001)
	local ix, iz = math.floor(fx), math.floor(fz)
	local tx, tz = fx - ix, fz - iz
	local at = (iz * NX + ix) * 4
	local a, b = buffer.readf32(field, at), buffer.readf32(field, at + 4)
	local c, d = buffer.readf32(field, at + NX * 4), buffer.readf32(field, at + NX * 4 + 4)
	local top = a + (b - a) * tx
	return top + (c + (d - c) * tx - top) * tz
end

----------------------------------------------------------------------- level pads

type Pad = { x: number, z: number, cos: number, sin: number, halfW: number, front: number, back: number, y: number }
local pads: { [number]: { Pad } } = {}

-- Levels a rectangle at height y. It is given like a lot: the pose looks along its local -Z, the
-- rectangle is local x -halfW..halfW and local z front..back. The ground eases back over 12 studs.
-- Roads and their pavements are never moved by a pad.
function RegionGround.level(x: number, z: number, yaw: number, halfW: number, front: number, back: number, y: number)
	local pad: Pad = { x = x, z = z, cos = math.cos(yaw), sin = math.sin(yaw), halfW = halfW, front = front, back = back, y = y }
	local reach = math.max(halfW, math.abs(front), math.abs(back)) * 1.5 + PAD_EDGE
	for cx = math.floor((x - reach) / NEAR), math.floor((x + reach) / NEAR) do
		for cz = math.floor((z - reach) / NEAR), math.floor((z + reach) / NEAR) do
			local key = cx * 4096 + cz
			local list = pads[key]
			if not list then
				list = {}
				pads[key] = list
			end
			table.insert(list :: { Pad }, pad)
		end
	end
end

-- The height the pads here ask for, and how strongly (1 on a pad, 0 from PAD_EDGE studs away).
-- Where two pads are close their heights are mixed, so nothing jumps between them.
local function padAt(x: number, z: number): (number, number)
	local list = pads[math.floor(x / NEAR) * 4096 + math.floor(z / NEAR)]
	if not list then
		return 0, 0
	end
	local sum, weight, strength = 0, 0, 0
	for _, pad in list do
		local dx, dz = x - pad.x, z - pad.z
		local lx, lz = pad.cos * dx - pad.sin * dz, pad.sin * dx + pad.cos * dz
		local ox = math.max(0, math.abs(lx) - pad.halfW)
		local oz = math.max(0, pad.front - lz, lz - pad.back)
		local d = math.sqrt(ox * ox + oz * oz)
		if d < PAD_EDGE then
			local w = 1 - smooth(d / PAD_EDGE)
			local pull = w / (1.0001 - w) -- on a pad its own height wins outright
			sum += pad.y * pull
			weight += pull
			strength = math.max(strength, w)
		end
	end
	if weight <= 0 then
		return 0, 0
	end
	return sum / weight, strength
end

----------------------------------------------------------------------- questions

-- Top of the ground (under a road: a little below the road surface).
function RegionGround.height(x: number, z: number): number
	local g = ready()
	local y, outside = shape(x, z, sample(g, x, z))
	if outside > 0 then
		local level, strength = padAt(x, z)
		y += (level - y) * strength * smooth(outside / 2)
	end
	return y
end

-- What feet stand on: road, pavement, bridge deck, lot or ground.
function RegionGround.standing(x: number, z: number): number
	local list = near[math.floor(x / NEAR) * 4096 + math.floor(z / NEAR)]
	if list then
		local road, roadD = nil :: number?, math.huge
		local walk, walkD = nil :: number?, math.huge
		for _, p in list do
			local d, y = measure(p, x, z)
			if d <= p.half then
				if d < roadD then
					road, roadD = y, d
				end
			elseif p.walk and d <= p.flat and d - p.half < walkD then
				walk, walkD = y + CURB, d - p.half
			end
		end
		if road then
			return road
		end
		if walk then
			return walk
		end
	end
	return RegionGround.height(x, z)
end

-- What the ground is made of here.
function RegionGround.surface(x: number, z: number): Surface
	local g, wet, f = ready()
	if sample(wet, x, z) < 12 then
		return "sand"
	end
	local y = sample(g, x, z)
	if math.abs(sample(g, x + 6, z) - y) > 3 or math.abs(sample(g, x, z + 6) - y) > 3 then
		return "rock"
	end
	local ix = math.clamp(math.floor((x - MIN_X) / CELL + 0.5), 0, NX - 1)
	local iz = math.clamp(math.floor((z - MIN_Z) / CELL + 0.5), 0, NZ - 1)
	local kind = buffer.readu8(f, iz * NX + ix)
	if kind == SAND then
		return "sand"
	elseif kind == MUD then
		return "mud"
	elseif kind == DRY or (y > 20 and x > 1400) or y > 40 then
		return "dry"
	end
	return "grass"
end

return RegionGround
