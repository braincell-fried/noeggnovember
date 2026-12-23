--!strict
-- The shape of a tree, grown by "space colonization": scatter points where the leaves should
-- be, let branches creep towards them, and remove each point once a branch reaches it. The
-- result is then cut down to a handful of pieces so a phone can draw many trees.
-- Plain numbers and tables only, so it can be tested outside Roblox.
--
-- Everything is at scale 1: the trunk's foot is at 0,0,0, the tree is about 12 tall and the
-- crown about 5 in radius. Branches join exactly: a branch starts where its parent ends.

export type Style = "round" | "bare" | "blossom"
export type Segment = {
	x0: number,
	y0: number,
	z0: number,
	x1: number,
	y1: number,
	z1: number,
	r0: number, -- radius at the start
	r1: number, -- radius at the end
}
export type Tuft = { x: number, y: number, z: number, size: number } -- size is the ball's width
export type Tree = { segments: { Segment }, tufts: { Tuft } } -- segments 1 and 2 are the trunk

type Point = { x: number, y: number, z: number }
type Node = { x: number, y: number, z: number, parent: number }
type Branch = { from: Point, to: Point, path: { Point }, kids: { Branch } }

local TreeShape = {}

-- Leaves never come lower than this. Branches start at 6, so nobody walks into them, and the
-- space between the two is where you can see the trunk fork.
local CLEAR = 7

local STEP = 0.65
local REACH = 3 -- how far a branch can "smell" a leaf point
local KILL = 1 -- a point this close to a branch has been reached

type Crown = {
	spread: number, -- how far out leaf points are scattered, and how far out branches may go
	middle: number, -- height of the middle of the crown
	half: number, -- half its height
	highest: number, -- the highest a branch may go
	top: number, -- the highest a tuft may reach
	twig: number, -- radius of the thinnest branches
	tips: number, -- branch ends to keep
	branches: number, -- most branches, not counting the trunk
	tufts: number,
	tuftSize: { number }, -- smallest and largest ball on a branch end
	fillSize: { number }, -- smallest and largest ball that fills a gap between those
}

local CROWNS: { [Style]: Crown } = {
	-- A full green crown.
	round = {
		spread = 3.7, middle = 9.6, half = 2.2, highest = 11, top = 12.6, twig = 0.165,
		tips = 8, branches = 11, tufts = 21, tuftSize = { 2.4, 3.1 }, fillSize = { 1.5, 2.5 },
	},
	-- Wider, flatter and airy, with room for flowers.
	blossom = {
		spread = 4.7, middle = 9.2, half = 1.6, highest = 10, top = 11.6, twig = 0.15,
		tips = 8, branches = 10, tufts = 12, tuftSize = { 2, 2.8 }, fillSize = { 1.5, 2.2 },
	},
	-- Mostly branches, with a few dry clumps left.
	bare = {
		spread = 3.8, middle = 9.4, half = 2.3, highest = 11.4, top = 12.2, twig = 0.14,
		tips = 9, branches = 13, tufts = 3, tuftSize = { 0.9, 1.5 }, fillSize = { 0.9, 1.5 },
	},
}

-- A small seeded random generator (0 to 1). The same seed always gives the same numbers.
function TreeShape.random(seed: number): () -> number
	if seed ~= seed or math.abs(seed) == math.huge then
		seed = 0
	end
	local state = (math.floor(seed) % 2147483646 * 48271 + 12345) % 2147483647
	local function roll(): number
		state = (state * 48271) % 2147483647
		if state == 0 then
			state = 1
		end
		return state / 2147483647
	end
	for _ = 1, 4 do
		roll()
	end
	return roll
end

local function distance(a: Point, b: Point): number
	local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Grows the fine skeleton. Node 1 is the top of the trunk.
