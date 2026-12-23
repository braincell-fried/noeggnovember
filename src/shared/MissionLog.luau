--!strict
-- MissionLog: the rules for story missions.
-- It picks the next mission to offer, counts progress from game events, and says when a mission is done.
-- The mission text and rewards are data (Missions.luau). This file only reads them.
-- This file makes no engine calls, so it can be tested outside Studio.

-- The two stats a mission can belong to.
export type Track = "craft" | "street"

-- What a mission asks the player to do.
-- job: finish jobs (with at least minStars stars, default 1).
-- steal: steal items.
-- perfect: finish jobs by stealing with at least minStars stars (default 4).
-- fence: sell stolen loot; each event adds its value.
-- city: when set, only events in that city count.
export type Goal = {
	kind: "job" | "steal" | "perfect" | "fence",
	count: number,
	city: string?,
	minStars: number?,
}

-- What a finished mission pays. rareBoxes and skin are optional.
export type Reward = {
	cash: number,
	xp: number,
	boxes: number,
	rareBoxes: number?,
	skin: string?,
}

-- One story mission. Missions are ordered within their city and track by order.
export type Mission = {
	id: string,
	city: string,
	track: Track,
	order: number,
	level: number,
	title: string,
	intro: string,
	waiting: string,
	outro: string,
	goal: Goal,
	reward: Reward,
}

-- Something that happened in the game, as the log needs to see it.
-- stars is for jobs, value is for fence sales, stole is true for a job done by stealing.
export type Event = {
	kind: "job" | "steal" | "fence",
	city: string,
	stars: number?,
	value: number?,
	stole: boolean?,
}

-- The shape of this module, so every function has a typed signature.
type MissionLogModule = {
	available: (
		missions: { Mission },
		done: { [string]: boolean },
		active: { [string]: boolean },
		city: string,
		track: Track
	) -> Mission?,
	record: (mission: Mission, progress: number, event: Event) -> number,
	isComplete: (mission: Mission, progress: number) -> boolean,
}

-- True for a normal number: not NaN and not infinity.
local function isFinite(x: number): boolean
	return x == x and x ~= math.huge and x ~= -math.huge
end

-- True when the goal has no city filter, or the filter matches the event's city.
local function cityMatches(goal: Goal, city: string): boolean
	return goal.city == nil or goal.city == city
end

-- True when the event has a usable star count of at least the minimum.
local function hasStars(event: Event, minimum: number): boolean
	local stars = event.stars
	return stars ~= nil and isFinite(stars) and stars >= minimum
end

-- The next mission for this city and track.
-- It is the not-yet-done mission with the lowest order. Missions that are done are skipped.
-- If another mission on the same track is already running (one at a time per track), it gives nil.
-- Returns nil when nothing is left.
local function available(
	missions: { Mission },
	done: { [string]: boolean },
	active: { [string]: boolean },
	city: string,
	track: Track
): Mission?
	local best: Mission? = nil
	for _, mission in ipairs(missions) do
		if mission.city == city and mission.track == track and done[mission.id] ~= true then
			if best == nil or mission.order < best.order then
				best = mission
			end
		end
	end
	if best == nil then
		return nil
	end
	local chosen: Mission = best
	for _, mission in ipairs(missions) do
		if mission.track == track and mission.id ~= chosen.id and active[mission.id] == true and done[mission.id] ~= true then
			return nil
		end
	end
	return chosen
end

-- The new progress after one game event.
-- Each event adds at most one step (fence adds its value). The result never goes above the goal count.
-- A bad current progress counts as 0. A goal with a bad count can never progress.
-- Events outside the goal's city (when it has one) add nothing.
local function record(mission: Mission, progress: number, event: Event): number
	local goal = mission.goal
	if not isFinite(goal.count) or goal.count <= 0 then
		return 0
	end
	local current = 0
	if isFinite(progress) and progress > 0 then
		current = math.min(progress, goal.count)
	end
	if not cityMatches(goal, event.city) then
		return current
	end

	local add = 0
	if goal.kind == "job" then
		if event.kind == "job" and hasStars(event, goal.minStars or 1) then
			add = 1
		end
	elseif goal.kind == "steal" then
		if event.kind == "steal" then
			add = 1
		end
	elseif goal.kind == "perfect" then
		if event.kind == "job" and event.stole == true and hasStars(event, goal.minStars or 4) then
			add = 1
		end
	elseif goal.kind == "fence" then
		local value = event.value
		if event.kind == "fence" and value ~= nil and isFinite(value) and value > 0 then
			add = math.floor(value)
		end
	end

	return math.min(goal.count, current + add)
end

-- True when progress has reached the goal count.
-- A mission with a bad goal count is never complete, so it cannot pay out by mistake.
local function isComplete(mission: Mission, progress: number): boolean
	local count = mission.goal.count
	return isFinite(count) and count > 0 and isFinite(progress) and progress >= count
end

local MissionLog: MissionLogModule = {
	available = available,
	record = record,
	isComplete = isComplete,
}

return MissionLog
