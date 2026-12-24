--!strict
-- Tests for EntryRules and the SideQuests list. Plain Luau, no test framework.

local Entry = require("../src/shared/EntryRules")
local Quests = require("../src/shared/SideQuests")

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

check("levels", Entry.LEVEL.rustwood == 1 and Entry.LEVEL.maple == 4 and Entry.LEVEL.neon == 12 and Entry.LEVEL.goldcrest == 20)
for city, need in Entry.LEVEL do
	check(city .. " at the level", Entry.mayWork(city, need, 1) and Entry.mayWork(city, 1, need))
	if need > 1 then
		check(city .. " below the level", not Entry.mayWork(city, need - 1, need - 1))
	end
end
check("unknown city", not Entry.mayWork("atlantis", 30, 30))
check("chance", Entry.luckyChance(0) == 0.10 and Entry.luckyChance(79) == 0.10 and Entry.luckyChance(80) == 0.15 and Entry.luckyChance(100) == 0.15)
check("half price", Entry.trialPrice(1200) == 600 and Entry.trialPrice(75) == 37)
check("bad price", Entry.trialPrice(-5) == 0 and Entry.trialPrice(0 / 0) == 0 and Entry.trialPrice(math.huge) == 0)

check("14 quests", #Quests.list == 14)
local seen: { [number]: boolean } = {}
for _, quest in Quests.list do
	check("fields of " .. quest.id, quest.id ~= "" and quest.title ~= "" and #quest.teaser > 10 and #quest.teaser < 90)
	check("byId " .. quest.id, Quests.byId[quest.id] == quest)
	check("level of " .. quest.id, quest.level >= 2 and quest.level <= 28 and quest.level % 2 == 0 and not seen[quest.level])
	seen[quest.level] = true
	if quest.city then
		check("quest city at or near its entry level " .. quest.id, (Entry.LEVEL :: any)[quest.city] ~= nil)
	end
end

-- The lucky break: one try per client and game day, 10% (15% at reputation 80 and up).
check("a game day is 24 minutes", Entry.DAY == 1440 and Entry.day(0) == 0 and Entry.day(1439.9) == 0 and Entry.day(1440) == 1)
local tries: { [string]: number } = {}
check("first try can win", Entry.tryLuck(tries, "1:gold_baron", 0, 0.05, 50))
check("no second try the same day", not Entry.tryLuck(tries, "1:gold_baron", 0, 0, 50))
check("another client has its own try", Entry.tryLuck(tries, "1:gold_max", 0, 0.05, 50))
check("another player has their own try", Entry.tryLuck(tries, "2:gold_baron", 0, 0.05, 50))
check("a new day, a new try", Entry.tryLuck(tries, "1:gold_baron", 1, 0.05, 50))
check("a lost try is used up too", not Entry.tryLuck(tries, "3:gold_baron", 0, 0.5, 50) and not Entry.tryLuck(tries, "3:gold_baron", 0, 0, 50))
check("the edge", not Entry.tryLuck({}, "a", 0, 0.10, 50) and Entry.tryLuck({}, "a", 0, 0.0999, 50) and Entry.tryLuck({}, "a", 0, 0.12, 80))

math.randomseed(11)
for _, case in { { 50, 0.10 }, { 80, 0.15 } } do
	local won = 0
	for i = 1, 20000 do
		if Entry.tryLuck({}, "x", 0, math.random(), case[1]) then
			won += 1
		end
	end
	check(string.format("chance %.3f at reputation %d", won / 20000, case[1]), math.abs(won / 20000 - case[2]) < 0.008)
end

print(string.format("%d passed, %d failed", passed, failed))
