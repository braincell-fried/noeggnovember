--!strict
--!native
-- Ground height, road heights and surface of the region. Numbers only (no engine calls).
--   * Road heights follow the hills but never climb more than about 11 in 100, and crossings agree.
--   * The ground is cut down to the roads, sinks into the water with a walkable bank, and is
--     levelled under lots, landmarks and buildings (and wherever RegionGround.level is used).
-- Road heights and pads are stored in GroundData (made by tools/region). The height grid is
-- worked out here: all at once on first use, or beforehand in slices with RegionGround.prepare.

local Region = require("./Region")
local Unpack = require("./Unpack")
local Countryside = require("./Countryside")

local Data: { heights: { string }, pads: string } = require("./GroundData") :: any

export type Surface = "grass" | "dry" | "sand" | "rock" | "mud" | "leaf"

local RegionGround = {}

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

local hills = Region.hillHeight

-- The grid is built inside a coroutine so that it can stop for a moment and go on later.
local deadline = math.huge
local function breathe()
	if os.clock() >= deadline then
		coroutine.yield()
	end
end

----------------------------------------------------------------------- road heights

local heights: { [Region.Road]: { number } } = {}
for i, road in Region.roads do
	heights[road] = Unpack.numbers(Data.heights[i])
end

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
type Cells = { [number]: { Piece } }
local near: Cells? = nil
local pieces: { Piece } = {}

-- The road segments as flat pieces, by map square. Made when first needed, so that requiring
-- this module stays quick.
local function roadPieces(): Cells
	if near then
		return near
	end
	local cells: Cells = {}
	local list: { Piece } = {}
	for _, rd in Region.roads do
		local sums, own = Region.distances(rd), heights[rd]
		for i = 1, #rd.points - 1 do
			breathe()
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
			table.insert(list, piece)
			local reach = piece.flat + BLEND + 2
			for cx = math.floor((math.min(a.x, b.x) - reach) / NEAR), math.floor((math.max(a.x, b.x) + reach) / NEAR) do
				for cz = math.floor((math.min(a.z, b.z) - reach) / NEAR), math.floor((math.max(a.z, b.z) + reach) / NEAR) do
					local key = cx * 4096 + cz
					local cell = cells[key]
					if not cell then
						cell = {}
						cells[key] = cell
					end
					table.insert(cell :: { Piece }, piece)
				end
			end
		end
	end
	near, pieces = cells, list
	return cells
end

-- Distance to a piece and the road height at its closest point.
local function measure(p: Piece, x: number, z: number): (number, number)
	local t = math.clamp(((x - p.ax) * p.dx + (z - p.az) * p.dz) / p.len2, 0, 1)
	local ex, ez = x - p.ax - p.dx * t, z - p.az - p.dz * t
	return math.sqrt(ex * ex + ez * ez), p.y + p.dy * t
end

-- Cuts or fills `open` ground to the roads here. Also returns how far outside the flat strips we are.
local function shape(x: number, z: number, open: number): (number, number)
	local list = roadPieces()[math.floor(x / NEAR) * 4096 + math.floor(z / NEAR)]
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

local SAND, MUD = 1, 2

-- Calls fill(index) for every grid node inside the polygon.
local function scan(P: { Region.Point }, fill: (number) -> ())
	for iz = 0, NZ - 1 do
		breathe()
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
		if i % NX == 0 then
			breathe()
		end
		buffer.writef32(wet, i * 4, 120)
	end
	local W = Region.water
	for i = 1, #W.river - 1 do
		breathe()
		stamp(wet, W.river[i], W.river[i + 1], W.riverHalf + 120, W.riverHalf)
	end
	for _, shore in { { W.lake, 120 }, { W.sea, 40 } } do
		local P, reach = shore[1] :: { Region.Point }, shore[2] :: number
		local edge = buffer.create(nodes * 4)
		for i = 0, nodes - 1 do
			if i % NX == 0 then
				breathe()
			end
			buffer.writef32(edge, i * 4, reach)
		end
		for i = 1, #P - 1 do
			breathe()
			stamp(edge, P[i], P[i + 1], reach, 0)
		end
		local inside = buffer.create(nodes)
		scan(P, function(i)
			buffer.writeu8(inside, i, 1)
		end)
		for i = 0, nodes - 1 do
			if i % NX == 0 then
				breathe()
			end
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
		breathe()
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
	roadPieces()
	for _, p in pieces do
		breathe()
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
			if k % NX == 0 then
				breathe()
			end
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
	scan(Region.cities.rustwood.border, paint(MUD))
	scan(Region.cities.neon.border, paint(SAND))
	scan(Region.beach, paint(SAND))

	return g, wet, f
