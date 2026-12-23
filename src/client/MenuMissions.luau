--!strict
-- Missions tab: what you are working on, and which stories are waiting for you.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Goals = require(script.Parent.Goals)
local UiKit = require(script.Parent.UiKit)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cities = require(Shared:WaitForChild("Cities"))
local MissionLog = require(Shared:WaitForChild("MissionLog"))
local Missions = require(Shared:WaitForChild("Missions"))
local Progress = require(Shared:WaitForChild("Progress"))

local player = Players.LocalPlayer
local gameState = ReplicatedStorage:WaitForChild("GameState")

local TRACKS: { MissionLog.Track } = { "craft", "street" }

local function rewardText(mission: Missions.Mission): string
	local reward = mission.reward
	local parts = {
		Goals.money(reward.cash),
		string.format("%d %s XP", reward.xp, if mission.track == "craft" then "Craft" else "Street"),
	}
	if reward.boxes > 0 then
		table.insert(parts, string.format("%d gift box%s", reward.boxes, if reward.boxes > 1 then "es" else ""))
	end
	local rare = reward.rareBoxes or 0
	if rare > 0 then
		table.insert(parts, string.format("%d RARE box%s", rare, if rare > 1 then "es" else ""))
	end
	if reward.skin then
		table.insert(parts, "a Legendary skin")
	end
	return "Reward: " .. table.concat(parts, ", ")
end

local function render(context: UiKit.Context)
	local data = context.data
	local value = player:GetAttribute("City")
	local here = if type(value) == "string" then value else "rustwood"
	local phase = gameState:GetAttribute("Phase")
	if not data.introDone and phase ~= "free" then
		UiKit.note(context, "Stories open up after your first jobs. Follow the goal at the top of the screen!")
		return
	end

	UiKit.heading(context, "Your stories")
	local active = Goals.active(data, here)
	if #active == 0 then
		UiKit.note(context, "Nothing running. Talk to a quest giver from the list below.")
	end
	local busyWith: { [string]: string } = {} -- one running story of each kind at a time
	for _, mission in active do
		busyWith[mission.track] = mission.title
		local progress = data.missions.progress[mission.id] or 0
		local done = progress >= mission.goal.count
		local giver = Goals.giver(mission)
		local city = Cities.byId[mission.city]
		local button: UiKit.ButtonSpec? = nil
		if city and mission.city ~= here then
			local can = data.van >= city.vanTier
			button = {
				key = "go_" .. mission.id,
				text = if can then "Drive to " .. city.name else "Needs van " .. city.vanTier,
				enabled = can,
				onClick = function()
					context.send("travel", city.id)
				end,
			}
		end
		UiKit.card(context, {
			title = string.format("%s: %s", giver, mission.title),
			lines = {
				{ text = Goals.progressText(mission, progress), color = UiKit.WHITE },
				{
					text = if done
						then string.format("Done! Talk to %s in %s for your reward.", giver, Goals.cityName(mission.city))
						else mission.waiting,
					color = if done then UiKit.GOOD else nil,
				},
				{ text = rewardText(mission), color = UiKit.GOLD },
			},
			bar = progress / math.max(1, mission.goal.count),
			button = button :: UiKit.ButtonSpec?,
		})
	end

	UiKit.heading(context, "Waiting for you")
	local found = false
	local teaser = false -- only the first city you cannot reach yet is shown
	for _, city in Cities.list do
		local reachable = data.van >= city.vanTier
		if not reachable and teaser then
			continue
		end
		teaser = teaser or not reachable
		for _, track in TRACKS do
			local mission = MissionLog.available(Missions.list, data.missions.done, data.missions.active, city.id, track)
			if not mission or data.missions.active[mission.id] then
				continue
			end
			found = true
			local xp = if track == "craft" then data.craftXp else data.streetXp
			local label = if track == "craft" then "Craft" else "Street"
			local lock: string? = nil
			if not reachable then
				lock = string.format("Needs van %d to reach %s", city.vanTier, city.name)
			elseif Progress.levelOf(xp) < mission.level then
				lock = string.format("%s level %d needed", label, mission.level)
			elseif busyWith[track] then
				lock = string.format("Finish \"%s\" first", busyWith[track])
			end
			UiKit.card(context, {
				title = string.format("%s: %s", Goals.giver(mission), mission.title),
				lines = {
					{ text = string.format("%s story in %s", label, city.name) },
					{
						text = lock or string.format("Talk to %s to start.", Goals.giver(mission)),
						color = if lock then UiKit.BAD else UiKit.GOOD,
					},
					{ text = rewardText(mission), color = UiKit.GOLD },
				},
				button = if reachable and city.id ~= here
					then {
						key = "go_" .. mission.id,
						text = "Drive to " .. city.name,
						enabled = lock == nil,
						onClick = function()
							context.send("travel", city.id)
						end,
					}
					else nil,
			})
		end
	end
	if not found then
		UiKit.note(context, "No new stories here. Finish the ones you have.")
	end
end

return render
