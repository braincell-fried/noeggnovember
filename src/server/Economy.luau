--!strict
-- Money. The truth is data.cash in the saved data; only server code may change it.
-- The "leaderstats" numbers in the player list are just a copy and are never read back.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerData = require(script.Parent.PlayerData)
local Progress = require(ReplicatedStorage.Shared.Progress)

local MAX_CASH = 1e12

local Economy = {}

local started = false

local function statValue(folder: Instance, name: string): IntValue
	local found = folder:FindFirstChild(name)
	if found and found:IsA("IntValue") then
		return found
	end
	local value = Instance.new("IntValue")
	value.Name = name
	value.Parent = folder
	return value
end

-- Copies cash and the two levels into the player list.
function Economy.refresh(player: Player)
	local data = PlayerData.get(player)
	local leaderstats = player:FindFirstChild("leaderstats")
	if not data or not leaderstats then
		return
	end
	statValue(leaderstats, "Cash").Value = data.cash
	statValue(leaderstats, "Craft").Value = Progress.levelOf(data.craftXp)
	statValue(leaderstats, "Street").Value = Progress.levelOf(data.streetXp)
end

local function setupPlayer(player: Player)
	if player:FindFirstChild("leaderstats") then
		return
	end
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	statValue(leaderstats, "Cash")
	statValue(leaderstats, "Craft").Value = 1
	statValue(leaderstats, "Street").Value = 1
	leaderstats.Parent = player
end

-- A whole number above zero (NaN and infinity fail).
local function isAmount(amount: unknown): boolean
	return type(amount) == "number" and amount > 0 and amount < math.huge and amount % 1 == 0
end

-- Adds money. Returns false if the player's data is not loaded or the amount is no good.
function Economy.addCash(player: Player, amount: number): boolean
	local data = PlayerData.get(player)
	if not data or not isAmount(amount) then
		return false
	end
	data.cash = math.min(data.cash + amount, MAX_CASH)
	Economy.refresh(player)
	PlayerData.changed(player)
	return true
end

-- How much money a player has (0 if unknown).
function Economy.cashOf(player: Player): number
	local data = PlayerData.get(player)
	return if data then data.cash else 0
end

-- Takes money, only if they have enough. Returns true if it worked.
function Economy.spend(player: Player, amount: number): boolean
	local data = PlayerData.get(player)
	if not data or not isAmount(amount) or data.cash < amount then
		return false
	end
	data.cash -= amount
	Economy.refresh(player)
	PlayerData.changed(player)
	return true
end

function Economy.start()
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(setupPlayer)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
	PlayerData.onLoaded(function(player)
		setupPlayer(player)
		Economy.refresh(player)
	end)
end

return Economy
