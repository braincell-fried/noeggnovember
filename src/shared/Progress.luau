--!strict
-- Progress: the math for levels, XP, pay bonuses, tool upgrades and van and polisher prices.
-- Craft XP (honest work) and Street XP (mischief) both use the same level curve.
-- Bad input never crashes; it gives the safest neutral answer (usually 0, or level 1).
-- Levels are whole numbers from 1 to MAX_LEVEL. Money is whole numbers.
-- This file makes no engine calls, so it can be tested outside Studio.

-- The shape of this module, so every function has a typed signature.
type ProgressModule = {
	MAX_LEVEL: number,
	xpFor: (level: number) -> number,
	levelOf: (xp: number) -> number,
	share: (xp: number) -> number,
	jobXp: (stars: number, tier: number) -> number,
	stealXp: (tier: number) -> number,
	payBonus: (craftLevel: number) -> number,
	fenceBonus: (streetLevel: number) -> number,
	suspicionFactor: (streetLevel: number) -> number,
	toolCost: (currentLevel: number) -> number?,
	toolPower: (level: number) -> number,
	VAN_COST: { number },
	vanCost: (currentTier: number) -> number?,
	vanLevel: (tier: number) -> number,
	POLISHER_COST: number,
	PRO_PAY: number,
}

-- The highest level a player can reach.
local MAX_LEVEL = 30

-- True for a normal number: not NaN and not infinity.
local function isFinite(x: number): boolean
	return x == x and x ~= math.huge and x ~= -math.huge
end

-- True for a normal number that is also a whole number.
local function isWhole(x: number): boolean
	return isFinite(x) and x % 1 == 0
end

-- Turns any level input into a whole level from 1 to MAX_LEVEL.
-- NaN and very small numbers count as level 1. Very big numbers count as the max.
local function clampLevel(level: number): number
	if level ~= level or level < 1 then
		return 1
	end
	if level > MAX_LEVEL then
		return MAX_LEVEL
	end
	return math.floor(level)
end

-- Total XP needed to reach a level, floor(45 * (level-1)^1.75). Level 1 needs 0 XP.
local function xpFor(level: number): number
	local l = clampLevel(level)
	return math.floor(45 * ((l - 1) ^ 1.75))
end

-- The highest level that the XP is enough for.
-- Negative XP, NaN and zero all give level 1. Infinity gives the max level.
local function levelOf(xp: number): number
	local level = 1
	for candidate = 2, MAX_LEVEL do
		if xp >= xpFor(candidate) then
			level = candidate
		else
			break
		end
	end
	return level
end

-- How far the XP is through the current level, from 0 to 1.
-- At the max level this is always 1. NaN gives 0.
local function share(xp: number): number
	if xp ~= xp then
		return 0
	end
	local level = levelOf(xp)
	if level >= MAX_LEVEL then
		return 1
	end
	local start = xpFor(level)
	local goal = xpFor(level + 1)
	local progress = (math.max(xp, start) - start) / (goal - start)
	return math.clamp(progress, 0, 1)
end

-- XP for a finished job, by star rating and by the city tier.
-- Stars 1 to 5 give 0, 3, 10, 18 and 25 before the tier. Stars or tier that are not whole numbers give 0.
local STAR_XP = { 0, 3, 10, 18, 25 }

local function jobXp(stars: number, tier: number): number
	if not isWhole(stars) or not isWhole(tier) or tier < 0 then
		return 0
	end
	local base = STAR_XP[stars]
	if base == nil then
		return 0
	end
	return base * tier
end

-- Street XP for a steal, by the city tier. Bad tier gives 0.
local function stealXp(tier: number): number
	if not isWhole(tier) or tier < 0 then
		return 0
	end
	return 25 * tier
end

-- Extra pay share from craft level: 1% for each level above 1, at most 25%.
local function payBonus(craftLevel: number): number
	local l = clampLevel(craftLevel)
	return math.min(0.25, 0.01 * (l - 1))
end

-- Extra fence money from street level: 2% for each level above 1, at most 50%.
local function fenceBonus(streetLevel: number): number
	local l = clampLevel(streetLevel)
	return math.min(0.5, 0.02 * (l - 1))
end

-- How much suspicion grows when a client sees you, from street level.
-- Each level above 1 takes 1.2% off, down to 0.65 at the lowest.
local function suspicionFactor(streetLevel: number): number
	local l = clampLevel(streetLevel)
	return math.max(0.65, 1 - 0.012 * (l - 1))
end

-- Price of the next tool level, from the level you have now.
-- Levels 0 to 4 have a price (200, 600, 1800, 5400, 16200). Level 5 is the top, so it gives nil.
-- Bad input gives nil.
local TOOL_COSTS = { 200, 600, 1800, 5400, 16200 }

local function toolCost(currentLevel: number): number?
	if not isWhole(currentLevel) or currentLevel < 0 or currentLevel > 4 then
		return nil
	end
	return TOOL_COSTS[currentLevel + 1]
end

-- Cleaning power of a tool at a level. Each level adds 15%. Levels are kept between 0 and 5.
local function toolPower(level: number): number
	local l: number
	if level ~= level or level < 0 then
		l = 0
	elseif level > 5 then
		l = 5
	else
		l = math.floor(level)
	end
	return 1 + 0.15 * l
end

-- Price of the next van, from the van tier you have now.
-- Tiers 0 to 2 have a price (1200, 8000, 40000). Tier 3 is the top, so it gives nil.
-- Bad input gives nil.
local VAN_COST = { 1200, 8000, 40000 }

local function vanCost(currentTier: number): number?
	if not isWhole(currentTier) or currentTier < 0 or currentTier > 2 then
		return nil
	end
	return VAN_COST[currentTier + 1]
end

-- The Craft or Street level you need before you can buy a van, by van number (1, 2 or 3).
-- Van 1 needs no level. Van 2 needs level 12 and van 3 needs level 20 (the higher of Craft and Street).
-- Bad input: NaN and numbers below 2 give 1 (no level needed); anything else that is not 2 gives 20.
local function vanLevel(tier: number): number
	if tier ~= tier or tier < 2 then
		return 1
	elseif tier == 2 then
		return 12
	end
	return 20
end

local Progress: ProgressModule = {
	MAX_LEVEL = MAX_LEVEL,
	xpFor = xpFor,
	levelOf = levelOf,
	share = share,
	jobXp = jobXp,
	stealXp = stealXp,
	payBonus = payBonus,
	fenceBonus = fenceBonus,
	suspicionFactor = suspicionFactor,
	toolCost = toolCost,
	toolPower = toolPower,
	VAN_COST = VAN_COST,
	vanCost = vanCost,
	vanLevel = vanLevel,
	POLISHER_COST = 6000,
	PRO_PAY = 0.25,
}

return Progress
