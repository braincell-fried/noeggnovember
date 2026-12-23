--!strict
-- Keeps each player's cash. Only server code may change it.

local Players = game:GetService("Players")

local Economy = {}

local started = false

-- Creates the "leaderstats" folder with a "Cash" number (shown in the player list).
local function setupPlayer(player: Player)
	if player:FindFirstChild("leaderstats") then
		return
	end
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"

	local cash = Instance.new("IntValue")
	cash.Name = "Cash"
	cash.Value = 0
	cash.Parent = leaderstats

	leaderstats.Parent = player
end

-- Adds money to a player. Returns true if it worked.
function Economy.addCash(player: Player, amount: number): boolean
	-- Must be a whole number above zero (also rejects NaN and infinity).
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 or amount == math.huge then
		return false
	end
	if amount ~= math.floor(amount) then
		return false
	end
	if player.Parent == nil then
		return false
	end
	local leaderstats = player:FindFirstChild("leaderstats")
	if not leaderstats then
		return false
	end
	local cash = leaderstats:FindFirstChild("Cash")
	if cash and cash:IsA("IntValue") then
		cash.Value += amount
		return true
	end
	return false
end

-- How much money a player has (0 if unknown).
function Economy.cashOf(player: Player): number
	local leaderstats = player:FindFirstChild("leaderstats")
	local cash = leaderstats and leaderstats:FindFirstChild("Cash")
	if cash and cash:IsA("IntValue") then
		return cash.Value
	end
	return 0
end

-- Takes money from a player, only if they have enough. Returns true if it worked.
function Economy.spend(player: Player, amount: number): boolean
	-- A whole number above zero (NaN and infinity fail).
	if amount ~= amount or amount <= 0 or amount == math.huge or amount ~= math.floor(amount) then
		return false
	end
	local leaderstats = player:FindFirstChild("leaderstats")
	local cash = leaderstats and leaderstats:FindFirstChild("Cash")
	if player.Parent == nil or not cash or not cash:IsA("IntValue") or cash.Value < amount then
		return false
	end
	cash.Value -= amount
	return true
end

-- Starts giving every player (now and in future) a Cash value.
function Economy.start()
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(setupPlayer)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
end

return Economy
