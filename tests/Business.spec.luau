--!strict
-- Tests for Business. Plain Luau, no test framework.
-- Run this file with a Luau runner that supports require-by-string.

local Business = require("../src/shared/Business")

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

-- Zero divided by zero gives NaN (not a number).
local NAN = 0 / 0
local INF = math.huge

-- Constants
check("MAX_LEVEL is 10", Business.MAX_LEVEL == 10)
check("CAP_HOURS is 8", Business.CAP_HOURS == 8)

-- cost: clean is floor(2000 * 2.1^level), shady is 80% of clean
check("cost: clean level 0 is 2000", Business.cost("clean", 0) == 2000)
check("cost: clean level 1 is 4200", Business.cost("clean", 1) == 4200)
check("cost: clean level 2 is 8820", Business.cost("clean", 2) == 8820)
check("cost: clean level 3 is 18522 (exact, no float drift)", Business.cost("clean", 3) == 18522)
check("cost: clean level 4 is 38896", Business.cost("clean", 4) == 38896)
check("cost: clean level 8 is 756457", Business.cost("clean", 8) == 756457)
check("cost: clean level 9 is 1588560", Business.cost("clean", 9) == 1588560)
check("cost: clean level 10 (max) gives nil", Business.cost("clean", 10) == nil)
check("cost: shady level 0 is 1600", Business.cost("shady", 0) == 1600)
check("cost: shady level 1 is 3360", Business.cost("shady", 1) == 3360)
check("cost: shady level 3 is 14817", Business.cost("shady", 3) == 14817)
check("cost: shady level 9 is 1270848", Business.cost("shady", 9) == 1270848)
check("cost: shady level 10 (max) gives nil", Business.cost("shady", 10) == nil)
check("cost: negative level gives nil", Business.cost("clean", -1) == nil)
check("cost: fractional level gives nil", Business.cost("clean", 0.5) == nil)
check("cost: NaN level gives nil", Business.cost("shady", NAN) == nil)
check("cost: infinite level gives nil", Business.cost("clean", INF) == nil)

-- levelNeeded: 1 + 2 x current level
check("levelNeeded: clean at level 0 needs 1", Business.levelNeeded("clean", 0) == 1)
check("levelNeeded: shady at level 0 needs 1", Business.levelNeeded("shady", 0) == 1)
check("levelNeeded: clean at level 1 needs 3", Business.levelNeeded("clean", 1) == 3)
check("levelNeeded: shady at level 4 needs 9", Business.levelNeeded("shady", 4) == 9)
check("levelNeeded: level 9 needs 19", Business.levelNeeded("clean", 9) == 19)
check("levelNeeded: level 10 needs 21", Business.levelNeeded("clean", 10) == 21)
check("levelNeeded: level above max gives math.huge", Business.levelNeeded("clean", 11) == INF)
check("levelNeeded: negative level gives math.huge", Business.levelNeeded("clean", -1) == INF)
check("levelNeeded: fractional level gives math.huge", Business.levelNeeded("shady", 0.5) == INF)
check("levelNeeded: NaN level gives math.huge", Business.levelNeeded("clean", NAN) == INF)

-- perHour: 0 at level 0; clean is floor(300 * 1.7^(level-1)); shady is 120% of clean
check("perHour: clean level 0 is 0", Business.perHour("clean", 0) == 0)
check("perHour: shady level 0 is 0", Business.perHour("shady", 0) == 0)
check("perHour: clean level 1 is 300", Business.perHour("clean", 1) == 300)
check("perHour: clean level 2 is 510", Business.perHour("clean", 2) == 510)
check("perHour: clean level 3 is 867 (exact, no float drift)", Business.perHour("clean", 3) == 867)
check("perHour: clean level 4 is 1473", Business.perHour("clean", 4) == 1473)
check("perHour: clean level 10 is 35576", Business.perHour("clean", 10) == 35576)
check("perHour: shady level 1 is 360", Business.perHour("shady", 1) == 360)
check("perHour: shady level 3 is 1040", Business.perHour("shady", 3) == 1040)
check("perHour: shady level 10 is 42691", Business.perHour("shady", 10) == 42691)
check("perHour: level 11 gives 0", Business.perHour("clean", 11) == 0)
check("perHour: negative level gives 0", Business.perHour("clean", -1) == 0)
check("perHour: fractional level gives 0", Business.perHour("clean", 1.5) == 0)
check("perHour: NaN level gives 0", Business.perHour("shady", NAN) == 0)

-- earned: cash since the last collect, capped at 8 hours
check("earned: one whole hour of clean level 1 is 300", (Business.earned(1, 0, 1000, 1000 + 3600)) == 300)
local amount, full = Business.earned(1, 0, 1000, 1000 + 3600)
check("earned: one hour is not full", full == false)

amount, full = Business.earned(1, 1, 1000, 1000 + 1800)
check("earned: half an hour of clean 1 and shady 1 is 330", amount == 330 and full == false)

amount, full = Business.earned(3, 3, 1000, 1000 + 7200)
check("earned: two hours of clean 3 and shady 3 is 3814", amount == 3814 and full == false)

amount, full = Business.earned(1, 0, 1000, 1000 + 90)
check("earned: 90 seconds of clean 1 rounds down to 7", amount == 7 and full == false)

amount, full = Business.earned(1, 0, 1000, 1000 + 8 * 3600 - 1)
check("earned: just under the cap is 2399 and not full", amount == 2399 and full == false)

amount, full = Business.earned(1, 0, 1000, 1000 + 8 * 3600)
check("earned: exactly 8 hours is 2400 and full", amount == 2400 and full == true)

amount, full = Business.earned(1, 0, 1000, 1000 + 40 * 3600)
check("earned: far past the cap still pays only 8 hours and is full", amount == 2400 and full == true)

amount, full = Business.earned(10, 10, 1000, 1000 + 3600)
check("earned: one hour at level 10 both lines is 78267", amount == 78267 and full == false)

amount, full = Business.earned(0, 0, 1000, 5000)
check("earned: no levels gives 0", amount == 0 and full == false)

amount, full = Business.earned(1, 0, 0, 5000)
check("earned: since 0 (never collected) gives 0", amount == 0 and full == false)

amount, full = Business.earned(1, 0, -5, 5000)
check("earned: negative since gives 0", amount == 0 and full == false)

amount, full = Business.earned(1, 0, 2000, 1000)
check("earned: now before since gives 0", amount == 0 and full == false)

amount, full = Business.earned(1, 0, 1000, 1000)
check("earned: same time gives 0", amount == 0 and full == false)

amount, full = Business.earned(1, 0, NAN, 5000)
check("earned: NaN since gives 0", amount == 0 and full == false)

amount, full = Business.earned(1, 0, 1000, INF)
check("earned: infinite now gives 0", amount == 0 and full == false)

amount, full = Business.earned(NAN, 0, 1000, 4600)
check("earned: NaN level counts as 0 for that line", amount == 0 and full == false)

-- Summary
print(string.format("Business tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d Business test(s) failed", failed))
end
