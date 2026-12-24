--!strict
-- The mission givers: who offers what, counting each player's progress and handing out rewards.
-- The rules are in shared/MissionLog and the words in shared/Missions.
-- Every player has their own missions, at most one honest and one shady at a time.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientService = require(script.Parent.ClientService)
local DialogService = require(script.Parent.DialogService)
local Growth = require(script.Parent.Growth)
local JobService = require(script.Parent.JobService)
local Npc = require(script.Parent.Npc)
local PlayerData = require(script.Parent.PlayerData)
local PlayerUtil = require(script.Parent.PlayerUtil)
local StoryService = require(script.Parent.StoryService)
local WorldBuilder = require(script.Parent.WorldBuilder)

local Cities = require(ReplicatedStorage.Shared.Cities)
local Clients = require(ReplicatedStorage.Shared.Clients)
local Config = require(ReplicatedStorage.Shared.Config)
local MissionLog = require(ReplicatedStorage.Shared.MissionLog)
local Missions = require(ReplicatedStorage.Shared.Missions)
local RegionLots = require(ReplicatedStorage.Shared.RegionLots)
local SaveTypes = require(ReplicatedStorage.Shared.SaveTypes)

local GameState = ReplicatedStorage:WaitForChild("GameState")
local JobState = ReplicatedStorage:WaitForChild("JobState")

type SaveData = SaveTypes.SaveData
type Mission = MissionLog.Mission
type Track = MissionLog.Track

-- One person who hands out one kind of mission in one city.
type Giver = {
	name: string,
	city: string,
	track: Track,
	idle: string,
	position: () -> Vector3,
}

local MissionService = {}

local world: WorldBuilder.World
local errandPrompt: ProximityPrompt? = nil
local rosa: Giver
local lucky: Giver
local started = false

local function giverName(mission: Mission): string
	local city = Cities.byId[mission.city]
	local giver = if city then (if mission.track == "craft" then city.honest else city.shady) else nil
	if giver then
		return giver.name
	end
	return if mission.track == "craft" then "Rosa" else "Lucky"
end

-- This player's running mission of one kind, if any.
local function activeOn(data: SaveData, track: Track): Mission?
	for id in data.missions.active do
		local mission = Missions.byId[id]
		if mission and mission.track == track then
			return mission
		end
	end
	return nil
end

local function progressText(data: SaveData, mission: Mission): string
	local progress = data.missions.progress[mission.id] or 0
	local money = if mission.goal.kind == "fence" then "$" else ""
	return string.format("%s%d / %s%d", money, progress, money, mission.goal.count)
end

local function complete(data: SaveData, mission: Mission): boolean
	return MissionLog.isComplete(mission, data.missions.progress[mission.id] or 0)
end

-- Progress --------------------------------------------------------------------

local function record(player: Player, event: MissionLog.Event, onlyTrack: Track?)
	local data = PlayerData.get(player)
	if not data then
		return
	end
	local changed = false
	for id in data.missions.active do
		local mission = Missions.byId[id]
		if mission and not data.missions.done[id] and (onlyTrack == nil or mission.track == onlyTrack) then
			local old = data.missions.progress[id] or 0
			local new = MissionLog.record(mission, old, event)
			if new ~= old then
				changed = true
				data.missions.progress[id] = new
				local count = mission.goal.count
				if MissionLog.isComplete(mission, new) then
					DialogService.notify(
						player,
						string.format("%s: done! See %s for your reward.", mission.title, giverName(mission)),
						"good"
					)
				elseif count <= 5 or math.floor(new * 4 / count) > math.floor(old * 4 / count) then
					DialogService.notify(player, mission.title .. ": " .. progressText(data, mission), "info")
				end
			end
		end
	end
	if changed then
		PlayerData.changed(player)
	end
end

local function onJobFinished(clientId: string, players: { Player }, stars: number, stole: { [Player]: boolean })
	local city = Clients.byId[clientId].city
	for _, player in players do
		record(player, { kind = "job", city = city, stars = stars, stole = stole[player] == true })
	end
	-- A thief who did none of the cleaning still pulled off their side of the plan.
	for thief in stole do
		if not table.find(players, thief) then
			record(thief, { kind = "job", city = city, stars = stars, stole = true }, "street")
		end
	end
