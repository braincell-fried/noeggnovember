--!strict
-- Tests for Progress. Plain Luau, no test framework.
-- Run this file with a Luau runner that supports require-by-string.

local Progress = require("../src/shared/Progress")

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

-- Constants
check("MAX_LEVEL is 30", Progress.MAX_LEVEL == 30)
check("POLISHER_COST is 6000", Progress.POLISHER_COST == 6000)
check("PRO_PAY is 0.25", near(Progress.PRO_PAY, 0.25))
check("VAN_COST has three prices", #Progress.VAN_COST == 3)
check("VAN_COST is 1200, 8000, 40000", Progress.VAN_COST[1] == 1200 and Progress.VAN_COST[2] == 8000 and Progress.VAN_COST[3] == 40000)

-- xpFor
check("xpFor: level 1 needs 0 XP", Progress.xpFor(1) == 0)
check("xpFor: level 2 needs 45 XP", Progress.xpFor(2) == 45)
check("xpFor: level 3 needs 151 XP", Progress.xpFor(3) == 151)
check("xpFor: level 4 needs 307 XP", Progress.xpFor(4) == 307)
check("xpFor: level 10 needs 2104 XP", Progress.xpFor(10) == 2104)
check("xpFor: level 20 needs 7780 XP", Progress.xpFor(20) == 7780)
check("xpFor: level 30 needs 16308 XP", Progress.xpFor(30) == 16308)
check("xpFor: level above 30 is clamped to 30", Progress.xpFor(31) == 16308)
check("xpFor: level 0 is clamped to 1", Progress.xpFor(0) == 0)
check("xpFor: negative level is clamped to 1", Progress.xpFor(-7) == 0)
check("xpFor: fractional level is rounded down", Progress.xpFor(2.9) == 45)
check("xpFor: NaN level counts as 1", Progress.xpFor(NAN) == 0)
check("xpFor: infinite level counts as 30", Progress.xpFor(INF) == 16308)
check("xpFor: never goes down as level rises", Progress.xpFor(5) < Progress.xpFor(6))

-- levelOf
check("levelOf: 0 XP is level 1", Progress.levelOf(0) == 1)
check("levelOf: 44 XP is still level 1", Progress.levelOf(44) == 1)
check("levelOf: 45 XP is level 2", Progress.levelOf(45) == 2)
check("levelOf: 150 XP is still level 2", Progress.levelOf(150) == 2)
check("levelOf: 151 XP is level 3", Progress.levelOf(151) == 3)
check("levelOf: 16307 XP is level 29", Progress.levelOf(16307) == 29)
check("levelOf: 16308 XP is level 30", Progress.levelOf(16308) == 30)
check("levelOf: huge XP is capped at 30", Progress.levelOf(1e9) == 30)
check("levelOf: infinite XP is 30", Progress.levelOf(INF) == 30)
check("levelOf: negative XP is level 1", Progress.levelOf(-10) == 1)
check("levelOf: NaN XP is level 1", Progress.levelOf(NAN) == 1)

-- share
check("share: 0 XP is 0 through level 1", Progress.share(0) == 0)
check("share: 22.5 XP is half way to level 2", near(Progress.share(22.5), 0.5))
check("share: exactly reaching level 2 starts it at 0", near(Progress.share(45), 0))
check("share: 80 XP is 35/106 through level 2", near(Progress.share(80), 35 / 106))
check("share: max level always gives 1", Progress.share(16308) == 1)
check("share: far above max still gives 1", Progress.share(1e9) == 1)
check("share: infinite XP gives 1", Progress.share(INF) == 1)
check("share: negative XP gives 0", Progress.share(-5) == 0)
check("share: NaN XP gives 0", Progress.share(NAN) == 0)
check("share: always between 0 and 1", Progress.share(500) >= 0 and Progress.share(500) <= 1)

-- jobXp
check("jobXp: 1 star gives 0", Progress.jobXp(1, 1) == 0)
check("jobXp: 2 stars at tier 1 gives 3", Progress.jobXp(2, 1) == 3)
check("jobXp: 3 stars at tier 1 gives 10", Progress.jobXp(3, 1) == 10)
check("jobXp: 4 stars at tier 2 gives 36", Progress.jobXp(4, 2) == 36)
check("jobXp: 5 stars at tier 3 gives 75", Progress.jobXp(5, 3) == 75)
check("jobXp: 0 stars gives 0", Progress.jobXp(0, 1) == 0)
check("jobXp: 6 stars gives 0", Progress.jobXp(6, 1) == 0)
check("jobXp: fractional stars give 0", Progress.jobXp(2.5, 1) == 0)
check("jobXp: tier 0 gives 0", Progress.jobXp(5, 0) == 0)
check("jobXp: negative tier gives 0", Progress.jobXp(5, -1) == 0)
check("jobXp: fractional tier gives 0", Progress.jobXp(5, 1.5) == 0)
check("jobXp: NaN stars give 0", Progress.jobXp(NAN, 1) == 0)
check("jobXp: NaN tier gives 0", Progress.jobXp(5, NAN) == 0)
check("jobXp: infinite tier gives 0", Progress.jobXp(5, INF) == 0)

-- stealXp
check("stealXp: tier 1 gives 25", Progress.stealXp(1) == 25)
check("stealXp: tier 3 gives 75", Progress.stealXp(3) == 75)
check("stealXp: tier 0 gives 0", Progress.stealXp(0) == 0)
check("stealXp: negative tier gives 0", Progress.stealXp(-1) == 0)
check("stealXp: fractional tier gives 0", Progress.stealXp(0.5) == 0)
check("stealXp: NaN tier gives 0", Progress.stealXp(NAN) == 0)

-- payBonus
check("payBonus: level 1 gives 0", Progress.payBonus(1) == 0)
check("payBonus: level 2 gives 1%", near(Progress.payBonus(2), 0.01))
check("payBonus: level 11 gives 10%", near(Progress.payBonus(11), 0.10))
check("payBonus: level 26 reaches the 25% cap", near(Progress.payBonus(26), 0.25))
check("payBonus: level 30 stays at 25%", near(Progress.payBonus(30), 0.25))
check("payBonus: level above 30 stays at 25%", near(Progress.payBonus(99), 0.25))
check("payBonus: level 0 gives 0", Progress.payBonus(0) == 0)
check("payBonus: negative level gives 0", Progress.payBonus(-3) == 0)
check("payBonus: NaN level gives 0", Progress.payBonus(NAN) == 0)

-- fenceBonus
check("fenceBonus: level 1 gives 0", Progress.fenceBonus(1) == 0)
check("fenceBonus: level 2 gives 2%", near(Progress.fenceBonus(2), 0.02))
check("fenceBonus: level 26 reaches the 50% cap", near(Progress.fenceBonus(26), 0.5))
check("fenceBonus: level 30 stays at 50%", near(Progress.fenceBonus(30), 0.5))
check("fenceBonus: NaN level gives 0", Progress.fenceBonus(NAN) == 0)
check("fenceBonus: negative level gives 0", Progress.fenceBonus(-2) == 0)

-- suspicionFactor
check("suspicionFactor: level 1 is 1", near(Progress.suspicionFactor(1), 1))
check("suspicionFactor: level 2 is 0.988", near(Progress.suspicionFactor(2), 0.988))
check("suspicionFactor: level 20 is 0.772", near(Progress.suspicionFactor(20), 0.772))
check("suspicionFactor: level 30 is 0.652", near(Progress.suspicionFactor(30), 0.652))
check("suspicionFactor: never below 0.65", Progress.suspicionFactor(30) >= 0.65 and Progress.suspicionFactor(INF) >= 0.65)
check("suspicionFactor: NaN level is 1 (no discount)", near(Progress.suspicionFactor(NAN), 1))
check("suspicionFactor: level 0 is 1 (no discount)", near(Progress.suspicionFactor(0), 1))

-- toolCost
check("toolCost: level 0 costs 200", Progress.toolCost(0) == 200)
check("toolCost: level 1 costs 600", Progress.toolCost(1) == 600)
check("toolCost: level 2 costs 1800", Progress.toolCost(2) == 1800)
check("toolCost: level 3 costs 5400", Progress.toolCost(3) == 5400)
check("toolCost: level 4 costs 16200", Progress.toolCost(4) == 16200)
check("toolCost: level 5 (top) gives nil", Progress.toolCost(5) == nil)
check("toolCost: negative level gives nil", Progress.toolCost(-1) == nil)
check("toolCost: fractional level gives nil", Progress.toolCost(1.5) == nil)
check("toolCost: NaN gives nil", Progress.toolCost(NAN) == nil)
check("toolCost: infinity gives nil", Progress.toolCost(INF) == nil)

-- toolPower
check("toolPower: level 0 is 1", near(Progress.toolPower(0), 1))
check("toolPower: level 1 is 1.15", near(Progress.toolPower(1), 1.15))
check("toolPower: level 5 is 1.75", near(Progress.toolPower(5), 1.75))
check("toolPower: level above 5 stays at 1.75", near(Progress.toolPower(6), 1.75))
check("toolPower: fractional level rounds down", near(Progress.toolPower(2.7), 1.3))
check("toolPower: negative level is 1", near(Progress.toolPower(-2), 1))
check("toolPower: NaN level is 1", near(Progress.toolPower(NAN), 1))

-- vanCost
check("vanCost: tier 0 costs 1200", Progress.vanCost(0) == 1200)
check("vanCost: tier 1 costs 8000", Progress.vanCost(1) == 8000)
check("vanCost: tier 2 costs 40000", Progress.vanCost(2) == 40000)
check("vanCost: tier 3 (top) gives nil", Progress.vanCost(3) == nil)
check("vanCost: negative tier gives nil", Progress.vanCost(-1) == nil)
check("vanCost: fractional tier gives nil", Progress.vanCost(0.5) == nil)
check("vanCost: NaN gives nil", Progress.vanCost(NAN) == nil)

-- vanLevel
check("vanLevel: van 1 needs no level", Progress.vanLevel(1) == 1)
check("vanLevel: van 2 needs level 12", Progress.vanLevel(2) == 12)
check("vanLevel: van 3 needs level 20", Progress.vanLevel(3) == 20)
check("vanLevel: no van (0) needs no level", Progress.vanLevel(0) == 1)
check("vanLevel: a level a player can really reach", Progress.vanLevel(3) <= Progress.MAX_LEVEL)
check("vanLevel: NaN needs no level", Progress.vanLevel(NAN) == 1)

-- Summary
print(string.format("Progress tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d Progress test(s) failed", failed))
end
