--!strict
-- Cosmetic looks for the van, the tools and the garage sign, plus preset company slogans.
-- Plain data only. Skins come from earned gifts and mission rewards; none are ever sold.
-- For signs: color = background, accent = writing colour, text = a small icon.
-- For slogans: text is the slogan itself.

export type Slot = "van" | "tool" | "sign" | "slogan"
export type Rarity = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary"

export type Skin = {
	id: string,
	slot: Slot,
	name: string,
	rarity: Rarity,
	color: Color3,
	material: Enum.Material?,
	accent: Color3?,
	text: string?,
	exclusive: boolean?, -- mission prize: never comes out of a gift
}
export type SkinDef = Skin

export type SkinsType = {
	list: { Skin },
	byId: { [string]: Skin },
	pool: { [string]: { string } }, -- pool[rarity] = ids that can come from gifts
}

local rgb = Color3.fromRGB

local list: { Skin } = {
	-- Vans
	{ id = "van_soap_white", slot = "van", name = "Soap Bar White", rarity = "Common", color = rgb(240, 240, 235), material = Enum.Material.SmoothPlastic, accent = rgb(120, 170, 220) },
	{ id = "van_mud_brown", slot = "van", name = "Honest Mud", rarity = "Common", color = rgb(130, 95, 65), material = Enum.Material.SmoothPlastic, accent = rgb(200, 170, 120) },
	{ id = "van_pickle", slot = "van", name = "Pickle Green", rarity = "Common", color = rgb(110, 160, 70), material = Enum.Material.SmoothPlastic, accent = rgb(230, 230, 150) },
	{ id = "van_bubblegum", slot = "van", name = "Bubblegum Express", rarity = "Uncommon", color = rgb(255, 130, 180), material = Enum.Material.SmoothPlastic, accent = rgb(255, 255, 255) },
	{ id = "van_tangerine", slot = "van", name = "Tangerine Dream", rarity = "Uncommon", color = rgb(250, 140, 40), material = Enum.Material.SmoothPlastic, accent = rgb(60, 60, 70) },
	{ id = "van_woodie", slot = "van", name = "Grandpa Woodie", rarity = "Rare", color = rgb(160, 110, 65), material = Enum.Material.Wood, accent = rgb(245, 230, 200) },
	{ id = "van_midnight", slot = "van", name = "Midnight Metal", rarity = "Rare", color = rgb(35, 45, 90), material = Enum.Material.Metal, accent = rgb(90, 200, 255) },
	{ id = "van_ice", slot = "van", name = "Frozen Yoghurt", rarity = "Epic", color = rgb(190, 235, 255), material = Enum.Material.Ice, accent = rgb(255, 120, 200) },
	{ id = "van_neon", slot = "van", name = "Glow Wagon", rarity = "Epic", color = rgb(120, 60, 220), material = Enum.Material.Neon, accent = rgb(60, 255, 220) },
	{ id = "van_disco", slot = "van", name = "Disco Submarine", rarity = "Legendary", color = rgb(200, 205, 215), material = Enum.Material.Foil, accent = rgb(255, 90, 200) },
	{ id = "van_lava", slot = "van", name = "Spicy Nacho", rarity = "Legendary", color = rgb(235, 110, 30), material = Enum.Material.CrackedLava, accent = rgb(255, 220, 60) },
	{ id = "van_golden_sponge", slot = "van", name = "Golden Sponge Cruiser", rarity = "Legendary", color = rgb(240, 200, 60), material = Enum.Material.Foil, accent = rgb(255, 250, 220), exclusive = true },
	-- Tools
	{ id = "tool_banana", slot = "tool", name = "Banana Grip", rarity = "Common", color = rgb(250, 220, 60), material = Enum.Material.SmoothPlastic, accent = rgb(120, 80, 40) },
	{ id = "tool_sky", slot = "tool", name = "Blue Sky", rarity = "Common", color = rgb(110, 180, 240), material = Enum.Material.SmoothPlastic, accent = rgb(255, 255, 255) },
	{ id = "tool_toast", slot = "tool", name = "Burnt Toast", rarity = "Common", color = rgb(110, 75, 45), material = Enum.Material.SmoothPlastic, accent = rgb(230, 190, 130) },
	{ id = "tool_mint", slot = "tool", name = "Minty Fresh", rarity = "Uncommon", color = rgb(150, 240, 200), material = Enum.Material.SmoothPlastic, accent = rgb(40, 120, 100) },
	{ id = "tool_flamingo", slot = "tool", name = "Flamingo", rarity = "Uncommon", color = rgb(255, 120, 150), material = Enum.Material.SmoothPlastic, accent = rgb(40, 40, 40) },
	{ id = "tool_checker", slot = "tool", name = "Picnic Plank", rarity = "Uncommon", color = rgb(210, 60, 60), material = Enum.Material.WoodPlanks, accent = rgb(250, 250, 240) },
	{ id = "tool_steel", slot = "tool", name = "Serious Steel", rarity = "Rare", color = rgb(170, 175, 185), material = Enum.Material.DiamondPlate, accent = rgb(50, 55, 65) },
	{ id = "tool_marble", slot = "tool", name = "Museum Marble", rarity = "Rare", color = rgb(235, 232, 225), material = Enum.Material.Marble, accent = rgb(120, 110, 100) },
	{ id = "tool_neon", slot = "tool", name = "Glow Stick", rarity = "Epic", color = rgb(80, 255, 160), material = Enum.Material.Neon, accent = rgb(255, 80, 200) },
	{ id = "tool_galaxy", slot = "tool", name = "Space Soap", rarity = "Legendary", color = rgb(70, 40, 130), material = Enum.Material.ForceField, accent = rgb(130, 220, 255) },
	{ id = "tool_velvet_bandit", slot = "tool", name = "Velvet Bandit", rarity = "Legendary", color = rgb(90, 20, 60), material = Enum.Material.Fabric, accent = rgb(240, 200, 60), exclusive = true },
	{ id = "tool_grape", slot = "tool", name = "Grape Escape", rarity = "Common", color = rgb(140, 90, 190), material = Enum.Material.SmoothPlastic, accent = rgb(200, 240, 120) },
	-- Garage signs: color is the background, accent the writing, text the little icon
	{ id = "sign_bubble", slot = "sign", name = "Bubble Blue", rarity = "Common", color = rgb(40, 110, 190), accent = rgb(255, 255, 255), text = "●" },
	{ id = "sign_sunny", slot = "sign", name = "Sunny Side", rarity = "Common", color = rgb(250, 210, 70), accent = rgb(70, 45, 20), text = "☼" },
	{ id = "sign_heart", slot = "sign", name = "Car Lover", rarity = "Uncommon", color = rgb(220, 70, 100), accent = rgb(255, 235, 240), text = "♥" },
	{ id = "sign_star", slot = "sign", name = "Five Star Night", rarity = "Rare", color = rgb(25, 30, 70), accent = rgb(255, 220, 80), text = "★" },
	{ id = "sign_sparkle", slot = "sign", name = "Neon Sparkle", rarity = "Epic", color = rgb(35, 10, 55), accent = rgb(70, 255, 230), text = "✦" },
	{ id = "sign_crown", slot = "sign", name = "Royal Suds", rarity = "Legendary", color = rgb(110, 20, 40), accent = rgb(245, 205, 80), text = "♛" },
	-- Company slogans (preset only: players never type text)
	{ id = "slogan_suds", slot = "slogan", name = "Suds Buds", rarity = "Common", color = rgb(255, 255, 255), text = "Suds Buds: We Wash, You Wow" },
	{ id = "slogan_grime", slot = "slogan", name = "Grime Fighters", rarity = "Common", color = rgb(200, 240, 120), text = "Grime Fighters: No Speck Escapes" },
	{ id = "slogan_mostly", slot = "slogan", name = "Mostly Clean", rarity = "Uncommon", color = rgb(255, 190, 120), text = "Mostly Clean Co: Mostly!" },
	{ id = "slogan_rosa", slot = "slogan", name = "Rosa Approved", rarity = "Uncommon", color = rgb(255, 170, 210), text = "Rosa Approved (Biscuits Included)" },
	{ id = "slogan_pigeon", slot = "slogan", name = "Pigeon Eviction", rarity = "Rare", color = rgb(170, 200, 255), text = "Pigeon Eviction Specialists" },
	{ id = "slogan_sneaky", slot = "slogan", name = "Totally Legit", rarity = "Rare", color = rgb(190, 140, 255), text = "Totally Legit Cleaning. Totally." },
	{ id = "slogan_foam", slot = "slogan", name = "Foam Royalty", rarity = "Epic", color = rgb(120, 240, 255), text = "His Royal Foaminess & Sons" },
	{ id = "slogan_legend", slot = "slogan", name = "Shine Legends", rarity = "Legendary", color = rgb(255, 215, 70), text = "So Shiny It Hurts, Ltd." },
}

local byId: { [string]: Skin } = {}
local pool: { [string]: { string } } = { Common = {}, Uncommon = {}, Rare = {}, Epic = {}, Legendary = {} }
for _, skin in list do
	byId[skin.id] = skin
	if not skin.exclusive then
		table.insert(pool[skin.rarity], skin.id)
	end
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

local Skins: SkinsType = { list = list, byId = byId, pool = pool }
deepFreeze(Skins)

return Skins
