--!strict
-- Is the running job one this player can see? Friends may be working in another city,
-- and then their progress bar and tool hints would only be confusing here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local jobState = ReplicatedStorage:WaitForChild("JobState")

local JobView = {}

function JobView.isHere(): boolean
	if jobState:GetAttribute("Active") ~= true then
		return false
	end
	local jobCity, city = jobState:GetAttribute("City"), player:GetAttribute("City")
	-- Until both are known, show the job: hiding it by mistake would be worse.
	return type(jobCity) ~= "string" or type(city) ~= "string" or jobCity == city
end

-- Calls fn whenever the answer may have changed because of the city.
function JobView.onCityChanged(fn: () -> ())
	jobState:GetAttributeChangedSignal("City"):Connect(fn)
	player:GetAttributeChangedSignal("City"):Connect(fn)
end

return JobView
