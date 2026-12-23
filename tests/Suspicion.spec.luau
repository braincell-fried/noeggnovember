--!strict
-- Tests for Suspicion. Plain Luau, no test framework.
-- Run this file with a Luau runner that supports require-by-string.

local Suspicion = require("../src/shared/Suspicion")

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

-- Builds the input for one step of the meter.
local function input(carrying: boolean, inside: boolean, away: boolean, heat: number)
	return { seenCarrying = carrying, seenInside = inside, away = away, heat = heat }
end

-- Builds a point with x, y and z.
local function point(x: number, y: number, z: number): { x: number, y: number, z: number }
	return { x = x, y = y, z = z }
end

-- Builds a ground-plane direction with x and z.
local function dir(x: number, z: number): { x: number, z: number }
	return { x = x, z = z }
end

-- The eye looks down +z from the origin in most of the tests below.
local EYE = point(0, 0, 0)
local LOOK_PLUS_Z = dir(0, 1)

-- step: rates
local NONE = input(false, false, false, 0)
local INSIDE = input(false, true, false, 0)
local AWAY = input(false, false, true, 0)
local CARRYING = input(true, false, false, 0)

check("step: carrying rises 60 per second", Suspicion.step(0, CARRYING, 1) == 60)
check("step: seen inside rises 22 per second", Suspicion.step(0, INSIDE, 1) == 22)
check("step: owner away rises 6 per second", Suspicion.step(0, AWAY, 1) == 6)
check("step: nothing seen cools by 8 per second", Suspicion.step(50, NONE, 1) == 42)
check("step: cooling stops at 0", Suspicion.step(0, NONE, 1) == 0)
check("step: carrying wins over inside", Suspicion.step(0, input(true, true, false, 0), 1) == 60)
check("step: inside wins over away", Suspicion.step(0, input(false, true, true, 0), 1) == 22)
check("step: rate scales with the step time", Suspicion.step(0, INSIDE, 2) == 44)
check("step: half a second of carrying gives 30", Suspicion.step(0, CARRYING, 0.5) == 30)

-- step: heat
check("step: heat 50 makes a rise 1.5 times faster", Suspicion.step(0, input(true, false, false, 50), 1) == 90)
check("step: heat 100 makes a rise 2 times faster", Suspicion.step(0, input(false, true, false, 100), 1) == 44)
check("step: heat above 100 counts as 100", Suspicion.step(0, input(false, true, false, 500), 1) == 44)
check("step: heat below 0 counts as 0", Suspicion.step(0, input(false, true, false, -50), 1) == 22)
check("step: NaN heat counts as 0", Suspicion.step(0, input(false, true, false, NAN), 1) == 22)
check("step: infinite heat counts as 100", Suspicion.step(0, input(false, true, false, INF), 1) == 44)
check("step: heat does not speed up cooling", Suspicion.step(50, input(false, false, false, 100), 1) == 42)

-- step: clamping
check("step: rise stops at 100", Suspicion.step(90, CARRYING, 1) == 100)
check("step: a value already at 100 stays at 100 when seen", Suspicion.step(100, INSIDE, 1) == 100)
check("step: a value above 100 is brought back to 100", Suspicion.step(150, NONE, 1) == 100)
check("step: a value above 100 with no time passing is clamped", Suspicion.step(150, NONE, 0) == 100)
check("step: a value below 0 with no time passing is clamped", Suspicion.step(-20, NONE, 0) == 0)
check("step: a value at 100 cools by 0.5 per half second", Suspicion.step(100, NONE, 0.5) == 96)
check("step: a value at 100 cools by 8 per second", Suspicion.step(100, NONE, 1) == 92)
check("step: an infinite value is clamped to 100", Suspicion.step(INF, NONE, 0) == 100)

-- step: no time passing, or a bad time
check("step: zero time leaves the value", Suspicion.step(30, CARRYING, 0) == 30)
check("step: negative time leaves the value", Suspicion.step(30, CARRYING, -1) == 30)
check("step: NaN time leaves the value", Suspicion.step(30, CARRYING, NAN) == 30)
check("step: infinite time with carrying caught at 100", Suspicion.step(0, CARRYING, INF) == 100)
check("step: infinite time with cooling reaches 0", Suspicion.step(50, NONE, INF) == 0)

-- step: bad value
check("step: NaN value cooling starts from 0", Suspicion.step(NAN, NONE, 1) == 0)
check("step: NaN value carrying starts from 0", Suspicion.step(NAN, CARRYING, 1) == 60)
check("step: NaN value with no time gives 0", Suspicion.step(NAN, CARRYING, 0) == 0)
check("step: infinite value with no time gives 100", Suspicion.step(INF, NONE, 0) == 100)

-- isCaught
check("isCaught: 100 is caught", Suspicion.isCaught(100))
check("isCaught: 99.99 is not caught", not Suspicion.isCaught(99.99))
check("isCaught: 0 is not caught", not Suspicion.isCaught(0))
check("isCaught: above 100 is caught", Suspicion.isCaught(100.5))
check("isCaught: infinity is caught", Suspicion.isCaught(INF))
check("isCaught: negative infinity is not caught", not Suspicion.isCaught(-INF))
check("isCaught: NaN is not caught", not Suspicion.isCaught(NAN))