end

-- Talking ---------------------------------------------------------------------

local function near(player: Player, giver: Giver): boolean
	return PlayerUtil.isNear(player, giver.position(), Config.HANDOVER_DISTANCE)
end

local function claim(player: Player, giver: Giver, mission: Mission)
	local data = PlayerData.get(player)
	local id = mission.id
	if not data or not data.missions.active[id] or data.missions.done[id] or not complete(data, mission) then
		return
	end
	-- Marked as done before paying, so it can only be paid once.
	data.missions.done[id] = true
	data.missions.active[id] = nil
	data.missions.progress[id] = nil
	local reward = mission.reward
	Growth.grantReward(player, {
		cash = reward.cash,
		xp = reward.xp,
		boxes = reward.boxes,
		rareBoxes = reward.rareBoxes,
		skin = reward.skin,
	}, mission.track)
	PlayerData.changed(player)
	PlayerData.save(player)
	DialogService.ask(player, {
		speaker = giver.name,
		text = string.format("%s (+$%d, +%d XP)", mission.outro, mission.reward.cash, mission.reward.xp),
		options = { "Nice!" },
	}, function() end)
end

local function accept(player: Player, giver: Giver, mission: Mission)
	local data = PlayerData.get(player)
	if not data or not near(player, giver) then
		return
	end
	local offered = MissionLog.available(Missions.list, data.missions.done, data.missions.active, giver.city, giver.track)
	if
		offered ~= mission
		or activeOn(data, giver.track)
		or Growth.levelOf(player, giver.track) < mission.level
	then
		return
	end
	data.missions.active[mission.id] = true
	data.missions.progress[mission.id] = 0
	PlayerData.changed(player)
	DialogService.notify(player, "New mission: " .. mission.title, "info")
end

