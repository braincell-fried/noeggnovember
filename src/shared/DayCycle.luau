--!strict
-- The shared clock and weather rules: what hour it is, what the weather does next, what
-- it does to the game, and how it changes a city's light. Numbers and tables only (no
-- engine calls), so it can be tested outside Studio.

export type Weather = "clear" | "cloudy" | "rain"

export type Colour = { r: number, g: number, b: number }

-- The same shape as Mood.CityMood (written out here so this file needs no other file).
export type CityMood = {
	clockTime: number,
	brightness: number,
	ambient: Colour,
	outdoorAmbient: Colour,
	exposure: number,
	shadowSoftness: number,
	atmosphere: { density: number, offset: number, haze: number, glare: number, color: Colour, decay: Colour },
	bloom: { intensity: number, size: number, threshold: number },
	colour: { brightness: number, contrast: number, saturation: number, tint: Colour },
	sunRays: { intensity: number, spread: number },
	water: { color: Colour, reflectance: number, transparency: number, waveSize: number, waveSpeed: number },
	air: "dust" | "petals" | "sparks" | "leaves",
}

export type Effects = { pay: number, sight: number }

-- One day lasts 24 real minutes: 05:00 to 21:00 takes 18 of them, the night takes 6.
local DAY_SECONDS = 1080
local NIGHT_SECONDS = 360
local DAY_FROM = 5
local DAY_TO = 21
local DAY_HOURS = DAY_TO - DAY_FROM
local NIGHT_HOURS = 24 - DAY_HOURS
local START_HOUR = 7.8 -- a new server starts on Rustwood's golden morning
local START_SECONDS = (START_HOUR - DAY_FROM) / DAY_HOURS * DAY_SECONDS

local RAIN_PAY = 1.1
local DARK_SIGHT = 0.75
local AMBIENT_FLOOR = 100 -- outdoor light never gets darker than this (0 to 255)

local DayCycle = {}

function DayCycle.hourAt(seconds: number): number
	local u = (seconds + START_SECONDS) % (DAY_SECONDS + NIGHT_SECONDS)
	if u < DAY_SECONDS then
		return DAY_FROM + u / DAY_SECONDS * DAY_HOURS
	end
	return (DAY_TO + (u - DAY_SECONDS) / NIGHT_SECONDS * NIGHT_HOURS) % 24
end

-- `roll` is a random number from 0 to 1. Returns the next weather and how long it lasts.
-- Rain only ever follows clouds, and fills about 18% of the time.
function DayCycle.nextWeather(current: Weather, roll: number): (Weather, number)
	local r = math.clamp(roll, 0, 1)
	if current == "clear" then
		return "cloudy", math.floor(150 + 120 * r)
	elseif current == "cloudy" then
		-- half the time it rains, half the time it clears up
		if r < 0.5 then
			return "rain", math.floor(120 + 90 * (r * 2))
		end
		return "clear", math.floor(270 + 120 * ((r - 0.5) * 2))
	end
	return "cloudy", math.floor(150 + 120 * r)
end

function DayCycle.isDark(hour: number): boolean
	local h = hour % 24
	return h >= 19 or h < 6
end

function DayCycle.greeting(hour: number, weather: string): "rain" | "night" | "morning" | nil
	if weather == "rain" then
		return "rain"
	elseif DayCycle.isDark(hour) then
		return "night"
	end
	local h = hour % 24
	if h >= 5 and h < 10 then
		return "morning"
	end
	return nil
end

function DayCycle.effects(hour: number?, weather: string?): Effects
	local pay = if weather == "rain" then RAIN_PAY else 1
	local sight = 1
	-- hour == hour is false only for "not a number"
	if hour ~= nil and hour == hour and math.abs(hour) ~= math.huge and DayCycle.isDark(hour) then
		sight = DARK_SIGHT
	end
	return { pay = pay, sight = sight }
end

-- The light of the day -------------------------------------------------------------

-- What the sky is like at some hours. A city's look is its own Mood plus the difference
-- between the sky now and the sky at the Mood's own hour.
type Sky = {
	hour: number,
	brightness: number,
	ambient: { number },
	outdoor: { number },
	exposure: number,
	softness: number,
	density: number,
	haze: number,
	glare: number,
	air: { number },
	decay: { number },
	bloom: number,
	threshold: number,
	saturation: number,
	contrast: number,
	tint: { number },
	rays: number,
	water: { number },
}

local function sky(hour: number, values: { [string]: any }): Sky
	local made: any = table.clone(values)
	made.hour = hour
	return made
end

