--!strict
-- Travel tab: drive to another city, or see which van you still need.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Goals = require(script.Parent.Goals)
local UiKit = require(script.Parent.UiKit)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cities = require(Shared:WaitForChild("Cities"))
local Clients = require(Shared:WaitForChild("Clients"))
local Progress = require(Shared:WaitForChild("Progress"))

local player = Players.LocalPlayer

-- "Fair prices $120 to $260" from the people who live there.
local function prices(cityId: string): string
	local low, high = math.huge, 0
	for _, lot in Clients.lots do
		local fair = lot.fair
		if lot.city == cityId and fair then
			low = math.min(low, fair)
			high = math.max(high, fair)
		end
	end
	return if high > 0 then string.format("Jobs worth %s to %s", Goals.money(low), Goals.money(high)) else ""
end

local function render(context: UiKit.Context)
	local data = context.data
	local value = player:GetAttribute("City")
	local here = if type(value) == "string" then value else "rustwood"
	local carried = player:GetAttribute("Carrying")
	local carrying = type(carried) == "string" and carried ~= ""
	local team = #Players:GetPlayers() > 1

	UiKit.heading(context, "Cities")
	if carrying then
		UiKit.note(context, "Deal with what you're holding before you drive off.").TextColor3 = UiKit.BAD
	end
	for _, city in Cities.list do
		local owns = data.van >= city.vanTier
		local current = city.id == here
		local lines: { UiKit.Line } = {
			{ text = string.format("%s. XP x%d", prices(city.id), city.tier), color = UiKit.WHITE },
		}
		if not owns then
			local price = Progress.vanCost(city.vanTier - 1)
			table.insert(lines, {
				text = string.format("Needs van %d%s. Buy it under Upgrades.", city.vanTier, if price then " (" .. Goals.money(price) .. ")" else ""),
				color = UiKit.BAD,
			})
			-- The van itself needs a Craft or Street level (the higher one counts).
			local needed = Progress.vanLevel(city.vanTier)
			local have = math.max(Progress.levelOf(data.craftXp), Progress.levelOf(data.streetXp))
			if have < needed then
				table.insert(lines, { text = string.format("Van %d needs Craft or Street level %d.", city.vanTier, needed), color = UiKit.BAD })
			end
			if team then
				table.insert(lines, { text = "Or ride along if a teammate has that van." })
			end
		end
		UiKit.card(context, {
			title = city.name .. (if current then "  (you are here)" else ""),
			lines = lines,
			button = {
				key = "travel_" .. city.id,
				text = if current
					then "You are here"
					elseif owns then "Drive there"
					elseif team then "Ride with team"
					else "Locked",
				color = if owns then UiKit.GREEN else UiKit.BLUE,
				enabled = not current and not carrying and (owns or team),
				onClick = function()
					context.send("travel", city.id)
				end,
			},
		})
	end
end

return render
