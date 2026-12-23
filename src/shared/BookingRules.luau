--!strict
-- Bookings, regulars and wishes: the numbers and the yes/no questions behind them.
-- Happy clients phone later and book a visit; street-path players get "bring me that" calls.
-- This file makes no engine calls, so it can be tested outside Studio.

export type Kind = "visit" | "wish"

-- What the game knows about one player when it looks for someone to call them.
export type Facts = { van: number, craftLevel: number, streetLevel: number }

-- What a client needs from the player before a call makes sense.
export type Need = { vanTier: number, track: string?, level: number? }

type BookingRulesModule = {
	TIME_LIMIT: number,
	GAP: number,
	FIRST_DELAY: number,
	GRACE: number,
	CALL_SHARE: number,
	REGULAR_SHARE: number,
	WISH_SHARE: number,
	GOOD_STARS: number,
	PAID_STARS: number,
	REGULAR_JOBS: number,
	CALL_REPUTATION: number,
	MAX_COUNT: number,
	addJob: (count: number?, stars: number) -> number,
	isRegular: (count: number?) -> boolean,
	canReach: (facts: Facts, need: Need) -> boolean,
	onStreetPath: (path: string, craftXp: number, streetXp: number) -> boolean,
	chooseKind: (street: boolean, visits: number, wishes: number, roll: number) -> Kind?,
	pick: <T>(list: { T }, roll: number) -> T?,
	callBonus: (price: number, people: number, stars: number) -> number,
	regularBonus: (price: number, people: number, stars: number, count: number?) -> number,
	wishBonus: (itemValue: number) -> number,
	wishText: (itemName: string) -> string,
}

local TIME_LIMIT = 300 -- seconds to get there
local GAP = 600 -- at least this long between two calls to the same player
local FIRST_DELAY = 240 -- nobody rings in the first minutes after joining
local GRACE = 60 -- extra time after someone else's job ends
local CALL_SHARE = 0.25 -- extra share of your part of the price, for being on time
local REGULAR_SHARE = 0.02 -- small steady bonus from a regular
local WISH_SHARE = 0.25 -- extra share of the item's value
local GOOD_STARS = 4 -- this many stars counts towards "regular"
local PAID_STARS = 3 -- bonuses need a job that was actually decent
local REGULAR_JOBS = 3
local CALL_REPUTATION = 3
local MAX_COUNT = 999

-- A normal number above zero, or 0.
local function clean(x: number): number
	if x ~= x or x == math.huge or x <= 0 then
		return 0
	end
	return x
end

-- The number of good jobs for a client after one more job.
local function addJob(count: number?, stars: number): number
	local have = math.floor(clean(count or 0))
	if stars >= GOOD_STARS then
		have += 1
	end
	return math.min(have, MAX_COUNT)
end

local function isRegular(count: number?): boolean
	return count ~= nil and count >= REGULAR_JOBS
end

local function canReach(facts: Facts, need: Need): boolean
	if facts.van < need.vanTier then
		return false
	end
	local level = need.level
	if level then
		local have = if need.track == "street" then facts.streetLevel else facts.craftLevel
		return have >= level
	end
	return true
end

local function onStreetPath(path: string, craftXp: number, streetXp: number): boolean
	return path == "bad" or streetXp > craftXp
end

-- Which sort of call to make. Only street-path players get wishes. roll is 0 up to 1.
local function chooseKind(street: boolean, visits: number, wishes: number, roll: number): Kind?
	local canWish = street and wishes > 0
	if canWish and (visits <= 0 or roll < 0.5) then
		return "wish"
	end
	return if visits > 0 then "visit" else nil
end

local function pick<T>(list: { T }, roll: number): T?
	if #list == 0 then
		return nil
	end
	return list[math.clamp(math.floor(roll * #list) + 1, 1, #list)]
end

-- One person's part of the agreed price.
local function part(price: number, people: number): number
	if clean(people) < 1 then
		return 0
	end
	return math.floor(clean(price) / math.floor(people))
end

local function callBonus(price: number, people: number, stars: number): number
	if stars < PAID_STARS then
		return 0
	end
	return math.floor(part(price, people) * CALL_SHARE)
end

local function regularBonus(price: number, people: number, stars: number, count: number?): number
	if stars < PAID_STARS or not isRegular(count) then
		return 0
	end
	return math.floor(part(price, people) * REGULAR_SHARE)
end

local function wishBonus(itemValue: number): number
	return math.floor(clean(itemValue) * WISH_SHARE)
end

local function wishText(itemName: string): string
	return string.format("Psst. Bring me the %s within 5 minutes and I'll add a bit extra.", itemName)
end

local BookingRules: BookingRulesModule = {
	TIME_LIMIT = TIME_LIMIT,
	GAP = GAP,
	FIRST_DELAY = FIRST_DELAY,
	GRACE = GRACE,
	CALL_SHARE = CALL_SHARE,
	REGULAR_SHARE = REGULAR_SHARE,
	WISH_SHARE = WISH_SHARE,
	GOOD_STARS = GOOD_STARS,
	PAID_STARS = PAID_STARS,
	REGULAR_JOBS = REGULAR_JOBS,
	CALL_REPUTATION = CALL_REPUTATION,
	MAX_COUNT = MAX_COUNT,
	addJob = addJob,
	isRegular = isRegular,
	canReach = canReach,
	onStreetPath = onStreetPath,
	chooseKind = chooseKind,
	pick = pick,
	callBonus = callBonus,
	regularBonus = regularBonus,
	wishBonus = wishBonus,
	wishText = wishText,
}

return table.freeze(BookingRules)
