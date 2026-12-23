--!strict
-- Getting between the cities: the parked vans, the "Travel" prompts and menu button, and
-- making sure you come back to life in the city you are in. Only your own character moves.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actions = require(script.Parent.Actions)
local ClientService = require(script.Parent.ClientService)
local DialogService = require(script.Parent.DialogService)
local Growth = require(script.Parent.Growth)
local JobService = require(script.Parent.JobService)
local PlayerData = require(script.Parent.PlayerData)
local PlayerUtil = require(script.Parent.PlayerUtil)
local VanBuilder = require(script.Parent.VanBuilder)
local WorldBuilder = require(script.Parent.WorldBuilder)

local Cities = require(ReplicatedStorage.Shared.Cities)
local Progress = require(ReplicatedStorage.Shared.Progress)
local Skins = require(ReplicatedStorage.Shared.Skins)

local HOME = "rustwood"
local COOLDOWN = 3 -- seconds between two trips by one player
local STREAM_TIMEOUT = 5
local SPAWN_GRACE = 6 -- nobody can walk to another city this soon after coming to life
-- Cities are 700 studs apart; closer than this counts as being in that city.
local CITY_REACH = 350

local Travel = {}

local world: WorldBuilder.World
local spawns: { [string]: SpawnLocation } = {}
local vans: { [string]: Model } = {}
local vanSignature = ""
local travelling: { [Player]: boolean } = {}
local lastTrip: { [Player]: number } = {}
local lastSpawn: { [Player]: number } = {}
local connections: { [Player]: RBXScriptConnection } = {}
local started = false

local function cityOf(player: Player): string
	local id = PlayerUtil.cityOf(player)
	return if world.cities[id] then id else HOME
end

-- The vans -------------------------------------------------------------------

-- Who has the best van on this server, or nil if nobody has one.
local function bestOwner(leaving: Player?): Player?
	local best: Player? = nil
	local tier = 0
	for _, player in Players:GetPlayers() do
		if player ~= leaving then
			local data = PlayerData.get(player)
			if data and data.van > tier then
				best, tier = player, data.van
			end
		end
	end
	return best
end

local function refreshVans(leaving: Player?)
	local owner = bestOwner(leaving)
	local data = owner and PlayerData.get(owner)
	local signature = if data
		then table.concat({ tostring(data.van), data.skins.van, data.skins.sign, data.skins.slogan }, "|")
		else ""
	if signature == vanSignature then
		return
	end
	vanSignature = signature
	for _, van in vans do
		van:Destroy()
	end
	table.clear(vans)
	if not data then
		return
	end
	for id, city in world.cities do
		vans[id] = VanBuilder.build(city.folder, city.vanSpot, {
			tier = data.van,
			skin = Skins.byId[data.skins.van],
			sign = Skins.byId[data.skins.sign],
			slogan = Skins.byId[data.skins.slogan],
		})
	end
end

-- Travelling -----------------------------------------------------------------

-- What the van stop says when a city needs a van you do not have: the van and the level it needs.
local function vanHint(city: Cities.City): string
	local needed = Progress.vanLevel(city.vanTier)
	if needed <= 1 then
		return string.format("You need van %d: buy it under PHONE > Upgrades.", city.vanTier)
	end
	return string.format("You need van %d: buy it under PHONE > Upgrades, at Craft or Street level %d.", city.vanTier, needed)
end

-- You may drive there with your own van, or ride in a teammate's.
local function hasRide(player: Player, city: Cities.City): boolean
	if city.vanTier <= 0 then
		return true
	end
	for _, other in Players:GetPlayers() do
		local data = PlayerData.get(other)
		if data and data.van >= city.vanTier then
			return true
		end
	end
	return false
end

-- Why this player cannot leave right now, or nil if they can.
local function refusal(player: Player, city: Cities.City): string?
	if player:GetAttribute("Carrying") ~= nil then
		return "Put that down before you drive anywhere."
	elseif JobService.isContributor(player) then
		return "Finish the job you are working on first."
	elseif not hasRide(player, city) then
		return vanHint(city)
	end
	return nil
end

local function moveTo(player: Player, cityId: string)
	local record = world.cities[cityId]
	local character = player.Character
	if record and character then
		character:PivotTo(CFrame.new(record.arrival + Vector3.new(0, 3, 0)))
	end
end

-- From now on this player belongs to, and comes back to life in, this city.
local function settle(player: Player, cityId: string)
	ClientService.prepareCity(cityId)
	player:SetAttribute("City", cityId)
	player.RespawnLocation = spawns[cityId]
end

function Travel.go(player: Player, cityId: unknown)
	if type(cityId) ~= "string" then
		return
	end
	local city = Cities.byId[cityId]
	local record = if city then world.cities[city.id] else nil
	if not city or not record or cityId == cityOf(player) or travelling[player] then
		return
	end
	if not PlayerUtil.aliveRoot(player) or os.clock() - (lastTrip[player] or -COOLDOWN) < COOLDOWN then
		return
	end
	local reason = refusal(player, city)
	if reason then
		DialogService.notify(player, reason, "bad")
		return
	end

	travelling[player] = true
	ClientService.prepareCity(city.id)
	-- Ask for the far city to be sent to their device before they arrive there.
	pcall(function()
		player:RequestStreamAroundAsync(record.arrival, STREAM_TIMEOUT)
	end)
	travelling[player] = nil

	-- That took a moment, so check everything again.
	if player.Parent ~= Players or not PlayerUtil.aliveRoot(player) or refusal(player, city) then
		return
	end
	lastTrip[player] = os.clock()
	DialogService.close(player)
	settle(player, city.id)
	moveTo(player, city.id)
	DialogService.notify(player, "Welcome to " .. city.name .. "!", "info")
