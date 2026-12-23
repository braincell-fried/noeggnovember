--!strict
-- Tests for TownRoutes. Plain Luau, no test framework.
-- Run this file with a Luau runner that supports require-by-string.

local TownRoutes = require("../src/shared/TownRoutes")
local DayCycle = require("../src/shared/DayCycle")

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

local ENDS = { rustwood = { -340, 230 }, maple = { -145, 145 }, neon = { -145, 145 }, goldcrest = { -190, 190 } }

for city, ends in ENDS do
	local lanes = TownRoutes.lanes(city)
	check(city .. ": two lanes", #lanes == 2)
	for _, lane in lanes do
		-- heading towards +x your right hand is towards +z
		check(city .. ": keeps right", lane.z == 6 * lane.dir)
		check(city .. ": lane runs the whole street", lane.from == ends[1] and lane.to == ends[2])
	end
	local walks = TownRoutes.walks(city)
	check(city .. ": four walking lines", #walks == 4)
	for index, walk in walks do
		check(city .. ": on the pavement", math.abs(walk.z) >= 13 and math.abs(walk.z) <= 15)
		check(city .. ": sides", (walk.z > 0) == (index <= 2))
	end
	check(city .. ": both ways on each pavement", walks[1].dir == -walks[2].dir and walks[3].dir == -walks[4].dir)
	for hour = 0, 23 do
		local d = TownRoutes.density(city, hour)
		check(city .. ": density in range", d > 0 and d <= 1)
		local darkFactor = TownRoutes.density(city, hour) < TownRoutes.density(city, 12)
		check(city .. ": quieter exactly when dark, hour " .. hour, darkFactor == DayCycle.isDark(hour))
	end
	check(city .. ": has kinds", #TownRoutes.kinds(city) > 0)
end

check("Rustwood is quiet", TownRoutes.density("rustwood", 12) < TownRoutes.density("maple", 12))
check("Neon Bay is busiest", TownRoutes.density("neon", 12) > TownRoutes.density("goldcrest", 12) and TownRoutes.density("neon", 12) > TownRoutes.density("maple", 12))
check("Goldcrest is slowest", TownRoutes.speed("goldcrest") < TownRoutes.speed("rustwood"))
local limos = 0
for _, kind in TownRoutes.kinds("goldcrest") do
	if kind == "limousine" then
		limos += 1
	end
end
check("Goldcrest has limousines", limos >= 2)
check("unknown city", #TownRoutes.lanes("moon") == 0 and #TownRoutes.walks("moon") == 0 and TownRoutes.density("moon", 12) == 0 and #TownRoutes.kinds("moon") == 0)

check("count: none", TownRoutes.count(5, 0) == 0)
check("count: at least one", TownRoutes.count(3, 0.05) == 1)
check("count: full", TownRoutes.count(7, 1) == 7)
check("count: never over", TownRoutes.count(3, 2) == 3)

-- braking
check("pulls away", TownRoutes.nextSpeed(0, math.huge, 0.1, 20) > 0)
check("never over cruise", TownRoutes.nextSpeed(100, math.huge, 0.1, 20) == 20)
check("stops when too near", TownRoutes.nextSpeed(20, 5, 1 / 60, 20) == 0)
check("stops when overlapping", TownRoutes.nextSpeed(20, -3, 1 / 60, 20) == 0)
check("NaN gap stops", TownRoutes.nextSpeed(20, 0 / 0, 0.1, 20) == 0)
check("zero dt", TownRoutes.nextSpeed(20, 50, 0, 20) == 0)

-- drive at a wall from far away, at several frame rates: always stops between 5 and 7 studs
for _, dt in { 1 / 240, 1 / 60, 1 / 30, 0.1 } do
	for _, cruise in { 10, 14, 17, 22 } do
		local gap, speed = 100, cruise
		for _ = 1, 20000 do
			speed = TownRoutes.nextSpeed(speed, gap, dt, cruise)
			gap -= speed * dt
		end
		check(string.format("stops in time dt=%.3f cruise=%d (gap %.2f)", dt, cruise, gap), gap >= 5 - 1e-9 and gap < 7)
	end
end

-- something steps out right in front: not one stud nearer than 5
for _, start in { 5.5, 6, 8, 12 } do
	local gap, speed = start, 22
	for _ = 1, 600 do
		speed = TownRoutes.nextSpeed(speed, gap, 0.1, 22)
		gap -= speed * 0.1
	end
	check("sudden obstacle at " .. start, gap >= 5 - 1e-9)
end

print(string.format("TownRoutes tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d TownRoutes test(s) failed", failed))
end
