--!strict
-- What the growth modules share: XP and levels, the player attributes, and the
-- "something changed" callbacks that other server scripts can listen to.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cities = require(ReplicatedStorage.Shared.Cities)
local Clients = require(ReplicatedStorage.Shared.Clients)
local Progress = require(ReplicatedStorage.Shared.Progress)
local SaveTypes = require(ReplicatedStorage.Shared.SaveTypes)
local DialogService = require(script.Parent.DialogService)
local Economy = require(script.Parent.Economy)
local PlayerData = require(script.Parent.PlayerData)

type SaveData = SaveTypes.SaveData

local GrowthCore = {}

-- Simple lists of callbacks -------------------------------------------------

local styleListeners: { (player: Player) -> () } = {}
local boughtListeners: { (player: Player, what: string) -> () } = {}
local returnedListeners: { (player: Player, lotId: string) -> () } = {}
local farmListeners: { (player: Player) -> () } = {}

-- The player's van or tool looks changed (also fired once their data has loaded).
function GrowthCore.onStyleChanged(fn: (player: Player) -> ())
	table.insert(styleListeners, fn)
	-- Anyone whose data arrived before this script started listening.
	for _, player in Players:GetPlayers() do
		if PlayerData.get(player) then
			task.spawn(fn, player)
		end
	end
end

-- The player bought a "van", "polisher" or "tool" upgrade.
function GrowthCore.onBought(fn: (player: Player, what: string) -> ())
	table.insert(boughtListeners, fn)
end

-- The player gave a stolen item back, so that client can forgive them.
function GrowthCore.onReturned(fn: (player: Player, lotId: string) -> ())
	table.insert(returnedListeners, fn)
end

function GrowthCore.onFarmChanged(fn: (player: Player) -> ())
	table.insert(farmListeners, fn)
end

function GrowthCore.fireStyle(player: Player)
	for _, fn in styleListeners do
		task.spawn(fn, player)
	end
end

function GrowthCore.fireBought(player: Player, what: string)
	for _, fn in boughtListeners do
		task.spawn(fn, player, what)
	end
end

function GrowthCore.fireReturned(player: Player, lotId: string)
	for _, fn in returnedListeners do
		task.spawn(fn, player, lotId)
	end
end

function GrowthCore.fireFarm(player: Player)
	for _, fn in farmListeners do
		task.spawn(fn, player)
	end
end

-- Helpers --------------------------------------------------------------------

function GrowthCore.notify(player: Player, text: string, tone: "good" | "bad" | "info")
	DialogService.notify(player, text, tone)
end

-- Writes the player attributes that come from the saved data.
function GrowthCore.publish(player: Player)
	local data = PlayerData.get(player)
	if not data or player.Parent ~= Players then
		return
	end
	local loot = 0
	for _, count in data.loot do
		loot += count
	end
	player:SetAttribute("CraftLevel", Progress.levelOf(data.craftXp))
	player:SetAttribute("StreetLevel", Progress.levelOf(data.streetXp))
	player:SetAttribute("Loot", loot)
end

-- Call after changing data: updates attributes and the player list, and sends a Sync.
function GrowthCore.commit(player: Player)
	GrowthCore.publish(player)
	Economy.refresh(player)
	PlayerData.changed(player)
end

-- Stat level for "craft" or "street" (1 while the data is not loaded).
function GrowthCore.levelOf(player: Player, track: "craft" | "street"): number
	local data = PlayerData.get(player)
	if not data then
		return 1
	end
	return Progress.levelOf(if track == "craft" then data.craftXp else data.streetXp)
end

function GrowthCore.addXp(player: Player, track: "craft" | "street", amount: number)
	local data = PlayerData.get(player)
	if not data or (track ~= "craft" and track ~= "street") then
		return
	end
	if not (amount > 0 and amount < math.huge) then
		return
	end
	local before = GrowthCore.levelOf(player, track)
	local whole = math.floor(amount)
	if track == "craft" then
		data.craftXp = math.min(data.craftXp + whole, 1e12)
	else
		data.streetXp = math.min(data.streetXp + whole, 1e12)
	end
	GrowthCore.commit(player)
	local after = GrowthCore.levelOf(player, track)
	if after > before then
		local label = if track == "craft" then "Craft" else "Street"
		GrowthCore.notify(player, string.format("%s level %d!", label, after), "good")
	end
end

-- Which city tier (1 to 4) a client's house belongs to.
function GrowthCore.tierOfCity(cityId: string): number
	local city = Cities.byId[cityId]
	return if city then city.tier else 1
end

function GrowthCore.tierOfLot(lotId: string): number
	local lot = Clients.byId[lotId]
	return if lot then GrowthCore.tierOfCity(lot.city) else 1
end

return GrowthCore
