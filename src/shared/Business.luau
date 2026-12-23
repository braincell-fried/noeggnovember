--!strict
-- Business: the math for the two company lines, clean and shady.
-- Money is whole numbers. Times are unix seconds passed in by the caller.
-- Bad input never crashes; it gives the safest answer (usually 0, or "not possible").
-- Costs and earnings use exact whole-number arithmetic, so no rounding surprises.
-- This file makes no engine calls, so it can be tested outside Studio.

-- The two company lines.
export type Line = "clean" | "shady"

-- The shape of this module, so every function has a typed signature.
type BusinessModule = {
	MAX_LEVEL: number,
	CAP_HOURS: number,
	cost: (line: Line, currentLevel: number) -> number?,
	levelNeeded: (line: Line, currentLevel: number) -> number,
	perHour: (line: Line, level: number) -> number,
	earned: (clean: number, shady: number, since: number, now: number) -> (number, boolean),
}

-- The highest level of each line.
local MAX_LEVEL = 10

-- A line stops earning after this many hours until it is collected.
local CAP_HOURS = 8

-- True for a normal number: not NaN and not infinity.
local function isFinite(x: number): boolean
	return x == x and x ~= math.huge and x ~= -math.huge
end

-- True for a normal number that is also a whole number.
local function isWhole(x: number): boolean
	return isFinite(x) and x % 1 == 0
end

-- Rounds a non-negative whole number down when divided by a positive whole number.
-- The remainder is taken with % (exact for whole numbers this size), so no float error creeps in.
local function floorDiv(a: number, b: number): number
	return (a - a % b) / b
end

-- Computes floor(start * (ratioNum / ratioDen) ^ steps) with whole numbers only.
-- The numerator and denominator are kept whole and divided once at the end, so there is no rounding drift.
-- Only used with small steps, so the numbers stay far below the exact limit of a double.
local function growFloor(start: number, ratioNum: number, ratioDen: number, steps: number): number
	local num = start
	local den = 1
	for _ = 1, steps do
		num *= ratioNum
		den *= ratioDen
	end
	return floorDiv(num, den)
end

-- Price of the clean line's next level from a level, floor(2000 * 2.1^level).
local function cleanCost(level: number): number
	return growFloor(2000, 21, 10, level)
end

-- Earnings per hour of the clean line at a level, floor(300 * 1.6^(level-1)).
-- With 1.6 two full businesses earn about a fifth of what a top player makes by working.
local function cleanPerHour(level: number): number
	return growFloor(300, 16, 10, level - 1)
end

-- Price of the next level for a line, from the level you have now.
-- Shady costs 80% of clean. Level 10 is the top, so it gives nil. Bad input gives nil.
local function cost(line: Line, currentLevel: number): number?
	if not isWhole(currentLevel) or currentLevel < 0 or currentLevel >= MAX_LEVEL then
		return nil
	end
	if line == "clean" then
		return cleanCost(currentLevel)
	end
	if line == "shady" then
		return floorDiv(cleanCost(currentLevel) * 8, 10)
	end
	return nil
end

-- The stat level you need to buy the next level of a line.
-- It is 1 + 2 x the current level. Clean needs craft level, shady needs street level.
-- Bad input gives math.huge, so the level can never be bought.
local function levelNeeded(line: Line, currentLevel: number): number
	if not isWhole(currentLevel) or currentLevel < 0 or currentLevel > MAX_LEVEL then
		return math.huge
	end
	return 1 + currentLevel * 2
end

-- Cash per hour that a line makes at a level. Level 0 makes nothing.
-- Shady makes 120% of clean at the same level. Levels outside 0 to 10 give 0.
local function perHour(line: Line, level: number): number
	if not isWhole(level) or level < 1 or level > MAX_LEVEL then
		return 0
	end
	local clean = cleanPerHour(level)
	if line == "clean" then
		return clean
	end
	if line == "shady" then
		return floorDiv(clean * 12, 10)
	end
	return 0
end

-- Cash waiting in the company since the last collect.
-- since is the unix time of the last collect, now is the current unix time.
-- The company stops counting after CAP_HOURS. isFull is true once that cap is reached.
-- A missing or future since, or a bad time, gives 0 and not full.
local function earned(clean: number, shady: number, since: number, now: number): (number, boolean)
	if not isFinite(since) or not isFinite(now) or since <= 0 or now < since then
		return 0, false
	end
	local rate = perHour("clean", clean) + perHour("shady", shady)
	local cap = CAP_HOURS * 3600
	local elapsed = now - since
	local isFull = elapsed >= cap
	if isFull then
		elapsed = cap
	end
	return math.floor(rate * elapsed / 3600), isFull
end

local Business: BusinessModule = {
	MAX_LEVEL = MAX_LEVEL,
	CAP_HOURS = CAP_HOURS,
	cost = cost,
	levelNeeded = levelNeeded,
	perHour = perHour,
	earned = earned,
}

return Business
