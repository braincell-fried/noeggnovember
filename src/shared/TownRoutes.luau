--!strict
-- Where passing traffic and passers-by go, how many there are and how a car brakes.
-- Numbers and tables only (no engine calls), so it can be tested outside Studio.
-- All x and z are LOCAL to the city (the middle of its street).

export type Lane = {
	z: number,
	dir: number, -- 1 = towards +x, -1 = towards -x
	from: number, -- the two ends of the street
	to: number,
}

type Town = {
	from: number,
	to: number,
	busy: number, -- 0 to 1: how much is going on by day
	night: number, -- what is left of that after dark
	speed: number, -- cruising speed of cars, studs per second
	kinds: { string }, -- car kinds (see CarShapes), repeated ones are more common
}

local TOWNS: { [string]: Town } = {
	rustwood = { from = -340, to = 230, busy = 0.4, night = 0.5, speed = 14, kinds = { "pickup", "classic", "hatchback" } },
	maple = { from = -145, to = 145, busy = 0.7, night = 0.4, speed = 17, kinds = { "sedan", "suv", "hatchback", "pickup" } },
	neon = { from = -145, to = 145, busy = 1, night = 0.8, speed = 22, kinds = { "sports", "hatchback", "suv", "sedan", "sports" } },
	goldcrest = { from = -190, to = 190, busy = 0.6, night = 0.6, speed = 10, kinds = { "limousine", "classic", "limousine", "sedan", "sports" } },
}

local STOP_AT = 6 -- a braking car aims to stop this far before what is ahead
local NEVER_NEARER = 5 -- and never drives closer than this
local BRAKE = 22 -- studs per second, per second
local PULL_AWAY = 9
local CRUISE = 18

for _, town in TOWNS do
	table.freeze(town.kinds)
	table.freeze(town)
end
table.freeze(TOWNS)

local NO_LANES: { Lane } = {}
local NO_KINDS: { string } = {}
table.freeze(NO_LANES :: any)
table.freeze(NO_KINDS :: any)

local TownRoutes = {}

local function lane(z: number, dir: number, town: Town): Lane
	local made: Lane = { z = z, dir = dir, from = town.from, to = town.to }
	table.freeze(made :: any) -- "any" keeps the Lane type
	return made
end

-- The two lanes of the road. Traffic keeps right.
function TownRoutes.lanes(city: string): { Lane }
	local town = TOWNS[city]
	if not town then
		return NO_LANES
	end
	local list = { lane(6, 1, town), lane(-6, -1, town) }
	table.freeze(list :: any)
	return list
end

-- Two lines on each pavement, one for each way, clear of the letterboxes at its back edge. Lines 1 and 2 are the north side, 3 and 4 the south.
function TownRoutes.walks(city: string): { Lane }
	local town = TOWNS[city]
	if not town then
		return NO_LANES
	end
	local list = { lane(13, -1, town), lane(14.3, 1, town), lane(-13, 1, town), lane(-14.3, -1, town) }
	table.freeze(list :: any)
	return list
end

-- How busy a town is at this hour, 0 to 1. Dark hours are the same as DayCycle.isDark.
function TownRoutes.density(city: string, hour: number): number
	local town = TOWNS[city]
	if not town then
		return 0
	end
	local h = hour % 24
	if h >= 19 or h < 6 then
		return town.busy * town.night
	end
	return town.busy
end

-- How many of at most `most` things are out at this density.
function TownRoutes.count(most: number, density: number): number
	if density <= 0 then
		return 0
	end
	return math.clamp(math.floor(most * density + 0.5), 1, most)
end

function TownRoutes.kinds(city: string): { string }
	local town = TOWNS[city]
	return if town then town.kinds else NO_KINDS
end

function TownRoutes.speed(city: string): number
	local town = TOWNS[city]
	return if town then town.speed else CRUISE
end

-- A car's speed after dt seconds. gap = free road in studs from its front bumper to the next
-- thing ahead (math.huge when clear).
function TownRoutes.nextSpeed(speed: number, gap: number, dt: number, cruise: number?): number
	if gap ~= gap or dt <= 0 then
		return 0
	end
	local safe = math.sqrt(2 * BRAKE * math.max(0, gap - STOP_AT))
	local nextOne = math.min(cruise or CRUISE, speed + PULL_AWAY * dt, safe)
	-- however long the frame was, the step stops short of the line
	nextOne = math.min(nextOne, math.max(0, gap - NEVER_NEARER) / dt)
	return math.max(0, nextOne)
end

return table.freeze(TownRoutes)
