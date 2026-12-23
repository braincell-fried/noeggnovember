--!strict
-- Tests for Mood. Plain Luau, no test framework.
-- Run this file with a Luau runner that supports require-by-string.

local Mood = require("../src/shared/Mood")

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

local function between(x: number, low: number, high: number): boolean
	return x >= low and x <= high
end

local function colourOk(c: Mood.Colour): boolean
	return between(c.r, 0, 255) and between(c.g, 0, 255) and between(c.b, 0, 255)
end

for _, id in { "rustwood", "maple", "neon", "goldcrest" } do
	local m = Mood[id]
	check(id .. " exists", m ~= nil)
	check(id .. " clock", between(m.clockTime, 0, 24))
	check(id .. " colours", colourOk(m.ambient) and colourOk(m.outdoorAmbient) and colourOk(m.atmosphere.color)
		and colourOk(m.atmosphere.decay) and colourOk(m.colour.tint) and colourOk(m.water.color))
	check(id .. " atmosphere", between(m.atmosphere.density, 0, 0.45) and between(m.atmosphere.haze, 0, 3))
	check(id .. " sun rays", between(m.sunRays.intensity, 0, 0.25) and between(m.sunRays.spread, 0, 1))
	check(id .. " shadow softness", between(m.shadowSoftness, 0, 1))
	-- Cars must stay readable everywhere.
	check(id .. " light enough", (m.outdoorAmbient.r + m.outdoorAmbient.g + m.outdoorAmbient.b) / 3 >= 100)
end

check("rustwood is dust and faded", Mood.rustwood.air == "dust" and Mood.rustwood.colour.saturation < 0)
check("maple has petals", Mood.maple.air == "petals")
check("neon has sparks after sunset", Mood.neon.air == "sparks" and Mood.neon.clockTime > 18)
check("goldcrest is late and soft", Mood.goldcrest.air == "leaves" and Mood.goldcrest.clockTime > 15.5 and Mood.goldcrest.shadowSoftness > 0.5)
check("frozen", table.isfrozen(Mood))

print(string.format("Mood tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d Mood test(s) failed", failed))
end
