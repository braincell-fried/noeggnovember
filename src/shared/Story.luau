--!strict
-- Story: the order of story phases in the first 10 minutes, and which path the player is on.
-- Events move the state forward. Events that don't fit the current phase change nothing.
-- This file makes no engine calls, so it can be tested outside Studio.

-- Where the story is now.
export type Phase = "knock" | "first_job" | "leads" | "mission_talk" | "mission_job" | "mission_return" | "free"

-- Good or bad, decided when the first job ends.
export type Path = "undecided" | "good" | "bad"

-- Everything the story needs to remember.
export type State = {
	phase: Phase,
	path: Path,
	stole: boolean,
	caught: boolean,
	leadJobs: number,
	leadsNeeded: number,
	cased: boolean,
	missionJobDone: boolean,
}

-- Things that happen in the game and are reported to the story.
export type Event =
	"first_accepted"
	| "first_finished"
	| "first_caught"
	| "stole"
	| "lead_finished"
	| "mission_accepted"
	| "mission_job_finished"
	| "mission_cased"
	| "mission_reported"

-- The shape of this module, so every function has a typed signature.
type StoryModule = {
	new: (leadsNeeded: number) -> State,
	apply: (state: State, event: Event) -> boolean,
}

-- True only for a normal whole number (not NaN, not infinity, no fraction).
local function isWhole(x: number): boolean
	return x == x and x ~= math.huge and x ~= -math.huge and x % 1 == 0
end

-- Makes a new story at the start. leadsNeeded is how many neighbour jobs come before the mission.
local function new(leadsNeeded: number): State
	if not isWhole(leadsNeeded) or leadsNeeded < 1 then
		error("Story.new: leadsNeeded must be a whole number of at least 1", 2)
	end
	return {
		phase = "knock",
		path = "undecided",
		stole = false,
		caught = false,
		leadJobs = 0,
		leadsNeeded = leadsNeeded,
		cased = false,
		missionJobDone = false,
	}
end

-- Applies one event. Returns true if anything in the state changed, false otherwise.
-- "stole" works in any phase: it marks the theft, and the path is only decided when the first job ends.
local function apply(state: State, event: Event): boolean
	if event == "stole" then
		if state.stole then
			return false
		end
		state.stole = true
		return true
	end

	if state.phase == "knock" then
		if event == "first_accepted" then
			state.phase = "first_job"
			return true
		end

	elseif state.phase == "first_job" then
		if event == "first_finished" then
			-- Finishing the job decides the path: bad if anything was stolen.
			state.path = if state.stole then "bad" else "good"
			state.phase = "leads"
			return true
		end
		if event == "first_caught" then
			state.caught = true
			state.path = "bad"
			state.phase = "leads"
			return true
		end

	elseif state.phase == "leads" then
		if event == "lead_finished" then
			state.leadJobs += 1
			if state.leadJobs >= state.leadsNeeded then
				state.phase = "mission_talk"
			end
			return true
		end

	elseif state.phase == "mission_talk" then
		if event == "mission_accepted" then
			state.phase = "mission_job"
			return true
		end

	elseif state.phase == "mission_job" then
		local changed = false
		if event == "mission_cased" and not state.cased then
			state.cased = true
			changed = true
		elseif event == "mission_job_finished" and not state.missionJobDone then
			state.missionJobDone = true
			changed = true
		end
		if not changed then
			return false
		end
		-- Good path: the job being done is enough. Bad path: it also needs the casing, in either order.
		if state.path == "good" and state.missionJobDone then
			state.phase = "free"
		elseif state.path == "bad" and state.cased and state.missionJobDone then
			state.phase = "mission_return"
		end
		return true

	elseif state.phase == "mission_return" then
		if event == "mission_reported" then
			state.phase = "free"
			return true
		end
	end

	-- Nothing matched the current phase.
	return false
end

local Story: StoryModule = {
	new = new,
	apply = apply,
}

return Story
