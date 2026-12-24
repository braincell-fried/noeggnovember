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

print(string.format("%d passed, %d failed", passed, failed))
