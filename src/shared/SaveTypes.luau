--!strict
-- The shape of one player's saved data. The server owns it; the same table is sent to its
-- owner by the Sync remote so the menus can draw it. Only plain numbers, text, true/false
-- and tables may go in here (no Roblox types, no gaps in lists).

export type Business = { clean: number, shady: number, since: number } -- since = os.time of the last collect

export type FarmData = {
	plots: { string }, -- seed id per plot, "" = empty (3 to 8 plots)
	planted: { number }, -- os.time when each plot was planted, 0 = empty
	jars: { [string]: number }, -- harvested wax: seed id -> count
}

export type GiftData = {
	boxes: number,
	rareBoxes: number,
	day: number, -- UTC day number the two counters below belong to
	seconds: number, -- seconds played that day
	claimed: number, -- playtime gifts taken that day
}

export type SkinData = {
	owned: { [string]: boolean },
	van: string, -- equipped skin ids, "" = none
	tool: string,
	sign: string,
	slogan: string,
}

export type MissionData = {
	active: { [string]: boolean },
	progress: { [string]: number },
	done: { [string]: boolean },
}

-- How far an unfinished intro got, so leaving halfway does not start the story again.
export type IntroData = {
	phase: string, -- a Story phase
	path: string,
	stole: boolean,
	cased: boolean,
	jobDone: boolean,
}

export type Stats = { jobs: number, fiveStars: number, stolen: number, giftsOpened: number, returned: number }

export type SaveData = {
	v: number, -- format version
	cash: number,
	craftXp: number,
	streetXp: number,
	introDone: boolean,
	path: string, -- "undecided" until the intro is over, then "good" or "bad"
	intro: IntroData, -- only matters while introDone is false
	van: number, -- 0..3
	polisher: boolean,
	tools: { [string]: number }, -- upgrade level 0..5
	business: Business,
	farm: FarmData,
	waxBoost: number, -- extra pay share for the next finished job, 0 = none
	gifts: GiftData,
	skins: SkinData,
	loot: { [string]: number }, -- client id -> how many of their item
	trophies: { [string]: boolean },
	missions: MissionData,
	regulars: { [string]: number }, -- client id -> good jobs done for them (4 stars or more)
	stats: Stats,
	lastSeen: number,
}

local SaveTypes = {}

SaveTypes.VERSION = 1

-- A brand new save.
function SaveTypes.new(): SaveData
	return {
		v = SaveTypes.VERSION,
		cash = 0,
		craftXp = 0,
		streetXp = 0,
		introDone = false,
		path = "undecided",
		intro = { phase = "knock", path = "undecided", stole = false, cased = false, jobDone = false },
		van = 0,
		polisher = false,
		tools = { Sponge = 0, Bucket = 0, TireBrush = 0, PressureWasher = 0, FoamCannon = 0, Polisher = 0 },
		business = { clean = 0, shady = 0, since = 0 },
		farm = { plots = { "", "", "" }, planted = { 0, 0, 0 }, jars = {} },
		waxBoost = 0,
		gifts = { boxes = 0, rareBoxes = 0, day = 0, seconds = 0, claimed = 0 },
		skins = { owned = {}, van = "", tool = "", sign = "", slogan = "" },
		loot = {},
		trophies = {},
		missions = { active = {}, progress = {}, done = {} },
		regulars = {},
		stats = { jobs = 0, fiveStars = 0, stolen = 0, giftsOpened = 0, returned = 0 },
		lastSeen = 0,
	}
end

return SaveTypes
