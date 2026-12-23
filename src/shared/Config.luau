--!strict
-- Game-wide constants. Change numbers here instead of hunting through scripts.

-- Settings for one detailing tool.
export type ToolConfig = {
	displayName: string, -- name shown to the player
	range: number, -- max distance (studs) from the player to the patch being worked on
	radius: number, -- one hit also cleans patches this close to the hit patch (0 = only the hit patch)
	amount: number, -- how much (0..1) one hit removes
	cooldown: number, -- seconds between uses (0 = no limit besides the rate limit)
	hold: boolean, -- true = hold to keep working, false = one use per click/tap
}

-- How a patch looks while one step is being done.
-- fade = false: the colour changes from "from" to "to".
-- fade = true: the colour stays "from" and the patch turns see-through.
export type Look = {
	from: Color3,
	to: Color3,
	fade: boolean,
}

-- One step of the job. Steps must be done in this order.
export type StageConfig = {
	id: string,
	label: string, -- name shown in the checklist
	tool: string, -- which tool does this step
	layer: "Body" | "Tires", -- which set of patches this step works on
	look: Look,
}

-- A set of tools and the steps done with them.
export type KitConfig = {
	stages: { StageConfig },
	toolOrder: { string }, -- hotbar order (slot 1, 2, 3...)
}

export type ConfigType = {
	CLIENT_SEND_RATE: number, -- hits per second the client sends while working
	SERVER_MAX_RATE: number, -- hits per second the server accepts per player
	CLEAN_THRESHOLD: number, -- percent needed to finish a step
	PATCH_SIZE: number, -- target side length of one dirt patch (studs)
	DIRT_TAG: string, -- CollectionService tag put on every body dirt patch
	TIRE_TAG: string, -- CollectionService tag put on every tire patch
	FACING_MIN_DOT: number, -- how much the player must face a patch (1 = dead ahead, 0 = sideways)
	TOOLS: { [string]: ToolConfig },
	KITS: { [string]: KitConfig },
	SOUNDS: {
		SPONGE_LOOP: string,
		BUCKET_SPLASH: string,
		BRUSH_LOOP: string,
		WASHER_LOOP: string,
		FOAM_LOOP: string,
		POLISHER_LOOP: string,
		STEP_DONE: string,
		JOB_DONE: string,
	},
	CAMERA: {
		OFFSET: Vector3, -- shoulder offset of the camera
		ZOOM: number, -- fixed camera distance while a tool is held
	},
	JOB_COOLDOWN: number, -- seconds before a cleaned car is dirty again
	HANDOVER_DISTANCE: number, -- studs from a door within which you can deal with the client
	LEADS_NEEDED: number, -- neighbour jobs needed before the next story step
	WASHER_PRICE: number,
	HEIST_PAY: number,
	START_REPUTATION: number,
	CAUGHT_BAN: number, -- seconds a client will not deal with you after catching you
	MISSION_BAN: number, -- same, for the mission client
	ITEM_RESTOCK: number, -- seconds before a robbed client has something worth stealing again
	CHAT_TIME: number, -- seconds a chat keeps the client busy
	CHASE_TIME: number,
	AWAY_GRACE: number, -- seconds nobody may be near the car before the client gets annoyed
	AWAY_DISTANCE: number,
	HEAT_DECAY: number, -- heat lost per second
	HEAT_REFUSE: number, -- ordinary clients refuse a player with this much heat
}

local DIRT = Color3.fromRGB(110, 85, 55)
local LIGHT_DIRT = Color3.fromRGB(165, 140, 105)
local FOAM = Color3.fromRGB(255, 255, 255)
-- Clearly blue: "done" must stand out from white foam, and from white paint while rinsing.
local SUDS = Color3.fromRGB(170, 206, 245)
local GRIME = Color3.fromRGB(80, 60, 40)
local WAX = Color3.fromRGB(250, 240, 190)

local TIRES: StageConfig = {
	id = "tires",
	label = "Tires",
	tool = "TireBrush",
	layer = "Tires",
	look = { from = GRIME, to = GRIME, fade = true },
}

