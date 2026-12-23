--!strict
-- The one door for menu buttons: the client sends Action(name, arg), and only registered
-- names with a sensible argument, from a player whose data is loaded, are passed on.
-- Handlers must still check price, level and ownership themselves.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerData = require(script.Parent.PlayerData)

local MAX_PER_SECOND = 8
local MAX_TEXT = 40

local Action = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Action") :: RemoteEvent

export type Handler = (player: Player, arg: unknown) -> ()

local Actions = {}

local handlers: { [string]: Handler } = {}
local recent: { [Player]: { number } } = {} -- times of the latest calls
local started = false

function Actions.register(name: string, handler: Handler)
	assert(handlers[name] == nil, "Action registered twice: " .. name)
	handlers[name] = handler
end

-- True if this player has not used up their calls for the last second.
local function allow(player: Player): boolean
	local now = os.clock()
	local times = recent[player]
	if not times then
		times = {}
		recent[player] = times
	end
	while times[1] and now - times[1] >= 1 do
		table.remove(times, 1)
	end
	if #times >= MAX_PER_SECOND then
		return false
	end
	table.insert(times, now)
	return true
end

local function isAllowedArg(arg: unknown): boolean
	if arg == nil then
		return true
	elseif type(arg) == "string" then
		return #arg <= MAX_TEXT
	elseif type(arg) == "number" then
		return arg == arg and math.abs(arg) ~= math.huge
	end
	return false
end

local function onAction(player: Player, name: unknown, arg: unknown)
	if player.Parent ~= Players or not allow(player) then
		return
	end
	if type(name) ~= "string" or not isAllowedArg(arg) then
		return
	end
	local handler = handlers[name]
	if handler and PlayerData.get(player) then
		handler(player, arg)
	end
end

function Actions.start()
	if started then
		return
	end
	started = true
	Action.OnServerEvent:Connect(onAction)
	Players.PlayerRemoving:Connect(function(player)
		recent[player] = nil
	end)
end

return Actions
