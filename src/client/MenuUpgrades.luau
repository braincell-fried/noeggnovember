--!strict
-- Upgrades tab: the next van, the wax polisher and stronger tools.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Goals = require(script.Parent.Goals)
local UiKit = require(script.Parent.UiKit)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cities = require(Shared:WaitForChild("Cities"))
local Config = require(Shared:WaitForChild("Config"))
local Progress = require(Shared:WaitForChild("Progress"))

local gameState = ReplicatedStorage:WaitForChild("GameState")

local TOOL_ORDER = { "Sponge", "Bucket", "TireBrush", "PressureWasher", "FoamCannon", "Polisher" }
local NEEDS_WASHER: { [string]: boolean } = { PressureWasher = true, FoamCannon = true }

-- "Buy $450" or, when short of money, a greyed button that says how much is missing.
local function buy(context: UiKit.Context, key: string, price: number, action: string, arg: string?): UiKit.ButtonSpec
	local short = price - context.data.cash
	return {
		key = key,
		text = if short > 0
			then string.format("%s\nNeed %s more", Goals.money(price), Goals.money(short))
			else "Buy " .. Goals.money(price),
		color = UiKit.GREEN,
		enabled = short <= 0,
		onClick = function()
			context.send(action, arg)
		end,
	}
end

local function render(context: UiKit.Context)
	local data = context.data

	UiKit.heading(context, "Van")
	local vanPrice = Progress.vanCost(data.van)
	if vanPrice then
		local where = "a new city"
		for _, city in Cities.list do
			if city.vanTier == data.van + 1 then
				where = city.name
			end
		end
		-- Van 2 and 3 also need a level in Craft or Street (the higher one counts).
		local needed = Progress.vanLevel(data.van + 1)
		local have = math.max(Progress.levelOf(data.craftXp), Progress.levelOf(data.streetXp))
		local lines: { UiKit.Line } = { { text = "Drive to " .. where .. ": bigger houses, better pay.", color = UiKit.WHITE } }
		local button: UiKit.ButtonSpec? = nil
		if have < needed then
			table.insert(lines, { text = string.format("Needs Craft or Street level %d and %s. You are level %d.", needed, Goals.money(vanPrice), have), color = UiKit.BAD })
			local blocked: UiKit.ButtonSpec = { key = "van", text = string.format("Needs level %d", needed), color = UiKit.BLUE, enabled = false, onClick = function() end }
			button = blocked
		else
			button = buy(context, "van", vanPrice, "buyVan", nil)
		end
		UiKit.card(context, {
			title = string.format("Van %d", data.van + 1),
			lines = lines,
			bar = data.cash / vanPrice,
			button = button,
		})
	else
		UiKit.card(context, { title = "Van 3: the best there is", lines = { { text = "Every city is open to you." } } })
	end

	UiKit.heading(context, "Equipment")
	if data.polisher then
		UiKit.card(context, {
			title = "Wax polisher: owned",
			titleColor = UiKit.GOOD,
			lines = { { text = string.format("Pro jobs pay +%d%%.", Progress.PRO_PAY * 100) } },
		})
	else
		UiKit.card(context, {
			title = "Wax polisher",
			lines = {
				{ text = string.format("Adds a wax step. Jobs pay +%d%%.", Progress.PRO_PAY * 100), color = UiKit.WHITE },
				{ text = "Used once your company has a pressure washer." },
			},
			button = buy(context, "polisher", Progress.POLISHER_COST, "buyPolisher", nil),
		})
	end

	UiKit.heading(context, "Tool upgrades")
	local hasWasher = gameState:GetAttribute("HasWasher") == true
	for _, name in TOOL_ORDER do
		local tool = Config.TOOLS[name]
		local level = data.tools[name] or 0
		if not tool or (name == "Polisher" and not data.polisher) then
			continue
		end
		local power = math.floor(Progress.toolPower(level) * 100 + 0.5)
		local price = Progress.toolCost(level)
		local lines: { UiKit.Line } = {}
		local button: UiKit.ButtonSpec? = nil
		if not price then
			lines = { { text = string.format("Fully upgraded: %d%% cleaning power", power), color = UiKit.GOOD } }
		else
			local after = math.floor(Progress.toolPower(level + 1) * 100 + 0.5)
			lines = { { text = string.format("Cleaning power %d%% → %d%%", power, after), color = UiKit.WHITE } }
			if NEEDS_WASHER[name] and not hasWasher and level == 0 then
				table.insert(lines, { text = "Your company needs a pressure washer first", color = UiKit.BAD })
				button = { key = "tool_" .. name, text = "Locked", enabled = false, onClick = function() end }
			else
				button = buy(context, "tool_" .. name, price, "upgradeTool", name)
			end
		end
		UiKit.card(context, {
			title = string.format("%s  (level %d/5)", tool.displayName, level),
			lines = lines :: { UiKit.Line },
			button = button :: UiKit.ButtonSpec?,
		})
	end
end

return render
