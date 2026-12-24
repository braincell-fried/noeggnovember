--!strict
-- Works out the bridges and the height of every road from the roads of MapRoads.
-- Becomes src/shared/GroundData.luau (the pads under buildings come from MapLots and MapCity).

local Region = require("./Region")
local Pack = require("./Pack")

----------------------------------------------------------------------- bridges

-- A road is on a bridge wherever water (or its bank) reaches under its full width.
local roads = Region.roads
local bridges = Region.bridges -- filled here; RegionGround needs them for its road pieces
for _, road in roads do
	local reach = road.half + Region.PAVE + 16
	local from: number? = nil
	local last, wet = 0, false
	local steps = math.ceil(road.length / 4)
	for k = 0, steps do
		local s = road.length * k / steps
		local x, z = Region.at(road, math.min(s, road.length - 1e-6))
		local d = Region.waterDistance(x, z)
		if d < reach then
			from = from or s
			last = s
			wet = wet or d < road.half + Region.PAVE
		elseif from then
			if wet then
				table.insert(bridges, { road = road.id, from = from, to = last })
			end
			from, wet = nil, false
		end
	end
	if from and wet then
		table.insert(bridges, { road = road.id, from = from, to = last })
	end
end

----------------------------------------------------------------------- road heights

local GRADE = 0.105 -- steepest road
local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local hills = Region.hillHeight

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

local packed: { string } = {}
for i, road in Region.roads do
	packed[i] = Pack.numbers(heights[road])
end
local rows: { string } = {}
for _, b in bridges do
	table.insert(rows, Pack.row(b.road, b.from, b.to))
end

return { heights = packed, pads = "", bridges = table.concat(rows, "\n") }