end

local builder: thread? = nil

-- Works on the height grid for about `budgetSeconds`. True once it is finished.
-- The server calls it while booting (with task.wait between calls) so nothing freezes.
function RegionGround.prepare(budgetSeconds: number): boolean
	if ground then
		return true
	end
	deadline = os.clock() + budgetSeconds
	local co = builder or coroutine.create(build)
	builder = co
	local results = table.pack(coroutine.resume(co))
	deadline = math.huge
	if not results[1] then
		builder = nil
		error(debug.traceback(co, tostring(results[2])))
	end
	if coroutine.status(co) ~= "dead" then
		return false
	end
	ground, water, flags = results[2] :: any, results[3] :: any, results[4] :: any
	builder = nil
	return true
end

local function ready(): (buffer, buffer, buffer)
	if not ground then
		RegionGround.prepare(math.huge)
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

local function addPad(x: number, z: number, yaw: number, halfW: number, front: number, back: number, y: number)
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

local built = false

-- The pads under everything that is built (x z yaw halfW front back y), read when first needed.
local function builtPads()
	if built then
		return
	end
	built = true
	local n = Unpack.numbers(Data.pads)
	for i = 1, #n, 7 do
		addPad(n[i], n[i + 1], n[i + 2], n[i + 3], n[i + 4], n[i + 5], n[i + 6])
	end
end

-- Levels a rectangle at height y. It is given like a lot: the pose looks along its local -Z, the
-- rectangle is local x -halfW..halfW and local z front..back. The ground eases back over 12 studs.
-- Roads and their pavements are never moved by a pad.
function RegionGround.level(x: number, z: number, yaw: number, halfW: number, front: number, back: number, y: number)
	builtPads()
	addPad(x, z, yaw, halfW, front, back, y)
end

-- The height the pads here ask for, and how strongly (1 on a pad, 0 from PAD_EDGE studs away).
-- Where two pads are close their heights are mixed, so nothing jumps between them.
local function padAt(x: number, z: number): (number, number)
	builtPads()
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
	local list = roadPieces()[math.floor(x / NEAR) * 4096 + math.floor(z / NEAR)]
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
	local y = RegionGround.column(x, z)
	return y
end

-- What the bare ground is made of here, without what grows on the fields.
function RegionGround.surface(x: number, z: number): Surface
	local g, wet, f = ready()
	if sample(wet, x, z) < 12 then
		return "sand"
	end
	local y = sample(g, x, z)
	-- only real cliffs are bare; the cuttings beside the roads stay green
	if math.abs(sample(g, x + 6, z) - y) > 4.4 or math.abs(sample(g, x, z + 6) - y) > 4.4 then
		return "rock"
	end
	local ix = math.clamp(math.floor((x - MIN_X) / CELL + 0.5), 0, NX - 1)
	local iz = math.clamp(math.floor((z - MIN_Z) / CELL + 0.5), 0, NZ - 1)
	local kind = buffer.readu8(f, iz * NX + ix)
	if kind == SAND then
		return "sand"
	end
	local patch = Countryside.noise(x, z, 46)
	if kind == MUD then
		-- Rustwood: worn earth, straw and the odd bit of green
		return if patch < 0.4 then "mud" elseif patch < 0.64 then "dry" else "grass"
	elseif y > 40 or (y > 20 and x > 1400 and patch > 0.4) then
		return "dry"
	end
	return "grass"
end

-- Everything about one spot of open ground: its height with what grows there, its surface, and
-- how far it is outside the flat strip of the nearest road (below 0: on the strip).
function RegionGround.column(x: number, z: number): (number, Surface, number)
	local g, wet = ready()
	local y, outside = shape(x, z, sample(g, x, z))
	if outside <= 0 then
		return y, "mud", outside
	end
	local pad, strength = padAt(x, z)
	y += (pad - y) * strength * smooth(outside / 2)
	if strength == 0 then
		local grows, rise = Countryside.cover(x, z, math.min(outside, sample(wet, x, z) - 4))
		if grows then
			return y + rise, grows :: any, outside
		end
	end
	return y, RegionGround.surface(x, z), outside
end

return RegionGround
