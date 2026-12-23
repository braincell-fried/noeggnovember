--!strict
-- Runs the story: who will talk to you, what the objective says, the neighbours' visits,
-- Victor's lesson, Lucky's shop and the photo job.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientService = require(script.Parent.ClientService)
local Company = require(script.Parent.Company)
local DialogService = require(script.Parent.DialogService)
local Economy = require(script.Parent.Economy)
local JobService = require(script.Parent.JobService)
local Npc = require(script.Parent.Npc)
local PlayerUtil = require(script.Parent.PlayerUtil)
local WorldBuilder = require(script.Parent.WorldBuilder)

local Clients = require(ReplicatedStorage.Shared.Clients)
local Config = require(ReplicatedStorage.Shared.Config)
local Pricing = require(ReplicatedStorage.Shared.Pricing)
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
	elseif phase == "mission_return" then
		return "Report back to Lucky", doorOf("lucky")
	end
	return string.format("Save $%d for a van", Config.VAN_PRICE), nil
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
	local spot = rosa.frontYard + Vector3.new(offset, 0, -2)

	WorldBuilder.setDoorOpen(home, true)
	npc:walk({ home.frontYard, spot }, 10, function()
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
			npc:walk({ home.frontYard, home.doorInside }, 10, function()
				if ClientService.epoch(id) == epoch then
					npc:face(home.frontYard)
					ClientService.closeUp(id)
				end
			end)
		end)
	end)
end

local function apply(event: Story.Event)
	local before = state.phase
	if not Story.apply(state, event) then
		return
	end
	if state.phase ~= before then
		print(string.format("[Story] %s (%s)", state.phase, state.path))
		if state.phase == "leads" then
			task.delay(8, function()
				for index, id in NEIGHBOURS do
					visit(id, index * 4 - 6)
				end
			end)
		end
	end
	refresh()
end

-- Hooks for ClientService ----------------------------------------------------

local function availability(clientId: string): ClientService.Availability
	local phase = state.phase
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
	say(player, data.name, data.lines.lesson[part], if last then "Take the washer" else "Next", function()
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
		Company.unlockPricing()
		Company.grantWasher()
		JobService.setKit("washer")
		DialogService.notifyAll("Pressure washer unlocked! You now name your own price.", "good")
		apply("mission_accepted")
	end)
end

local function intercept(clientId: string, player: Player): boolean
	if clientId == "victor" and state.phase == "mission_talk" and state.path == "good" then
		lesson(player, 1)
		return true
	end
	return false
end

local function onAccepted(clientId: string, _player: Player)
	if clientId == "rosa" then
		apply("first_accepted")
	end
	refresh()
end

local function onFinished(clientId: string, _player: Player)
	if clientId == "rosa" and state.phase == "first_job" then
		apply("first_finished")
	elseif table.find(NEIGHBOURS, clientId) then
		apply("lead_finished")
	elseif clientId == "victor" then
		apply("mission_job_finished")
	end
	refresh()
end

local function onCaught(clientId: string, blamed: boolean)
	-- Leaving the car alone loses the job, but it does not make you a thief.
	if clientId == "rosa" and blamed then
		apply("first_caught")
	end
	refresh()
end

local function onStole(_clientId: string, _player: Player)
	apply("stole")
end

-- Lucky's shop -------------------------------------------------------------

local function atLucky(player: Player): boolean
	return PlayerUtil.isNear(player, doorOf("lucky"), Config.HANDOVER_DISTANCE)
end

local function offerWasher(player: Player)
	local lucky = Clients.byId.lucky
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
		Company.unlockPricing()
		Company.grantWasher()
		JobService.setKit("washer")
		DialogService.notifyAll("Pressure washer unlocked! You now name your own price.", "good")
		apply("mission_accepted")
		say(player, lucky.name, lucky.lines.pricing[1], "Next", function()
			say(player, lucky.name, lucky.lines.mission[1])
		end)
	end)
end

local function reportBack(player: Player)
	-- apply only succeeds once, so the pay-off can't be collected twice.
	if state.phase ~= "mission_return" then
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

	local value = ClientService.stashValue(player)
	if value > 0 then
		add(string.format("Sell loot ($%d)", value), function()
			local paid = ClientService.takeLoot(player)
			if paid > 0 and Economy.addCash(player, paid) then
				DialogService.notify(player, string.format("Lucky paid you $%d.", paid), "good")
			end
		end)
	end
	if state.phase == "mission_talk" and state.path == "bad" then
		add("Hear him out", function()
			local pitch = lucky.lines[if state.stole then "recognise" else "recogniseAlt"][1]
			say(player, lucky.name, pitch, "Go on", function()
				if atLucky(player) then
					offerWasher(player)
				end
			end)
		end)
	elseif state.phase == "mission_return" then
		add("Report back", function()
			reportBack(player)
		end)
	end
	add("Leave", function() end)

	DialogService.ask(player, { speaker = lucky.name, text = lucky.lines.idle[1], options = options }, function(choice)
		local action = actions[choice]
		if action and atLucky(player) then
			action()
		end
	end)
end

-- Setup --------------------------------------------------------------------

local function setupDoors()
	for _, data in Clients.lots do
		local record = world.lots[data.id]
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

	local spots = world.lots.victor.caseSpots or {}
	for index, part in spots do
		local prompt = PlayerUtil.makePrompt(part, "Take a photo", "", 1)
		prompt.Enabled = false
		table.insert(casePrompts, prompt)
		PlayerUtil.onPrompt(prompt, function(player)
			if photographed[index] or JobService.activeClient() ~= "victor" then
				return
			end
			if state.phase ~= "mission_job" or state.path ~= "bad" or state.cased then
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
	setupDoors()
	ClientService.start(world, {
		availability = availability,
		intercept = intercept,
		onAccepted = onAccepted,
		onFinished = onFinished,
		onCaught = onCaught,
		onStole = onStole,
	})
	-- The objective follows the job's progress.
	for _, name in { "Active", "Stage" } do
		JobState:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()
end

return StoryService
