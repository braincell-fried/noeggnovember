--!strict
-- Tests for TreeShape. Plain Luau, no test framework.
-- Run this file with a Luau runner that supports require-by-string.

local TreeShape = require("../src/shared/TreeShape")

local passed = 0
local failed = 0

-- Records one result and prints the name of any failed check.
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. name)
	end
end

local SEEDS = 500
local LIMITS = {
	-- Together with the flowers this is at most 34 parts (18 for a bare tree).
	round = { segments = 13, tufts = 21 },
	bare = { segments = 15, tufts = 3 },
	blossom = { segments = 12, tufts = 12 },
}

local function gap(ax: number, ay: number, az: number, bx: number, by: number, bz: number): number
	return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2 + (az - bz) ^ 2)
end

local function flatten(tree: TreeShape.Tree): { number }
	local out: { number } = {}
	for _, s in tree.segments do
		for _, v in { s.x0, s.y0, s.z0, s.x1, s.y1, s.z1, s.r0, s.r1 } do
			table.insert(out, v)
		end
	end
	for _, t in tree.tufts do
		for _, v in { t.x, t.y, t.z, t.size } do
			table.insert(out, v)
		end
	end
	return out
end

local function same(a: { number }, b: { number }): boolean
	if #a ~= #b then
		return false
	end
	for i, v in a do
		if v ~= b[i] then
			return false
		end
	end
	return true
end

for _, style in { "round", "bare", "blossom" } :: { TreeShape.Style } do
	local bad: { [string]: number } = {}
	local function expect(name: string, cond: boolean, seed: number)
		if not cond and bad[name] == nil then
			bad[name] = seed
		end
	end
	local different, forked = 0, 0
	local lowest, highest, widest = math.huge, 0, 0
	local previous: { number } = {}

	for seed = -20, SEEDS do
		local tree = TreeShape.grow(seed, style)
		local numbers = flatten(tree)
		expect("same seed, same tree", same(numbers, flatten(TreeShape.grow(seed, style))), seed)
		if not same(numbers, previous) then
			different += 1
		end
		previous = numbers
		for _, v in numbers do
			expect("no NaN or infinity", v == v and math.abs(v) < 1000, seed)
		end

		local limit = LIMITS[style]
		expect("segment budget", #tree.segments <= limit.segments and #tree.segments >= 4, seed)
		expect("tuft budget", #tree.tufts <= limit.tufts, seed)
		expect("visible crown", #tree.tufts >= (if style == "bare" then 2 else 12), seed)

		local trunk = tree.segments[1]
		expect("trunk foot at the origin", trunk.x0 == 0 and trunk.y0 == 0 and trunk.z0 == 0, seed)
		expect("trunk reaches branch height", tree.segments[2].y1 >= 6 and tree.segments[2].y1 <= 7.5, seed)

		local top, maxKids = 0, 0
		for i, s in tree.segments do
			expect("radii positive", s.r0 > 0 and s.r1 > 0, seed)
			expect("no zero-length segment", gap(s.x0, s.y0, s.z0, s.x1, s.y1, s.z1) > 0.3, seed)
			top = math.max(top, s.y1)
			if i > 2 then
				expect("branches at least 6 up", s.y0 >= 6 and s.y1 >= 6, seed)
				lowest = math.min(lowest, s.y0, s.y1)
				local joined = false
				for j = 2, i - 1 do
					local parent = tree.segments[j]
					if s.x0 == parent.x1 and s.y0 == parent.y1 and s.z0 == parent.z1 then
						joined = true
					end
				end
				expect("every branch starts where an earlier one ends", joined, seed)
			end
			-- Pipe model: end area of the parent = sum of the children's start areas.
			local sum, kids = 0, 0
			for _, child in tree.segments do
				if child ~= s and child.x0 == s.x1 and child.y0 == s.y1 and child.z0 == s.z1 then
					sum += child.r0 ^ 2
					kids += 1
				end
			end
			if i > 1 and kids > 0 then
				expect("pipe model", math.abs(s.r1 ^ 2 - sum) < 1e-9, seed)
			elseif i > 1 and style ~= "bare" then
				local covered = false
				for _, t in tree.tufts do
					covered = covered or gap(t.x, t.y, t.z, s.x1, s.y1, s.z1) <= t.size / 2
				end
				expect("no naked branch tips", covered, seed)
			end
			maxKids = math.max(maxKids, kids)
		end
		if maxKids >= 2 then
			forked += 1
		end

		for i, t in tree.tufts do
			-- On a branch end, or growing out of a bigger ball.
			local touches = false
			for j = 1, i - 1 do
				local other = tree.tufts[j]
				touches = touches or gap(t.x, t.y, t.z, other.x, other.y, other.z) < (t.size + other.size) * 0.45
			end
			for _, s in tree.segments do
				touches = touches or gap(t.x, t.y, t.z, s.x1, s.y1, s.z1) <= t.size * 0.45
			end
			expect("no tuft floats", touches, seed)
			expect("tufts clear of heads", t.y - t.size / 2 >= 7 - 1e-9, seed)
			top = math.max(top, t.y + t.size / 2)
			widest = math.max(widest, math.sqrt(t.x ^ 2 + t.z ^ 2) + t.size / 2)
		end
		expect("about 12 tall", top >= 9.3 and top <= 12.7, seed)
		highest = math.max(highest, top)
	end

	for name, seed in bad do
		print(`FAIL: {style}: {name} (first at seed {seed})`)
		failed += 1
	end
	check(`{style}: per-seed rules`, next(bad) == nil)
	check(`{style}: seeds give different trees`, different > SEEDS * 0.95)
	check(`{style}: forks`, forked == SEEDS + 21)
	check(`{style}: crown radius about 5`, widest >= 3.5 and widest <= 6.6)
	print(string.format("%s: lowest branch %.2f, highest %.2f, widest %.2f", style, lowest, highest, widest))
end

-- Odd seeds must not break anything.
for _, seed in { 0 / 0, math.huge, -math.huge, 1e15, -1e15, 0.5 } do
	local tree = TreeShape.grow(seed, "round")
	check("odd seed gives a tree", #tree.segments >= 4 and #tree.tufts >= 1 and tree.segments[1].x1 == tree.segments[1].x1)
end

local roll = TreeShape.random(5)
local inside = true
for _ = 1, 1000 do
	local v = roll()
	inside = inside and v >= 0 and v <= 1
end
check("random stays between 0 and 1", inside)

print(string.format("TreeShape tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d TreeShape test(s) failed", failed))
end
