--!strict
-- Everyone who lives on the street: where their house is, what they own and what they say.
-- Plain data only, so writers can change the lines without touching any game logic.

export type Item = {
	name: string,
	value: number, -- what Lucky pays for it
	color: Color3,
	size: Vector3,
}

-- Lines are grouped by situation, for example lines.offer or lines.chat.
export type Lines = { [string]: { string } }

export type Lot = {
	id: string,
	kind: "client" | "refuser" | "pawn",
	name: string,
	side: "north" | "south",
	x: number, -- position along the street
	houseSize: Vector3, -- width, height, depth
	color: Color3,
	carColor: Color3?, -- clients only
	fair: number?, -- clients only: the fair price of a detail
	item: Item?, -- clients only: the valuable inside
	lines: Lines,
}

export type ClientsType = {
	lots: { Lot }, -- in building order
	byId: { [string]: Lot },
	reviews: { { string } }, -- reviews[stars] is a list of lines, stars 1 to 5
}

local HOUSE = Vector3.new(24, 10, 20)

local lots: { Lot } = {
	{
		id = "door1",
		kind = "refuser",
		name = "Grumpy Neighbour",
		side = "north",
		x = -60,
		houseSize = HOUSE,
		color = Color3.fromRGB(150, 120, 110),
		lines = {
			refuse = {
				"My car is not dirty. That's its natural colour.",
				"I wash it myself. Every leap year.",
				"No thanks. The mud is holding the bumper on.",
			},
		},
	},
	{
		id = "dave",
		kind = "client",
		name = "Big Dave",
		side = "north",
		x = 0,
		houseSize = HOUSE,
		color = Color3.fromRGB(120, 150, 190),
		carColor = Color3.fromRGB(170, 60, 50),
		fair = 60,
		item = {
			name = "signed baseball",
			value = 60,
			color = Color3.fromRGB(240, 235, 220),
			size = Vector3.new(0.9, 0.9, 0.9),
		},
		lines = {
			offer = { "Big Dave here. My truck smells like gym socks and regret. Fix it?" },
			early = { "Never heard of you." },
			busy = { "You look busy. Come back when you're free, champ." },
			banned = { "Nope. Big Dave remembers. Big Dave is still mad." },
			caught = { "HEY! Hands off Big Dave's stuff!" },
			chat = {
				"Did I ever tell you I almost went pro? At arm wrestling. Almost.",
				"That baseball is signed. By who? Great question.",
				"You missed a spot. Kidding! Or am I?",
			},
			visitGood = { "Rosa says you're the real deal! My truck is next. Knock anytime." },
			visitBad = { "Heard about the trouble at Rosa's. My truck's still filthy though..." },
		},
	},
	{
		id = "rosa",
		kind = "client",
		name = "Rosa",
		side = "north",
		x = 60,
		houseSize = HOUSE,
		color = Color3.fromRGB(215, 170, 180),
		carColor = Color3.fromRGB(70, 90, 120),
		fair = 50,
		item = {
			name = "gold clock",
			value = 180,
			color = Color3.fromRGB(235, 195, 60),
			size = Vector3.new(1.2, 1.5, 0.6),
		},
		lines = {
			offer = { "Oh, a car cleaner! A pigeon family has moved in. $PRICE to evict them?" },
			early = { "Never heard of you." },
			busy = { "Not now, dear. You've got your hands full already." },
			banned = { "I have my purse and I am not afraid to use it. Go away." },
			caught = { "THIEF! Not in my house, sweetie!" },
			chat = {
				"That clock was my late husband's. He was late for everything.",
				"Would you like a biscuit? They're only from last Christmas.",
				"In my day we washed cars with a toothbrush. And liked it!",
			},
		},
	},
	{
		id = "tanya",
		kind = "client",
		name = "Tanya",
		side = "south",
		x = -60,
		houseSize = HOUSE,
		color = Color3.fromRGB(150, 185, 140),
		carColor = Color3.fromRGB(230, 190, 60),
		fair = 70,
		item = {
			name = "game console",
			value = 110,
			color = Color3.fromRGB(35, 35, 45),
			size = Vector3.new(1.6, 0.5, 1.2),
		},
		lines = {
			offer = { "My kids finger-painted the car. With ketchup. Can you save it?" },
			early = { "Never heard of you." },
			busy = { "Finish what you're doing first. I can't watch two disasters." },
			banned = { "After last time? My door stays shut." },
			caught = { "PUT IT DOWN! I have three kids, I see EVERYTHING!" },
			chat = {
				"I only get to play that console after bedtime. Don't tell anyone.",
				"Is that soap safe? My youngest will lick the car.",
				"Coffee number six. I can hear colours now.",
			},
			visitGood = { "Rosa can't stop talking about you! Do mine too? I'm across the road." },
			visitBad = { "I heard something happened at Rosa's... I'll be watching. Still, my car!" },
		},
	},
	{
		id = "door2",
		kind = "refuser",
		name = "Sleepy Neighbour",
		side = "south",
		x = 0,
		houseSize = HOUSE,
		color = Color3.fromRGB(175, 160, 200),
		lines = {
			refuse = {
				"Zzz... is this about the car? The car is asleep too.",
				"I'd say yes, but then I'd have to stand up.",
				"Come back never. I nap then as well, but try.",
			},
		},
	},
	{
		id = "door3",
		kind = "refuser",
		name = "Suspicious Neighbour",
		side = "south",
		x = 60,
		houseSize = HOUSE,
		color = Color3.fromRGB(120, 140, 130),
		lines = {
			refuse = {
				"Who sent you? Was it the pigeons?",
				"I don't open doors to people holding sponges.",
				"Nice try, soap spy.",
			},
		},
	},
	{
		id = "lucky",
		kind = "pawn",
		name = "Lucky",
		side = "north",
		x = -130,
		houseSize = HOUSE,
		color = Color3.fromRGB(90, 70, 110),
		lines = {
			idle = { "Welcome to Lucky's. No questions asked. Few answered." },
			recognise = { "That clock... Rosa's, wasn't it? Relax. I like your style. Work for me." },
			recogniseAlt = { "Word is Rosa chased you off with her purse. Bold. I can use bold." },
			washer = { "Used pressure washer, $100. Fell off a truck. Gently." },
			pricing = { "Free tip: name your own price. Rich people don't trust anything cheap." },
			mission = { "Now go \"detail\" Victor's car. While you're there, photograph three things inside." },
			report = { "Photos of everything! Here's your cut. Meet the crew: Me. And my cousin." },
		},
	},
	{
		id = "victor",
		kind = "client",
		name = "Victor",
		side = "north",
		x = 170,
		houseSize = Vector3.new(48, 16, 30),
		color = Color3.fromRGB(235, 230, 215),
		carColor = Color3.fromRGB(230, 40, 50),
		fair = 250,
		item = {
			name = "crystal trophy",
			value = 600,
			color = Color3.fromRGB(170, 225, 255),
			size = Vector3.new(1, 2, 1),
		},
		lines = {
			offer = { "The supercar needs to sparkle. Do not breathe on it too hard." },
			early = { "Never heard of you." },
			busy = { "You're occupied. My car does not share attention." },
			banned = { "Security has your photo. Come back when I've calmed down." },
			caught = { "STOP! That trophy is for Best Trophy Collection!" },
			chat = {
				"I own twenty cars. I drive none. It's called taste.",
				"The trophy is real crystal. I awarded it to myself.",
				"Careful, that paint costs more than your street.",
			},
			lesson = {
				"So you're the one my aunt Rosa raves about. Lesson one: know your worth.",
				"Good work and good reviews let you charge more. Greed gets a slammed door.",
				"Name your price from now on. And take my spare pressure washer. Go on.",
			},
			badGreet = { "A detailer? Sure. The car's outside. Touch nothing inside." },
		},
	},
}

local reviews: { { string } } = {
	{
		"The car is dirtier. How is that possible?",
		"I want my pigeons back. They cleaned better.",
		"One star because zero is not an option.",
	},
	{
		"You cleaned about half. Which half is a mystery.",
		"It's... damp. I'll give you damp.",
		"My dog licked it cleaner.",
	},
	{
		"Not bad! Not good. Very much a car wash.",
		"Fine work. I only found three smudges.",
		"It'll do. The neighbours only laughed a bit.",
	},
	{
		"Lovely job! I can see the paint again.",
		"Really nice. I might even drive it.",
		"Great work, I'm telling my bingo club.",
	},
	{
		"I thought I'd bought a new car!",
		"So shiny I need sunglasses. Superb!",
		"Best detail ever. I cried a little.",
	},
}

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

local byId: { [string]: Lot } = {}
for _, lot in lots do
	byId[lot.id] = lot
end

local Clients: ClientsType = { lots = lots, byId = byId, reviews = reviews }
deepFreeze(Clients)

return Clients
