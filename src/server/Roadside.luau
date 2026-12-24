--!strict
-- The places beside the open roads: 5 gas stations, 6 plots, 4 old car washes and the 14 side
-- quest boards. Buildings only for now: walking up says what is coming, nothing is bought,
-- filled or saved. Drawn in the pose's own space: -Z faces the road, the plot runs back to +Z.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DialogService = require(script.Parent.DialogService)
local Kit = require(script.Parent.LandmarkKit)
local PlayerData = require(script.Parent.PlayerData)
local PlayerUtil = require(script.Parent.PlayerUtil)

local Progress = require(ReplicatedStorage.Shared.Progress)
local RegionLots = require(ReplicatedStorage.Shared.RegionLots)
local SideQuests = require(ReplicatedStorage.Shared.SideQuests)

type Pen = Kit.Pen
type Place = RegionLots.Place
type Pose = RegionLots.Pose

local M = Enum.Material
local rgb = Color3.fromRGB

local WHITE = rgb(246, 242, 232)
local CREAM = rgb(250, 228, 188)
local DARK = rgb(56, 58, 68)
local STEEL = rgb(176, 182, 192)
local WOOD = rgb(162, 116, 76)
local RED = rgb(218, 66, 54)
local YELLOW = rgb(250, 198, 52)
local GREEN = rgb(92, 160, 78)
local GLASS = rgb(150, 212, 236)

local NEAR = 600 -- built before build() returns

local Roadside = {}

-- Each station's paint and the name over its little shop.
local GAS_LOOKS: { [string]: { paint: Color3, shop: string } } = {
	gas_1 = { paint = rgb(222, 70, 56), shop = "SNACKS OF MYSTERY" },
	gas_2 = { paint = rgb(46, 150, 140), shop = "THE STICKY COUNTER" },
	gas_3 = { paint = rgb(238, 132, 40), shop = "LAST CHANCE CRISPS" },
	gas_4 = { paint = rgb(64, 112, 200), shop = "TWO-DAY HOT DOGS" },
	gas_5 = { paint = rgb(132, 86, 176), shop = "MOOSE'S MUNCHIES" },
}

local PLOT_JOKES: { [string]: string } = {
	plot_1 = "Mill not included",
	plot_2 = "Great view of traffic",
	plot_3 = "Smells faintly of fish",
	plot_4 = "Neighbours come free",
	plot_5 = "Mostly flat!",
	plot_6 = "Fancy neighbours",
}

local WASH_PAINT: { [string]: Color3 } = {
	wash_1 = rgb(126, 170, 186),
	wash_2 = rgb(196, 148, 140),
	wash_3 = rgb(188, 158, 100),
	wash_4 = rgb(150, 160, 196),
}

-- A walk-up prompt that only says what is coming.
local function comingSoon(part: BasePart, place: Place, words: string)
	local prompt = PlayerUtil.makePrompt(part, words, place.name, 0)
	prompt.MaxActivationDistance = 14
	PlayerUtil.onPrompt(prompt, function(player: Player)
		DialogService.notify(player, string.format("%s. %s.", place.name, words), "info")
	end)
end

-- A small bush or tuft of weeds, sunk a little into the ground.
local function tuft(pen: Pen, x: number, z: number, across: number, color: Color3)
	Kit.ball(pen, "Tuft", x, across * 0.22, z, across, color, M.LeafyGrass)
end

----------------------------------------------------------------------- gas station

local function pumpIsland(pen: Pen, x: number, paint: Color3)
	Kit.box(pen, "Island", x - 4, x + 4, 0.2, 0.9, 10.8, 13.2, rgb(232, 226, 214), M.Concrete, true)
	for _, dx in { -2, 2 } do
		local px = x + dx
		Kit.box(pen, "Pump", px - 0.9, px + 0.9, 0.9, 4.6, 11.4, 12.6, paint, M.SmoothPlastic, true)
		Kit.box(pen, "PumpScreen", px - 0.65, px + 0.65, 2.9, 4.1, 11.3, 11.4, rgb(190, 240, 230), M.Neon)
		Kit.box(pen, "PumpTop", px - 1.1, px + 1.1, 4.6, 5.3, 11.2, 12.8, WHITE)
	end
	Kit.barX(pen, "Hose", x + 3.05, 3.6, x + 3.6, 1.4, 11.8, 12.2, 0.3, DARK)
