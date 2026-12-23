--!strict
-- Gifts tab: open earned gift boxes, claim today's playtime gifts and see the odds.
-- Gifts are only ever earned; nothing here can be bought.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Goals = require(script.Parent.Goals)
local SaveStore = require(script.Parent.SaveStore)
local UiKit = require(script.Parent.UiKit)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gifts = require(Shared:WaitForChild("Gifts"))
local Progress = require(Shared:WaitForChild("Progress"))

local function boxCard(context: UiKit.Context, rare: boolean, have: number)
	UiKit.card(context, {
		title = string.format("%s  x%d", if rare then "RARE gift box" else "Gift box", have),
		titleColor = if rare then UiKit.RARITY.Rare else nil,
		lines = {
			{
				text = if rare
					then "Rare or better, guaranteed."
					else "Earn more with five-star jobs, stories and playing.",
			},
		},
		swatch = { color = if rare then UiKit.RARITY.Rare else UiKit.BLUE, text = "★" },
		button = {
			key = if rare then "openRare" else "openNormal",
			text = if have > 0 then "Open" else "None yet",
			color = UiKit.GREEN,
			enabled = have > 0,
			onClick = function()
				context.send("openGift", if rare then "rare" else "normal")
			end,
		},
	})
end

local function playtime(context: UiKit.Context)
	local data = context.data
	local total = #Gifts.PLAYTIME
	-- After midnight (UTC) the day starts again, even before the server says so.
	local function claimed(): number
		return if SaveStore.now() // 86400 > data.gifts.day then 0 else data.gifts.claimed
	end

	local row = UiKit.row(context, 52)
	local tiles: { TextLabel } = {}
	for index, minutes in Gifts.PLAYTIME do
		local tile = Instance.new("TextLabel")
		tile.Name = "Gift" .. index
		tile.Size = UDim2.new(1 / total, -4, 1, 0)
		tile.LayoutOrder = index
		tile.BorderSizePixel = 0
		tile.Font = Enum.Font.GothamBold
		tile.TextSize = 13
		tile.TextColor3 = UiKit.WHITE
		UiKit.corner(tile, 8)
		tile.Parent = row
		tiles[index] = tile
		tile:SetAttribute("Minutes", minutes)
	end

	local card = UiKit.card(context, {
		title = "",
		lines = { { text = "" } },
		button = {
			key = "claim",
			text = "Claim gift",
			color = UiKit.GREEN,
			onClick = function()
				-- The server checks that a gift really is ready.
				if Gifts.playtimeReady(SaveStore.playedSeconds(), claimed()) then
					context.send("claimPlaytime", nil)
				end
			end,
		},
	})

	local function update()
		local seconds = SaveStore.playedSeconds()
		local taken = claimed()
		local ready = Gifts.playtimeReady(seconds, taken)
		for index, tile in tiles do
			local minutes = Gifts.PLAYTIME[index]
			local rare = index == total
			local mark = if index <= taken
				then "✔ claimed"
				elseif seconds >= minutes * 60 then "Ready!"
				elseif rare then "RARE"
				else "gift"
			tile.Text = string.format("%d min\n%s", minutes, mark)
			tile.BackgroundColor3 = if index <= taken
				then UiKit.GREY
				elseif seconds >= minutes * 60 then UiKit.GREEN
				else UiKit.CARD
		end
		local button = card.button :: TextButton
		button.BackgroundColor3 = if ready then UiKit.GREEN else UiKit.GREY
		button.TextColor3 = if ready then UiKit.WHITE else UiKit.MUTED
		if taken >= total then
			card.title.Text = "That's all for today"
			card.lines[1].Text = "New playtime gifts tomorrow. Nothing is lost by stopping."
			button.Text = "All claimed"
		else
			local left = Gifts.PLAYTIME[taken + 1] * 60 - seconds
			card.title.Text = if ready then "A gift is ready!" else "Next gift in " .. Goals.time(left)
			card.lines[1].Text = string.format("Played today: %d minutes", seconds // 60)
			button.Text = if ready then "Claim gift" else "Not yet"
		end
	end
	update()
	context.onTick(update)
end

local function odds(context: UiKit.Context, title: string, list: { Gifts.Odd }, level: number)
	local lines: { UiKit.Line } = {}
	for _, odd in list do
		table.insert(lines, {
			text = string.format(
				"%s: %d%%  (cash gift %s)",
				odd.rarity,
				odd.percent,
				Goals.money(Gifts.cash(odd.rarity, level))
			),
			color = UiKit.RARITY[odd.rarity],
		})
	end
	UiKit.card(context, { title = title, lines = lines })
end

local function render(context: UiKit.Context)
	local data = context.data
	local level = math.max(Progress.levelOf(data.craftXp), Progress.levelOf(data.streetXp))
	UiKit.heading(context, "Your boxes")
	boxCard(context, false, data.gifts.boxes)
	boxCard(context, true, data.gifts.rareBoxes)
	UiKit.heading(context, "Today's playtime gifts")
	playtime(context)
	UiKit.heading(context, "Odds")
	UiKit.note(
		context,
		"Half of the gifts are a skin of that rarity (ones you don't have come first), the rest are cash. A skin you already own pays cash instead."
	)
	odds(context, "Gift box", Gifts.ODDS, level)
	odds(context, "RARE gift box", Gifts.RARE_ODDS, level)
end

return render
