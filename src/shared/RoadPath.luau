--!strict
-- A way on foot between two places, along the pavements instead of through houses.
-- Numbers only (no engine calls).

local Region = require("./Region")

local RoadPath = {}

local TOUCH = 10 -- road points of two roads this close are a crossing
local CELL = 16
local NEAR = 40 -- closer than this you simply cross over

type Node = { road: number, x: number, z: number, half: number, to: { number }, cost: { number } }

local nodes: { Node } = {}

local function link(a: number, b: number)
	local p, q = nodes[a], nodes[b]
	local cost = math.sqrt((p.x - q.x) ^ 2 + (p.z - q.z) ^ 2)
	table.insert(p.to, b)
	table.insert(p.cost, cost)
	table.insert(q.to, a)
	table.insert(q.cost, cost)
end

-- Every road point, joined along its road and wherever two roads meet. Made on first use.
local function build()
	local cells: { [number]: { number } } = {}
	for r, road in Region.roads do
		for i, p in road.points do
			local node: Node = { road = r, x = p.x, z = p.z, half = road.half, to = {}, cost = {} }
			table.insert(nodes, node)
			local n = #nodes
			if i > 1 then
				link(n - 1, n)
			end
			local cx, cz = math.floor(p.x / CELL), math.floor(p.z / CELL)
			for gx = cx - 1, cx + 1 do
				for gz = cz - 1, cz + 1 do
					for _, other in cells[gx * 4096 + gz] or {} do
						local o = nodes[other]
						if o.road ~= r and (o.x - p.x) ^ 2 + (o.z - p.z) ^ 2 < TOUCH * TOUCH then
							link(other, n)
						end
					end
				end
			end
			local key = cx * 4096 + cz
			local list: { number } = cells[key] or {}
			table.insert(list, n)
			cells[key] = list
		end
	end
end

local function nearest(x: number, z: number): (number, number)
	local best, found = math.huge, 1
	for n, node in nodes do
		local d = (node.x - x) ^ 2 + (node.z - z) ^ 2
		if d < best then
			best, found = d, n
		end
	end
	return found, math.sqrt(best)
end

-- The points to walk through, not counting the start; the last one is the destination.
function RoadPath.between(ax: number, az: number, bx: number, bz: number): { Region.Point }
	local goal: { Region.Point } = { { x = bx, z = bz } }
	local direct = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
	if direct < NEAR then
		return goal
	end
	if #nodes == 0 then
		build()
	end
	local from, to = nearest(ax, az), nearest(bx, bz)

	-- shortest way through the road points (Dijkstra; walks are short, so a plain list is enough)
	local far: { [number]: number } = { [from] = 0 }
	local before: { [number]: number } = {}
	local open: { [number]: boolean } = { [from] = true }
	local longest = direct * 3 + 200
	while not before[to] do
		local at, best = nil :: number?, longest
		for n in open do
			if far[n] < best then
				at, best = n, far[n]
			end
		end
		if not at or at == to then
			break
		end
		open[at] = nil
		local node = nodes[at]
		for k, other in node.to do
			local through = best + node.cost[k]
			if through < (far[other] or math.huge) then
				far[other] = through
				before[other] = at
				open[other] = true
			end
		end
	end
	if from ~= to and not before[to] then
		return goal
	end

	local way: { Node } = { nodes[to] }
	local n = to
	while n ~= from do
		n = before[n]
		table.insert(way, 1, nodes[n])
	end

	-- walk on the pavement of the side we start on
	local out: { Region.Point } = {}
	local side = 0
	for i = 1, #way - 1 do
		local p, q = way[i], way[i + 1]
		local dx, dz = q.x - p.x, q.z - p.z
		local length = math.sqrt(dx * dx + dz * dz)
		if length > 1 then
			dx, dz = dx / length, dz / length
			if side == 0 then
				side = if (ax - p.x) * -dz + (az - p.z) * dx >= 0 then 1 else -1
			end
			local off = side * (p.half + Region.PAVE / 2)
			local x, z = p.x - dz * off, p.z + dx * off
			-- at a crossing the pavement stops: go straight over
			local road, _, gap = Region.nearestRoad(x, z, 40)
			if not road or gap >= road.half then
				table.insert(out, { x = x, z = z })
			end
		end
	end
	table.insert(out, goal[1])
	return out
end

return RoadPath
