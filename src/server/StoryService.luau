--!strict
-- Runs the story: who will talk to you, what the objective says, the neighbours' visits,
-- Victor's lesson, Lucky's shop and the photo job.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientService = require(script.Parent.ClientService)
local Company = require(script.Parent.Company)
local DialogService = require(script.Parent.DialogService)
local Economy = require(script.Parent.Economy)
local Growth = require(script.Parent.Growth)
local JobService = require(script.Parent.JobService)
local Npc = require(script.Parent.Npc)
local PlayerData = require(script.Parent.PlayerData)
local PlayerUtil = require(script.Parent.PlayerUtil)
local WorldBuilder = require(script.Parent.WorldBuilder)

local Clients = require(ReplicatedStorage.Shared.Clients)
local Config = require(ReplicatedStorage.Shared.Config)
local Pricing = require(ReplicatedStorage.Shared.Pricing)
local SaveTypes = require(ReplicatedStorage.Shared.SaveTypes)
local Story = require(ReplicatedStorage.Shared.Story)

local GameState = ReplicatedStorage:WaitForChild("GameState")
local JobState = ReplicatedStorage:WaitForChild("JobState")

local StoryService = {}

local state = Story.new(Config.LEADS_NEEDED)
local world: WorldBuilder.World
local refusals = 0
local casePrompts: { ProximityPrompt } = {}
local photographed: { [number]: boolean } = {}
local photoCount = 0

local NEIGHBOURS = { "dave", "tanya" }

-- An extra button in Lucky's shop, or nil if there is nothing to show this player.
export type ShopExtra = (player: Player) -> (string?, (() -> ())?)

local shopExtra: ShopExtra? = nil

function StoryService.setShopExtra(extra: ShopExtra)
	shopExtra = extra
end

-- True once the intro is over on this server.
function StoryService.isFree(): boolean
	return state.phase == "free"
end

local function doorOf(id: string): Vector3
	return world.lots[id].doorstep.Position
end

local function say(player: Player, speaker: string, text: string, button: string?, after: (() -> ())?)
	DialogService.ask(player, { speaker = speaker, text = text, options = { button or "OK" } }, function(choice)
		if choice == 1 and after then
			after()
		end
	end)
end