end

local function gas(pen: Pen, place: Place)
	local look = GAS_LOOKS[place.id] or GAS_LOOKS.gas_1
	local paint = look.paint

	Kit.box(pen, "Forecourt", -23, 23, -0.4, 0.2, 1, 35, rgb(132, 134, 142), M.Concrete, true)
	Kit.box(pen, "LaneLine", -11, 11, 0.2, 0.25, 8.4, 8.8, YELLOW)

	-- The canopy over the pumps.
	for _, x in { -13, 13 } do
		Kit.drum(pen, "Pillar", x, 0.2, 11, 12, 1.4, WHITE, M.Metal, true)
	end
	Kit.box(pen, "Canopy", -15, 15, 11, 12.4, 4, 20, WHITE, M.SmoothPlastic, true)
	Kit.box(pen, "CanopyBand", -15.2, 15.2, 11.3, 12, 3.8, 20.2, paint)
	Kit.sign(pen, place.name, -9, 9, 12.4, 14.8, 4, 4.6, paint, WHITE)
	local lamp = Kit.box(pen, "Bulb", -5, 5, 10.8, 11, 10, 14, rgb(255, 244, 205), M.Neon)
	local light = Instance.new("PointLight")
	light.Range = 26
	light.Brightness = 0.9
	light.Color = rgb(255, 236, 190)
	light.Shadows = false
	light.Parent = lamp
	game:GetService("CollectionService"):AddTag(lamp, "CityGlow")

	pumpIsland(pen, -6.5, paint)
	pumpIsland(pen, 6.5, paint)

	-- The shop at the back, with a warm window.
	Kit.box(pen, "Shop", -18, 6, 0.2, 9, 25, 34, CREAM, M.Plaster, true)
	Kit.box(pen, "ShopRoof", -19, 7, 9, 10, 23.5, 34.5, paint)
	Kit.sign(pen, look.shop, -16, 4, 10, 12.4, 23.6, 24.2, WHITE, paint)
	Kit.wedge(pen, "Awning", -8, 7, 24, 18, 1.4, 2, 0, paint)
	Kit.glass(pen, "ShopWindow", -16, -1, 2, 6.6, 24.8, 25, rgb(255, 222, 150), 0.1, false)
	Kit.box(pen, "Sill", -16.3, -0.7, 1.4, 2, 24.4, 25, WHITE)
	Kit.box(pen, "Door", 1.6, 5, 0.2, 6.8, 24.8, 25, paint)
	Kit.glass(pen, "DoorGlass", 2.2, 4.4, 3, 6.2, 24.7, 24.8, GLASS, 0.2, false)

	-- Things by the door.
	Kit.box(pen, "Vending", -23, -20, 0.2, 6, 26, 28.6, rgb(60, 110, 190), M.SmoothPlastic, true)
	Kit.box(pen, "VendingGlass", -22.6, -20.4, 2, 5.4, 25.9, 26, rgb(220, 244, 255), M.Neon)
	Kit.box(pen, "IceChest", 8, 12, 0.2, 2.8, 27, 30, WHITE, M.SmoothPlastic, true)
	Kit.sign(pen, "FREE AIR (bring your own lungs)", 8, 14, 3.6, 6.2, 31, 31.4, YELLOW, DARK)
	Kit.drum(pen, "Tyres", 18, 0.2, 2.6, 27, 3, DARK, M.SmoothPlastic, true)
	Kit.box(pen, "Kerb", -22, -13, 0.2, 1, 2, 5, rgb(232, 226, 214), M.Concrete, true)
	Kit.ball(pen, "Bush", -19.6, 1.8, 3.5, 3, GREEN, M.LeafyGrass)
	Kit.ball(pen, "Bush", -16, 1.6, 3.5, 2.4, GREEN, M.LeafyGrass)

	-- The tall sign by the road.
	local post = Kit.box(pen, "SignPost", 19, 20, 0.2, 6, 3.6, 4.4, STEEL, M.Metal, true)
	Kit.sign(pen, "FUEL", 16, 23, 9, 13, 3.5, 4.5, paint, WHITE, true)
	Kit.sign(pen, "Coming soon", 16.5, 22.5, 6, 9, 3.6, 4.4, WHITE, DARK, true)
	Kit.ball(pen, "Bulb", 19.5, 13.8, 4, 1.6, rgb(255, 236, 170), M.Neon)
	comingSoon(post, place, "Fuel: coming soon")
