--!strict
-- Side quest spots, GTA style. Placeholders: a title, where it unlocks and one teaser line.
-- The content comes later. Plain data only (no engine calls). Poses are in RegionLots.quests[id].

export type Quest = {
	id: string,
	title: string,
	city: string?, -- nil: out on the open road
	level: number, -- the higher of Craft and Street needed to unlock it
	teaser: string,
}

local function q(id: string, title: string, city: string?, level: number, teaser: string): Quest
	return { id = id, title = title, city = city, level = level, teaser = teaser }
end

local list: { Quest } = {
	q("lost_sock", "The Lost Sock Mystery", "rustwood", 2, "Somebody's left sock went for a walk. It has not written home."),
	q("pigeon_boss", "King of the Pigeons", "rustwood", 4, "A pigeon has claimed one parked car. Negotiations have stalled."),
	q("gnome_escape", "The Great Gnome Escape", "maple", 6, "Twelve garden gnomes. One open gate. No witnesses."),
	q("scrap_derby", "Shopping Trolley Derby", "rustwood", 8, "Four wheels, one squeak and a dream. Mostly the squeak."),
	q("bake_off", "The Cursed Cupcake", "maple", 10, "The bake sale has one cupcake nobody dares to eat."),
	q("duck_parade", "Duck Parade Duty", "maple", 12, "The ducks cross at noon. Somebody has to tell the traffic."),
	q("tractor_trouble", "Tractor in a Hurry", nil, 14, "A farmer is late for his own birthday, at four miles an hour."),
	q("glow_thief", "Who Stole the Glow?", "neon", 16, "Half a neon sign is missing. The shop now just says EAT."),
	q("surf_van", "The Sandy Van", "neon", 18, "There is more beach inside this van than outside it."),
	q("golden_poodle", "The Golden Poodle", "goldcrest", 20, "A very expensive dog has rolled in something very cheap."),
	q("ice_cream_chase", "Melting Point", "neon", 22, "An ice cream truck, a broken freezer and a ticking sun."),
	q("ufo_field", "Lights Over the Fields", nil, 24, "Something left a very clean circle. Too clean. Professionally clean."),
	q("duchess_hat", "The Runaway Hat", "goldcrest", 26, "The Duchess's hat has left the building. It was last seen rolling."),
	q("midnight_gala", "The Midnight Gala", "goldcrest", 28, "A hundred fancy cars, one night, and one very nervous butler."),
}

local byId: { [string]: Quest } = {}
for _, quest in list do
	byId[quest.id] = quest
	table.freeze(quest :: any)
end

return table.freeze({ list = table.freeze(list), byId = table.freeze(byId) })
