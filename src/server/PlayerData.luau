--!strict
-- Loads, keeps and saves each player's progress using the ProfileStore library (in Vendor).
-- ProfileStore locks a save to one server at a time, saves by itself every few minutes,
-- and saves a last time when the player leaves or the server shuts down.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ProfileStore = require(script.Parent.Vendor.ProfileStore)
local Farm = require(ReplicatedStorage.Shared.Farm)
local SaveTypes = require(ReplicatedStorage.Shared.SaveTypes)

type SaveData = SaveTypes.SaveData
type Listener = (player: Player, data: SaveData) -> ()

local STORE_NAME = "PlayerData"
local SYNC_GAP = 0.4 -- at most one Sync per player in this many seconds
local SAVE_GAP = 30 -- extra saves asked for by the game are at least this far apart
-- Give up on loading after this long. Taking over a save from another server needs up to about 45 s.
local LOAD_TIMEOUT = 90
local LOAD_FAILED = "Your save could not be loaded. Please rejoin. Nothing was lost."
local SESSION_ENDED = "Your save was closed here (server restart, or you joined somewhere else). Please rejoin."

local Sync = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Sync") :: RemoteEvent

local PlayerData = {}

local store: any = nil
local profiles: { [Player]: any } = {}
local listeners: { Listener } = {}
local loading: { [Player]: boolean } = {}
local leaving: { [Player]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local syncPending: { [Player]: boolean } = {}
local lastSync: { [Player]: number } = {}
local lastSave: { [Player]: number } = {}

-- The player's live data, or nil while it is loading or after it has been released.
-- Change it directly (without yielding between checking and changing), then call changed().
function PlayerData.get(player: Player): SaveData?
	local profile = profiles[player]
	if profile and profile:IsActive() then
		return profile.Data
	end
	return nil
end

-- True while someone on this server is still waiting for their data.
function PlayerData.anyLoading(): boolean
	for _, player in Players:GetPlayers() do
		if not leaving[player] and not profiles[player] then
			return true
		end
	end
	return false
end

-- Calls fn for every player whose data is loaded, now and later.
function PlayerData.onLoaded(fn: Listener)
	table.insert(listeners, fn)
	for player in profiles do
		local data = PlayerData.get(player)
		if data then
			task.spawn(fn, player, data)
		end
	end
end

-- Sends the player a fresh copy of their data (several changes are sent together).
function PlayerData.changed(player: Player)
	if syncPending[player] or not PlayerData.get(player) then
		return
	end
	syncPending[player] = true
	local wait = math.max(0, (lastSync[player] or -SYNC_GAP) + SYNC_GAP - os.clock())
	task.delay(wait, function()
		syncPending[player] = nil
		local data = PlayerData.get(player)
		if data and player.Parent == Players then
			lastSync[player] = os.clock()
			Sync:FireClient(player, data, os.time())
		end
	end)
end

-- Asks for an early save (for big moments). Normal saving happens without this.
function PlayerData.save(player: Player)
	local profile = profiles[player]
	local now = os.clock()
	if profile and profile:IsActive() and now - (lastSave[player] or -SAVE_GAP) >= SAVE_GAP then
		lastSave[player] = now
		profile:Save()
	end
end

-- Old or damaged saves ------------------------------------------------------

-- A usable whole number inside [0, max]; anything else becomes the fallback.
local function whole(value: unknown, max: number, fallback: number): number
	if type(value) ~= "number" or value ~= value or value < 0 then
		return fallback
	end
	return math.floor(math.min(value, max))
end

local function counts(value: any)
	for key, amount in value do
		value[key] = whole(amount, 1e9, 0)
	end
end

-- Brings a loaded save up to the current format and repairs values that make no sense.
-- Version 1 is the first format, so there are no older steps yet: add them here.
local function migrate(data: any)
	local fresh: any = SaveTypes.new()
	-- A field of the wrong kind is replaced by a new one (Reconcile has filled in missing ones).
	local function sameKinds(target: any, template: any)
		for key, value in template do
			if type(target[key]) ~= type(value) then
				target[key] = value
			elseif type(value) == "table" then
				sameKinds(target[key], value)
			end
		end
	end
	sameKinds(data, fresh)

	data.v = SaveTypes.VERSION
	for _, key in { "cash", "craftXp", "streetXp" } do
		data[key] = whole(data[key], 1e12, 0)
	end
	data.lastSeen = whole(data.lastSeen, 1e12, 0)
	data.van = whole(data.van, 3, 0)
	if type(data.waxBoost) ~= "number" or not (data.waxBoost >= 0 and data.waxBoost <= 2) then
		data.waxBoost = 0
	end
	for name in fresh.tools do
		data.tools[name] = whole(data.tools[name], 5, 0)
	end
	data.business.clean = whole(data.business.clean, 10, 0)
	data.business.shady = whole(data.business.shady, 10, 0)
	data.business.since = whole(data.business.since, 1e12, 0)
	for key, value in data.gifts do
		data.gifts[key] = whole(value, 1e9, 0)
	end
	counts(data.stats)
	counts(data.farm.jars)
	counts(data.loot)
	counts(data.missions.progress)
	counts(data.regulars)

	-- The two plot lists must be the same length, 3 to 8, with no gaps.
	local plots, planted = {}, {}
	local count = math.clamp(math.max(#data.farm.plots, #data.farm.planted), 3, 8)
	for i = 1, count do
		local seed = data.farm.plots[i]
		-- A seed that is no longer in the game would block its plot for ever, so it is cleared.
		plots[i] = if type(seed) == "string" and Farm.seed(seed) then seed else ""
		planted[i] = if plots[i] == "" then 0 else whole(data.farm.planted[i], 1e12, 0)
	end
	data.farm.plots = plots
	data.farm.planted = planted
end

-- Joining and leaving -------------------------------------------------------

local function gone(player: Player): boolean
	return leaving[player] == true or player.Parent ~= Players
end

local function fail(player: Player, message: string)
	if not gone(player) then
		player:Kick(message)
	end
end

local function load(player: Player)
	if loading[player] or profiles[player] or gone(player) then
		return
	end
	loading[player] = true
	local deadline = os.clock() + LOAD_TIMEOUT

	local ok, profile = pcall(function()
		return store:StartSessionAsync("User_" .. player.UserId, {
			Cancel = function()
				-- With a Cancel function the library itself never gives up, so the time limit is here.
				return gone(player) or os.clock() > deadline
			end,
		})
	end)
	loading[player] = nil

	if not ok or profile == nil then
		if not ok then
			warn("[Data] Load error: " .. tostring(profile))
		end
		-- Never play on empty data: it could be saved over the real progress.
		fail(player, LOAD_FAILED)
		return
	end

	if gone(player) then
		profile:EndSession() -- they left while we were loading
		return
	end

	-- A save written by a newer version of the game is left exactly as it is.
	local newer = type(profile.Data.v) == "number" and profile.Data.v > SaveTypes.VERSION
	local repaired = false
	if not newer then
		repaired = pcall(function()
			profile:AddUserId(player.UserId) -- lets the save be found for data removal requests
			profile:Reconcile()
			migrate(profile.Data)
		end)
	end
	if not repaired then
		warn("[Data] Could not use the save of user " .. player.UserId)
		profile:EndSession()
		fail(player, LOAD_FAILED)
		return
	end

	-- Stamped on every save, including the last one.
	profile.OnSave:Connect(function()
		profile.Data.lastSeen = os.time()
	end)
	profile.OnSessionEnd:Connect(function()
		if profiles[player] == profile then
			profiles[player] = nil
			fail(player, SESSION_ENDED)
		end
	end)
	-- The session may already have been ended (server closing) before we could listen.
	if not profile:IsActive() then
		fail(player, SESSION_ENDED)
		return
	end

	profiles[player] = profile
	for _, fn in listeners do
		task.spawn(fn, player, profile.Data)
	end
	PlayerData.changed(player)
end

local function release(player: Player)
	leaving[player] = true
	local profile = profiles[player]
	profiles[player] = nil
	syncPending[player] = nil
	lastSync[player] = nil
	lastSave[player] = nil
	if profile then
		profile:EndSession() -- final save and unlock
	end
end

function PlayerData.start()
	if store then
		return
	end
	store = ProfileStore.New(STORE_NAME, SaveTypes.new() :: any)
	ProfileStore.OnError:Connect(function(message: string)
		warn("[Data] " .. message)
	end)
	Players.PlayerAdded:Connect(load)
	Players.PlayerRemoving:Connect(release)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end

	if RunService:IsStudio() then
		task.spawn(function()
			while ProfileStore.DataStoreState == "NotReady" do
				task.wait(0.5)
			end
			if ProfileStore.DataStoreState ~= "Access" then
				print("[Data] Studio has no API access: progress is NOT saved after you stop the test.")
			end
		end)
	end
end

return PlayerData