end

----------------------------------------------------------------------- plot for sale

-- One thick fence board (the posts are placed once by the caller).
local function rail(pen: Pen, x0: number, x1: number, z0: number, z1: number)
	Kit.box(pen, "Rail", x0, x1, 1.6, 2.8, z0, z1, WHITE, M.WoodPlanks, true)
end

local function plot(pen: Pen, place: Place)
	Kit.box(pen, "Soil", -20.6, 20.6, -0.4, 0.12, 3, 32.6, rgb(172, 132, 88), M.Sand, true)

	-- A white fence with a gap for the gate.
	rail(pen, -21, -5, 2.8, 3.2)
	rail(pen, 5, 21, 2.8, 3.2)
	rail(pen, -21, 21, 32.8, 33.2)
	rail(pen, -21.2, -20.8, 3.2, 32.8)
	rail(pen, 20.8, 21.2, 3.2, 32.8)
	for _, at in { { -21, 3 }, { -5, 3 }, { 5, 3 }, { 21, 3 }, { -21, 33 }, { 21, 33 } } do
		Kit.box(pen, "FencePost", at[1] - 0.5, at[1] + 0.5, 0, 3.8, at[2] - 0.5, at[2] + 0.5, WHITE, M.WoodPlanks, true)
	end

	-- The sign, where it can be read from the road.
	local post = Kit.box(pen, "SignPost", 10.9, 12.1, 0, 6, 5.6, 6.4, WOOD, M.Wood, true)
	Kit.sign(pen, "FOR SALE", 5, 18, 6, 10, 5.5, 6.5, RED, WHITE, true)
	Kit.sign(pen, place.name, 6, 17, 3.8, 6, 5.6, 6.3, WHITE, DARK, true)
	Kit.sign(pen, PLOT_JOKES[place.id] or "Lots of potential", 7, 16, 2, 3.8, 5.7, 6.2, YELLOW, DARK)
	comingSoon(post, place, "For sale: coming soon")

	-- A shady tree and some wild flowers: room to dream.
	Kit.drum(pen, "Trunk", -14, 0, 6, 26, 1.6, rgb(116, 82, 56), M.Wood, true)
	Kit.ball(pen, "Crown", -14, 9, 26, 9, GREEN, M.LeafyGrass)
	tuft(pen, -13, 8, 3.4, rgb(130, 184, 84))
	tuft(pen, 13, 25, 4, GREEN)
end

----------------------------------------------------------------------- old car wash