local function colonize(roll: () -> number, top: Point, crown: Crown): { Node }
	local spread, middle, half = crown.spread, crown.middle, crown.half
	local points: { Point } = {}
	while #points < 120 do
		local a, b, c = roll() * 2 - 1, roll() * 2 - 1, roll() * 2 - 1
		local r = a * a + b * b + c * c
		-- Mostly the outer part of a flattened ball, which is where leaves are.
		if r <= 1 and r >= 0.25 then
			table.insert(points, { x = top.x + a * spread, y = middle + b * half, z = top.z + c * spread })
		end
	end

	local nodes: { Node } = { { x = top.x, y = top.y, z = top.z, parent = 0 } }
	for _ = 1, 40 do
		if #points == 0 or #nodes >= 160 then
			break
		end
		-- Every point pulls on the branch node closest to it.
		local pull: { [number]: Point } = {}
		local nearestNode, nearestGap, nearestPoint = 1, math.huge, points[1]
		for _, point in points do
			local best, bestGap = 0, REACH
			for i, node in nodes do
				local gap = distance(node, point)
				if gap < bestGap then
					best, bestGap = i, gap
				end
				if gap < nearestGap then
					nearestNode, nearestGap, nearestPoint = i, gap, point
				end
			end
			if best > 0 and bestGap > 0.001 then
				local node = nodes[best]
				local sum = pull[best] or { x = 0, y = 0, z = 0 }
				sum.x += (point.x - node.x) / bestGap
				sum.y += (point.y - node.y) / bestGap
				sum.z += (point.z - node.z) / bestGap
				pull[best] = sum
			end
		end
		if next(pull) == nil then
			local node = nodes[nearestNode]
			pull[nearestNode] = { x = nearestPoint.x - node.x, y = nearestPoint.y - node.y, z = nearestPoint.z - node.z }
		end

		local grown = 0
		local count = #nodes
		for i = 1, count do
			local sum = pull[i]
			if sum then
				local node = nodes[i]
				local x, y, z = sum.x, sum.y + 0.25, sum.z -- branches like to go up a little
				local length = math.sqrt(x * x + y * y + z * z)
				if length > 0.001 then
					local fresh = {
						x = node.x + x / length * STEP,
						y = math.clamp(node.y + y / length * STEP, top.y, crown.highest),
						z = node.z + z / length * STEP,
						parent = i,
					}
					local out = math.sqrt(fresh.x * fresh.x + fresh.z * fresh.z)
					if out > spread then
						fresh.x *= spread / out
						fresh.z *= spread / out
					end
					local crowded = false
					for _, other in nodes do
						if distance(other, fresh) < STEP * 0.5 then
							crowded = true
							break
						end
					end
					if not crowded then
						table.insert(nodes, fresh)
						grown += 1
					end
				end
			end
		end
		-- Remove the points that have been reached.
		for p = #points, 1, -1 do
			for _, node in nodes do
				if distance(node, points[p]) < KILL then
					table.remove(points, p)
					break
				end
			end
		end
		if grown == 0 then
			-- Stuck against a limit: give up on the point that was causing it.
			local at = table.find(points, nearestPoint)
			if at then
				table.remove(points, at)
			end
		end
	end
	return nodes
end

-- Cuts the skeleton down to the paths that lead to the chosen tips, one branch per fork-to-fork.
local function simplify(nodes: { Node }, tips: { number }): Branch
	local kept: { [number]: boolean } = { [1] = true }
	for _, tip in tips do
		local i = tip
		while i > 0 and not kept[i] do
			kept[i] = true
			i = nodes[i].parent
		end
	end
	local children: { { number } } = {}
	for i = 1, #nodes do
		children[i] = {}
	end
	for i = 2, #nodes do
		if kept[i] then
			table.insert(children[nodes[i].parent], i)
		end
	end

	local function follow(start: number, first: number): Branch
		local path: { Point } = { nodes[start] }
		local i = first
		table.insert(path, nodes[i])
		while #children[i] == 1 do
			i = children[i][1]
			table.insert(path, nodes[i])
		end
		local branch: Branch = { from = nodes[start], to = nodes[i], path = path, kids = {} }
		for _, child in children[i] do
			local kid = follow(i, child)
			if #kid.kids > 0 and distance(kid.from, kid.to) < 0.9 then
				-- Too short to be worth a part: its children sprout from here instead.
				for _, grandchild in kid.kids do
					grandchild.from = branch.to
					grandchild.path[1] = branch.to
					table.insert(branch.kids, grandchild)
				end
			else
				table.insert(branch.kids, kid)
			end
		end
		return branch
	end

	local root: Branch = { from = nodes[1], to = nodes[1], path = { nodes[1] }, kids = {} }
	for _, child in children[1] do
		table.insert(root.kids, follow(1, child))
	end
	-- A single first branch that goes almost straight up is really just more trunk.
	while #root.kids == 1 do
		local only = root.kids[1]
		local dx, dz = only.to.x - root.to.x, only.to.z - root.to.z
		if #only.kids == 0 or dx * dx + dz * dz > 0.5 or only.to.y > 7 then
			break
		end
		root.to = only.to
		root.kids = only.kids
	end
	return root
