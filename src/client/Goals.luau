--!strict
-- Turns saved data into short sentences: mission progress and "what should I do next".
-- Also the shared number and time formatting. Makes no engine calls.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cities = require(Shared:WaitForChild("Cities"))
local Clients = require(Shared:WaitForChild("Clients"))
local Missions = require(Shared:WaitForChild("Missions"))
local Progress = require(Shared:WaitForChild("Progress"))
local SaveTypes = require(Shared:WaitForChild("SaveTypes"))

type SaveData = SaveTypes.SaveData
type Mission = Missions.Mission

local Goals = {}

-- 1500 -> "1,500"
function Goals.number(amount: number): string
	local text = tostring(math.floor(amount))
	while true do
		local replaced, count = string.gsub(text, "^(%-?%d+)(%d%d%d)", "%1,%2")
		text = replaced
		if count == 0 then
			return text
		end
	end
end

function Goals.money(amount: number): string
	return "$" .. Goals.number(amount)
end

-- 75 -> "1:15", 3700 -> "1h 01m"
function Goals.time(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	if s >= 3600 then
		return string.format("%dh %02dm", s // 3600, (s % 3600) // 60)
	end
	return string.format("%d:%02d", s // 60, s % 60)
end

-- Who hands out this mission.
function Goals.giver(mission: Mission): string
	local city = Cities.byId[mission.city]
	local giver = if city then (if mission.track == "craft" then city.honest else city.shady) else nil
	if giver then
		return giver.name
	end
	return if mission.track == "craft" then "Rosa" else "Lucky"
end

function Goals.cityName(cityId: string): string
	local city = Cities.byId[cityId]
	return if city then city.name else cityId
end

-- "3/6 five-star jobs"
function Goals.progressText(mission: Mission, progress: number): string
	local goal = mission.goal
	local have = math.min(math.floor(progress), goal.count)
	if goal.kind == "fence" then
		return string.format("%s / %s of loot sold", Goals.money(have), Goals.money(goal.count))
	end
	local words = "jobs"
	if goal.kind == "steal" then
		words = "items borrowed"
	elseif goal.kind == "perfect" then
		words = string.format("shine-and-swipe jobs (%d★+)", goal.minStars or 4)
	elseif goal.minStars == 5 then
		words = "five-star jobs"
	elseif goal.minStars and goal.minStars > 1 then
		words = string.format("jobs with %d★+", goal.minStars)
	end
	return string.format("%d/%d %s", have, goal.count, words)
end

-- The player's running missions; ones in the city they are in come first.
function Goals.active(data: SaveData, cityId: string): { Mission }
	local list: { Mission } = {}
	local later: { Mission } = {}
	for _, mission in Missions.list do
		if data.missions.active[mission.id] and not data.missions.done[mission.id] then
			table.insert(if mission.city == cityId then list else later, mission)
		end
	end
	table.move(later, 1, #later, #list + 1, list)
	return list
end

-- The countdown for an open phone call, or nil if there is nothing to show.
function Goals.call(kind: any, clientId: any, giver: any, seconds: number, cityId: string): string?
	local lot = if type(clientId) == "string" then Clients.byId[clientId] else nil
	if not lot then
		return nil
	end
	local where = if lot.city ~= cityId then " in " .. Goals.cityName(lot.city) else ""
	if kind == "visit" then
		return string.format("%s is waiting%s: %s left", lot.name, where, Goals.time(seconds))
	elseif kind == "wish" and lot.item then
		local who = if type(giver) == "string" then giver else "Lucky"
		return string.format("%s wants the %s%s: %s left", who, lot.item.name, where, Goals.time(seconds))
	end
	return nil
end

-- The line under the screen's top edge during free play.
function Goals.objective(data: SaveData, cityId: string): string
	local mission = Goals.active(data, cityId)[1]
	if mission then
		local progress = data.missions.progress[mission.id] or 0
		if progress >= mission.goal.count then
			return string.format("Done! Go see %s in %s", Goals.giver(mission), Goals.cityName(mission.city))
		end
		local text = string.format("%s: %s", Goals.giver(mission), Goals.progressText(mission, progress))
		-- Say where, if working in this city would not count.
		local where = mission.goal.city
		return if where and where ~= cityId then text .. " in " .. Goals.cityName(where) else text
	end
	local cost = Progress.vanCost(data.van)
	if cost then
		for _, city in Cities.list do
			if city.vanTier == data.van + 1 then
				-- Never say "you can buy" while the Craft or Street level is still too low.
				local needed = Progress.vanLevel(data.van + 1)
				local have = math.max(Progress.levelOf(data.craftXp), Progress.levelOf(data.streetXp))
				if have < needed then
					return string.format("Van %d for %s needs Craft or Street level %d", data.van + 1, city.name, needed)
				end
				if data.cash >= cost then
					return string.format("You can buy the van for %s! PHONE > Upgrades", city.name)
				end
				return string.format(
					"Next: van for %s, %s / %s",
					city.name,
					Goals.money(data.cash),
					Goals.money(cost)
				)
			end
		end
	end
	return "Visit a quest giver for your next story"
end

return Goals