local Config: ConfigType = {
	CLIENT_SEND_RATE = 10,
	SERVER_MAX_RATE = 14,
	CLEAN_THRESHOLD = 95,
	PATCH_SIZE = 1.5,
	DIRT_TAG = "DirtPatch",
	TIRE_TAG = "TirePatch",
	FACING_MIN_DOT = 0.2,

	TOOLS = {
		Sponge = { displayName = "Sponge", range = 8, radius = 1.45, amount = 0.15, cooldown = 0, hold = true },
		Bucket = { displayName = "Bucket", range = 12, radius = 2.95, amount = 0.6, cooldown = 0.6, hold = false },
		TireBrush = { displayName = "Tire brush", range = 7, radius = 0, amount = 0.06, cooldown = 0, hold = true },
		PressureWasher = {
			displayName = "Pressure washer",
			range = 16,
			radius = 2.15,
			amount = 0.25,
			cooldown = 0,
			hold = true,
		},
		FoamCannon = { displayName = "Foam cannon", range = 14, radius = 2.7, amount = 0.34, cooldown = 0, hold = true },
		Polisher = { displayName = "Wax polisher", range = 8, radius = 1.9, amount = 0.22, cooldown = 0, hold = true },
	},

	KITS = {
		basic = {
			stages = {
				{
					id = "scrub",
					label = "Soap & scrub",
					tool = "Sponge",
					layer = "Body",
					look = { from = DIRT, to = SUDS, fade = false },
				},
				{
					id = "rinse",
					label = "Rinse",
					tool = "Bucket",
					layer = "Body",
					look = { from = SUDS, to = SUDS, fade = true },
				},
				TIRES,
			},
			toolOrder = { "Sponge", "Bucket", "TireBrush" },
		},
		washer = {
			stages = {
				{
					id = "prerinse",
					label = "Pressure rinse",
					tool = "PressureWasher",
					layer = "Body",
					look = { from = DIRT, to = LIGHT_DIRT, fade = false },
				},
				{
					id = "foam",
					label = "Snow foam",
					tool = "FoamCannon",
					layer = "Body",
					look = { from = LIGHT_DIRT, to = FOAM, fade = false },
				},
				{
					id = "scrub",
					label = "Hand wash",
					tool = "Sponge",
					layer = "Body",
					look = { from = FOAM, to = SUDS, fade = false },
				},
				{
					id = "rinse",
					label = "Final rinse",
					tool = "PressureWasher",
					layer = "Body",
					look = { from = SUDS, to = SUDS, fade = true },
				},
				TIRES,
			},
			toolOrder = { "PressureWasher", "FoamCannon", "Sponge", "TireBrush" },
		},
		-- The washer kit plus a last wax step. Needs a player who owns the polisher.
		pro = {
			stages = {
				{
					id = "prerinse",
					label = "Pressure rinse",
					tool = "PressureWasher",
					layer = "Body",
					look = { from = DIRT, to = LIGHT_DIRT, fade = false },
				},
				{
					id = "foam",
					label = "Snow foam",
					tool = "FoamCannon",
					layer = "Body",
					look = { from = LIGHT_DIRT, to = FOAM, fade = false },
				},
				{
					id = "scrub",
					label = "Hand wash",
					tool = "Sponge",
					layer = "Body",
					look = { from = FOAM, to = SUDS, fade = false },
				},
				{
					id = "rinse",
					label = "Final rinse",
					tool = "PressureWasher",
					layer = "Body",
					look = { from = SUDS, to = SUDS, fade = true },
				},
				TIRES,
				{
					id = "wax",
					label = "Wax & buff",
					tool = "Polisher",
					layer = "Body",
					look = { from = WAX, to = WAX, fade = true },
				},
			},
			toolOrder = { "PressureWasher", "FoamCannon", "Sponge", "TireBrush", "Polisher" },
		},
	},

	SOUNDS = {
		SPONGE_LOOP = "rbxassetid://98433355182276",
		BUCKET_SPLASH = "rbxassetid://9120646426",
		BRUSH_LOOP = "rbxassetid://9113597077",
		-- Placeholders (the splash sound): swap for real washer and foam sounds later.
		WASHER_LOOP = "rbxassetid://9120646426",
		FOAM_LOOP = "rbxassetid://9120646426",
		-- Placeholder (the brush sound): swap for a real polisher sound later.
		POLISHER_LOOP = "rbxassetid://9113597077",
		STEP_DONE = "rbxassetid://120005759558278",
		JOB_DONE = "rbxassetid://90531793028786",
	},

	CAMERA = {
		OFFSET = Vector3.new(1.75, 0.6, 0),
		ZOOM = 7,
	},

	JOB_COOLDOWN = 60,
	HANDOVER_DISTANCE = 14,
	LEADS_NEEDED = 1,
	WASHER_PRICE = 100,
	HEIST_PAY = 300,
	START_REPUTATION = 50,
	CAUGHT_BAN = 120,
	MISSION_BAN = 20,
	ITEM_RESTOCK = 300,
	CHAT_TIME = 8,
	CHASE_TIME = 8,
	AWAY_GRACE = 20,
	AWAY_DISTANCE = 22,
	HEAT_DECAY = 0.15,
	HEAT_REFUSE = 70,
}

-- Freeze so no script can change a constant by accident while the game runs.
return table.freeze(Config)
