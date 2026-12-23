--!strict
-- The four cities: where they are, how they look, and who hands out missions there.
-- Plain data only. Every x/z below is LOCAL to the city: world position = origin + (x, 0, z).

export type PropKind = "tree" | "palm" | "lamp" | "tower" | "neon" | "fountain" | "fence"

export type Prop = {
	kind: PropKind,
	x: number,
	z: number,
	scale: number,
	color: Color3,
}

export type Giver = {
	name: string,
	look: { shirt: Color3, hair: Color3, purse: Color3? },
	x: number,
	z: number,
	idle: string, -- said when there is no mission for you
}

export type City = {
	id: string,
	name: string,
	vanTier: number, -- the van you need to drive here
	tier: number, -- XP multiplier
	origin: Vector3, -- the middle of the street
	ground: Color3,
	street: Color3,
	accents: { Color3 }, -- wall and trim colours for extra decoration
	streetFrom: number, -- local x where the street starts and ends
	streetTo: number,
	props: { Prop },
	vanSpot: Vector3, -- local, beside the street
	honest: Giver?, -- Rustwood has none: Rosa and Lucky play those parts
	shady: Giver?,
}

export type CitiesType = {
	list: { City }, -- in travel order
	byId: { [string]: City },
}

local rgb = Color3.fromRGB

local function p(kind: PropKind, x: number, z: number, scale: number, color: Color3): Prop
	return { kind = kind, x = x, z = z, scale = scale, color = color }
end

-- Colours used by the props.
local LEAF_DRY = rgb(130, 125, 70)
local LEAF = rgb(80, 160, 80)
local LEAF_PINK = rgb(235, 150, 170)
local PICKET = rgb(245, 245, 240)
local RUSTY = rgb(130, 90, 70)
local LAMP = rgb(255, 225, 150)
local PALM = rgb(60, 170, 110)
local PINK = rgb(255, 70, 180)
local CYAN = rgb(60, 230, 255)
local PURPLE = rgb(170, 100, 255)
local MARBLE = rgb(235, 232, 225)
local GOLD = rgb(230, 190, 70)
local HEDGE = rgb(45, 110, 65)
local WATER = rgb(120, 200, 240)

