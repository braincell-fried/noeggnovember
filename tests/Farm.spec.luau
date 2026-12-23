--!strict
-- Tests for Farm. Plain Luau, no test framework.
-- Run this file with a Luau runner that supports require-by-string.

local Farm = require("../src/shared/Farm")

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

-- True when two decimal numbers are within a tiny tolerance of each other.
local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-9
end

-- Zero divided by zero gives NaN (not a number).
local NAN = 0 / 0
local INF = math.huge

-- Constants and the seed list
check("MAX_PLOTS is 8", Farm.MAX_PLOTS == 8)
check("SEEDS has four seeds", #Farm.SEEDS == 4)
check("SEEDS are in order sprout, honey, candle, golden", Farm.SEEDS[1].id == "sprout" and Farm.SEEDS[2].id == "honey" and Farm.SEEDS[3].id == "candle" and Farm.SEEDS[4].id == "golden")

local sprout = Farm.SEEDS[1]
check("sprout: name, time, cost, sell, boost, level", sprout.name == "Carnauba Sprout" and sprout.minutes == 5 and sprout.cost == 20 and sprout.sell == 45 and near(sprout.boost, 0.10) and sprout.craftLevel == 1)

local honey = Farm.SEEDS[2]
check("honey: name, time, cost, sell, boost, level", honey.name == "Beeswax Hive" and honey.minutes == 30 and honey.cost == 60 and honey.sell == 190 and near(honey.boost, 0.20) and honey.craftLevel == 3)

local candle = Farm.SEEDS[3]
check("candle: name, time, cost, sell, boost, level", candle.name == "Candle Cactus" and candle.minutes == 120 and candle.cost == 220 and candle.sell == 800 and near(candle.boost, 0.35) and candle.craftLevel == 6)

local golden = Farm.SEEDS[4]
check("golden: name, time, cost, sell, boost, level", golden.name == "Golden Carnauba" and golden.minutes == 480 and golden.cost == 900 and golden.sell == 3600 and near(golden.boost, 0.60) and golden.craftLevel == 10)

-- seed lookup
local foundSprout = Farm.seed("sprout")
check("seed: finds sprout by id", foundSprout ~= nil and foundSprout.minutes == 5)
local foundGolden = Farm.seed("golden")
check("seed: finds golden by id", foundGolden ~= nil and foundGolden.craftLevel == 10)
check("seed: unknown id gives nil", Farm.seed("pumpkin") == nil)
check("seed: empty id gives nil", Farm.seed("") == nil)

-- growth: 0 at planting, 1 when ready, grows by time only
check("growth: just planted is 0", Farm.growth("sprout", 1000, 1000) == 0)
check("growth: half way through sprout (150 of 300 seconds) is 0.5", near(Farm.growth("sprout", 1000, 1150), 0.5))
check("growth: exactly ready is 1", Farm.growth("sprout", 1000, 1300) == 1)
check("growth: long after ready stays at 1", Farm.growth("sprout", 1000, 999999) == 1)
check("growth: a planting time in the future counts as 0", Farm.growth("sprout", 1000, 500) == 0)
check("growth: unknown seed gives 0", Farm.growth("pumpkin", 1000, 1300) == 0)
check("growth: planting time 0 (never planted) gives 0", Farm.growth("sprout", 0, 1300) == 0)
check("growth: negative planting time gives 0", Farm.growth("sprout", -50, 1300) == 0)
check("growth: NaN planting time gives 0", Farm.growth("sprout", NAN, 1300) == 0)
check("growth: NaN now gives 0", Farm.growth("sprout", 1000, NAN) == 0)
check("growth: infinite now gives 0", Farm.growth("sprout", 1000, INF) == 0)
check("growth: golden 240 of 28800 seconds is 1/120", near(Farm.growth("golden", 1000, 1000 + 240), 240 / 28800))

-- isReady
check("isReady: one second short is not ready", Farm.isReady("sprout", 1000, 1299) == false)
check("isReady: exactly at the end is ready", Farm.isReady("sprout", 1000, 1300) == true)
check("isReady: long after is ready", Farm.isReady("sprout", 1000, 5000) == true)
check("isReady: unknown seed is not ready", Farm.isReady("pumpkin", 1000, 5000) == false)
check("isReady: planting time 0 is not ready", Farm.isReady("sprout", 0, 5000) == false)
check("isReady: NaN now is not ready", Farm.isReady("sprout", 1000, NAN) == false)

-- secondsLeft: whole seconds, rounded up, never below 0
check("secondsLeft: just planted is the full 300 seconds", Farm.secondsLeft("sprout", 1000, 1000) == 300)
check("secondsLeft: 100 seconds in leaves 200", Farm.secondsLeft("sprout", 1000, 1100) == 200)
check("secondsLeft: a fraction of a second rounds up", Farm.secondsLeft("sprout", 1000, 1100.5) == 200)
check("secondsLeft: ready gives 0", Farm.secondsLeft("sprout", 1000, 1300) == 0)
check("secondsLeft: long after ready is still 0", Farm.secondsLeft("sprout", 1000, 2000) == 0)
check("secondsLeft: planting time in the future counts as just planted", Farm.secondsLeft("sprout", 1000, 500) == 300)
check("secondsLeft: unknown seed gives 0", Farm.secondsLeft("pumpkin", 1000, 1100) == 0)
check("secondsLeft: planting time 0 gives the full growth time", Farm.secondsLeft("sprout", 0, 1100) == 300)
check("secondsLeft: NaN now gives the full growth time", Farm.secondsLeft("sprout", 1000, NAN) == 300)

-- plotCost
check("plotCost: 2 plots gives nil (not a real count)", Farm.plotCost(2) == nil)
check("plotCost: 3 plots costs 500", Farm.plotCost(3) == 500)
check("plotCost: 4 plots costs 1500", Farm.plotCost(4) == 1500)
check("plotCost: 5 plots costs 4500", Farm.plotCost(5) == 4500)
check("plotCost: 6 plots costs 13500", Farm.plotCost(6) == 13500)
check("plotCost: 7 plots costs 40500", Farm.plotCost(7) == 40500)
check("plotCost: 8 plots (the max) gives nil", Farm.plotCost(8) == nil)
check("plotCost: negative count gives nil", Farm.plotCost(-1) == nil)
check("plotCost: fractional count gives nil", Farm.plotCost(3.5) == nil)
check("plotCost: NaN gives nil", Farm.plotCost(NAN) == nil)
check("plotCost: infinity gives nil", Farm.plotCost(INF) == nil)

-- Summary
print(string.format("Farm tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d Farm test(s) failed", failed))
end