local function wash(pen: Pen, place: Place)
	local paint = WASH_PAINT[place.id] or WASH_PAINT.wash_1
	local faded = paint:Lerp(rgb(206, 186, 156), 0.55)
	local rust = rgb(158, 92, 56)

	Kit.box(pen, "Slab", -19, 19, -0.4, 0.15, 1, 31, rgb(160, 138, 110), M.Concrete, true)
	for _, stain in { { 7, 6, 3 }, { -14, 19, 6 } } do
		Kit.drum(pen, "Stain", stain[1], 0.15, 0.17, stain[2], stain[3], rgb(122, 100, 78), M.Ground)
	end
	Kit.part(pen, "Crack", Vector3.new(8, 0.05, 0.25), CFrame.new(-5, 0.17, 6.5) * CFrame.Angles(0, 0.5, 0), rgb(104, 96, 86))

	-- The wash bay: two walls and a roof, open at both ends.
	for _, side in { -1, 1 } do
		Kit.box(pen, "BayWall", side * 9 - 0.5, side * 9 + 0.5, 0.15, 10, 9, 27, faded, M.Concrete, true)
		Kit.box(pen, "Stripe", side * 9 - 0.65, side * 9 + 0.65, 3, 4.4, 8.9, 27.1, paint)
		Kit.box(pen, "Grime", side * 9 - 0.6, side * 9 + 0.6, 0.15, 1.6, 8.95, 27.05, rgb(128, 106, 82), M.Ground)
		-- A tired brush on each side.
		Kit.drum(pen, "BrushAxle", side * 6.6, 0.15, 8.6, 17, 0.5, STEEL, M.Metal)
		Kit.drum(pen, "Brush", side * 6.6, 1, 7.6, 17, 2.8, paint, M.Fabric, true)
	end
	Kit.box(pen, "BayRoof", -10.5, 10.5, 10, 11, 8, 28, paint, M.Metal, true)
	Kit.box(pen, "RoofRust", 3, 8, 11, 11.1, 12, 19, rust, M.CorrodedMetal)
	Kit.part(pen, "TopBrush", Vector3.new(12, 2.4, 2.4), CFrame.new(0, 8.2, 20), faded, M.Fabric).Shape = Enum.PartType.Cylinder
	Kit.box(pen, "Track", -4.3, -3.7, 0.15, 0.4, 9, 27, STEEL, M.Metal)
	Kit.box(pen, "Track", 3.7, 4.3, 0.15, 0.4, 9, 27, STEEL, M.Metal)
	Kit.sign(pen, place.name, -10, 10, 11, 14.4, 7.6, 8.4, CREAM, paint:Lerp(DARK, 0.55))
	-- A chain nobody has taken down.
	Kit.box(pen, "Chain", -8.5, 8.5, 2.6, 2.85, 9.2, 9.45, DARK, M.Metal)
	Kit.sign(pen, "CLOSED", -3, 3, 1.4, 3.2, 9, 9.2, rgb(196, 176, 140), DARK)
	for _, b in { { -10.4, 15, 2.6 }, { 10.2, 15.2, 2.2 } } do
		Kit.ball(pen, "Bubble", b[1], b[2], 8, b[3], rgb(214, 240, 255), M.Glass)
	end

	-- The office, boarded up.
	Kit.box(pen, "Office", 11, 18.5, 0.15, 8, 17, 26, faded, M.WoodPlanks, true)
	Kit.box(pen, "OfficeRoof", 10.4, 19, 8, 9, 16, 26.6, rust, M.CorrodedMetal)
	Kit.box(pen, "OfficeWindow", 11.8, 14.8, 3, 6, 16.85, 17, DARK)
	Kit.barX(pen, "Plank", 11.6, 3.2, 15, 5.8, 16.7, 16.85, 0.7, WOOD, M.WoodPlanks)
	Kit.barX(pen, "Plank", 11.6, 5.8, 15, 3.2, 16.55, 16.7, 0.7, WOOD, M.WoodPlanks)
	Kit.box(pen, "OfficeDoor", 15.8, 18, 0.15, 6.2, 16.85, 17, WOOD, M.WoodPlanks)

	-- The offer, big and bright in all the dust.
	Kit.box(pen, "SignPost", -18.4, -17.6, 0, 4, 2.6, 3.4, WOOD, M.Wood, true)
	local post = Kit.box(pen, "SignPost", -13.4, -12.6, 0, 4, 2.6, 3.4, WOOD, M.Wood, true)
	Kit.sign(pen, "FOR SALE", -20, -11, 4, 7.4, 2.5, 3.5, RED, WHITE, true)
	Kit.sign(pen, "Needs love. Lots of it.", -19.5, -11.5, 2.2, 4, 2.6, 3.3, YELLOW, DARK, true)
	comingSoon(post, place, "For sale: coming soon")

	-- What was left behind.
	Kit.box(pen, "CoinBox", 11, 12.6, 0.15, 4, 9, 10, STEEL, M.Metal, true)
	Kit.box(pen, "CoinSlot", 11.3, 12.3, 2.8, 3.5, 8.9, 9, YELLOW, M.Neon)
	Kit.drum(pen, "Puddle", -3, 0.15, 0.2, 5, 5.5, rgb(108, 140, 156), M.Glass)
	Kit.drum(pen, "Bucket", -12, 0.15, 1.9, 13, 1.8, RED, M.SmoothPlastic)
	Kit.box(pen, "Sponge", -13.8, -12.6, 0.15, 0.8, 11, 11.8, YELLOW, M.Fabric)
	Kit.drum(pen, "Tyres", -15, 0.15, 2.5, 25, 3, DARK, M.SmoothPlastic, true)
	for _, t in { { -18, 9, 2.4 }, { 8.2, 6, 1.8 }, { 16, 12, 2.6 } } do
		tuft(pen, t[1], t[2], t[3], if t[3] > 2 then rgb(84, 112, 50) else rgb(112, 122, 58))
	end
