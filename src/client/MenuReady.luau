--!strict
-- Is anything waiting in the phone menu (for the red dot), and if not, how soon will it be?

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Business = require(Shared:WaitForChild("Business"))
local Farm = require(Shared:WaitForChild("Farm"))
local Gifts = require(Shared:WaitForChild("Gifts"))
local Missions = require(Shared:WaitForChild("Missions"))
local SaveTypes = require(Shared:WaitForChild("SaveTypes"))

local MenuReady = {}

-- now = server time, played = seconds played today. Returns ready, seconds until the next thing.
function MenuReady.check(data: SaveTypes.SaveData, now: number, played: number): (boolean, number?)
	local ready = data.gifts.boxes > 0 or data.gifts.rareBoxes > 0
	local soonest: number? = nil
	local function later(seconds: number)
		if seconds > 0 and (not soonest or seconds < soonest) then
			soonest = seconds
		end
	end

	local claimed = if now // 86400 > data.gifts.day then 0 else data.gifts.claimed
	if Gifts.playtimeReady(played, claimed) then
		ready = true
	elseif claimed < #Gifts.PLAYTIME then
		later(Gifts.PLAYTIME[claimed + 1] * 60 - played)
	end

	for index, id in data.farm.plots do
		local planted = data.farm.planted[index]
		if Farm.isReady(id, planted, now) then
			ready = true
		elseif id ~= "" then
			later(Farm.secondsLeft(id, planted, now))
		end
	end

	local business = data.business
	if business.clean + business.shady > 0 then
		local _, full = Business.earned(business.clean, business.shady, business.since, now)
		if full then
			ready = true
		else
			later(business.since + Business.CAP_HOURS * 3600 - now)
		end
	end

	for id in data.missions.active do
		local mission = Missions.byId[id]
		if mission and not data.missions.done[id] and (data.missions.progress[id] or 0) >= mission.goal.count then
			ready = true
		end
	end
	return ready, soonest
end

return MenuReady