-- canSee: the cone, looking down +z
check("canSee: straight ahead is seen", Suspicion.canSee(EYE, LOOK_PLUS_Z, point(0, 0, 10), 20, 45))
check("canSee: straight behind is not seen", not Suspicion.canSee(EYE, LOOK_PLUS_Z, point(0, 0, -10), 20, 45))
check("canSee: at exactly the range is seen", Suspicion.canSee(EYE, LOOK_PLUS_Z, point(0, 0, 20), 20, 45))
check("canSee: just beyond the range is not seen", not Suspicion.canSee(EYE, LOOK_PLUS_Z, point(0, 0, 20.5), 20, 45))
check("canSee: inside the half-angle (about 27 degrees) is seen", Suspicion.canSee(EYE, LOOK_PLUS_Z, point(5, 0, 10), 20, 45))
check("canSee: outside the half-angle (about 63 degrees) is not seen", not Suspicion.canSee(EYE, LOOK_PLUS_Z, point(10, 0, 5), 20, 45))
check("canSee: at 90 degrees to the side is not seen", not Suspicion.canSee(EYE, LOOK_PLUS_Z, point(10, 0, 0), 20, 45))
check("canSee: the cone is symmetric left and right", Suspicion.canSee(EYE, LOOK_PLUS_Z, point(-5, 0, 10), 20, 45))

-- canSee: forward length does not matter
check("canSee: a long forward vector gives the same answer", Suspicion.canSee(EYE, dir(0, 100), point(0, 0, 10), 20, 45))

-- canSee: close targets are always seen (within 0.5 studs)
check("canSee: same spot is seen", Suspicion.canSee(EYE, LOOK_PLUS_Z, point(0, 0, 0), 20, 45))
check("canSee: 0.5 studs ahead is seen", Suspicion.canSee(EYE, LOOK_PLUS_Z, point(0, 0, 0.5), 20, 45))
check("canSee: 0.5 studs behind is seen", Suspicion.canSee(EYE, LOOK_PLUS_Z, point(0, 0, -0.5), 20, 45))
check("canSee: 0.6 studs behind is not seen", not Suspicion.canSee(EYE, LOOK_PLUS_Z, point(0, 0, -0.6), 20, 45))
check("canSee: close target is seen with a zero forward", Suspicion.canSee(EYE, dir(0, 0), point(0, 0, 0.3), 20, 45))
check("canSee: far target with a zero forward is not seen", not Suspicion.canSee(EYE, dir(0, 0), point(0, 0, 5), 20, 45))

-- canSee: height is ignored (ground plane only)
check("canSee: the eye's height does not matter", Suspicion.canSee(point(0, 100, 0), LOOK_PLUS_Z, point(0, 0, 10), 20, 45))
check("canSee: the target's height does not matter", Suspicion.canSee(EYE, LOOK_PLUS_Z, point(0, 500, 10), 20, 45))

-- canSee: the eye can stand anywhere
check("canSee: works from an eye that is not at the origin", Suspicion.canSee(point(5, 0, 5), LOOK_PLUS_Z, point(5, 0, 15), 20, 45))

-- canSee: half-angle edges
check("canSee: a 180 degree cone sees straight behind", Suspicion.canSee(EYE, LOOK_PLUS_Z, point(0, 0, -10), 20, 180))
check("canSee: a 0 degree cone sees straight ahead", Suspicion.canSee(EYE, LOOK_PLUS_Z, point(0, 0, 10), 20, 0))
check("canSee: a 0 degree cone does not see off-axis", not Suspicion.canSee(EYE, LOOK_PLUS_Z, point(1, 0, 10), 20, 0))

-- canSee: range edges
check("canSee: an infinite range sees far away", Suspicion.canSee(EYE, LOOK_PLUS_Z, point(0, 0, 1000000), INF, 45))
check("canSee: a range of 0 sees nothing beyond 0.5 studs", not Suspicion.canSee(EYE, LOOK_PLUS_Z, point(0, 0, 10), 0, 45))
check("canSee: a negative range sees nothing beyond 0.5 studs", not Suspicion.canSee(EYE, LOOK_PLUS_Z, point(0, 0, 5), -1, 45))
check("canSee: a long range sees a far target", Suspicion.canSee(EYE, LOOK_PLUS_Z, point(0, 0, 500), 1000, 45))

-- canSee: bad numbers always give false
check("canSee: NaN target coordinate is not seen", not Suspicion.canSee(EYE, LOOK_PLUS_Z, point(NAN, 0, 10), 20, 45))
check("canSee: NaN eye coordinate is not seen", not Suspicion.canSee(point(0, 0, NAN), LOOK_PLUS_Z, point(0, 0, 10), 20, 45))
check("canSee: NaN forward is not seen", not Suspicion.canSee(EYE, dir(NAN, 1), point(0, 0, 10), 20, 45))
check("canSee: NaN range is not seen", not Suspicion.canSee(EYE, LOOK_PLUS_Z, point(0, 0, 10), NAN, 45))
check("canSee: NaN half-angle is not seen", not Suspicion.canSee(EYE, LOOK_PLUS_Z, point(0, 0, 10), 20, NAN))
check("canSee: infinite target distance is not seen", not Suspicion.canSee(EYE, LOOK_PLUS_Z, point(0, 0, INF), INF, 45))
check("canSee: infinite target coordinate is not seen", not Suspicion.canSee(EYE, LOOK_PLUS_Z, point(-INF, 0, 0), 20, 45))

-- Summary
print(string.format("Suspicion tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d Suspicion test(s) failed", failed))
end
