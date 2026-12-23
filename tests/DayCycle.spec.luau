--!strict
-- Tests for DayCycle. Plain Luau, no test framework.
-- Run from inside tests/ with a Luau runner that supports require-by-string.

local DayCycle = require("../src/shared/DayCycle")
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

local CITIES = { "rustwood", "maple", "neon", "goldcrest" }
local WEATHERS: { DayCycle.Weather } = { "clear", "cloudy", "rain" }

-- Clock ------------------------------------------------------------------------------

local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-6
end

check("starts at 7.8", near(DayCycle.hourAt(0), 7.8))
check("a whole day later", near(DayCycle.hourAt(1440), 7.8) and near(DayCycle.hourAt(1440 * 9), 7.8))
do
	local dayTime, nightTime, previous, range, forwards = 0, 0, DayCycle.hourAt(0), true, true
	for s = 1, 1440 do
		local h = DayCycle.hourAt(s)
		range = range and h >= 0 and h < 24
		forwards = forwards and (h - previous) % 24 > 0 and (h - previous) % 24 < 0.03
		previous = h
		if h >= 5 and h < 21 then
			dayTime += 1
		else
			nightTime += 1
		end
	end
	check("hours in range", range)
	check("clock runs forwards without jumps", forwards)
	check("day is 18 minutes", math.abs(dayTime - 1080) <= 2)
	check("night is 6 minutes", math.abs(nightTime - 360) <= 2)
end

-- Weather ----------------------------------------------------------------------------

do
	local state = 12345
	local function roll(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
	local current: DayCycle.Weather = "clear"
	local seconds: { [string]: number } = { clear = 0, cloudy = 0, rain = 0 }
	local good, fromClear = true, false
	for _ = 1, 20000 do
		local after, length = DayCycle.nextWeather(current, roll())
		good = good and seconds[after] ~= nil and length >= 100 and length <= 400
		fromClear = fromClear or (current == "clear" and after == "rain")
		seconds[after] += length
		current = after
	end
	local share = seconds.rain / (seconds.clear + seconds.cloudy + seconds.rain)
	print(string.format("rain share %.3f", share))
	check("weather values sane", good)
	check("never rain straight from clear", not fromClear)
	check("rain 15 to 20 percent", share >= 0.15 and share <= 0.2)
	for _, w in WEATHERS do
		for _, r in { -1, 0, 0.5, 1, 2 } do
			local after, length = DayCycle.nextWeather(w, r)
			check("edge roll " .. w, after ~= nil and length >= 100 and length <= 400)
		end
	end
end

-- Rules ------------------------------------------------------------------------------

check("dark", DayCycle.isDark(19) and DayCycle.isDark(23.9) and DayCycle.isDark(0) and DayCycle.isDark(5.99))
check("light", not DayCycle.isDark(6) and not DayCycle.isDark(12) and not DayCycle.isDark(18.99))
check("greeting rain first", DayCycle.greeting(23, "rain") == "rain" and DayCycle.greeting(8, "rain") == "rain")
check("greeting night", DayCycle.greeting(23, "clear") == "night" and DayCycle.greeting(5.5, "cloudy") == "night")
check("greeting morning", DayCycle.greeting(6, "clear") == "morning" and DayCycle.greeting(9.9, "cloudy") == "morning")
check("greeting none", DayCycle.greeting(10, "clear") == nil and DayCycle.greeting(15, "cloudy") == nil)

local function effects(h: number?, w: string?, pay: number, sight: number): boolean
	local e = DayCycle.effects(h, w)
	return e.pay == pay and e.sight == sight
end

check("effects day", effects(12, "clear", 1, 1) and effects(12, "cloudy", 1, 1))
check("effects rain", effects(12, "rain", 1.1, 1))
check("effects night", effects(2, "clear", 1, 0.75) and effects(20, "rain", 1.1, 0.75))
check("effects nil", effects(nil, nil, 1, 1))
check("effects unknown", effects(0 / 0, "snow", 1, 1) and effects(math.huge, "", 1, 1))

-- Looks ------------------------------------------------------------------------------

local function flatten(value: any, prefix: string, out: { [string]: any })
	if type(value) == "table" then
		for key, child in value do
			flatten(child, prefix .. "." .. tostring(key), out)
		end
	else
		out[prefix] = value
	end
end

local function flat(value: any): { [string]: any }
	local out = {}
	flatten(value, "", out)
	return out
end

local function same(a: any, b: any): boolean
	local x, y = flat(a), flat(b)
	for key, value in x do
		if y[key] ~= value then
			return false
		end
	end
	for key in y do
		if x[key] == nil then
			return false
		end
	end
	return true
end

local lowest = 255
for _, city in CITIES do
	local mood = Mood[city]
	check(city .. " own hour is its Mood", same(DayCycle.look(mood, mood.clockTime, "clear"), mood))
	-- Just off its own hour it must still be almost the Mood.
	local beside = flat(DayCycle.look(mood, mood.clockTime + 1e-6, "clear"))
	local close = true
	for key, value in flat(mood) do
		if type(value) == "number" then
			close = close and math.abs(beside[key] - value) < 0.01
		end
	end
	check(city .. " no jump beside its own hour", close)
	for _, weather in WEATHERS do
		local ambientOk, smooth, ranged = true, true, true
		local previous = flat(DayCycle.look(mood, 23.95, weather))
		for step = 0, 479 do
			local hour = step * 0.05
			local look = DayCycle.look(mood, hour, weather)
			local o = look.outdoorAmbient
			local average = (o.r + o.g + o.b) / 3
			lowest = math.min(lowest, average)
			ambientOk = ambientOk and average >= 95
			local now = flat(look)
			for key, value in now do
				if type(value) == "number" then
					local isColour = string.match(key, "%.[rgb]$") ~= nil
					if isColour then
						ranged = ranged and value >= 0 and value <= 255
						smooth = smooth and math.abs(value - previous[key]) <= 6
					else
						ranged = ranged and value == value and math.abs(value) < 100
						if key ~= ".clockTime" then
							smooth = smooth and math.abs(value - previous[key]) <= 0.2
						end
					end
				end
			end
			previous = now
		end
		check(city .. " " .. weather .. " bright enough", ambientOk)
		check(city .. " " .. weather .. " no jumps", smooth)
		check(city .. " " .. weather .. " in range", ranged)
	end
	local noon, night = DayCycle.look(mood, 12, "clear"), DayCycle.look(mood, 0, "clear")
	check(city .. " night darker than noon", night.brightness < noon.brightness and night.outdoorAmbient.g < noon.outdoorAmbient.g)
	check(city .. " rain hazier", DayCycle.look(mood, 12, "rain").atmosphere.density > noon.atmosphere.density)
	check(city .. " keeps its air", night.air == mood.air)
end
print(string.format("lowest outdoor ambient average %.1f", lowest))

do
	local a = DayCycle.look(Mood.maple, 12, "clear")
	local b = DayCycle.look(Mood.maple, 12, "rain")
	check("mix ends", same(DayCycle.mix(a, b, 0), a) and same(DayCycle.mix(a, b, 1), b))
	local half = DayCycle.mix(a, b, 0.5)
	check("mix middle", math.abs(half.brightness - (a.brightness + b.brightness) / 2) < 1e-9 and half.air == "petals")
end

print(string.format("DayCycle tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d DayCycle test(s) failed", failed))
end