local NIGHT = {
	brightness = 1.3, ambient = { 75, 82, 115 }, outdoor = { 90, 105, 150 }, exposure = 0.2, softness = 0.5,
	density = 0.3, haze = 1, glare = 0, air = { 55, 65, 105 }, decay = { 30, 35, 70 }, bloom = 0.65,
	threshold = 1.2, saturation = -0.06, contrast = 0.04, tint = { 215, 225, 255 }, rays = 0, water = { 30, 55, 90 },
}
local BLUE = {
	brightness = 1.6, ambient = { 100, 90, 130 }, outdoor = { 120, 115, 165 }, exposure = 0.15, softness = 0.5,
	density = 0.31, haze = 1.4, glare = 0.1, air = { 140, 120, 180 }, decay = { 180, 105, 125 }, bloom = 0.6,
	threshold = 1.3, saturation = 0.04, contrast = 0.04, tint = { 232, 228, 255 }, rays = 0.02, water = { 50, 90, 140 },
}
local SUNRISE = {
	brightness = 2, ambient = { 110, 90, 85 }, outdoor = { 145, 120, 115 }, exposure = 0.05, softness = 0.4,
	density = 0.33, haze = 1.8, glare = 0.5, air = { 235, 180, 150 }, decay = { 215, 120, 85 }, bloom = 0.45,
	threshold = 1.5, saturation = 0.03, contrast = 0.04, tint = { 255, 232, 212 }, rays = 0.12, water = { 100, 125, 140 },
}
local MORNING = {
	brightness = 2.2, ambient = { 105, 100, 95 }, outdoor = { 145, 135, 125 }, exposure = 0, softness = 0.3,
	density = 0.3, haze = 1.4, glare = 0.3, air = { 215, 205, 190 }, decay = { 160, 140, 130 }, bloom = 0.35,
	threshold = 1.7, saturation = 0.02, contrast = 0.03, tint = { 255, 246, 232 }, rays = 0.08, water = { 90, 145, 165 },
}
local NOON = {
	brightness = 2.6, ambient = { 110, 112, 118 }, outdoor = { 142, 148, 155 }, exposure = -0.05, softness = 0.15,
	density = 0.25, haze = 0.6, glare = 0.1, air = { 200, 220, 242 }, decay = { 125, 160, 205 }, bloom = 0.28,
	threshold = 1.9, saturation = 0.08, contrast = 0.05, tint = { 255, 253, 248 }, rays = 0.05, water = { 70, 160, 190 },
}
local GOLDEN = {
	brightness = 2.4, ambient = { 112, 95, 78 }, outdoor = { 148, 125, 100 }, exposure = 0.05, softness = 0.6,
	density = 0.29, haze = 1.3, glare = 0.5, air = { 242, 200, 145 }, decay = { 215, 130, 75 }, bloom = 0.45,
	threshold = 1.5, saturation = 0.08, contrast = 0.07, tint = { 255, 236, 205 }, rays = 0.13, water = { 90, 150, 165 },
}

-- In order of the hour. The first and last entries are the same so midnight is smooth.
local SKIES: { Sky } = {
	sky(0, NIGHT),
	sky(3.75, NIGHT),
	sky(5.25, BLUE),
	sky(6.5, SUNRISE),
	sky(8, MORNING),
	sky(12, NOON),
	sky(14.5, NOON),
	sky(17, GOLDEN),
	sky(18.3, SUNRISE), -- sunset has the same colours as sunrise
	sky(19.5, BLUE),
	sky(21, NIGHT),
	sky(24, NIGHT),
}

