--!strict
-- Style tab: wear the looks you have won, and see what else there is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiKit = require(script.Parent.UiKit)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Missions = require(Shared:WaitForChild("Missions"))
local Skins = require(Shared:WaitForChild("Skins"))

local SLOTS: { { slot: Skins.Slot, title: string } } = {
	{ slot = "van", title = "Van paint" },
	{ slot = "tool", title = "Tool looks" },
	{ slot = "sign", title = "Garage sign" },
	{ slot = "slogan", title = "Company slogan" },
}

-- Where a locked look comes from.
local function source(skin: Skins.Skin): string
	if not skin.exclusive then
		return "Found in gift boxes"
	end
	for _, mission in Missions.list do
		if mission.reward.skin == skin.id then
			return string.format("Prize of the story \"%s\"", mission.title)
		end
	end
	return "Story prize"
end

local function card(context: UiKit.Context, skin: Skins.Skin, owned: boolean, worn: boolean)
	local lines: { UiKit.Line } = { { text = skin.rarity, color = UiKit.RARITY[skin.rarity] } }
	if skin.slot == "slogan" and skin.text then
		table.insert(lines, { text = skin.text, color = UiKit.WHITE })
	end
	if not owned then
		table.insert(lines, { text = source(skin) })
	end
	UiKit.card(context, {
		title = skin.name .. (if worn then "  ✔ on" else ""),
		lines = lines,
		swatch = {
			color = skin.color,
			text = if skin.slot == "sign" then skin.text else nil,
			textColor = skin.accent,
		},
		button = {
			key = "skin_" .. skin.id,
			text = if worn then "Take off" elseif owned then "Wear" else "Locked",
			color = if worn then UiKit.BLUE else UiKit.GREEN,
			enabled = owned,
			onClick = function()
				if worn then
					context.send("unequip", skin.slot)
				else
					context.send("equip", skin.id)
				end
			end,
		},
	})
end

local function render(context: UiKit.Context)
	local skins = context.data.skins
	local equipped: { [string]: string } = { van = skins.van, tool = skins.tool, sign = skins.sign, slogan = skins.slogan }
	for _, entry in SLOTS do
		UiKit.heading(context, entry.title)
		-- What you own first, then the rest.
		for _, owned in { true, false } do
			for _, skin in Skins.list do
				if skin.slot == entry.slot and (skins.owned[skin.id] == true) == owned then
					card(context, skin, owned, equipped[entry.slot] == skin.id)
				end
			end
		end
	end
end

return render
