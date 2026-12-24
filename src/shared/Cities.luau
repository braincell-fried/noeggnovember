--!strict
-- The four cities: names, levels and who hands out missions there. Plain data only.
-- Where things are is in Region (borders, roads) and RegionLots (houses, vans, givers).

export type Giver = {
	name: string,
	look: { shirt: Color3, hair: Color3, purse: Color3? },
	idle: string, -- said when there is no mission for you
}

export type City = {
	id: string,
	name: string,
	vanTier: number, -- the van you need to drive here
	tier: number, -- XP multiplier
	ground: Color3, -- the gardens round the houses
	honest: Giver?, -- Rustwood has none: Rosa and Lucky play those parts
	shady: Giver?,
}

export type CitiesType = {
	list: { City }, -- in travel order
	byId: { [string]: City },
}

local rgb = Color3.fromRGB

local list: { City } = {
	{
		id = "rustwood",
		name = "Rustwood",
		vanTier = 0,
		tier = 1,
		ground = rgb(130, 116, 84),
	},
	{
		id = "maple",
		name = "Maple Heights",
		vanTier = 1,
		tier = 2,
		ground = rgb(110, 165, 90),
		honest = {
			name = "Penny Plum",
			look = { shirt = rgb(90, 170, 150), hair = rgb(150, 75, 40), purse = rgb(245, 225, 120) },
			idle = "My clipboard has nothing for you yet. It's a very picky clipboard.",
		},
		shady = {
			name = "Cousin Nico",
			look = { shirt = rgb(110, 75, 140), hair = rgb(30, 25, 25) },
			idle = "Nothing cooking. Well, grilled cheese. But no jobs.",
		},
	},
	{
		id = "neon",
		name = "Neon Bay",
		vanTier = 2,
		tier = 3,
		ground = rgb(215, 190, 140),
		honest = {
			name = "Victor",
			look = { shirt = rgb(245, 245, 235), hair = rgb(70, 45, 30) },
			idle = "I'm busy admiring my reflection. Come back when the paint needs you.",
		},
		shady = {
			name = "Madame Fizz",
			look = { shirt = rgb(255, 90, 170), hair = rgb(120, 60, 200), purse = rgb(60, 230, 255) },
			idle = "No schemes today, sugar. Only smoothies. Suspiciously good ones.",
		},
	},
	{
		id = "goldcrest",
		name = "Goldcrest",
		vanTier = 3,
		tier = 4,
		ground = rgb(95, 150, 100),
		honest = {
			name = "Rosa",
			look = { shirt = rgb(160, 90, 140), hair = rgb(210, 210, 215), purse = rgb(230, 190, 70) },
			idle = "Sit, dear. Have a biscuit. No errands until you've had a biscuit.",
		},
		shady = {
			name = "Lucky",
			look = { shirt = rgb(30, 30, 40), hair = rgb(40, 30, 30) },
			idle = "I'm in a tuxedo, kid. I'm too fancy to plot right now.",
		},
	},
}

local byId: { [string]: City } = {}
for _, city in list do
	byId[city.id] = city
end

-- Freeze everything, including the tables inside.
local function deepFreeze(value: any)
	if type(value) == "table" then
		for _, child in value do
			deepFreeze(child)
		end
		if not table.isfrozen(value) then
			table.freeze(value)
		end
	end
end

local Cities: CitiesType = { list = list, byId = byId }
deepFreeze(Cities)

return Cities
