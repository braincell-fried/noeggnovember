--!strict
-- The client's copy of this player's saved data, as last sent by the server (Sync).
-- Display only. The server owns every number; nothing here is ever sent back as a fact.
-- One module so that only one place listens to Sync and checks its shape.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SaveTypes = require(Shared:WaitForChild("SaveTypes"))
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local syncRemote = remotes:WaitForChild("Sync") :: RemoteEvent
local actionRemote = remotes:WaitForChild("Action") :: RemoteEvent

type SaveData = SaveTypes.SaveData

local SEND_GAP = 0.4 -- buttons ignore further presses for this long

local SaveStore = {}

local data: SaveData? = nil
local offset = 0 -- server clock minus this device's clock
local syncedAt = 0 -- server time of the last Sync
local lastSend = -math.huge
local listeners: { () -> () } = {}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

-- Tables whose keys are not known in advance, with the kind of value each one holds.
local DICTIONARIES: { [string]: string } = {
	jars = "number",
	owned = "boolean",
	loot = "number",
	trophies = "boolean",
	active = "boolean",
	progress = "number",
	done = "boolean",
	regulars = "number",
}

-- Copies what arrived onto a fresh save, so every field exists and has the right kind.
local function merge(template: any, value: any)
	for key, default in template do
		local got = value[key]
		local kind = DICTIONARIES[key]
		if kind then
			if type(got) == "table" then
				for name, item in got do
					if type(name) == "string" and type(item) == kind then
						default[name] = item
					end
				end
			end
		elseif key == "plots" or key == "planted" then
			local wanted = if key == "plots" then "string" else "number"
			if type(got) == "table" and #got >= #default and #got <= 8 then
				local empty: any = if key == "plots" then "" else 0
				for index = 1, #got do
					default[index] = if type(got[index]) == wanted then got[index] else empty
				end
			end
		elseif type(default) == "table" then
			if type(got) == "table" then
				merge(default, got)
			end
		elseif type(got) == type(default) and (type(got) ~= "number" or isFinite(got)) then
			template[key] = got
		end
	end
end

-- The latest data, or nil until the first Sync has arrived.
function SaveStore.get(): SaveData?
	return data
end

-- The server's os.time(), estimated from this device's clock.
function SaveStore.now(): number
	return os.time() + offset
end

-- Server time at which the data was sent.
function SaveStore.syncedAt(): number
	return syncedAt
end

-- Seconds played today, counted on from the last Sync.
function SaveStore.playedSeconds(): number
	local current = data
	if not current then
		return 0
	end
	local now = SaveStore.now()
	if now // 86400 > current.gifts.day then
		return 0
	end
	return current.gifts.seconds + math.max(0, now - syncedAt)
end

-- Calls fn after every Sync.
function SaveStore.onChanged(fn: () -> ())
	table.insert(listeners, fn)
end

-- Asks the server to do something. Returns false if pressed again too quickly.
function SaveStore.send(action: string, arg: (string | number)?): boolean
	if os.clock() - lastSend < SEND_GAP then
		return false
	end
	lastSend = os.clock()
	actionRemote:FireServer(action, arg)
	return true
end

syncRemote.OnClientEvent:Connect(function(raw: any, serverNow: any)
	if type(raw) ~= "table" or not isFinite(raw.cash) or not isFinite(serverNow) then
		return
	end
	local fresh = SaveTypes.new()
	merge(fresh, raw)
	data = fresh
	offset = serverNow - os.time()
	syncedAt = serverNow
	for _, fn in listeners do
		task.spawn(fn)
	end
end)

-- The first Sync can be missed while the server is still loading the save, so ask a few times.
task.spawn(function()
	for _ = 1, 10 do
		task.wait(3)
		if data then
			return
		end
		actionRemote:FireServer("sync")
	end
end)

return SaveStore
