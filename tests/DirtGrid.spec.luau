--!strict
-- Tests for DirtGrid. Plain Luau, no test framework.
-- Run this file with a Luau runner that supports require-by-string.

local DirtGrid = require("../src/shared/DirtGrid")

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

-- True when two numbers match within a tiny rounding margin.
local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-9
end

-- Zero divided by zero gives NaN (not a number).
local NAN = 0 / 0

-- True when DirtGrid.new raises an error for this count.
local function badCount(count: number): boolean
	local ok = pcall(DirtGrid.new, count)
	return not ok
end

-- Defaults
local g = DirtGrid.new(4)
check("new: count is stored", g.count == 4)
check("new: default dirt is 1", DirtGrid.getDirt(g, 1) == 1)
check("new: default percent is 0", near(DirtGrid.cleanPercent(g), 0))

-- Start value clamping
local high = DirtGrid.new(3, 2)
check("new: startDirt above 1 clamps to 1", DirtGrid.getDirt(high, 2) == 1)
local low = DirtGrid.new(3, -1)
check("new: startDirt below 0 clamps to 0", DirtGrid.getDirt(low, 2) == 0)
check("new: startDirt 0 gives 100% clean", near(DirtGrid.cleanPercent(low), 100))
local half = DirtGrid.new(3, 0.5)
check("new: startDirt 0.5 is kept", near(DirtGrid.getDirt(half, 3), 0.5))
check("new: NaN startDirt uses default 1", DirtGrid.getDirt(DirtGrid.new(3, NAN), 1) == 1)

-- Invalid counts must raise an error
check("new: count 0 errors", badCount(0))
check("new: negative count errors", badCount(-3))
check("new: fractional count errors", badCount(2.5))
check("new: NaN count errors", badCount(NAN))
check("new: infinite count errors", badCount(math.huge))

-- Clean lowers dirt and clamps at 0
local c = DirtGrid.new(4)
local after = DirtGrid.clean(c, 1, 0.34)
check("clean: returns new dirt", near(after, 0.66))
check("clean: stored value matches", near(DirtGrid.getDirt(c, 1), 0.66))
check("clean: other patches untouched", DirtGrid.getDirt(c, 2) == 1)
check("clean: over-clean clamps and returns 0", DirtGrid.clean(c, 1, 5) == 0)
check("clean: getDirt is 0 after clamp", DirtGrid.getDirt(c, 1) == 0)
check("clean: cleaning a clean patch stays 0", DirtGrid.clean(c, 1, 0.5) == 0)

-- Negative and NaN amounts
local n = DirtGrid.new(4)
check("clean: negative amount changes nothing", DirtGrid.clean(n, 1, -0.5) == 1)
check("clean: negative amount leaves dirt at 1", DirtGrid.getDirt(n, 1) == 1)
check("clean: NaN amount returns -1", DirtGrid.clean(n, 1, NAN) == -1)
check("clean: NaN amount changes nothing", DirtGrid.getDirt(n, 1) == 1)

-- Invalid indexes: 0, past the end (count + 1), fractional, NaN, negative
local bad = DirtGrid.new(4)
local beforePercent = DirtGrid.cleanPercent(bad)
local allInvalidReturnMinusOne = true
for _, idx in ipairs({ 0, 5, 1.5, NAN, -1 }) do
	if DirtGrid.clean(bad, idx, 0.5) ~= -1 then
		allInvalidReturnMinusOne = false
	end
	if DirtGrid.getDirt(bad, idx) ~= -1 then
		allInvalidReturnMinusOne = false
	end
end
check("invalid index: clean and getDirt return -1", allInvalidReturnMinusOne)
check(
	"invalid index: nothing changed",
	near(DirtGrid.cleanPercent(bad), beforePercent) and DirtGrid.getDirt(bad, 1) == 1 and DirtGrid.getDirt(bad, 4) == 1
)

-- cleanPercent at 0, partial and 100
local p = DirtGrid.new(4)
check("percent: all dirty is 0", near(DirtGrid.cleanPercent(p), 0))
DirtGrid.clean(p, 1, 1)
check("percent: one of four cleaned is 25", near(DirtGrid.cleanPercent(p), 25))
DirtGrid.clean(p, 2, 1)
DirtGrid.clean(p, 3, 1)
DirtGrid.clean(p, 4, 1)
check("percent: all cleaned is 100", near(DirtGrid.cleanPercent(p), 100))

-- isClean threshold edge: 19 of 20 patches clean gives exactly 95%
local e = DirtGrid.new(20)
for i = 2, 20 do
	DirtGrid.clean(e, i, 1)
end
check("isClean: exactly 95% passes threshold 95", DirtGrid.isClean(e, 95))
check("isClean: exactly 95% fails threshold 95.5", not DirtGrid.isClean(e, 95.5))
DirtGrid.clean(e, 1, 0.5) -- half of the last dirty patch removed: 97.5%
check("isClean: 97.5% passes threshold 95", DirtGrid.isClean(e, 95))

local f = DirtGrid.new(20)
for i = 3, 20 do
	DirtGrid.clean(f, i, 1)
end
check("isClean: 90% fails threshold 95", not DirtGrid.isClean(f, 95))
check("isClean: NaN threshold returns false", not DirtGrid.isClean(f, NAN))

-- reset
local r = DirtGrid.new(4)
DirtGrid.clean(r, 1, 1)
DirtGrid.reset(r)
check("reset: back to default dirt 1", DirtGrid.getDirt(r, 1) == 1 and near(DirtGrid.cleanPercent(r), 0))
DirtGrid.reset(r, 0.25)
check("reset: custom start 0.25", near(DirtGrid.getDirt(r, 4), 0.25))
DirtGrid.reset(r, 0)
check("reset: start 0 makes everything clean", near(DirtGrid.cleanPercent(r), 100))

-- Summary
print(string.format("DirtGrid tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d DirtGrid test(s) failed", failed))
end
