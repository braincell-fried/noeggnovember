--!strict
-- DirtGrid: pure logic for a row of dirt patches.
-- Each patch holds a dirt amount: 1 = fully dirty, 0 = clean.
-- This file makes no engine calls, so it can be tested outside Studio.

-- The grid: dirt amounts for patches 1..count, plus the patch count.
export type Grid = {
	dirt: { number },
	count: number,
}

-- The shape of this module, so every function has a typed signature.
type DirtGridModule = {
	new: (count: number, startDirt: number?) -> Grid,
	clean: (grid: Grid, index: number, amount: number) -> number,
	getDirt: (grid: Grid, index: number) -> number,
	cleanPercent: (grid: Grid) -> number,
	isClean: (grid: Grid, threshold: number) -> boolean,
	reset: (grid: Grid, startDirt: number?) -> (),
}

-- Turns a starting dirt value into a safe number from 0 to 1.
-- A missing value or NaN gives the default, 1.
local function normaliseDirt(value: number?): number
	if value == nil or value ~= value then
		return 1
	end
	return math.clamp(value, 0, 1)
end

-- True only when index is a whole number from 1 to grid.count.
local function isValidIndex(grid: Grid, index: number): boolean
	if index ~= index then
		return false
	end
	return index % 1 == 0 and index >= 1 and index <= grid.count
end

-- Makes a new grid of `count` patches, all starting at `startDirt`.
local function new(count: number, startDirt: number?): Grid
	-- count must be a whole number of at least 1. NaN fails these checks too.
	if count ~= count or count < 1 or count % 1 ~= 0 then
		error("DirtGrid.new: count must be a whole number of at least 1", 2)
	end

	local start = normaliseDirt(startDirt)
	local dirt: { number } = {}
	for i = 1, count do
		dirt[i] = start
	end
	return { dirt = dirt, count = count }
end

-- Lowers the dirt on one patch by `amount`. Returns the new dirt value,
-- or -1 if the index is invalid or the amount is NaN (nothing changes then).
local function clean(grid: Grid, index: number, amount: number): number
	if not isValidIndex(grid, index) then
		return -1
	end
	if amount ~= amount then
		return -1
	end

	-- A negative amount removes nothing.
	local removed = math.max(amount, 0)
	-- Dirt never goes below 0.
	local newDirt = math.max(grid.dirt[index] - removed, 0)
	grid.dirt[index] = newDirt
	return newDirt
end

-- Returns the dirt on one patch, or -1 if the index is invalid.
local function getDirt(grid: Grid, index: number): number
	if not isValidIndex(grid, index) then
		return -1
	end
	return grid.dirt[index]
end

-- Returns how clean the whole grid is, from 0 to 100.
local function cleanPercent(grid: Grid): number
	if grid.count < 1 then
		return 0
	end

	-- Add up the dirt on every patch.
	local dirtTotal = 0
	for i = 1, grid.count do
		dirtTotal = dirtTotal + grid.dirt[i]
	end

	local percent = (1 - dirtTotal / grid.count) * 100
	return math.clamp(percent, 0, 100)
end

-- True when the grid is at least `threshold` percent clean.
local function isClean(grid: Grid, threshold: number): boolean
	if threshold ~= threshold then
		return false
	end
	return cleanPercent(grid) >= threshold
end

-- Sets every patch back to `startDirt` (default 1, fully dirty).
local function reset(grid: Grid, startDirt: number?): ()
	local start = normaliseDirt(startDirt)
	for i = 1, grid.count do
		grid.dirt[i] = start
	end
end

local DirtGrid: DirtGridModule = {
	new = new,
	clean = clean,
	getDirt = getDirt,
	cleanPercent = cleanPercent,
	isClean = isClean,
	reset = reset,
}

return DirtGrid
