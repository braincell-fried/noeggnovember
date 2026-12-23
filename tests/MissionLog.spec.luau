--!strict
-- Tests for MissionLog. Plain Luau, no test framework.
-- Run this file with a Luau runner that supports require-by-string.

local MissionLog = require("../src/shared/MissionLog")

type Mission = MissionLog.Mission
type Goal = MissionLog.Goal
type Event = MissionLog.Event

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

local NAN = 0 / 0
local INF = math.huge

-- Builds a mission with plain filler text. Only the id, city, track, order and goal matter to the log.
local function mission(id: string, city: string, track: "craft" | "street", order: number, goal: Goal): Mission
	return {
		id = id,
		city = city,
		track = track,
		order = order,
		level = order,
		title = "Test " .. id,
		intro = "Intro",
		waiting = "Waiting",
		outro = "Outro",
		goal = goal,
		reward = { cash = 0, xp = 0, boxes = 0 },
	}
end

-- Shorthand for a job event.
local function job(city: string, stars: number?, stole: boolean?): Event
	return { kind = "job", city = city, stars = stars, stole = stole }
end

-- record: job goal
local jobGoal = mission("j", "maple", "craft", 1, { kind = "job", count = 3 })
check("job: a job with 1 star counts by default", MissionLog.record(jobGoal, 0, job("maple", 1)) == 1)
check("job: a job with 0 stars does not count", MissionLog.record(jobGoal, 0, job("maple", 0)) == 0)
check("job: a job with no stars does not count", MissionLog.record(jobGoal, 0, { kind = "job", city = "maple" }) == 0)
check("job: NaN stars do not count", MissionLog.record(jobGoal, 0, job("maple", NAN)) == 0)
check("job: a steal event does not count for a job goal", MissionLog.record(jobGoal, 0, { kind = "steal", city = "maple" }) == 0)
check("job: a fence event does not count for a job goal", MissionLog.record(jobGoal, 0, { kind = "fence", city = "maple", value = 50 }) == 0)
check("job: adds exactly 1 per event", MissionLog.record(jobGoal, 1, job("maple", 5)) == 2)

-- record: job goal with minStars and city filter
local fiveStar = mission("f", "maple", "craft", 1, { kind = "job", count = 6, minStars = 5, city = "maple" })
check("job minStars 5: 4 stars does not count", MissionLog.record(fiveStar, 0, job("maple", 4)) == 0)
check("job minStars 5: 5 stars counts", MissionLog.record(fiveStar, 0, job("maple", 5)) == 1)
check("job city filter: a job in another city does not count", MissionLog.record(fiveStar, 0, job("neon", 5)) == 0)
check("job city filter: a job in the right city counts", MissionLog.record(fiveStar, 0, job("maple", 5)) == 1)

local anyCity = mission("a", "maple", "craft", 1, { kind = "job", count = 2 })
check("job with no city filter counts in any city", MissionLog.record(anyCity, 0, job("neon", 2)) == 1)

-- record: steal goal
local stealGoal = mission("s", "rustwood", "street", 1, { kind = "steal", count = 2 })
check("steal: a steal event adds 1", MissionLog.record(stealGoal, 0, { kind = "steal", city = "rustwood" }) == 1)
check("steal: a job event does not count", MissionLog.record(stealGoal, 0, job("rustwood", 5, true)) == 0)
check("steal: the stars of a steal event are ignored", MissionLog.record(stealGoal, 0, { kind = "steal", city = "rustwood", stars = 0 }) == 1)
check("steal: city filter applies (other city does not count)", MissionLog.record(mission("s2", "maple", "street", 1, { kind = "steal", count = 2, city = "maple" }), 0, { kind = "steal", city = "neon" }) == 0)

