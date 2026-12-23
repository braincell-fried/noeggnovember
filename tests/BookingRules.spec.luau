--!strict
-- Tests for BookingRules. Plain Luau, no test framework.

local R = require("../src/shared/BookingRules")

local passed = 0
local failed = 0

local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. name)
	end
end

local NAN = 0 / 0
local INF = math.huge

check("five minutes", R.TIME_LIMIT == 300)
check("ten minutes between calls", R.GAP == 600)
check("first call waits", R.FIRST_DELAY > 0)
check("frozen", table.isfrozen(R))

-- Counting good jobs
check("nil count, good job", R.addJob(nil, 4) == 1)
check("five stars counts", R.addJob(2, 5) == 3)
check("three stars does not", R.addJob(2, 3) == 2)
check("nil count, bad job", R.addJob(nil, 1) == 0)
check("NaN count repaired", R.addJob(NAN, 5) == 1)
check("negative count repaired", R.addJob(-4, 5) == 1)
check("count is capped", R.addJob(R.MAX_COUNT, 5) == R.MAX_COUNT)
check("2 is not regular", not R.isRegular(2))
check("3 is regular", R.isRegular(3))
check("nil is not regular", not R.isRegular(nil))

-- Reach
local facts = { van = 1, craftLevel = 4, streetLevel = 2 }
check("own van tier", R.canReach(facts, { vanTier = 1 }))
check("van too small", not R.canReach(facts, { vanTier = 2 }))
check("craft level met", R.canReach(facts, { vanTier = 0, track = "craft", level = 4 }))
check("craft level missing", not R.canReach(facts, { vanTier = 0, track = "craft", level = 5 }))
check("street level missing", not R.canReach(facts, { vanTier = 0, track = "street", level = 4 }))

-- Who gets wishes
check("bad path is street", R.onStreetPath("bad", 500, 0))
check("more street xp is street", R.onStreetPath("good", 10, 20))
check("honest is not", not R.onStreetPath("good", 20, 10))
check("honest never gets a wish", R.chooseKind(false, 1, 5, 0) == "visit")
check("honest with nobody: nothing", R.chooseKind(false, 0, 5, 0) == nil)
check("street low roll wishes", R.chooseKind(true, 2, 2, 0.1) == "wish")
check("street high roll visits", R.chooseKind(true, 2, 2, 0.9) == "visit")
check("street without visits wishes", R.chooseKind(true, 0, 2, 0.9) == "wish")
check("street without wishes visits", R.chooseKind(true, 2, 0, 0.1) == "visit")
check("nothing at all", R.chooseKind(true, 0, 0, 0.5) == nil)

check("pick empty", R.pick({}, 0.5) == nil)
check("pick first", R.pick({ 1, 2, 3 }, 0) == 1)
check("pick last", R.pick({ 1, 2, 3 }, 0.999999) == 3)
check("pick roll of 1 stays inside", R.pick({ 1, 2, 3 }, 1) == 3)

-- Money
check("call bonus 25% of price", R.callBonus(100, 1, 5) == 25)
check("call bonus of a share", R.callBonus(100, 2, 4) == 12)
check("call bonus needs a decent job", R.callBonus(100, 1, 2) == 0)
check("call bonus NaN price", R.callBonus(NAN, 1, 5) == 0)
check("call bonus infinite price", R.callBonus(INF, 1, 5) == 0)
check("call bonus nobody", R.callBonus(100, 0, 5) == 0)
check("regular 2%", R.regularBonus(200, 1, 5, 3) == 4)
check("regular split", R.regularBonus(200, 2, 5, 7) == 2)
check("not yet regular", R.regularBonus(200, 1, 5, 2) == 0)
check("regular needs a decent job", R.regularBonus(200, 1, 1, 9) == 0)
check("wish 25% of value", R.wishBonus(180) == 45)
check("wish bad value", R.wishBonus(-5) == 0 and R.wishBonus(NAN) == 0 and R.wishBonus(INF) == 0)
check("wish text names the item", string.find(R.wishText("cuckoo clock"), "cuckoo clock", 1, true) ~= nil)
check("wish text is short", #R.wishText("a fairly long item name here") <= 110)

print(string.format("BookingRules tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d BookingRules test(s) failed", failed))
end