local list: { City } = {
	{
		id = "rustwood",
		name = "Rustwood",
		vanTier = 0,
		tier = 1,
		origin = Vector3.new(0, 0, 0),
		ground = rgb(105, 100, 80),
		street = rgb(65, 65, 70),
		accents = { rgb(150, 120, 110), RUSTY },
		streetFrom = -340,
		streetTo = 230,
		props = {
			p("lamp", -92, -18, 1, LAMP),
			p("lamp", 38, 18, 1, LAMP),
			p("lamp", 22, -18, 1, LAMP),
			p("lamp", 110, 18, 1, LAMP),
			p("tree", -30, 40, 0.9, LEAF_DRY),
			p("tree", 120, -34, 1, LEAF_DRY),
			p("fence", -30, -24, 1, RUSTY),
			p("fence", 110, 34, 1, RUSTY),
		},
		vanSpot = Vector3.new(-87, 0, 24),
	},
	{
		id = "maple",
		name = "Maple Heights",
		vanTier = 1,
		tier = 2,
		origin = Vector3.new(0, 0, -700),
		ground = rgb(110, 165, 90),
		street = rgb(85, 85, 92),
		accents = { PICKET, rgb(200, 80, 70), rgb(120, 160, 200) },
		streetFrom = -145,
		streetTo = 145,
		props = {
			p("tree", -135, 24, 1.2, LEAF),
			p("tree", -135, -26, 1, LEAF_PINK),
			p("tree", -56, 46, 1.1, LEAF),
			p("tree", -20, 40, 0.9, LEAF_PINK),
			p("tree", 60, 44, 1.2, LEAF),
			p("tree", 135, 30, 1, LEAF),
			p("tree", -62, -44, 1, LEAF),
			p("tree", 24, -42, 1.1, LEAF_PINK),
			p("tree", 50, -44, 1.2, LEAF),
			p("tree", 130, -28, 1.1, LEAF),
			p("tree", -45, 66, 1.4, LEAF),
			p("tree", 45, -66, 1.4, LEAF),
			p("lamp", -52, 17, 1, LAMP),
			p("lamp", 64, 17, 1, LAMP),
			p("lamp", -40, -17, 1, LAMP),
			p("lamp", 48, -17, 1, LAMP),
			p("fence", -23, 17, 1, PICKET),
			p("fence", 66, 30, 1, PICKET),
			p("fence", -60, -30, 1, PICKET),
			p("fence", 22, -30, 1, PICKET),
		},
		vanSpot = Vector3.new(-38, 0, 25),
		honest = {
			name = "Penny Plum",
			look = { shirt = rgb(90, 170, 150), hair = rgb(150, 75, 40), purse = rgb(245, 225, 120) },
			x = 45,
			z = 21,
			idle = "My clipboard has nothing for you yet. It's a very picky clipboard.",
		},
		shady = {
			name = "Cousin Nico",
			look = { shirt = rgb(110, 75, 140), hair = rgb(30, 25, 25) },
			x = 38,
			z = -22,
			idle = "Nothing cooking. Well, grilled cheese. But no jobs.",
		},
	},
	{
		id = "neon",
		name = "Neon Bay",
		vanTier = 2,
		tier = 3,
		origin = Vector3.new(0, 0, 700),
		ground = rgb(215, 190, 140),
		street = rgb(40, 40, 60),
		accents = { PINK, CYAN, PURPLE },
		streetFrom = -145,
		streetTo = 145,
		props = {
			p("palm", -135, 22, 1.2, PALM),
			p("palm", -135, -24, 1, PALM),
			p("palm", -56, 40, 1.1, PALM),
			p("palm", 60, 42, 1.3, PALM),
			p("palm", 135, 26, 1, PALM),
			p("palm", -62, -40, 1.2, PALM),
			p("palm", 24, -42, 1, PALM),
			p("palm", 130, -24, 1.1, PALM),
			p("neon", -22, 30, 1, PINK),
			p("neon", 66, 26, 1.2, CYAN),
			p("neon", -60, -24, 1.1, PURPLE),
			p("neon", 50, -40, 1, PINK),
			p("neon", -45, 72, 1.6, CYAN),
			p("neon", 45, -72, 1.6, PINK),
			p("lamp", -52, 17, 1, CYAN),
			p("lamp", 64, 17, 1, PINK),
			p("lamp", -40, -17, 1, PINK),
			p("lamp", 48, -17, 1, CYAN),
			p("tower", -90, 100, 1, PURPLE),
			p("tower", 0, 110, 1.3, CYAN),
			p("tower", 90, 100, 0.9, PINK),
			p("fountain", 24, -24, 0.8, WATER),
		},
		vanSpot = Vector3.new(-38, 0, 25),
		honest = {
			name = "Victor",
			look = { shirt = rgb(245, 245, 235), hair = rgb(70, 45, 30) },
			x = 45,
			z = 21,
			idle = "I'm busy admiring my reflection. Come back when the paint needs you.",
		},
		shady = {
			name = "Madame Fizz",
			look = { shirt = rgb(255, 90, 170), hair = rgb(120, 60, 200), purse = rgb(60, 230, 255) },
			x = 38,
			z = -22,
			idle = "No schemes today, sugar. Only smoothies. Suspiciously good ones.",
		},
	},
	{
		id = "goldcrest",
		name = "Goldcrest",
		vanTier = 3,
		tier = 4,
		origin = Vector3.new(0, 0, -1400),
		ground = rgb(95, 150, 100),
		street = rgb(120, 115, 115),
		accents = { MARBLE, GOLD, rgb(60, 70, 110) },
		streetFrom = -190,
		streetTo = 190,
		props = {
			p("fountain", -62, 46, 1.3, WATER),
			p("fountain", 65, 46, 1.3, WATER),
			p("fountain", -65, -36, 1.2, WATER),
			p("fountain", 175, 30, 1.5, WATER),
			p("fountain", -175, -30, 1.5, WATER),
			p("tree", -175, 26, 1.3, HEDGE),
			p("tree", 175, -30, 1.3, HEDGE),
			p("tree", -36, 50, 1, HEDGE),
			p("tree", 82, 36, 1.1, HEDGE),
			p("tree", -82, -48, 1.1, HEDGE),
			p("tree", 36, -44, 1, HEDGE),
			p("lamp", -68, 17, 1.3, GOLD),
			p("lamp", 48, 17, 1.3, GOLD),
			p("lamp", -48, -17, 1.3, GOLD),
			p("lamp", 68, -17, 1.3, GOLD),
			p("fence", -30, 30, 1.2, GOLD),
			p("fence", 82, 22, 1.2, GOLD),
			p("fence", -84, -26, 1.2, GOLD),
			p("fence", 30, -30, 1.2, GOLD),
			p("tower", -130, 120, 1.4, MARBLE),
			p("tower", -45, 130, 1.8, GOLD),
			p("tower", 45, 125, 1.6, MARBLE),
			p("tower", 130, 120, 1.3, GOLD),
		},
		vanSpot = Vector3.new(-50, 0, 25),
		honest = {
			name = "Rosa",
			look = { shirt = rgb(160, 90, 140), hair = rgb(210, 210, 215), purse = rgb(230, 190, 70) },
			x = 62,
			z = 22,
			idle = "Sit, dear. Have a biscuit. No errands until you've had a biscuit.",
		},
		shady = {
			name = "Lucky",
			look = { shirt = rgb(30, 30, 40), hair = rgb(40, 30, 30) },
			x = 50,
			z = -22,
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
