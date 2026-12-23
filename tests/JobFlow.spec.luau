--!strict
-- Tests for JobFlow. Plain Luau, no test framework.
-- Run this file with a Luau runner that supports require-by-string.

local JobFlow = require("../src/shared/JobFlow")

-- The type of a flow, taken from what JobFlow.new returns.
type Flow = typeof(JobFlow.new(1))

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

-- True when JobFlow.new raises an error for this stage count.
local function badCount(count: number): boolean
	local ok = pcall(JobFlow.new, count)
	return not ok
end

-- True when stateOf gives the expected state for every stage, in order.
local function statesAre(flow: Flow, expected: { string }): boolean
	for i = 1, #expected do
		if JobFlow.stateOf(flow, i) ~= expected[i] then
			return false
		end
	end
	return true
end

-- new
local f = JobFlow.new(3)
check("new: stageCount is stored", f.stageCount == 3)
check("new: current starts at 1", JobFlow.current(f) == 1)
check("new: not done at start", not JobFlow.isDone(f))
check("new: a single stage is allowed", JobFlow.current(JobFlow.new(1)) == 1)

-- Invalid counts must raise an error
check("new: count 0 errors", badCount(0))
check("new: fractional count 1.5 errors", badCount(1.5))
check("new: NaN count errors", badCount(NAN))

-- advance through all stages
local a = JobFlow.new(3)
check("advance: first call returns false", JobFlow.advance(a) == false)
check("advance: now at stage 2", JobFlow.current(a) == 2)
check("advance: second call returns false", JobFlow.advance(a) == false)
check("advance: now at stage 3", JobFlow.current(a) == 3)
check("advance: not done before the last stage is left", not JobFlow.isDone(a))
check("advance: leaving the last stage returns true", JobFlow.advance(a) == true)
check("advance: done after the last stage", JobFlow.isDone(a))
check("advance: current is stageCount + 1 when done", JobFlow.current(a) == 4)

-- advance on a single-stage job finishes it at once
local single = JobFlow.new(1)
check("advance: one-stage job is done on first advance", JobFlow.advance(single) == true)
check("advance: one-stage job reports done", JobFlow.isDone(single))

-- advance when already done is a no-op that returns true
check("advance when done: returns true", JobFlow.advance(a) == true)
check("advance when done: still done", JobFlow.isDone(a))
check("advance when done: current does not move", JobFlow.current(a) == 4)

-- reset
JobFlow.reset(a)
check("reset: back to stage 1", JobFlow.current(a) == 1)
check("reset: not done", not JobFlow.isDone(a))
check("reset: advance works again", JobFlow.advance(a) == false and JobFlow.current(a) == 2)
JobFlow.reset(a)
check("reset: second reset still at stage 1", JobFlow.current(a) == 1)

-- stateOf before advancing
local s = JobFlow.new(3)
check("stateOf: start is active, todo, todo", statesAre(s, { "active", "todo", "todo" }))

-- stateOf after one advance
JobFlow.advance(s)
check("stateOf: after one advance is done, active, todo", statesAre(s, { "done", "active", "todo" }))

-- stateOf after two advances
JobFlow.advance(s)
check("stateOf: after two advances is done, done, active", statesAre(s, { "done", "done", "active" }))

-- stateOf after done: every stage reads done
JobFlow.advance(s)
check("stateOf: after done every stage is done", statesAre(s, { "done", "done", "done" }))

-- stateOf for invalid indexes: 0, count + 1, fractional, NaN, all read todo
local bad = JobFlow.new(3)
local allInvalidTodo = true
for _, idx in ipairs({ 0, 4, 1.5, NAN }) do
	if JobFlow.stateOf(bad, idx) ~= "todo" then
		allInvalidTodo = false
	end
end
check("stateOf invalid index: start reads todo", allInvalidTodo)

JobFlow.advance(bad)
JobFlow.advance(bad)
JobFlow.advance(bad)
allInvalidTodo = true
for _, idx in ipairs({ 0, 4, 1.5, NAN }) do
	if JobFlow.stateOf(bad, idx) ~= "todo" then
		allInvalidTodo = false
	end
end
check("stateOf invalid index: after done still reads todo", allInvalidTodo)

-- Summary
print(string.format("JobFlow tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d JobFlow test(s) failed", failed))
end
