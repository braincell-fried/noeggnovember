--!strict
-- Tests for Story. Plain Luau, no test framework.
-- Run this file with a Luau runner that supports require-by-string.

local Story = require("../src/shared/Story")

-- The type of a story state, taken from what Story.new returns.
type State = typeof(Story.new(1))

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

-- True when Story.new raises an error for this count.
local function badCount(count: number): boolean
	local ok = pcall(Story.new, count)
	return not ok
end

-- True when the state is in this phase with this path.
local function isAt(s: State, phase: string, path: string): boolean
	return s.phase == phase and s.path == path
end

-- new
local n = Story.new(3)
check("new: starts at knock", n.phase == "knock")
check("new: path is undecided", n.path == "undecided")
check("new: nothing stolen or caught", not n.stole and not n.caught)
check("new: no lead jobs done", n.leadJobs == 0)
check("new: leadsNeeded is stored", n.leadsNeeded == 3)
check("new: no casing or mission job yet", not n.cased and not n.missionJobDone)
check("new: a count of 1 is allowed", Story.new(1).leadsNeeded == 1)
check("new: count 0 errors", badCount(0))
check("new: negative count errors", badCount(-1))
check("new: fractional count errors", badCount(1.5))
check("new: NaN count errors", badCount(NAN))
check("new: infinite count errors", badCount(INF))
check("new: negative infinite count errors", badCount(-INF))

-- The full good path: a clean first job, two neighbour jobs, the mission, then free play.
local good = Story.new(2)
check("good: first_accepted changes the state", Story.apply(good, "first_accepted"))
check("good: now in first_job", good.phase == "first_job")
check("good: first_finished changes the state", Story.apply(good, "first_finished"))
check("good: clean first job gives the good path", isAt(good, "leads", "good"))
check("good: first neighbour job counts", Story.apply(good, "lead_finished") and good.leadJobs == 1)
check("good: still in leads after one of two", good.phase == "leads")
check("good: second neighbour job moves to mission_talk", Story.apply(good, "lead_finished") and good.phase == "mission_talk")
check("good: mission_accepted moves to mission_job", Story.apply(good, "mission_accepted") and good.phase == "mission_job")
check("good: mission job finished frees the story", Story.apply(good, "mission_job_finished") and good.phase == "free")
check("good: path stays good to the end", good.path == "good")

-- The bad path through stealing: the path is decided only when the first job ends.
local stolen = Story.new(1)
Story.apply(stolen, "first_accepted")
check("stole: stealing during the first job is recorded", Story.apply(stolen, "stole") and stolen.stole)
check("stole: path is still undecided before the first job ends", stolen.path == "undecided")
check("stole: stealing twice changes nothing", not Story.apply(stolen, "stole"))
Story.apply(stolen, "first_finished")
check("stole: first job ending after theft gives the bad path", isAt(stolen, "leads", "bad"))
check("stole: a stolen first job is not counted as caught", not stolen.caught)
Story.apply(stolen, "lead_finished")
check("stole: one neighbour job goes to mission_talk", stolen.phase == "mission_talk")
Story.apply(stolen, "mission_accepted")
check("stole: mission_cased only records the casing", Story.apply(stolen, "mission_cased") and stolen.cased and stolen.phase == "mission_job")
check("stole: casing twice changes nothing", not Story.apply(stolen, "mission_cased"))
check("stole: bad path needs the report, not just the casing and job", stolen.phase == "mission_job")
check("stole: finishing the job after casing goes to mission_return", Story.apply(stolen, "mission_job_finished") and stolen.phase == "mission_return")
check("stole: mission_reported frees the story", Story.apply(stolen, "mission_reported") and stolen.phase == "free")

-- The bad path through being caught on the first job.
local caught = Story.new(1)
Story.apply(caught, "first_accepted")
check("caught: first_caught changes the state", Story.apply(caught, "first_caught"))
check("caught: being caught sets caught and the bad path", caught.caught and isAt(caught, "leads", "bad"))
check("caught: being caught does not count as stealing", not caught.stole)
Story.apply(caught, "lead_finished")
check("caught: one neighbour job still leads to mission_talk", caught.phase == "mission_talk")

-- Mission events in both orders on the bad path.
local jobFirst = Story.new(1)
Story.apply(jobFirst, "first_accepted")
Story.apply(jobFirst, "stole")
Story.apply(jobFirst, "first_finished")
Story.apply(jobFirst, "lead_finished")
Story.apply(jobFirst, "mission_accepted")
Story.apply(jobFirst, "mission_job_finished")
check("order: job finished before casing waits in mission_job", jobFirst.phase == "mission_job")
check("order: casing after the job finished goes to mission_return", Story.apply(jobFirst, "mission_cased") and jobFirst.phase == "mission_return")

-- The good path does not need the casing, but casing is still recorded.
local goodCased = Story.new(1)
Story.apply(goodCased, "first_accepted")
Story.apply(goodCased, "first_finished")
Story.apply(goodCased, "lead_finished")
Story.apply(goodCased, "mission_accepted")
check("good casing: casing alone does not free the story", Story.apply(goodCased, "mission_cased") and goodCased.phase == "mission_job")
check("good casing: the job finishing frees the story on the good path", Story.apply(goodCased, "mission_job_finished") and goodCased.phase == "free")

-- Stealing after the path is decided changes only the stole flag.
local lateSteal = Story.new(1)
Story.apply(lateSteal, "first_accepted")
Story.apply(lateSteal, "first_finished")
check("late steal: stealing after a good first job is recorded", Story.apply(lateSteal, "stole") and lateSteal.stole)
check("late steal: the path stays good", lateSteal.path == "good")