end

local function countBranches(branch: Branch): number
	local n = 0
	for _, kid in branch.kids do
		n += 1 + countBranches(kid)
	end
	return n
end

local function everyBranch(branch: Branch, list: { Branch })
	for _, kid in branch.kids do
		table.insert(list, kid)
		everyBranch(kid, list)
	end
end

-- The point of a branch furthest from the straight line between its ends, and how far.
local function bend(branch: Branch): (number, Point?)
	local a, b = branch.from, branch.to
	local dx, dy, dz = b.x - a.x, b.y - a.y, b.z - a.z
	local length2 = dx * dx + dy * dy + dz * dz
	local worst, at: Point? = 0, nil
	for _, p in branch.path do
		local t = if length2 > 0 then math.clamp(((p.x - a.x) * dx + (p.y - a.y) * dy + (p.z - a.z) * dz) / length2, 0, 1) else 0
		local off = distance(p, { x = a.x + dx * t, y = a.y + dy * t, z = a.z + dz * t })
		if off > worst then
			worst, at = off, p
		end
	end
	return worst, at
end

-- Picks up to `wanted` tips that are far apart, without going over `limit` branches.
local function chooseTips(nodes: { Node }, wanted: number, limit: number): { number }
	local hasChild: { [number]: boolean } = {}
	for i = 2, #nodes do
		hasChild[nodes[i].parent] = true
	end
	local open: { number } = {}
	for i = 2, #nodes do
		if not hasChild[i] and nodes[i].y >= CLEAR + 0.7 then
			table.insert(open, i)
		end
	end
	local trunk = nodes[1]
	local tips: { number } = {}
	while #tips < wanted and #open > 0 do
		local best, bestScore = 1, -1
		for k, i in open do
			local node = nodes[i]
			local score: number
			if #tips == 0 then
				score = (node.x - trunk.x) ^ 2 + (node.z - trunk.z) ^ 2
			else
				score = math.huge
				for _, tip in tips do
					score = math.min(score, distance(node, nodes[tip]))
				end
			end
			if score > bestScore then
				best, bestScore = k, score
			end
		end
		local i = table.remove(open, best) :: number
		if #tips >= 3 and bestScore < 1.3 then
			break -- only near-duplicates are left
		end
		table.insert(tips, i)
		if countBranches(simplify(nodes, tips)) > limit then
			table.remove(tips)
		end
	end
	return tips
end

local function direction(a: Point, b: Point): Point
	local d = distance(a, b)
	if d < 0.001 then
		return { x = 0, y = 1, z = 0 }
	end
	return { x = (b.x - a.x) / d, y = (b.y - a.y) / d, z = (b.z - a.z) / d }
end

-- A ball of leaves sitting on a branch end: a little beyond it, but never loose from it.
local function tuftOn(endPoint: Point, along: Point, size: number, top: number): Tuft
	local x = endPoint.x + along.x * 0.35
	local z = endPoint.z + along.z * 0.35
	local y = endPoint.y + along.y * 0.35 + 0.25
	y = math.clamp(y, CLEAR + size / 2, top - size / 2)
	-- The branch end must stay well inside the ball.
	local gap = distance({ x = x, y = y, z = z }, endPoint)
	local most = size * 0.42
	if gap > most then
		local k = most / gap
		x, y, z = endPoint.x + (x - endPoint.x) * k, endPoint.y + (y - endPoint.y) * k, endPoint.z + (z - endPoint.z) * k
		y = math.max(y, CLEAR + size / 2)
	end
	return { x = x, y = y, z = z, size = size }
end

local function between(roll: () -> number, range: { number }): number
	return range[1] + roll() * (range[2] - range[1])
end

