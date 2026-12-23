--!strict
-- Farm tab: grow wax in the garage plant beds, then use it on a job or sell it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Goals = require(script.Parent.Goals)
local SaveStore = require(script.Parent.SaveStore)
local UiKit = require(script.Parent.UiKit)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Farm = require(Shared:WaitForChild("Farm"))
local Progress = require(Shared:WaitForChild("Progress"))

local chosen = "sprout" -- the seed that the Plant buttons use

local function percent(share: number): number
	return math.floor(share * 100 + 0.5)
end

local function seedPicker(context: UiKit.Context, craft: number)
	local row = UiKit.row(context, 56)
	for index, seed in Farm.SEEDS do
		local locked = craft < seed.craftLevel
		local button = UiKit.button(row, {
			key = "seed_" .. seed.id,
			text = if locked
				then string.format("%s\nCraft %d", seed.name, seed.craftLevel)
				else string.format("%s\n%s", seed.name, Goals.money(seed.cost)),
			color = if seed.id == chosen then UiKit.GREEN else UiKit.BLUE,
			enabled = not locked,
			onClick = function()
				chosen = seed.id
				context.rerender()
			end,
		})
		button.Size = UDim2.new(1 / #Farm.SEEDS, -3, 1, 0)
		button.TextSize = 13
		button.LayoutOrder = index
	end
end

local function plots(context: UiKit.Context)
	local data = context.data
	local seed = Farm.seed(chosen) or Farm.SEEDS[1]
	UiKit.note(
		context,
		string.format(
			"Planting %s: ready in %s, sells for %s or gives +%d%% job pay. Plants never wither.",
			seed.name,
			Goals.time(seed.minutes * 60),
			Goals.money(seed.sell),
			percent(seed.boost)
		)
	)
	for index, id in data.farm.plots do
		local planted = Farm.seed(id)
		local title = string.format("Bed %d", index)
		if not planted then
			UiKit.card(context, {
				title = title,
				lines = { { text = "Empty" } },
				button = {
					key = "bed" .. index,
					text = if data.cash < seed.cost
						then "Need " .. Goals.money(seed.cost)
						else "Plant " .. Goals.money(seed.cost),
					color = UiKit.GREEN,
					enabled = data.cash >= seed.cost,
					onClick = function()
						context.send("plant", string.format("%d:%s", index, seed.id))
					end,
				},
			})
			continue
		end
		local plantedAt = data.farm.planted[index]
		local ready = Farm.isReady(id, plantedAt, SaveStore.now())
		local function status(): string
			return if ready then "Ready to harvest!" else "Ready in " .. Goals.time(Farm.secondsLeft(id, plantedAt, SaveStore.now()))
		end
		local card = UiKit.card(context, {
			title = title .. ": " .. planted.name,
			lines = { { text = status(), color = if ready then UiKit.GOOD else UiKit.WHITE } },
			bar = Farm.growth(id, plantedAt, SaveStore.now()),
			button = {
				key = "bed" .. index,
				text = if ready then "Harvest" else "Growing",
				color = UiKit.GREEN,
				enabled = ready,
				onClick = function()
					context.send("harvest", index)
				end,
			},
		})
		if not ready then
			context.onTick(function()
				if Farm.isReady(id, plantedAt, SaveStore.now()) then
					context.rerender()
					return
				end
				card.lines[1].Text = status()
				local fill = card.fill
				if fill then
					fill.Size = UDim2.fromScale(Farm.growth(id, plantedAt, SaveStore.now()), 1)
				end
			end)
		end
	end
end

local function render(context: UiKit.Context)
	local data = context.data
	local craft = Progress.levelOf(data.craftXp)

	UiKit.heading(context, "Plant beds")
	seedPicker(context, craft)
	local ready = 0
	for index, id in data.farm.plots do
		if Farm.isReady(id, data.farm.planted[index], SaveStore.now()) then
			ready += 1
		end
	end
	if ready > 1 then
		UiKit.card(context, {
			title = string.format("%d beds are ready", ready),
			lines = {},
			button = {
				key = "harvestAll",
				text = "Harvest all",
				color = UiKit.GREEN,
				onClick = function()
					context.send("harvestAll", nil)
				end,
			},
		})
	end
	plots(context)

	local count = #data.farm.plots
	local price = Farm.plotCost(count)
	if price and count < Farm.MAX_PLOTS then
		UiKit.card(context, {
			title = "Another plant bed",
			lines = { { text = string.format("You have %d of %d.", count, Farm.MAX_PLOTS) } },
			button = {
				key = "buyPlot",
				text = if data.cash < price then "Need " .. Goals.money(price) else "Buy " .. Goals.money(price),
				enabled = data.cash >= price,
				onClick = function()
					context.send("buyPlot", nil)
				end,
			},
		})
	end

	UiKit.heading(context, "Wax jars")
	if data.waxBoost > 0 then
		UiKit.note(context, string.format("Your next job is waxed: +%d%% pay.", percent(data.waxBoost))).TextColor3 = UiKit.GOOD
	end
	local any = false
	for _, seed in Farm.SEEDS do
		local jars = data.farm.jars[seed.id] or 0
		if jars < 1 then
			continue
		end
		any = true
		UiKit.card(context, {
			title = string.format("%s wax  x%d", seed.name, jars),
			lines = { { text = string.format("Use for +%d%% on your next job, or sell it.", percent(seed.boost)) } },
			button = {
				key = "use_" .. seed.id,
				text = if data.waxBoost > 0 then "Already waxed" else "Use on next job",
				color = UiKit.GREEN,
				enabled = data.waxBoost <= 0,
				onClick = function()
					context.send("useWax", seed.id)
				end,
			},
			second = {
				key = "sell_" .. seed.id,
				text = "Sell " .. Goals.money(seed.sell),
				onClick = function()
					context.send("sellWax", seed.id)
				end,
			},
		})
	end
	if not any then
		UiKit.note(context, "No jars yet. Harvest a plant to get one.")
	end
end

return render
