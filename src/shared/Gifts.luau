--!strict
-- Gifts: the odds and rewards for gift boxes and the playtime gifts.
-- Every gift is earned in play. Nothing here is bought with Robux or cash.
-- A duplicate skin pays cash, so every roll has value.
-- Bad input never crashes; it gives the safest answer (the lowest outcome).
-- This file makes no engine calls, so it can be tested outside Studio.

-- One row of an odds table: a rarity and its chance in percent.
export type Odd = {
	rarity: string,
	percent: number,
}

-- What a gift box gives. Cash has no id. A skin has an id, and duplicate says if it was already owned.
export type Reward = {
	kind: "cash" | "skin",
	amount: number,
	id: string?,
	duplicate: boolean?,
}

-- The shape of this module, so every function has a typed signature.
type GiftsModule = {
	ODDS: { Odd },
	RARE_ODDS: { Odd },
	PLAYTIME: { number },
	rarity: (roll: number, rare: boolean) -> string,
	reward: (
		rarity: string,
		skinIds: { string },
		owned: { [string]: boolean },
		kindRoll: number,
		pickRoll: number,
		craftLevel: number,
		streetLevel: number
	) -> Reward,
	cash: (rarity: string, level: number) -> number,
	playtimeReady: (seconds: number, claimed: number) -> boolean,
	playtimeIsRare: (claimed: number) -> boolean,
	dayOf: (unix: number) -> number,
}

-- Odds for a normal gift box. The percentages add up to 100.
local ODDS: { Odd } = table.freeze({
	{ rarity = "Common", percent = 55 },
	{ rarity = "Uncommon", percent = 26 },
	{ rarity = "Rare", percent = 13 },
	{ rarity = "Epic", percent = 5 },
	{ rarity = "Legendary", percent = 1 },
})

-- Odds for a rare gift box. The percentages add up to 100.
local RARE_ODDS: { Odd } = table.freeze({
	{ rarity = "Rare", percent = 70 },
	{ rarity = "Epic", percent = 25 },
	{ rarity = "Legendary", percent = 5 },
})

-- The cash base for each rarity, before the level bonus.
local BASE_CASH: { [string]: number } = {
	Common = 60,
	Uncommon = 150,
	Rare = 400,
	Epic = 1200,
	Legendary = 5000,
}

-- Minutes played today for each playtime gift, in order. The last one is a rare box.
local PLAYTIME: { number } = table.freeze({ 5, 12, 20, 30, 45, 60 })

-- True for a normal number: not NaN and not infinity.
local function isFinite(x: number): boolean
	return x == x and x ~= math.huge and x ~= -math.huge
end

-- True for a normal number that is also a whole number.
local function isWhole(x: number): boolean
	return isFinite(x) and x % 1 == 0
end

-- A level is a whole number of 1 or more. Anything else counts as level 1.
local function safeLevel(level: number): number
	if not isFinite(level) or level < 1 then
		return 1
	end
	return math.floor(level)
end

-- The cash for a rarity at a level. Each level above 1 adds 12% of the base, rounded down.
-- An unknown rarity gives 0.
local function cashFor(rarityName: string, level: number): number
	local base = BASE_CASH[rarityName]
	if base == nil then
		return 0
	end
	-- Whole-number maths (times 100, then divide) so the 12% step has no rounding drift.
	return math.floor(base * (100 + 12 * (safeLevel(level) - 1)) / 100)
end

-- Picks one rarity from an odds table using a roll from 0 up to (not including) 1.
-- The table is walked in order: a roll below the first total is the first rarity, and so on.
-- A roll that is NaN or outside 0 to 1 gives the lowest rarity of that table.
local function rarity(roll: number, rare: boolean): string
	local table_: { Odd } = ODDS
	if rare then
		table_ = RARE_ODDS
	end
	if not isFinite(roll) or roll < 0 or roll > 1 then
		return table_[1].rarity
	end
	local running = 0
	for _, odd in ipairs(table_) do
		running += odd.percent
		-- Compare with the total divided by 100, so a roll of exactly 0.55 is not below the 55% mark.
		if roll < running / 100 then
			return odd.rarity
		end
	end
	return table_[#table_].rarity
end

-- Turns a roll from 0 to 1 into a list position from 1 to count. Bad rolls use the first position.
local function pickIndex(roll: number, count: number): number
	local r = 0
	if isFinite(roll) then
		r = math.clamp(roll, 0, 1)
	end
	return math.clamp(math.floor(r * count) + 1, 1, count)
end

-- What a gift box gives.
-- Half the rolls (kindRoll below 0.5) give a skin if there is one in the list. The rest give cash.
-- A skin the player does not own yet is picked first. If they own them all, the skin is a duplicate and pays cash.
-- The cash uses the higher of the two stats. Bad kindRoll values (NaN, negative) give cash.
local function reward(
	rarityName: string,
	skinIds: { string },
	owned: { [string]: boolean },
	kindRoll: number,
	pickRoll: number,
	craftLevel: number,
	streetLevel: number
): Reward
	local level = math.max(safeLevel(craftLevel), safeLevel(streetLevel))
	local wantsSkin = isFinite(kindRoll) and kindRoll >= 0 and kindRoll < 0.5

	if not wantsSkin or #skinIds == 0 then
		return { kind = "cash", amount = cashFor(rarityName, level) }
	end

	local unowned: { string } = {}
	for _, id in ipairs(skinIds) do
		if owned[id] ~= true then
			table.insert(unowned, id)
		end
	end

	if #unowned > 0 then
		return { kind = "skin", id = unowned[pickIndex(pickRoll, #unowned)], duplicate = false, amount = 0 }
	end

	-- Every skin of this rarity is already owned, so the gift pays cash instead.
	local id = skinIds[pickIndex(pickRoll, #skinIds)]
	return { kind = "skin", id = id, duplicate = true, amount = cashFor(rarityName, level) }
end

-- Whether a player has played long enough for their next playtime gift.
-- claimed is how many playtime gifts were taken today (0 to 6). After 6 there is nothing more.
-- seconds is the time played today. A bad number gives false.
local function playtimeReady(seconds: number, claimed: number): boolean
	if not isFinite(seconds) or not isWhole(claimed) then
		return false
	end
	if claimed < 0 or claimed >= #PLAYTIME then
		return false
	end
	return seconds >= PLAYTIME[claimed + 1] * 60
end

-- True when the next playtime gift is the last one, the 60-minute rare box.
-- A bad number gives false.
local function playtimeIsRare(claimed: number): boolean
	return isWhole(claimed) and claimed == #PLAYTIME - 1
end

-- The UTC day number for a unix time in seconds. A bad or negative time gives day 0.
local function dayOf(unix: number): number
	if not isFinite(unix) or unix < 0 then
		return 0
	end
	return math.floor(unix / 86400)
end

local Gifts: GiftsModule = {
	ODDS = ODDS,
	RARE_ODDS = RARE_ODDS,
	PLAYTIME = PLAYTIME,
	rarity = rarity,
	reward = reward,
	cash = cashFor,
	playtimeReady = playtimeReady,
	playtimeIsRare = playtimeIsRare,
	dayOf = dayOf,
}

return Gifts
