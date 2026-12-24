--!strict
-- The height grid built in slices (RegionGround.prepare), and the long lists of CityPlan that are
-- only read when asked for.

local Ground = require("../src/shared/RegionGround")
local Plan = require("../src/shared/CityPlan")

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

check("trees are not read until asked for", rawget(Plan :: any, "trees") == nil)
check("lamps are not read until asked for", rawget(Plan :: any, "lamps") == nil)
check("more than 1400 trees", #Plan.trees > 1400 and Plan.trees == Plan.trees)
check("314 lamps, frozen", #Plan.lamps == 314 and table.isfrozen(Plan.lamps[1] :: any))

local calls, longest, done = 0, 0, false
while not done and calls < 10000 do
	local from = os.clock()
	done = Ground.prepare(0.004)
	longest = math.max(longest, os.clock() - from)
	calls += 1
end
print(string.format("grid ready after %d slices, longest %.1f ms", calls, longest * 1000))
check("prepare finishes", done)
check("it takes several slices", calls > 10)
check(string.format("no slice runs far over its budget (%.1f ms)", longest * 1000), longest < 0.03)
check("prepare stays true", Ground.prepare(0))
-- values of the ground before the grid was sliced
check("Rustwood ground", math.abs(Ground.height(100, 80) - -0.3) < 0.01)
check("sand in Neon Bay", Ground.surface(1900, 500) == "sand")
check("sand in Neon Bay", Ground.surface(1900, 500) == "sand")

print(string.format("%d passed, %d failed", passed, failed))