-- record: perfect goal (job by stealing, default minStars 4)
local perfectGoal = mission("p", "neon", "street", 1, { kind = "perfect", count = 2 })
check("perfect: stolen 4-star job counts (default minStars 4)", MissionLog.record(perfectGoal, 0, job("neon", 4, true)) == 1)
check("perfect: stolen 5-star job counts", MissionLog.record(perfectGoal, 0, job("neon", 5, true)) == 1)
check("perfect: stolen 3-star job does not count", MissionLog.record(perfectGoal, 0, job("neon", 3, true)) == 0)
check("perfect: honest 5-star job does not count", MissionLog.record(perfectGoal, 0, job("neon", 5, false)) == 0)
check("perfect: job with no stole flag does not count", MissionLog.record(perfectGoal, 0, job("neon", 5)) == 0)
check("perfect: a steal event does not count", MissionLog.record(perfectGoal, 0, { kind = "steal", city = "neon", stars = 5, stole = true }) == 0)
check("perfect: city filter applies", MissionLog.record(mission("p2", "neon", "street", 1, { kind = "perfect", count = 2, city = "neon" }), 0, job("maple", 5, true)) == 0)

local perfectFive = mission("p5", "neon", "street", 1, { kind = "perfect", count = 2, minStars = 5 })
check("perfect minStars 5: stolen 4-star job does not count", MissionLog.record(perfectFive, 0, job("neon", 4, true)) == 0)

-- record: fence goal adds the value of each sale
local fenceGoal = mission("fc", "goldcrest", "street", 1, { kind = "fence", count = 500 })
check("fence: a sale adds its value", MissionLog.record(fenceGoal, 0, { kind = "fence", city = "goldcrest", value = 120 }) == 120)
check("fence: a sale adds on top of progress", MissionLog.record(fenceGoal, 120, { kind = "fence", city = "goldcrest", value = 80 }) == 200)
check("fence: a fractional value is rounded down", MissionLog.record(fenceGoal, 0, { kind = "fence", city = "goldcrest", value = 10.9 }) == 10)
check("fence: a sale with no value adds nothing", MissionLog.record(fenceGoal, 0, { kind = "fence", city = "goldcrest" }) == 0)
check("fence: a zero or negative value adds nothing", MissionLog.record(fenceGoal, 5, { kind = "fence", city = "goldcrest", value = -40 }) == 5)
check("fence: a NaN value adds nothing", MissionLog.record(fenceGoal, 5, { kind = "fence", city = "goldcrest", value = NAN }) == 5)
check("fence: a job event does not add fence value", MissionLog.record(fenceGoal, 0, { kind = "job", city = "goldcrest", stars = 5, value = 300 }) == 0)
check("fence: infinite value adds nothing", MissionLog.record(fenceGoal, 5, { kind = "fence", city = "goldcrest", value = INF }) == 5)

-- record: cap at the count
check("cap: progress never goes above the count", MissionLog.record(jobGoal, 3, job("maple", 5)) == 3)
check("cap: a big fence sale is capped at the count", MissionLog.record(fenceGoal, 400, { kind = "fence", city = "goldcrest", value = 900 }) == 500)
check("cap: progress already above the count is capped", MissionLog.record(jobGoal, 10, job("maple", 5)) == 3)

-- record: bad progress and bad counts
check("record: NaN progress counts as 0", MissionLog.record(jobGoal, NAN, job("maple", 5)) == 1)
check("record: negative progress counts as 0", MissionLog.record(jobGoal, -4, job("maple", 5)) == 1)
local zeroCount = mission("z", "maple", "craft", 1, { kind = "job", count = 0 })
check("record: a goal with count 0 never progresses", MissionLog.record(zeroCount, 0, job("maple", 5)) == 0)
local nanCount = mission("n", "maple", "craft", 1, { kind = "job", count = NAN })
check("record: a goal with NaN count never progresses", MissionLog.record(nanCount, 0, job("maple", 5)) == 0)