-- What this giver has to say to this player, with up to three buttons.
local function talk(player: Player, giver: Giver)
	local data = PlayerData.get(player)
	if not data then
		return
	end
	local text = giver.idle
	local options: { string } = {}
	local actions: { () -> () } = {}

	local active = activeOn(data, giver.track)
	if active and active.city == giver.city then
		if complete(data, active) then
			claim(player, giver, active)
			return
		end
		text = string.format("%s (%s)", active.waiting, progressText(data, active))
	elseif active then
		local city = Cities.byId[active.city]
		text = string.format("Finish \"%s\" in %s first.", active.title, if city then city.name else active.city)
	else
		local nextMission =
			MissionLog.available(Missions.list, data.missions.done, data.missions.active, giver.city, giver.track)
		if nextMission and Growth.levelOf(player, giver.track) < nextMission.level then
			text = string.format(
				"Come back at %s level %d. I have something for you then.",
				if giver.track == "craft" then "Craft" else "Street",
				nextMission.level
			)
		elseif nextMission then
			local offered: Mission = nextMission
			text = offered.intro
			table.insert(options, "I'm in")
			table.insert(actions, function()
				accept(player, giver, offered)
			end)
		end
	end

	-- Lucky's shop has its own sell button; the other shady givers get one here.
	local value = if giver.track == "street" and giver.city ~= "rustwood" then Growth.lootValue(player) else 0
	if value > 0 then
		table.insert(options, string.format("Sell loot ($%d)", value))
		table.insert(actions, function()
			ClientService.sellLoot(player)
		end)
	end
	table.insert(options, if #options == 0 then "OK" else "Not now")

	DialogService.ask(player, { speaker = giver.name, text = text, options = options }, function(choice)
		local action = actions[choice]
		if action and near(player, giver) then
			action()
		end
	end)
end

-- Rustwood ----------------------------------------------------------------------

-- Rustwood's missions only start once the intro is behind you.
local function settledIn(data: SaveData): boolean
	return data.introDone or StoryService.isFree()
end

local function shopExtra(player: Player): (string?, (() -> ())?)
	local data = PlayerData.get(player)
	if not data or not settledIn(data) then
		return nil, nil
	end
	local active = activeOn(data, "street")
	local label = "Lucky's job"
	if active then
		if active.city ~= "rustwood" then
			return nil, nil
		elseif complete(data, active) then
			label = "Claim reward"
		end
	elseif
		not MissionLog.available(Missions.list, data.missions.done, data.missions.active, "rustwood", "street")
	then
		return nil, nil
	end
	return label, function()
		talk(player, lucky)
	end
end

-- Rosa's second button, for her errands. Hidden until somebody can use it.
local function updateErrandPrompt()
	local prompt = errandPrompt
	if not prompt then
		return
	end
	local anyone = StoryService.isFree()
	for _, player in Players:GetPlayers() do
		local data = PlayerData.get(player)
		anyone = anyone or (data ~= nil and data.introDone)
	end
	prompt.Enabled = anyone and JobService.activeClient() ~= "rosa"
end

-- Setup -----------------------------------------------------------------------

local function addCityGiver(city: Cities.City, data: Cities.Giver, side: "honest" | "shady")
	local track: Track = if side == "honest" then "craft" else "street"
	local pose = RegionLots.giver(city.id, side)
	if not pose then
		return
	end
	local frame = WorldBuilder.frameOf(pose)
	local npc = Npc.new(data.name, frame.Position, data.look)
	npc.model.Name = string.format("Giver_%s_%s", city.id, track)
	npc:face(frame:PointToWorldSpace(Vector3.new(0, 0, -10))) -- the street
	local giver: Giver = {
		name = data.name,
		city = city.id,
		track = track,
		idle = data.idle,
		position = function()
			return npc.root.Position
		end,
	}
	PlayerUtil.onPrompt(PlayerUtil.makePrompt(npc.root, "Talk", data.name, 0), function(player)
		if PlayerUtil.cityOf(player) ~= city.id then
			return -- only just walked in; Travel notices within a second
		end
		talk(player, giver)
	end)
end

function MissionService.start(newWorld: WorldBuilder.World)
	if started then
		return
	end
	started = true
	world = newWorld

	WorldBuilder.onCityReady(function(cityId)
		local city = Cities.byId[cityId]
		if city.honest then
			addCityGiver(city, city.honest, "honest")
		end
		if city.shady then
			addCityGiver(city, city.shady, "shady")
		end
	end)

	local rosaDoor = world.lots.rosa.doorstep
	rosa = {
		name = "Rosa",
		city = "rustwood",
		track = "craft",
		idle = "No errands today, dear. Go and make something shine.",
		position = function()
			return rosaDoor.Position
		end,
	}
	lucky = {
		name = "Lucky",
		city = "rustwood",
		track = "street",
		idle = "Nothing on the books today, kid.",
		position = function()
			return world.lots.lucky.doorstep.Position
		end,
	}

	local prompt = PlayerUtil.makePrompt(rosaDoor, "Errands", "Rosa", 0)
	prompt.Name = "ErrandPrompt"
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.UIOffset = Vector2.new(0, 80)
	prompt.Enabled = false
	errandPrompt = prompt
	PlayerUtil.onPrompt(prompt, function(player)
		local data = PlayerData.get(player)
		if data and settledIn(data) then
			talk(player, rosa)
		elseif data then
			DialogService.notify(player, "Rosa has errands for you once you've settled in.", "info")
		end
	end)

	StoryService.setShopExtra(shopExtra)
	ClientService.onJobFinished(onJobFinished)
	ClientService.onStolen(function(clientId, player)
		record(player, { kind = "steal", city = Clients.byId[clientId].city })
	end)
	ClientService.onSold(function(player, value)
		local city = player:GetAttribute("City")
		record(player, { kind = "fence", city = if type(city) == "string" then city else "rustwood", value = value })
	end)

	GameState:GetAttributeChangedSignal("Phase"):Connect(updateErrandPrompt)
	JobState:GetAttributeChangedSignal("Active"):Connect(updateErrandPrompt)
	Players.PlayerRemoving:Connect(function()
		task.defer(updateErrandPrompt)
	end)
	PlayerData.onLoaded(function(player, data)
		-- Forget running missions that no longer exist in the game.
		for id in data.missions.active do
			if not Missions.byId[id] or data.missions.done[id] then
				data.missions.active[id] = nil
				data.missions.progress[id] = nil
				PlayerData.changed(player)
			end
		end
		updateErrandPrompt()
	end)
	updateErrandPrompt()
end

return MissionService