-- What the objective line says, and where the marker points.
local function objective(): (string, Vector3?)
	local phase = state.phase
	-- In free play everyone has their own goals, which their own screen shows.
	if phase == "free" then
		return "", nil
	end
	local casing = phase == "mission_job" and state.path == "bad" and not state.cased

	local jobClient = JobService.activeClient()
	if jobClient then
		if casing and jobClient == "victor" then
			return string.format("Take photos inside the mansion (%d/%d)", photoCount, #casePrompts), doorOf("victor")
		end
		local name = Clients.byId[jobClient].name
		if JobService.isComplete() then
			return string.format("Hand the car over at %s's door", name), doorOf(jobClient)
		end
		return string.format("Clean %s's car", name), JobService.carCentre(jobClient)
	end

	if phase == "knock" then
		return "Knock on doors and find your first client", if refusals >= 2 then doorOf("rosa") else nil
	elseif phase == "first_job" then
		return "Go back to Rosa and finish her car", doorOf("rosa")
	elseif phase == "leads" then
		return "The neighbours want a detail: try Big Dave or Tanya", doorOf("dave")
	elseif phase == "mission_talk" then
		if state.path == "good" then
			return "Visit Victor's mansion", doorOf("victor")
		end
		return "Visit Lucky's Pawn", doorOf("lucky")
	elseif phase == "mission_job" then
		if state.path == "good" then
			return "Detail Victor's supercar", doorOf("victor")
		elseif casing then
			return "Do a \"detail job\" at Victor's and take photos inside", doorOf("victor")
		end
		return "Finish a detail at Victor's", doorOf("victor")
	end
	return "Report back to Lucky", doorOf("lucky")
end

-- Veterans and beginners ---------------------------------------------------

-- Someone whose save says they have finished the intro before.
local function isVeteran(player: Player): boolean
	local data = PlayerData.get(player)
	return data ~= nil and data.introDone
end

local function beginnerPresent(): boolean
	for _, player in Players:GetPlayers() do
		local data = PlayerData.get(player)
		if data and not data.introDone then
			return true
		end
	end
	return false
end

-- May what this player does move the story on? The story belongs to the beginners;
-- veterans only move it when there is no beginner to do so.
local function drives(player: Player): boolean
	return not isVeteran(player) or not beginnerPresent()
end

-- Publishes the story and turns the photo spots on or off.
local function refresh()
	GameState:SetAttribute("Phase", state.phase)
	GameState:SetAttribute("Path", state.path)
	local text, position = objective()
	GameState:SetAttribute("Objective", text)
	GameState:SetAttribute("ObjectivePos", position)

	local canPhotograph = state.phase == "mission_job"
		and state.path == "bad"
		and not state.cased
		and JobService.activeClient() == "victor"
	for index, prompt in casePrompts do
		prompt.Enabled = canPhotograph and not photographed[index]
	end
end

-- Leaving halfway through the intro -------------------------------------------

-- The phases worth coming back to, in order. Before that there is nothing to lose.
local INTRO_ORDER: { Story.Phase } = { "leads", "mission_talk", "mission_job", "mission_return" }

-- Notes how far the story is in the save of everyone who has not finished the intro yet.
local function saveIntro()
	local reached = table.find(INTRO_ORDER, state.phase)
	if not reached then
		return
	end
	for _, player in Players:GetPlayers() do
		local data = PlayerData.get(player)
		-- Never replace a player's own progress by an earlier point in someone else's story.
		if data and not data.introDone and (table.find(INTRO_ORDER, data.intro.phase :: any) or 0) <= reached then
			data.intro = {
				phase = state.phase,
				path = state.path,
				stole = state.stole,
				cased = state.cased,
				jobDone = state.missionJobDone,
			}
		end
	end
end

local unlockWasher: () -> ()

-- A story that has not started yet picks up where the beginner left off last time.
-- With several beginners it starts at the point the least advanced of them had reached.
local function resumeIntro()
	if state.phase ~= "knock" or JobService.isActive() or PlayerData.anyLoading() then
		return
	end
	local intro: SaveTypes.IntroData? = nil
	local lowest = math.huge
	for _, player in Players:GetPlayers() do
		local data = PlayerData.get(player)
		if data and not data.introDone then
			local reached = table.find(INTRO_ORDER, data.intro.phase :: any)
			if not reached or (data.intro.path ~= "good" and data.intro.path ~= "bad") then
				return -- somebody here is new: tell the whole story
			end
			if reached < lowest then
				lowest = reached
				intro = data.intro
			end
		end
	end
	if not intro then
		return
	end
	state.phase = INTRO_ORDER[lowest]
	state.path = if intro.path == "bad" then "bad" else "good"
	state.stole = intro.stole
	state.cased = intro.cased
	state.missionJobDone = intro.jobDone
	state.leadJobs = if state.phase == "leads" then 0 else state.leadsNeeded
	-- The washer came with accepting the mission.
	if state.phase == "mission_job" or state.phase == "mission_return" then
		unlockWasher()
	end
	print(string.format("[Story] picked up at %s (%s)", state.phase, state.path))
	refresh()
end

-- A neighbour walks over to Rosa's yard, says a few words and walks home.
local function visit(id: string, offset: number)
	local npc = ClientService.npcOf(id)
	if not npc or JobService.activeClient() == id then
		return
	end
	-- If a job starts for this neighbour, the rest of the visit is dropped.
	local epoch = ClientService.epoch(id)
	if epoch ~= 0 then
		return -- already had a job: don't interrupt what they are doing
	end
	local home = world.lots[id]
	local rosa = world.lots.rosa
	local lines = Clients.byId[id].lines[if state.path == "bad" then "visitBad" else "visitGood"]
	local spot = rosa.cframe:PointToWorldSpace(Vector3.new(-4 + offset, 0, 7)) -- just outside her door

	WorldBuilder.setDoorOpen(home, true)
	local path = WorldBuilder.route(home.frontYard, spot)
	table.insert(path, 1, home.frontYard)
	npc:walk(path, 10, function()
		if ClientService.epoch(id) ~= epoch then
			return
		end
		ClientService.closeUp(id)
		npc:face(rosa.doorstep.Position)
		npc:say(lines[1], 7)
		DialogService.notifyAll(Clients.byId[id].name .. ": " .. lines[1], "info")
		task.delay(7, function()
			if ClientService.epoch(id) ~= epoch then
				return
			end
			WorldBuilder.setDoorOpen(home, true)
			local back = WorldBuilder.route(spot, home.frontYard)
			table.insert(back, home.doorInside)
			npc:walk(back, 10, function()
				if ClientService.epoch(id) == epoch then
					npc:face(home.frontYard)
					ClientService.closeUp(id)
				end
			end)
		end)
	end)
end

-- Remembers in a player's save that they have finished the intro.
local function markIntroDone()
	for _, player in Players:GetPlayers() do
		local data = PlayerData.get(player)
		if data and not data.introDone then
			data.introDone = true
			data.path = if state.path == "bad" then "bad" else "good"
			PlayerData.changed(player)
			PlayerData.save(player)
		end
	end
end

local function apply(event: Story.Event)
	local before = state.phase
	if not Story.apply(state, event) then
		return
	end
	saveIntro()
	if state.phase ~= before then
		print(string.format("[Story] %s (%s)", state.phase, state.path))
		if state.phase == "free" then
			markIntroDone()
		elseif state.phase == "leads" then
			task.delay(8, function()
				for index, id in NEIGHBOURS do
					visit(id, index * 4 - 6)
				end
			end)
		end
	end
	refresh()
end

function unlockWasher()
	Company.unlockPricing()
	Company.grantWasher()
	Company.refreshKit()
end

-- A veteran brings their washer and pricing with them. With no beginner about and nothing
-- started yet, the server also skips the intro; otherwise the story carries on as it was.
local function welcomeVeterans()
	resumeIntro()
	if state.phase == "free" or JobService.isActive() then
		return
	end
	local veteran: SaveTypes.SaveData? = nil
	for _, player in Players:GetPlayers() do
		if isVeteran(player) then
			veteran = PlayerData.get(player)
			break
		end
	end
	if not veteran then
		return
	end
	-- Someone whose save is still loading may turn out to be a beginner, so wait for them.
	if state.phase == "knock" and not beginnerPresent() and not PlayerData.anyLoading() then
		state.phase = "free"
		state.path = if veteran.path == "bad" then "bad" else "good"
		state.leadJobs = state.leadsNeeded
		state.cased = true
		state.missionJobDone = true
		unlockWasher()
		print(string.format("[Story] intro skipped (%s)", state.path))
		refresh()
	elseif not Company.hasWasher() or not Company.pricingUnlocked() then
		unlockWasher()
		DialogService.notifyAll("A seasoned detailer joined: pressure washer and pricing unlocked!", "good")
		refresh()
	end
end

-- Hooks for ClientService ----------------------------------------------------

local function availability(clientId: string, player: Player): ClientService.Availability
	local phase = state.phase
	-- The other cities are not part of the intro.
	if Clients.byId[clientId].city ~= "rustwood" or isVeteran(player) then
		return "open"
	end
	if clientId == "victor" then
		if phase == "mission_job" or phase == "mission_return" or phase == "free" then
			return "open"
		end
		return "early"
	end
	if clientId == "rosa" then
		return "open"
	end
	return if phase == "knock" or phase == "first_job" then "early" else "open"
end

-- Victor's three-part lesson (good path).
local function lesson(player: Player, part: number)
	local data = Clients.byId.victor
	local last = part >= #data.lines.lesson
	local button = if not last then "Next" elseif Company.hasWasher() then "Thanks" else "Take the washer"
	say(player, data.name, data.lines.lesson[part], button, function()
		if not PlayerUtil.isNear(player, doorOf("victor"), Config.HANDOVER_DISTANCE) then
			return
		end
		if state.phase ~= "mission_talk" or state.path ~= "good" then
			return
		end
		if not last then
			lesson(player, part + 1)
			return
		end
		if JobService.isActive() then
			DialogService.notify(player, "Finish your current job first.", "bad")
			return
		end
		if not Company.hasWasher() then
			unlockWasher()
			DialogService.notifyAll("Pressure washer unlocked! You now name your own price.", "good")
		end
		apply("mission_accepted")
	end)
end

local function intercept(clientId: string, player: Player): boolean
	if clientId == "victor" and state.phase == "mission_talk" and state.path == "good" and drives(player) then
		lesson(player, 1)
		return true
	end
	return false
end

local function onAccepted(clientId: string, player: Player)
	if clientId == "rosa" and drives(player) then
		apply("first_accepted")
	end
	refresh()
end

local function onFinished(clientId: string, players: { Player }, starter: Player)
	-- It counts if someone who drives the story agreed the job or helped with it.
	local counts = starter.Parent == Players and drives(starter)
	for _, player in players do
		counts = counts or drives(player)
	end
	if counts then
		if clientId == "rosa" and state.phase == "first_job" then
			apply("first_finished")
		elseif table.find(NEIGHBOURS, clientId) then
			apply("lead_finished")
		elseif clientId == "victor" then
			apply("mission_job_finished")
		end
	end
	refresh()
end

local function onCaught(clientId: string, blamed: boolean, culprit: Player?)
	-- Leaving the car alone loses the job, but it does not make you a thief.
	if clientId == "rosa" and blamed and culprit and drives(culprit) then
		apply("first_caught")
	end
	refresh()
end

local function onStole(_clientId: string, player: Player)
	if drives(player) then
		apply("stole")
	end
end

-- Lucky's shop -------------------------------------------------------------

local function atLucky(player: Player): boolean
	return PlayerUtil.isNear(player, doorOf("lucky"), Config.HANDOVER_DISTANCE)
end

-- Lucky hands over the mission once the washer question is settled.
local function startHeist(player: Player)
	local lucky = Clients.byId.lucky
	apply("mission_accepted")
	say(player, lucky.name, lucky.lines.pricing[1], "Next", function()
		say(player, lucky.name, lucky.lines.mission[1])
	end)
end

local function offerWasher(player: Player)
	local lucky = Clients.byId.lucky
	-- A veteran already brought one: nothing to sell.
	if Company.hasWasher() then
		if state.phase == "mission_talk" and state.path == "bad" then
			startHeist(player)
		end
		return
	end
	DialogService.ask(player, {
		speaker = lucky.name,
		text = lucky.lines.washer[1],
		options = { string.format("Buy it ($%d)", Config.WASHER_PRICE), "Not yet" },
	}, function(choice)
		if choice ~= 1 or not atLucky(player) then
			return
		end
		if state.phase ~= "mission_talk" or state.path ~= "bad" then
			return
		end
		if JobService.isActive() then
			DialogService.notify(player, "Finish your current job first.", "bad")
			return
		end
		if not Economy.spend(player, Config.WASHER_PRICE) then
			say(player, lucky.name, "Come back with the money. A few more car jobs should do it.")
			return
		end
		unlockWasher()
		DialogService.notifyAll("Pressure washer unlocked! You now name your own price.", "good")
		startHeist(player)
	end)
end

local function reportBack(player: Player)
	-- apply only succeeds once, so the pay-off can't be collected twice.
	if state.phase ~= "mission_return" or not drives(player) then
		return
	end
	apply("mission_reported")
	local players = Players:GetPlayers()
	local share = Pricing.split(Config.HEIST_PAY, #players)
	for _, payee in players do
		if Economy.addCash(payee, share) then
			DialogService.notify(payee, string.format("Your cut: $%d", share), "good")
		end
	end
	local lucky = Clients.byId.lucky
	say(player, lucky.name, lucky.lines.report[1])
end

local function shop(player: Player)
	local lucky = Clients.byId.lucky
	local options: { string } = {}
	local actions: { () -> () } = {}

	local function add(label: string, action: () -> ())
		table.insert(options, label)
		table.insert(actions, action)
	end

	local value = Growth.lootValue(player)
	if value > 0 then
		add(string.format("Sell loot ($%d)", value), function()
			ClientService.sellLoot(player)
		end)
	end
	if state.phase == "mission_talk" and state.path == "bad" and drives(player) then
		add("Hear him out", function()
			local pitch = lucky.lines[if state.stole then "recognise" else "recogniseAlt"][1]
			say(player, lucky.name, pitch, "Go on", function()
				if atLucky(player) then
					offerWasher(player)
				end
			end)
		end)
	elseif state.phase == "mission_return" and drives(player) then
		add("Report back", function()
			reportBack(player)
		end)
	end
	if shopExtra then
		local label, action = shopExtra(player)
		if label and action then
			add(label, action)
		end
	end
	-- A dialog holds three buttons; walking away closes it too.
	if #options < 3 then
		add("Leave", function() end)
	end

	DialogService.ask(player, { speaker = lucky.name, text = lucky.lines.idle[1], options = options }, function(choice)
		local action = actions[choice]
		if action and atLucky(player) then
			action()
		end
	end)
end

-- Setup --------------------------------------------------------------------

-- The refusers and Lucky; ClientService looks after the clients.
local function setupDoor(data: Clients.Lot, record: WorldBuilder.Lot)
	if data.kind == "refuser" then
		local used = 0
		PlayerUtil.onPrompt(PlayerUtil.makePrompt(record.doorstep, "Knock", data.name, 0), function(player)
			used += 1
			refusals += 1
			say(player, data.name, data.lines.refuse[(used - 1) % #data.lines.refuse + 1])
			refresh()
		end)
	elseif data.kind == "pawn" then
		-- Lucky stands behind his counter.
		local npc = Npc.new(data.name, record.doorInside, {
			shirt = Color3.fromRGB(120, 40, 60),
			hair = Color3.fromRGB(25, 25, 30),
		})
		npc:face(record.frontYard)
		PlayerUtil.onPrompt(PlayerUtil.makePrompt(record.doorstep, "Talk", "Lucky's Pawn", 0), shop)
	end
end

-- The three things to photograph in Victor's mansion.
local function setupPhotos()
	local spots = world.lots.victor.caseSpots or {}
	for index, part in spots do
		local prompt = PlayerUtil.makePrompt(part, "Take a photo", "", 1)
		prompt.Enabled = false
		table.insert(casePrompts, prompt)
		PlayerUtil.onPrompt(prompt, function(player)
			if photographed[index] or JobService.activeClient() ~= "victor" then
				return
			end
			if state.phase ~= "mission_job" or state.path ~= "bad" or state.cased or not drives(player) then
				return
			end
			-- The button also reaches through the walls, so being close is not enough.
			local root = PlayerUtil.aliveRoot(player)
			if not root or not world.lots.victor.isInside(root.Position) then
				DialogService.notify(player, "You have to go inside for a good photo.", "info")
				return
			end
			photographed[index] = true
			photoCount += 1
			DialogService.notify(player, string.format("Photo %d of %d", photoCount, #casePrompts), "info")
			if photoCount >= #casePrompts then
				apply("mission_cased")
			end
			refresh()
		end)
	end
end

function StoryService.start(newWorld: WorldBuilder.World)
	world = newWorld
	WorldBuilder.onCityReady(function(cityId)
		for _, data in Clients.lots do
			if data.city == cityId then
				setupDoor(data, world.lots[data.id])
			end
		end
	end)
	setupPhotos()
	ClientService.start(world, {
		availability = availability,
		intercept = intercept,
		onAccepted = onAccepted,
		onFinished = onFinished,
		onCaught = onCaught,
		onStole = onStole,
	})
	PlayerData.onLoaded(welcomeVeterans)
	-- Also once a job ends, or the last beginner leaves.
	JobState:GetAttributeChangedSignal("Active"):Connect(function()
		task.defer(welcomeVeterans)
	end)
	Players.PlayerRemoving:Connect(function()
		task.defer(welcomeVeterans)
	end)
	-- The objective follows the job's progress.
	for _, name in { "Active", "Stage" } do
		JobState:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()
end

return StoryService