-- isComplete
check("isComplete: progress equal to the count is complete", MissionLog.isComplete(jobGoal, 3))
check("isComplete: one short is not complete", not MissionLog.isComplete(jobGoal, 2))
check("isComplete: above the count is complete", MissionLog.isComplete(jobGoal, 9))
check("isComplete: NaN progress is not complete", not MissionLog.isComplete(jobGoal, NAN))
check("isComplete: a goal with count 0 is never complete", not MissionLog.isComplete(zeroCount, 0))
check("isComplete: a goal with NaN count is never complete", not MissionLog.isComplete(nanCount, 99))

-- available: a shared list for the tests below
local maple1 = mission("maple_1", "maple", "craft", 1, { kind = "job", count = 2 })
local maple2 = mission("maple_2", "maple", "craft", 2, { kind = "job", count = 2 })
local maple3 = mission("maple_3", "maple", "craft", 3, { kind = "job", count = 2 })
local mapleStreet1 = mission("maple_s1", "maple", "street", 1, { kind = "steal", count = 2 })
local neon1 = mission("neon_1", "neon", "craft", 1, { kind = "job", count = 2 })
-- Listed out of order on purpose: available must respect order, not list position.
local list = { maple3, neon1, maple1, mapleStreet1, maple2 }
local NOBODY: { [string]: boolean } = {}

local pick = MissionLog.available(list, NOBODY, NOBODY, "maple", "craft")
check("available: lowest order is offered first, even when listed last", pick ~= nil and pick.id == "maple_1")

local done1: { [string]: boolean } = { maple_1 = true }
pick = MissionLog.available(list, done1, NOBODY, "maple", "craft")
check("available: a done mission is skipped", pick ~= nil and pick.id == "maple_2")

local done12: { [string]: boolean } = { maple_1 = true, maple_2 = true }
pick = MissionLog.available(list, done12, NOBODY, "maple", "craft")
check("available: next after two done is order 3", pick ~= nil and pick.id == "maple_3")

local doneAll: { [string]: boolean } = { maple_1 = true, maple_2 = true, maple_3 = true }
pick = MissionLog.available(list, doneAll, NOBODY, "maple", "craft")
check("available: nil when every mission in the track is done", pick == nil)

pick = MissionLog.available(list, NOBODY, NOBODY, "neon", "craft")
check("available: city filter (neon gives only neon missions)", pick ~= nil and pick.id == "neon_1")

pick = MissionLog.available(list, NOBODY, NOBODY, "goldcrest", "craft")
check("available: a city with no missions gives nil", pick == nil)

pick = MissionLog.available(list, NOBODY, NOBODY, "maple", "street")
check("available: track filter (street gives the street mission)", pick ~= nil and pick.id == "maple_s1")

pick = MissionLog.available(list, NOBODY, NOBODY, "neon", "street")
check("available: a track with no missions in that city gives nil", pick == nil)

-- One mission at a time per track: an active mission on the same track blocks the next one
local activeMaple1: { [string]: boolean } = { maple_1 = true }
pick = MissionLog.available(list, NOBODY, activeMaple1, "maple", "craft")
check("available: the active mission itself is still offered (waiting line)", pick ~= nil and pick.id == "maple_1")

local activeOtherCity: { [string]: boolean } = { neon_1 = true }
pick = MissionLog.available(list, NOBODY, activeOtherCity, "maple", "craft")
check("available: an active mission in another city blocks the track", pick == nil)

local activeDone: { [string]: boolean } = { neon_1 = true }
local doneNeon: { [string]: boolean } = { neon_1 = true }
pick = MissionLog.available(list, doneNeon, activeDone, "maple", "craft")
check("available: a done active mission does not block", pick ~= nil and pick.id == "maple_1")

local activeStreet: { [string]: boolean } = { maple_s1 = true }
pick = MissionLog.available(list, NOBODY, activeStreet, "maple", "craft")
check("available: an active mission on the other track does not block", pick ~= nil and pick.id == "maple_1")

-- Summary
print(string.format("MissionLog tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d MissionLog test(s) failed", failed))
end
