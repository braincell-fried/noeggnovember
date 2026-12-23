--!strict
-- Farm: the seeds, plot prices and growth times for the garage plant beds.
-- Times are unix seconds passed in by the caller. Plants grow by time alone,
-- so leaving the game never makes them wither.
-- Bad input never crashes; it gives the safest answer (usually 0, false or nil).
-- This file makes no engine calls, so it can be tested outside Studio.

-- One kind of seed. Money is whole numbers. Growth is in minutes. Boost is a pay share.
export type Seed = {
	id: string,
	name: string,
	minutes: number,
	cost: number,
	sell: number,
	boost: number,
	craftLevel: number,
}

-- The shape of this module, so every function has a typed signature.
type FarmModule = {
	SEEDS: { Seed },
	MAX_PLOTS: number,
	seed: (id: string) -> Seed?,
	growth: (id: string, plantedAt: number, now: number) -> number,
	isReady: (id: string, plantedAt: number, now: number) -> boolean,
	secondsLeft: (id: string, plantedAt: number, now: number) -> number,
	plotCost: (currentCount: number) -> number?,
}

-- The most plots a garage can have.
local MAX_PLOTS = 8

-- The seeds, in shop order from the cheapest to the most expensive.
local SEEDS: { Seed } = {
	{ id = "sprout", name = "Carnauba Sprout", minutes = 5, cost = 20, sell = 45, boost = 0.10, craftLevel = 1 },
	{ id = "honey", name = "Beeswax Hive", minutes = 30, cost = 60, sell = 190, boost = 0.20, craftLevel = 3 },
	{ id = "candle", name = "Candle Cactus", minutes = 120, cost = 220, sell = 800, boost = 0.35, craftLevel = 6 },
	{ id = "golden", name = "Golden Carnauba", minutes = 480, cost = 900, sell = 3600, boost = 0.60, craftLevel = 10 },
}

-- Quick lookup from a seed id to its seed.
local byId: { [string]: Seed } = {}
for _, entry in ipairs(SEEDS) do
	byId[entry.id] = entry
end

-- Price of the next plot, from how many plots you have now. Nothing past 8 plots, so 8 gives nil.
local PLOT_COSTS: { [number]: number } = {
	[3] = 500,
	[4] = 1500,
	[5] = 4500,
	[6] = 13500,
	[7] = 40500,
}

-- True for a normal number: not NaN and not infinity.
local function isFinite(x: number): boolean
	return x == x and x ~= math.huge and x ~= -math.huge
end

-- True for a normal number that is also a whole number.
local function isWhole(x: number): boolean
	return isFinite(x) and x % 1 == 0
end

-- Seconds since a plant was put in the ground.
-- Returns nil when the plant time is not a real planting time (0 or less, NaN, infinity) or now is bad.
-- A time in the future counts as 0 seconds.
local function elapsedSince(plantedAt: number, now: number): number?
	if not isFinite(plantedAt) or not isFinite(now) or plantedAt <= 0 then
		return nil
	end
	return math.max(0, now - plantedAt)
end

-- The seed with this id, or nil when there is no such seed.
local function seed(id: string): Seed?
	return byId[id]
end

-- How grown a plant is, from 0 (just planted) to 1 (ready).
-- An unknown seed or a bad planting time gives 0.
local function growth(id: string, plantedAt: number, now: number): number
	local s = byId[id]
	local elapsed = elapsedSince(plantedAt, now)
	if s == nil or elapsed == nil then
		return 0
	end
	return math.clamp(elapsed / (s.minutes * 60), 0, 1)
end

-- True once the plant has finished growing. Unknown seeds and bad planting times give false.
local function isReady(id: string, plantedAt: number, now: number): boolean
	local s = byId[id]
	local elapsed = elapsedSince(plantedAt, now)
	if s == nil or elapsed == nil then
		return false
	end
	return elapsed >= s.minutes * 60
end

-- Whole seconds still to wait, rounded up. Zero once the plant is ready.
-- An unknown seed gives 0. A bad planting time gives the full growth time, as if it were planted now.
local function secondsLeft(id: string, plantedAt: number, now: number): number
	local s = byId[id]
	if s == nil then
		return 0
	end
	local duration = s.minutes * 60
	local elapsed = elapsedSince(plantedAt, now)
	if elapsed == nil then
		return duration
	end
	return math.max(0, math.ceil(duration - elapsed))
end

-- Price of the next plot. Bad input and the maximum (8 plots) give nil.
local function plotCost(currentCount: number): number?
	if not isWhole(currentCount) then
		return nil
	end
	return PLOT_COSTS[currentCount]
end

local Farm: FarmModule = {
	SEEDS = SEEDS,
	MAX_PLOTS = MAX_PLOTS,
	seed = seed,
	growth = growth,
	isReady = isReady,
	secondsLeft = secondsLeft,
	plotCost = plotCost,
}

return Farm