end

-- The cities are far apart, but the baseplate lets you walk between some of them. With a van
-- that is fine and you simply arrive; without one you are brought back.
local function checkBorder(player: Player)
	local root = PlayerUtil.aliveRoot(player)
	if not root or travelling[player] or os.clock() - (lastTrip[player] or -COOLDOWN) < COOLDOWN then
		return
	end
	local here = cityOf(player)
	for _, city in Cities.list do
		if city.id ~= here and math.abs(root.Position.Z - city.origin.Z) < CITY_REACH then
			lastTrip[player] = os.clock()
			if os.clock() - (lastSpawn[player] or -SPAWN_GRACE) < SPAWN_GRACE then
				moveTo(player, here) -- not a walk: they came to life in the wrong city
			elseif hasRide(player, city) then
				settle(player, city.id)
			else
				moveTo(player, here)
				DialogService.notify(player, string.format("%s is a long way. %s", city.name, vanHint(city)), "bad")
			end
			return
		end
	end
end

-- The prompt at the van offers the other three cities.
local function ask(player: Player)
	local options: { string } = {}
	local ids: { string } = {}
	for _, city in Cities.list do
		if city.id ~= cityOf(player) then
			local label = city.name
			if not hasRide(player, city) then
				label = string.format("%s (van %d)", city.name, city.vanTier)
			end
			table.insert(options, label)
			table.insert(ids, city.id)
		end
	end
	DialogService.ask(player, { speaker = "The van", text = "Where to?", options = options }, function(choice)
		if ids[choice] then
			Travel.go(player, ids[choice])
		end
	end)
end

-- Setup ----------------------------------------------------------------------

local function buildStops()
	for _, city in Cities.list do
		local record = world.cities[city.id]

		-- Where you come back to life while you are in this city.
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "Spawn_" .. city.id
		spawn.Size = Vector3.new(6, 0.2, 4)
		local position = if city.id == HOME then city.origin + Vector3.new(0, 0, 6) else record.arrival
		spawn.CFrame = CFrame.new(position + Vector3.new(0, 0.1, 0))
		spawn.Anchored = true
		spawn.Transparency = 1
		spawn.CanCollide = false
		spawn.CanQuery = false
		spawn.CanTouch = false
		spawn.Neutral = true
		spawn.Duration = 0
		spawn.Parent = record.folder
		spawns[city.id] = spawn

		local stop = Instance.new("Part")
		stop.Name = "VanSpot"
		stop.Size = Vector3.new(2, 2, 1)
		-- At the side of the van that faces the street.
		local towardsStreet = if city.vanSpot.Z >= 0 then -4.5 else 4.5
		stop.CFrame = CFrame.new(record.vanSpot + Vector3.new(0, 2, towardsStreet))
		stop.Anchored = true
		stop.Transparency = 1
		stop.CanCollide = false
		stop.CanQuery = false
		stop.CanTouch = false
		stop.Parent = record.folder
		PlayerUtil.onPrompt(PlayerUtil.makePrompt(stop, "Travel", "Van stop", 0), ask)
	end
end

local function setupPlayer(player: Player)
	if connections[player] then
		return
	end
	if player:GetAttribute("City") == nil then
		player:SetAttribute("City", HOME)
	end
	-- Without this, Roblox could pick any city's spawn point for a new arrival.
	player.RespawnLocation = spawns[cityOf(player)]
	local function onCharacter(character: Model)
		lastSpawn[player] = os.clock()
		task.defer(function()
			-- Safety net: if they appeared in the wrong city, move them.
			task.wait()
			local record = world.cities[cityOf(player)]
			local root = character:FindFirstChild("HumanoidRootPart")
			if player.Character == character and root and root:IsA("BasePart") then
				if math.abs(root.Position.Z - record.data.origin.Z) > CITY_REACH then
					moveTo(player, record.data.id)
				end
			end
		end)
	end
	connections[player] = player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		onCharacter(player.Character)
	end
end

function Travel.start(newWorld: WorldBuilder.World)
	if started then
		return
	end
	started = true
	world = newWorld
	buildStops()

	Actions.register("travel", Travel.go)

	Players.PlayerAdded:Connect(setupPlayer)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local connection = connections[player]
		if connection then
			connection:Disconnect()
		end
		connections[player] = nil
		travelling[player] = nil
		lastTrip[player] = nil
		lastSpawn[player] = nil
		refreshVans(player)
	end)

	PlayerData.onLoaded(function()
		refreshVans()
	end)
	-- Fired after buying a van and after changing paint, sign or slogan.
	Growth.onStyleChanged(function()
		refreshVans()
	end)

	task.spawn(function()
		while true do
			task.wait(1)
			for _, player in Players:GetPlayers() do
				checkBorder(player)
			end
		end
	end)
end

return Travel