-- Adds smaller balls that grow out of the ones already there, each time in the emptiest of a
-- few random places, until there are `wanted`.
local function fillGaps(roll: () -> number, tufts: { Tuft }, wanted: number, crown: Crown)
	local first = #tufts
	for _ = first + 1, wanted do
		local size = between(roll, crown.fillSize)
		local best: Tuft? = nil
		local bestGap = -math.huge
		for _ = 1, 16 do
			local from = tufts[1 + math.floor(roll() * first) % first]
			local turn, lift = roll() * math.pi * 2, roll() * 2 - 0.7
			local reach = from.size * 0.45 + size * 0.2
			local x = from.x + math.cos(turn) * math.cos(lift) * reach
			local z = from.z + math.sin(turn) * math.cos(lift) * reach
			local y = math.clamp(from.y + math.sin(lift) * reach, CLEAR + size / 2, crown.top - size / 2)
			local gap = math.huge
			for _, other in tufts do
				if other ~= from then
					gap = math.min(gap, distance({ x = x, y = y, z = z }, other) - other.size / 2)
				end
			end
			if gap > bestGap and math.sqrt(x * x + z * z) + size / 2 < crown.spread + 1.3 then
				best, bestGap = { x = x, y = y, z = z, size = size }, gap
			end
		end
		if best then
			table.insert(tufts, best)
		end
	end
end

function TreeShape.grow(seed: number, style: Style): Tree
	local roll = TreeShape.random(seed * 3 + (if style == "round" then 0 elseif style == "bare" then 1 else 2))
	local crown = CROWNS[style]
	local top = { x = (roll() - 0.5) * 1.2, y = 6 + roll() * 0.4, z = (roll() - 0.5) * 1.2 }
	local nodes = colonize(roll, top, crown)

	local limit = crown.branches
	local tips = chooseTips(nodes, crown.tips, limit)
	local root = simplify(nodes, tips)

	-- Where a branch curves a lot, spend any spare parts on showing the bend.
	local used = countBranches(root)
	while used < limit do
		local list: { Branch } = {}
		everyBranch(root, list)
		local chosen: Branch? = nil
		local worst, at: Point? = 0.3, nil
		for _, branch in list do
			local off, point = bend(branch)
			if point and off > worst and distance(branch.from, point) > 0.6 and distance(point, branch.to) > 0.6 then
				chosen, worst, at = branch, off, point
			end
		end
		if not chosen or not at then
			break
		end
		local middle = at :: Point
		local cut = table.find(chosen.path, middle) :: number
		local second: Branch = { from = middle, to = chosen.to, path = table.move(chosen.path, cut, #chosen.path, 1, {}), kids = chosen.kids }
		chosen.to = middle
		chosen.path = table.move(chosen.path, 1, cut, 1, {})
		chosen.kids = { second }
		used += 1
	end

	-- Thickness by the "pipe model": a branch is as thick as all its children together.
	local segments: { Segment } = {}
	local function thickness(branch: Branch): number
		if #branch.kids == 0 then
			return crown.twig
		end
		local sum = 0
		for _, kid in branch.kids do
			sum += thickness(kid) ^ 2
		end
		return math.sqrt(sum)
	end
	local function add(a: Point, b: Point, r0: number, r1: number)
		table.insert(segments, { x0 = a.x, y0 = a.y, z0 = a.z, x1 = b.x, y1 = b.y, z1 = b.z, r0 = r0, r1 = r1 })
	end

	local trunkRadius = thickness(root)
	-- The trunk is thicker at the foot and has a slight bend a third of the way up.
	local knee = { x = -root.to.x * 0.3, y = root.to.y * 0.4, z = root.to.z * 0.7 }
	add({ x = 0, y = 0, z = 0 }, knee, trunkRadius * 1.25, trunkRadius * 1.05)
	add(knee, root.to, trunkRadius * 1.05, trunkRadius)
	local ends: { { at: Point, along: Point } } = {}
	local function walk(branch: Branch)
		for _, kid in branch.kids do
			local r = thickness(kid)
			local leaf = #kid.kids == 0
			add(kid.from, kid.to, r, if leaf then r * 0.7 else r)
			if leaf then
				table.insert(ends, { at = kid.to, along = direction(kid.from, kid.to) })
			end
			walk(kid)
		end
	end
	walk(root)

	local tufts: { Tuft } = {}
	while #tufts < crown.tufts and #ends > 0 do
		local spot = table.remove(ends, 1 + math.floor(roll() * #ends) % #ends) :: { at: Point, along: Point }
		table.insert(tufts, tuftOn(spot.at, spot.along, between(roll, crown.tuftSize), crown.top))
	end
	fillGaps(roll, tufts, crown.tufts, crown)

	return { segments = segments, tufts = tufts }
end

return TreeShape
