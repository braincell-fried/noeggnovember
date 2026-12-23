--!strict
-- Business tab: company income (also earned while away) and what to do with stashed items.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Goals = require(script.Parent.Goals)
local SaveStore = require(script.Parent.SaveStore)
local UiKit = require(script.Parent.UiKit)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Business = require(Shared:WaitForChild("Business"))
local Cities = require(Shared:WaitForChild("Cities"))
local Clients = require(Shared:WaitForChild("Clients"))
local Progress = require(Shared:WaitForChild("Progress"))

local LINES: { { line: Business.Line, title: string, stat: string } } = {
	{ line = "clean", title = "Clean Co. (honest)", stat = "Craft" },
	{ line = "shady", title = "Side Hustle (mischief)", stat = "Street" },
}

local function income(context: UiKit.Context)
	local data = context.data
	local business = data.business
	if business.clean + business.shady < 1 then
		UiKit.note(context, "Start a business below. It earns money even while you are away.")
		return
	end
	local rate = Business.perHour("clean", business.clean) + Business.perHour("shady", business.shady)
	local function waiting(): (number, boolean)
		return Business.earned(business.clean, business.shady, business.since, SaveStore.now())
	end
	local function words(): (string, string)
		local amount, full = waiting()
		local left = business.since + Business.CAP_HOURS * 3600 - SaveStore.now()
		return "Waiting: " .. Goals.money(amount),
			if full
				then "Full! Collect to start earning again."
				else string.format("Full in %s", Goals.time(left))
	end
	local first, second = words()
	local card = UiKit.card(context, {
		title = first,
		titleColor = UiKit.GOOD,
		lines = {
			{ text = string.format("%s per hour, stored for up to %d hours", Goals.money(rate), Business.CAP_HOURS) },
			{ text = second, color = UiKit.WHITE },
		},
		button = {
			key = "collect",
			text = "Collect",
			color = UiKit.GREEN,
			onClick = function()
				context.send("collectBusiness", nil)
			end,
		},
	})
	context.onTick(function()
		local top, bottom = words()
		card.title.Text = top
		card.lines[2].Text = bottom
	end)
end

local function upgrades(context: UiKit.Context)
	local data = context.data
	for _, entry in LINES do
		local line = entry.line
		local level = if line == "clean" then data.business.clean else data.business.shady
		local xp = if line == "clean" then data.craftXp else data.streetXp
		local price = Business.cost(line, level)
		local lines: { UiKit.Line } = {}
		local button: UiKit.ButtonSpec? = nil
		if price then
			local needed = Business.levelNeeded(line, level)
			local locked = Progress.levelOf(xp) < needed
			table.insert(lines, {
				text = string.format(
					"%s/hour → %s/hour",
					Goals.money(Business.perHour(line, level)),
					Goals.money(Business.perHour(line, level + 1))
				),
				color = UiKit.WHITE,
			})
			table.insert(lines, {
				text = if locked
					then string.format("%s level %d needed", entry.stat, needed)
					else "Costs " .. Goals.money(price),
				color = if locked then UiKit.BAD else nil,
			})
			button = {
				key = "business_" .. line,
				text = if locked
					then "Locked"
					elseif data.cash < price then string.format("%s\nNeed %s more", Goals.money(price), Goals.money(price - data.cash))
					else (if level == 0 then "Start " else "Upgrade ") .. Goals.money(price),
				color = UiKit.GREEN,
				enabled = not locked and data.cash >= price,
				onClick = function()
					context.send("buyBusiness", line)
				end,
			}
		else
			lines = { { text = Goals.money(Business.perHour(line, level)) .. "/hour: top level!", color = UiKit.GOOD } }
		end
		UiKit.card(context, {
			title = string.format("%s  (level %d/%d)", entry.title, level, Business.MAX_LEVEL),
			lines = lines :: { UiKit.Line },
			button = button :: UiKit.ButtonSpec?,
		})
	end
end

local function loot(context: UiKit.Context)
	local data = context.data
	local office = data.business.clean + data.business.shady >= 1
	local bonus = 1 + Progress.fenceBonus(Progress.levelOf(data.streetXp))
	UiKit.heading(context, "Stashed items")
	local any = false
	local shelf: { string } = {}
	for _, lot in Clients.lots do
		local item = lot.item
		if not item then
			continue
		end
		if data.trophies[lot.id] then
			table.insert(shelf, item.name)
		end
		local count = data.loot[lot.id] or 0
		if count < 1 then
			continue
		end
		any = true
		local city = Cities.byId[lot.city]
		local tier = if city then city.tier else 1
		local trophied = data.trophies[lot.id] == true
		local lines: { UiKit.Line } = {
			{ text = string.format("From %s. Lucky's Pawn pays about %s.", lot.name, Goals.money(item.value * bonus)) },
			{ text = string.format("Give back: +%d Craft XP, better reputation", 20 * tier), color = UiKit.GOOD },
			{
				text = if trophied
					then "Already on your trophy shelf"
					else string.format("Trophy: +%d Street XP (once)", 15 * tier),
				color = UiKit.GOLD,
			},
		}
		if not office then
			table.insert(lines, { text = "Start a business first (you need an office)", color = UiKit.BAD })
		end
		UiKit.card(context, {
			title = string.format("%s  x%d", item.name, count),
			lines = lines,
			button = {
				key = "return_" .. lot.id,
				text = "Give it back",
				color = UiKit.GREEN,
				enabled = office,
				onClick = function()
					context.send("returnItem", lot.id)
				end,
			},
			second = {
				key = "trophy_" .. lot.id,
				text = "Keep as trophy",
				enabled = office and not trophied,
				onClick = function()
					context.send("trophy", lot.id)
				end,
			},
		})
	end
	if not any then
		UiKit.note(context, "Nothing stashed.")
	end
	if #shelf > 0 then
		UiKit.heading(context, "Trophy shelf")
		UiKit.note(context, table.concat(shelf, ", "))
	end
end

local function render(context: UiKit.Context)
	UiKit.heading(context, "Company")
	income(context)
	upgrades(context)
	loot(context)
end

return render