end

----------------------------------------------------------------------- side quest board

local function penAt(model: Model, p: Pose): Pen
	return { model = model, base = CFrame.new(p.x, p.y, p.z) * CFrame.Angles(0, p.yaw, 0) }
end

-- A little notice board behind the spot. The floating "?" is drawn by each player's own game.
function Roadside.makeQuest(parent: Instance, id: string): Model
	local quest = SideQuests.byId[id]
	local model = Instance.new("Model")
	model.Name = "quest_" .. id
	local pen = penAt(model, RegionLots.quests[id])
	Kit.drum(pen, "Spot", 0, 0, 0.2, 0, 4.4, rgb(214, 196, 150), M.Cobblestone)
	Kit.box(pen, "BoardPost", -0.4, 0.4, 0, 2, 2.5, 3, WOOD, M.Wood, true)
	local board = Kit.box(pen, "Board", -2.5, 2.5, 1.8, 4.6, 2.55, 2.95, rgb(190, 146, 98), M.WoodPlanks, true)
	Kit.box(pen, "BoardRoof", -3, 3, 4.6, 5, 2.1, 3.4, RED, M.ClayRoofTiles)
	Kit.box(pen, "Note", -1.4, 1.4, 2.3, 4.1, 2.45, 2.55, WHITE)

	local prompt = PlayerUtil.makePrompt(board, "Side quest", quest.title, 0)
	prompt.MaxActivationDistance = 10
	PlayerUtil.onPrompt(prompt, function(player: Player)
		local data = PlayerData.get(player)
		if not data then
			return
		end
		local level = math.max(Progress.levelOf(data.craftXp), Progress.levelOf(data.streetXp))
		local text = if level >= quest.level
			then quest.teaser .. " Coming soon."
			else string.format("Come back at level %d.", quest.level)
		DialogService.ask(player, { speaker = quest.title, text = text, options = { "OK" } }, function() end)
	end)
	model.Parent = parent
	return model
end

----------------------------------------------------------------------- all of them

local BUILDERS: { [string]: (Pen, Place) -> () } = { gas = gas, plot = plot, wash = wash }

-- One roadside place as a Model, standing where its pose says.
function Roadside.make(parent: Instance, place: Place): Model
	local model = Instance.new("Model")
	model.Name = place.id
	model:SetAttribute("Kind", place.kind)
	BUILDERS[place.kind](penAt(model, place.pose), place)
	model.Parent = parent
	return model
end

local started = false

-- Builds those within 600 studs of `near` before returning, the rest one a frame, nearest first.
function Roadside.build(parent: Instance, near: Vector3): ()
	if started then
		return
	end
	started = true

	local folder = Instance.new("Folder")
	folder.Name = "Roadside"
	folder.Parent = parent

	type Job = { far: number, make: () -> () }
	local jobs: { Job } = {}
	local function job(pose: Pose, make: () -> ())
		table.insert(jobs, { far = math.sqrt((pose.x - near.X) ^ 2 + (pose.z - near.Z) ^ 2), make = make })
	end
	for _, place in RegionLots.roadside do
		job(place.pose, function()
			Roadside.make(folder, place)
		end)
	end
	for _, quest in SideQuests.list do
		job(RegionLots.quests[quest.id], function()
			Roadside.makeQuest(folder, quest.id)
		end)
	end
	table.sort(jobs, function(a: Job, b: Job): boolean
		return a.far < b.far
	end)

	local first = 1
	while first <= #jobs and jobs[first].far < NEAR do
		jobs[first].make()
		first += 1
	end
	task.spawn(function()
		for i = first, #jobs do
			task.wait()
			jobs[i].make()
		end
	end)
end

return Roadside
