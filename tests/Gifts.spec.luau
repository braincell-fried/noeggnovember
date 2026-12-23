--!strict
-- Tests for Gifts. Plain Luau, no test framework.
-- Run this file with a Luau runner that supports require-by-string.

local Gifts = require("../src/shared/Gifts")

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

-- Sums the percentages of an odds table.
local function total(odds: { Gifts.Odd }): number
	local sum = 0
	for _, odd in ipairs(odds) do
		sum += odd.percent
	end
	return sum
end

-- Odds tables add up to 100
check("ODDS: percentages sum to 100", total(Gifts.ODDS) == 100)
check("RARE_ODDS: percentages sum to 100", total(Gifts.RARE_ODDS) == 100)
check("ODDS: five rarities in order", #Gifts.ODDS == 5 and Gifts.ODDS[1].rarity == "Common" and Gifts.ODDS[5].rarity == "Legendary")
check("ODDS: Common 55, Uncommon 26, Rare 13, Epic 5, Legendary 1", Gifts.ODDS[1].percent == 55 and Gifts.ODDS[2].percent == 26 and Gifts.ODDS[3].percent == 13 and Gifts.ODDS[4].percent == 5 and Gifts.ODDS[5].percent == 1)
check("RARE_ODDS: Rare 70, Epic 25, Legendary 5", Gifts.RARE_ODDS[1].rarity == "Rare" and Gifts.RARE_ODDS[1].percent == 70 and Gifts.RARE_ODDS[2].percent == 25 and Gifts.RARE_ODDS[3].percent == 5)

-- rarity: normal box boundaries (Common under 0.55, Uncommon under 0.81, Rare under 0.94, Epic under 0.99)
check("rarity: roll 0 is Common", Gifts.rarity(0, false) == "Common")
check("rarity: just under 0.55 is Common", Gifts.rarity(0.5499, false) == "Common")
check("rarity: exactly 0.55 is Uncommon", Gifts.rarity(0.55, false) == "Uncommon")
check("rarity: just under 0.81 is Uncommon", Gifts.rarity(0.8099, false) == "Uncommon")
check("rarity: exactly 0.81 is Rare", Gifts.rarity(0.81, false) == "Rare")
check("rarity: just under 0.94 is Rare", Gifts.rarity(0.9399, false) == "Rare")
check("rarity: exactly 0.94 is Epic", Gifts.rarity(0.94, false) == "Epic")
check("rarity: just under 0.99 is Epic", Gifts.rarity(0.9899, false) == "Epic")
check("rarity: exactly 0.99 is Legendary", Gifts.rarity(0.99, false) == "Legendary")
check("rarity: roll 1 is Legendary", Gifts.rarity(1, false) == "Legendary")

-- rarity: rare box boundaries (Rare under 0.70, Epic under 0.95)
check("rarity: rare box roll 0 is Rare", Gifts.rarity(0, true) == "Rare")
check("rarity: rare box just under 0.70 is Rare", Gifts.rarity(0.6999, true) == "Rare")
check("rarity: rare box exactly 0.70 is Epic", Gifts.rarity(0.7, true) == "Epic")
check("rarity: rare box just under 0.95 is Epic", Gifts.rarity(0.9499, true) == "Epic")
check("rarity: rare box exactly 0.95 is Legendary", Gifts.rarity(0.95, true) == "Legendary")
check("rarity: rare box roll 1 is Legendary", Gifts.rarity(1, true) == "Legendary")

-- rarity: bad rolls give the lowest rarity of the box
check("rarity: NaN gives Common in a normal box", Gifts.rarity(NAN, false) == "Common")
check("rarity: NaN gives Rare in a rare box", Gifts.rarity(NAN, true) == "Rare")
check("rarity: negative roll gives Common", Gifts.rarity(-0.1, false) == "Common")
check("rarity: roll above 1 gives Common", Gifts.rarity(1.5, false) == "Common")
check("rarity: infinite roll gives Common", Gifts.rarity(INF, false) == "Common")
check("rarity: negative infinity gives Rare in a rare box", Gifts.rarity(-INF, true) == "Rare")

-- rarity: 200,000 simulated rolls land within 1 percentage point of the odds
math.randomseed(20261223)
local ROLLS = 200000

-- Counts rolls by rarity and checks each share against its percentage.
local function checkDistribution(label: string, odds: { Gifts.Odd }, rare: boolean)
	local counts: { [string]: number } = {}
	for _ = 1, ROLLS do
		local name = Gifts.rarity(math.random(), rare)
		counts[name] = (counts[name] or 0) + 1
	end
	for _, odd in ipairs(odds) do
		local share = (counts[odd.rarity] or 0) / ROLLS * 100
		check(
			string.format("%s: %s share near %d%% (got %.2f%%)", label, odd.rarity, odd.percent, share),
			math.abs(share - odd.percent) <= 1
		)
	end
end
checkDistribution("ODDS 200k", Gifts.ODDS, false)
checkDistribution("RARE_ODDS 200k", Gifts.RARE_ODDS, true)

-- cash: base values and the level bonus
check("cash: Common level 1 is 60", Gifts.cash("Common", 1) == 60)
check("cash: Uncommon level 1 is 150", Gifts.cash("Uncommon", 1) == 150)
check("cash: Rare level 1 is 400", Gifts.cash("Rare", 1) == 400)
check("cash: Epic level 1 is 1200", Gifts.cash("Epic", 1) == 1200)
check("cash: Legendary level 1 is 5000", Gifts.cash("Legendary", 1) == 5000)
check("cash: Common level 2 is 67 (60 * 1.12 = 67.2, rounded down)", Gifts.cash("Common", 2) == 67)
check("cash: Rare level 11 is 880 (400 * 2.2)", Gifts.cash("Rare", 11) == 880)
check("cash: Epic level 26 is 4800 (exact, no float drift)", Gifts.cash("Epic", 26) == 4800)
check("cash: level 0 counts as level 1", Gifts.cash("Common", 0) == 60)
check("cash: NaN level counts as level 1", Gifts.cash("Common", NAN) == 60)
check("cash: fractional level is rounded down", Gifts.cash("Common", 2.9) == Gifts.cash("Common", 2))
check("cash: unknown rarity gives 0", Gifts.cash("Mythic", 1) == 0)

-- reward: cash and skin choices
local skins = { "van_red", "van_blue", "van_gold" }
local noOwned: { [string]: boolean } = {}

local r = Gifts.reward("Rare", skins, noOwned, 0.6, 0, 1, 1)
check("reward: kindRoll 0.6 gives cash", r.kind == "cash" and r.amount == 400)

r = Gifts.reward("Rare", skins, noOwned, 0.5, 0, 1, 1)
check("reward: kindRoll exactly 0.5 gives cash", r.kind == "cash")

r = Gifts.reward("Rare", skins, noOwned, NAN, 0, 1, 1)
check("reward: NaN kindRoll gives cash", r.kind == "cash")

r = Gifts.reward("Rare", skins, noOwned, -1, 0, 1, 1)
check("reward: negative kindRoll gives cash", r.kind == "cash")

r = Gifts.reward("Rare", skins, noOwned, 0.49, 0, 1, 1)
check("reward: kindRoll just under 0.5 gives a skin", r.kind == "skin")
check("reward: a new skin is not a duplicate and pays 0 cash", r.duplicate == false and r.amount == 0)

-- reward: unowned skins are preferred
local owned = { van_red = true }
r = Gifts.reward("Rare", skins, owned, 0.1, 0, 1, 1)
check("reward: owned skin is skipped, first unowned picked", r.id == "van_blue" and r.duplicate == false)
r = Gifts.reward("Rare", skins, owned, 0.1, 0.99, 1, 1)
check("reward: pick roll 0.99 gives the last unowned skin", r.id == "van_gold")
r = Gifts.reward("Rare", skins, owned, 0.1, 1, 1, 1)
check("reward: pick roll 1 gives the last unowned skin", r.id == "van_gold")
r = Gifts.reward("Rare", skins, owned, 0.1, NAN, 1, 1)
check("reward: NaN pick roll gives the first unowned skin", r.id == "van_blue")

-- reward: duplicates pay cash, using the higher stat
local all = { van_red = true, van_blue = true, van_gold = true }
r = Gifts.reward("Rare", skins, all, 0.1, 0, 1, 1)
check("reward: all owned gives a duplicate skin", r.kind == "skin" and r.duplicate == true)
check("reward: duplicate pays the Rare cash value", r.amount == 400)
r = Gifts.reward("Rare", skins, all, 0.1, 0, 1, 1)
check("reward: duplicate id is still one of the skins", r.id == "van_red")

r = Gifts.reward("Epic", skins, all, 0.1, 0, 3, 11)
check("reward: cash uses the higher stat (street 11 beats craft 3)", r.amount == Gifts.cash("Epic", 11) and r.amount == 2640)

r = Gifts.reward("Epic", skins, noOwned, 0.6, 0, 9, 2)
check("reward: cash uses the higher stat (craft 9 beats street 2)", r.kind == "cash" and r.amount == Gifts.cash("Epic", 9))

-- reward: an empty skin list falls back to cash
r = Gifts.reward("Epic", {}, noOwned, 0.1, 0, 1, 1)
check("reward: empty skin list gives cash", r.kind == "cash" and r.amount == 1200)
check("reward: cash reward has no id", r.id == nil)

-- playtimeReady: 5, 12, 20, 30, 45, 60 minutes
check("playtimeReady: 299 seconds is not enough for the first gift", not Gifts.playtimeReady(299, 0))
check("playtimeReady: 300 seconds (5 min) is ready for the first gift", Gifts.playtimeReady(300, 0))
check("playtimeReady: 719 seconds is not ready for the second gift", not Gifts.playtimeReady(719, 1))
check("playtimeReady: 720 seconds (12 min) is ready for the second gift", Gifts.playtimeReady(720, 1))
check("playtimeReady: 3600 seconds is ready for the sixth gift", Gifts.playtimeReady(3600, 5))
check("playtimeReady: 3599 seconds is not ready for the sixth gift", not Gifts.playtimeReady(3599, 5))
check("playtimeReady: nothing after the sixth gift, even with more time", not Gifts.playtimeReady(99999, 6))
check("playtimeReady: a negative count is not ready", not Gifts.playtimeReady(99999, -1))
check("playtimeReady: a fractional count is not ready", not Gifts.playtimeReady(99999, 1.5))
check("playtimeReady: NaN seconds is not ready", not Gifts.playtimeReady(NAN, 0))
check("playtimeReady: infinite seconds is not ready", not Gifts.playtimeReady(INF, 0))

-- playtimeIsRare: only the sixth (60 minute) gift is rare
check("playtimeIsRare: the fifth claim is followed by the rare box", Gifts.playtimeIsRare(5))
check("playtimeIsRare: the first gift is not rare", not Gifts.playtimeIsRare(0))
check("playtimeIsRare: the fourth gift is not rare", not Gifts.playtimeIsRare(4))
check("playtimeIsRare: NaN is not rare", not Gifts.playtimeIsRare(NAN))

-- dayOf: UTC day number
check("dayOf: time 0 is day 0", Gifts.dayOf(0) == 0)
check("dayOf: one second before midnight is still day 0", Gifts.dayOf(86399) == 0)
check("dayOf: midnight starts day 1", Gifts.dayOf(86400) == 1)
check("dayOf: NaN gives 0", Gifts.dayOf(NAN) == 0)
check("dayOf: negative time gives 0", Gifts.dayOf(-5) == 0)
check("dayOf: infinite time gives 0", Gifts.dayOf(INF) == 0)

-- Summary
print(string.format("Gifts tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d Gifts test(s) failed", failed))
end