-- Leads: the mission only starts after enough neighbour jobs.
local leads = Story.new(3)
Story.apply(leads, "first_accepted")
Story.apply(leads, "first_finished")
Story.apply(leads, "lead_finished")
Story.apply(leads, "lead_finished")
check("leads: two of three is not enough", leads.phase == "leads" and leads.leadJobs == 2)
Story.apply(leads, "lead_finished")
check("leads: three of three starts the mission talk", leads.phase == "mission_talk" and leads.leadJobs == 3)

-- Events that don't fit the phase change nothing.
local knock = Story.new(2)
check("knock: lead_finished does nothing", not Story.apply(knock, "lead_finished") and knock.phase == "knock")
check("knock: first_finished does nothing", not Story.apply(knock, "first_finished") and knock.phase == "knock")
check("knock: first_caught does nothing", not Story.apply(knock, "first_caught") and not knock.caught)
check("knock: mission_accepted does nothing", not Story.apply(knock, "mission_accepted") and knock.phase == "knock")
check("knock: mission_cased does nothing", not Story.apply(knock, "mission_cased") and not knock.cased)
check("knock: mission_reported does nothing", not Story.apply(knock, "mission_reported") and knock.phase == "knock")

local firstJob = Story.new(2)
Story.apply(firstJob, "first_accepted")
check("first_job: a second first_accepted does nothing", not Story.apply(firstJob, "first_accepted") and firstJob.phase == "first_job")
check("first_job: lead_finished does nothing", not Story.apply(firstJob, "lead_finished") and firstJob.leadJobs == 0)
check("first_job: mission_accepted does nothing", not Story.apply(firstJob, "mission_accepted") and firstJob.phase == "first_job")

local leadsPhase = Story.new(2)
Story.apply(leadsPhase, "first_accepted")
Story.apply(leadsPhase, "first_finished")
check("leads: first_finished again does nothing", not Story.apply(leadsPhase, "first_finished"))
check("leads: first_caught does nothing and sets no caught flag", not Story.apply(leadsPhase, "first_caught") and not leadsPhase.caught)
check("leads: mission_cased does nothing", not Story.apply(leadsPhase, "mission_cased") and not leadsPhase.cased)
check("leads: mission_accepted does nothing", not Story.apply(leadsPhase, "mission_accepted") and leadsPhase.phase == "leads")

local talk = Story.new(1)
Story.apply(talk, "first_accepted")
Story.apply(talk, "first_finished")
Story.apply(talk, "lead_finished")
check("mission_talk: lead_finished does nothing", not Story.apply(talk, "lead_finished") and talk.leadJobs == 1)
check("mission_talk: mission_cased does nothing", not Story.apply(talk, "mission_cased") and not talk.cased)
check("mission_talk: mission_job_finished does nothing", not Story.apply(talk, "mission_job_finished") and talk.phase == "mission_talk")
check("mission_talk: mission_reported does nothing", not Story.apply(talk, "mission_reported") and talk.phase == "mission_talk")

local missionJob = Story.new(1)
Story.apply(missionJob, "first_accepted")
Story.apply(missionJob, "first_finished")
Story.apply(missionJob, "lead_finished")
Story.apply(missionJob, "mission_accepted")
check("mission_job: mission_reported does nothing", not Story.apply(missionJob, "mission_reported") and missionJob.phase == "mission_job")
check("mission_job: lead_finished does nothing", not Story.apply(missionJob, "lead_finished") and missionJob.leadJobs == 1)
check("mission_job: mission_accepted again does nothing", not Story.apply(missionJob, "mission_accepted"))
check("mission_job: job finished twice changes nothing on the second time", Story.apply(missionJob, "mission_job_finished") and not Story.apply(missionJob, "mission_job_finished"))

local ret = Story.new(1)
Story.apply(ret, "first_accepted")
Story.apply(ret, "stole")
Story.apply(ret, "first_finished")
Story.apply(ret, "lead_finished")
Story.apply(ret, "mission_accepted")
Story.apply(ret, "mission_cased")
Story.apply(ret, "mission_job_finished")
check("mission_return: reached as expected", ret.phase == "mission_return")
check("mission_return: mission_cased does nothing", not Story.apply(ret, "mission_cased"))
check("mission_return: mission_job_finished does nothing", not Story.apply(ret, "mission_job_finished"))
check("mission_return: mission_accepted does nothing", not Story.apply(ret, "mission_accepted") and ret.phase == "mission_return")
check("mission_return: mission_reported moves to free", Story.apply(ret, "mission_reported") and ret.phase == "free")

-- Free play: story events do nothing, but stealing still gets recorded.
local free = Story.new(1)
Story.apply(free, "first_accepted")
Story.apply(free, "first_finished")
Story.apply(free, "lead_finished")
Story.apply(free, "mission_accepted")
Story.apply(free, "mission_job_finished")
check("free: lead_finished does nothing", not Story.apply(free, "lead_finished"))
check("free: mission_reported does nothing", not Story.apply(free, "mission_reported"))
check("free: first_accepted does nothing", not Story.apply(free, "first_accepted"))
check("free: stealing is still recorded", Story.apply(free, "stole") and free.stole)
check("free: stays free", free.phase == "free" and free.path == "good")

-- Summary
print(string.format("Story tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d Story test(s) failed", failed))
end
