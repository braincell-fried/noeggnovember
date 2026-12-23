--!strict
-- JobFlow: pure logic for the order of cleaning stages in one job.
-- The job moves through stages 1..stageCount in order, then becomes done.
-- This file makes no engine calls, so it can be tested outside Studio.

-- The flow: how many stages there are, which one is active, and whether the job is done.
export type Flow = {
	stageCount: number,
	current: number,
	done: boolean,
}

-- The shape of this module, so every function has a typed signature.
type JobFlowModule = {
	new: (stageCount: number) -> Flow,
	current: (flow: Flow) -> number,
	advance: (flow: Flow) -> boolean,
	isDone: (flow: Flow) -> boolean,
	reset: (flow: Flow) -> (),
	stateOf: (flow: Flow, index: number) -> "done" | "active" | "todo",
}

-- True only when index is a whole number from 1 to flow.stageCount.
local function isValidStage(flow: Flow, index: number): boolean
	if index ~= index then
		return false
	end
	return index % 1 == 0 and index >= 1 and index <= flow.stageCount
end

-- Makes a new flow with `stageCount` stages, starting at stage 1 and not done.
local function new(stageCount: number): Flow
	-- stageCount must be a whole number of at least 1. NaN and infinity fail these checks too.
	if stageCount ~= stageCount or stageCount < 1 or stageCount % 1 ~= 0 then
		error("JobFlow.new: stageCount must be a whole number of at least 1", 2)
	end
	return { stageCount = stageCount, current = 1, done = false }
end

-- Returns the active stage (1 to stageCount), or stageCount + 1 once the job is done.
local function current(flow: Flow): number
	if flow.done then
		return flow.stageCount + 1
	end
	return flow.current
end

-- Moves to the next stage. Returns true only when the whole job is now done.
-- Leaving the last stage marks the job done. Calling this on a done job does nothing and returns true.
local function advance(flow: Flow): boolean
	if flow.done then
		return true
	end
	if flow.current < flow.stageCount then
		flow.current += 1
		return false
	end
	flow.done = true
	return true
end

-- True when the whole job has been finished.
local function isDone(flow: Flow): boolean
	return flow.done
end

-- Sends the flow back to stage 1 and clears the done flag.
local function reset(flow: Flow): ()
	flow.current = 1
	flow.done = false
end

-- For the checklist: "done" for finished stages, "active" for the current stage, "todo" for the rest.
-- Once the job is done, every stage reads "done". An invalid index reads "todo".
local function stateOf(flow: Flow, index: number): "done" | "active" | "todo"
	if not isValidStage(flow, index) then
		return "todo"
	end
	if flow.done or index < flow.current then
		return "done"
	end
	if index == flow.current then
		return "active"
	end
	return "todo"
end

local JobFlow: JobFlowModule = {
	new = new,
	current = current,
	advance = advance,
	isDone = isDone,
	reset = reset,
	stateOf = stateOf,
}

return JobFlow