local function mixNumber(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function mixList(a: { number }, b: { number }, t: number): { number }
	return { mixNumber(a[1], b[1], t), mixNumber(a[2], b[2], t), mixNumber(a[3], b[3], t) }
end

local function skyAt(hour: number): Sky
	local h = hour % 24
	local index = 1
	while index < #SKIES - 1 and SKIES[index + 1].hour <= h do
		index += 1
	end
	local a: any, b: any = SKIES[index], SKIES[index + 1]
	local t = math.clamp((h - a.hour) / (b.hour - a.hour), 0, 1)
	local out: any = {}
	for key, value in a do
		out[key] = if type(value) == "number" then mixNumber(value, b[key], t) else mixList(value, b[key], t)
	end
	return out
end

local function channel(x: number): number
	return math.clamp(x, 0, 255)
end

-- How much of a city's own colour cast is left at another hour: all of it at its own hour,
-- easing down to CAST_FAR. Without this Neon Bay's purple evening would tint its noon and night
-- so strongly that brown dirt is hard to see.
local CAST_FAR = 0.4
local CAST_HOURS = 3.5
local function castAt(hour: number, own: number): number
	local apart = math.abs((hour - own + 12) % 24 - 12)
	return mixNumber(1, CAST_FAR, math.min(1, apart / CAST_HOURS))
end

-- The sky now, plus what makes this city different from the sky at its own hour.
local function shift(base: Colour, now: { number }, before: { number }, cast: number): Colour
	return {
		r = channel(now[1] + (base.r - before[1]) * cast),
		g = channel(now[2] + (base.g - before[2]) * cast),
		b = channel(now[3] + (base.b - before[3]) * cast),
	}
end

local function grey(c: Colour, amount: number, darken: number): Colour
	local level = (c.r + c.g + c.b) / 3
	return {
		r = channel(mixNumber(c.r, level, amount) * darken),
		g = channel(mixNumber(c.g, level, amount) * darken),
		b = channel(mixNumber(c.b, level, amount) * darken),
	}
end

-- What clouds and rain do on top of the hour.
local WEATHERS: { [string]: { [string]: number } } = {
	cloudy = {
		brightness = -0.6, grey = 0.45, darken = 0.96, softness = 0.3, density = 0.06, haze = 0.8,
		glare = 0.2, rays = 0.25, saturation = -0.08, contrast = -0.02, wave = 0.03, speed = 2,
	},
	rain = {
		brightness = -0.9, grey = 0.65, darken = 0.9, softness = 0.45, density = 0.11, haze = 1.2,
		glare = 0, rays = 0, saturation = -0.14, contrast = -0.03, wave = 0.09, speed = 6,
	},
}

local function liftAmbient(c: Colour): Colour
	local missing = AMBIENT_FLOOR - (c.r + c.g + c.b) / 3
	if missing <= 0 then
		return c
	end
	return { r = channel(c.r + missing), g = channel(c.g + missing), b = channel(c.b + missing) }
end

-- The city's light at this hour and weather. At the city's own hour in clear weather this
-- is exactly the city's Mood.
function DayCycle.look(mood: CityMood, hour: number, weather: Weather): CityMood
	local wet = WEATHERS[weather]
	if hour == mood.clockTime and not wet then
		return mood
	end
	local now, before = skyAt(hour), skyAt(mood.clockTime)
	local cast = castAt(hour, mood.clockTime)
	local air = mood.atmosphere
	local look: CityMood = {
		clockTime = hour % 24,
		brightness = math.clamp(mood.brightness + now.brightness - before.brightness, 1, 3),
		ambient = shift(mood.ambient, now.ambient, before.ambient, cast),
		outdoorAmbient = shift(mood.outdoorAmbient, now.outdoor, before.outdoor, cast),
		exposure = math.clamp(mood.exposure + now.exposure - before.exposure, -0.2, 0.4),
		shadowSoftness = math.clamp(mood.shadowSoftness + now.softness - before.softness, 0, 1),
		atmosphere = {
			density = math.clamp(air.density + now.density - before.density, 0.15, 0.4),
			offset = air.offset,
			haze = math.clamp(air.haze + now.haze - before.haze, 0, 2.5),
			glare = math.clamp(air.glare + now.glare - before.glare, 0, 1),
			color = shift(air.color, now.air, before.air, cast),
			decay = shift(air.decay, now.decay, before.decay, cast),
		},
		bloom = {
			intensity = math.clamp(mood.bloom.intensity + now.bloom - before.bloom, 0.2, 1),
			size = mood.bloom.size,
			threshold = math.clamp(mood.bloom.threshold + now.threshold - before.threshold, 0.9, 2.2),
		},
		colour = {
			brightness = mood.colour.brightness,
			contrast = math.clamp(mood.colour.contrast + now.contrast - before.contrast, -0.05, 0.15),
			saturation = math.clamp(mood.colour.saturation + now.saturation - before.saturation, -0.25, 0.2),
			tint = shift(mood.colour.tint, now.tint, before.tint, cast),
		},
		sunRays = {
			intensity = math.clamp(mood.sunRays.intensity + now.rays - before.rays, 0, 0.2),
			spread = mood.sunRays.spread,
		},
		water = {
			color = shift(mood.water.color, now.water, before.water, cast),
			reflectance = mood.water.reflectance,
			transparency = mood.water.transparency,
			waveSize = mood.water.waveSize,
			waveSpeed = mood.water.waveSpeed,
		},
		air = mood.air,
	}
	if wet then
		look.brightness = math.max(look.brightness + wet.brightness, 0.9)
		look.ambient = grey(look.ambient, wet.grey, wet.darken)
		look.outdoorAmbient = grey(look.outdoorAmbient, wet.grey, wet.darken)
		look.shadowSoftness = math.min(look.shadowSoftness + wet.softness, 1)
		look.atmosphere.density = math.min(look.atmosphere.density + wet.density, 0.45)
		look.atmosphere.haze = math.min(look.atmosphere.haze + wet.haze, 3)
		look.atmosphere.glare *= wet.glare
		look.atmosphere.color = grey(look.atmosphere.color, wet.grey, wet.darken)
		look.atmosphere.decay = grey(look.atmosphere.decay, wet.grey, wet.darken)
		look.sunRays.intensity *= wet.rays
		look.colour.saturation = math.max(look.colour.saturation + wet.saturation, -0.3)
		look.colour.contrast += wet.contrast
		look.water.color = grey(look.water.color, wet.grey, wet.darken)
		look.water.waveSize += wet.wave
		look.water.waveSpeed += wet.speed
	end
	look.outdoorAmbient = liftAmbient(look.outdoorAmbient)
	return look
end

-- Part of the way (t from 0 to 1) from one look to another, for smooth weather changes.
-- The hour is taken from `b`.
function DayCycle.mix(a: CityMood, b: CityMood, t: number): CityMood
	if t >= 1 then
		return b
	end
	local function blend(x: any, y: any): any
		if type(y) == "number" then
			return mixNumber(x, y, t)
		elseif type(y) == "table" then
			local out: any = {}
			for key, value in y :: any do
				out[key] = blend((x :: any)[key], value)
			end
			return out
		end
		return y
	end
	local out: CityMood = blend(a, b)
	out.clockTime = b.clockTime
	return out
end

return table.freeze(DayCycle)
