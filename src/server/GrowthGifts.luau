--!strict
-- Gift boxes, playtime gifts, wearing skins, and what to do with loot (keep, return, sell).
-- Gifts are only ever EARNED: there is no way to pay for one.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Clients = require(ReplicatedStorage.Shared.Clients)
local Gifts = require(ReplicatedStorage.Shared.Gifts)
local Progress = require(ReplicatedStorage.Shared.Progress)
local SaveTypes = require(ReplicatedStorage.Shared.SaveTypes)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Company = require(script.Parent.Company)
local Economy = require(script.Parent.Economy)
local GrowthCore = require(script.Parent.GrowthCore)
local PlayerData = require(script.Parent.PlayerData)

type SaveData = SaveTypes.SaveData

local GiftOpened = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("GiftOpened") :: RemoteEvent

local commit, notify = GrowthCore.commit, GrowthCore.notify
local random = Random.new()

local GrowthGifts = {}

-- Gift boxes -------------------------------------------------------------------

function GrowthGifts.openGift(player: Player, kind: unknown)
	local data = PlayerData.get(player)
	if not data or (kind ~= "normal" and kind ~= "rare") then
		return
	end
	local rare = kind == "rare"
	local have = if rare then data.gifts.rareBoxes else data.gifts.boxes
	if have < 1 then
		return
	end

	local rarity = Gifts.rarity(random:NextNumber(), rare)
	local reward = Gifts.reward(
		rarity,
		Skins.pool[rarity] or {}, -- mission-only skins are not in the pool
		data.skins.owned,
		random:NextNumber(),
		random:NextNumber(),
		GrowthCore.levelOf(player, "craft"),
		GrowthCore.levelOf(player, "street")
	)

	-- Take the box and give the reward together.
	if rare then
		data.gifts.rareBoxes = have - 1
	else
		data.gifts.boxes = have - 1
	end
	data.stats.giftsOpened += 1
	local id = reward.id or ""
	local skin = Skins.byId[id]
	local duplicate = reward.duplicate == true
	if reward.kind == "skin" and not duplicate then
		data.skins.owned[id] = true
	end
	if reward.amount > 0 then
		Economy.addCash(player, reward.amount)
	end
	commit(player)

	GiftOpened:FireClient(player, {
		rarity = rarity,
		kind = reward.kind,
		name = if skin then skin.name else "Cash",
		amount = reward.amount,
		id = id,
		duplicate = duplicate,
	})
end

-- Gives the next playtime gift as a box. Returns true if it was the rare one.
function GrowthGifts.grantPlaytime(data: SaveData): boolean
	local rare = Gifts.playtimeIsRare(data.gifts.claimed)
	data.gifts.claimed += 1
	if rare then
		data.gifts.rareBoxes += 1
	else
		data.gifts.boxes += 1
	end
	return rare
end

function GrowthGifts.claimPlaytime(player: Player)
	local data = PlayerData.get(player)
	if not data or not Gifts.playtimeReady(data.gifts.seconds, data.gifts.claimed) then
		return
	end
	local rare = GrowthGifts.grantPlaytime(data)
	commit(player)
	notify(player, if rare then "You got a RARE gift box!" else "You got a gift box!", "good")
end

-- Skins --------------------------------------------------------------------------

local function isSlot(slot: unknown): boolean
	return slot == "van" or slot == "tool" or slot == "sign" or slot == "slogan"
end

local function wear(player: Player, data: SaveData, slot: string, id: string)
	local worn = data.skins :: any
	if worn[slot] == id then
		return
	end
	worn[slot] = id
	commit(player)
	GrowthCore.fireStyle(player)
end

function GrowthGifts.equip(player: Player, skinId: unknown)
	local data = PlayerData.get(player)
	if not data or type(skinId) ~= "string" or data.skins.owned[skinId] ~= true then
		return
	end
	local skin = Skins.byId[skinId]
	if skin and isSlot(skin.slot) then
		wear(player, data, skin.slot, skinId)
	end
end

function GrowthGifts.unequip(player: Player, slot: unknown)
	local data = PlayerData.get(player)
	if data and type(slot) == "string" and isSlot(slot) then
		wear(player, data, slot, "")
	end
end

-- Loot ----------------------------------------------------------------------------

function GrowthGifts.addLoot(player: Player, lotId: string)
	local data = PlayerData.get(player)
	local lot = Clients.byId[lotId]
	if not data or not lot or not lot.item then
		return
	end
	data.loot[lotId] = (data.loot[lotId] or 0) + 1
	data.stats.stolen += 1
	commit(player)
end

local function takeLoot(data: SaveData, lotId: string): boolean
	local have = data.loot[lotId] or 0
	if have < 1 then
		return false
	end
	data.loot[lotId] = if have > 1 then have - 1 else nil
	return true
end

-- What a buyer would pay for everything in the stash, with the street bonus.
function GrowthGifts.lootValue(player: Player): number
	local data = PlayerData.get(player)
	if not data then
		return 0
	end
	local total = 0
	for lotId, count in data.loot do
		local lot = Clients.byId[lotId]
		if lot and lot.item then
			total += lot.item.value * count
		end
	end
	local bonus = Progress.fenceBonus(GrowthCore.levelOf(player, "street"))
	return math.floor(total * (1 + bonus) + 1e-6)
end

function GrowthGifts.sellLoot(player: Player): number
	local data = PlayerData.get(player)
	local value = GrowthGifts.lootValue(player)
	if not data or value <= 0 then
		return 0
	end
	for lotId in data.loot do
		local lot = Clients.byId[lotId]
		if lot and lot.item then
			data.loot[lotId] = nil
		end
	end
	Economy.addCash(player, value)
	commit(player)
	return value
end

-- Trophies and returns need an office, meaning at least one business level.
local function hasOffice(player: Player, data: SaveData): boolean
	if data.business.clean + data.business.shady >= 1 then
		return true
	end
	notify(player, "You need an office first: buy a business.", "bad")
	return false
end

function GrowthGifts.trophy(player: Player, lotId: unknown)
	local data = PlayerData.get(player)
	if not data or type(lotId) ~= "string" or not Clients.byId[lotId] or not hasOffice(player, data) then
		return
	end
	if data.trophies[lotId] then
		notify(player, "You already have that one on the shelf.", "info")
		return
	end
	if not takeLoot(data, lotId) then
		return
	end
	data.trophies[lotId] = true
	commit(player)
	notify(player, "A new trophy for the office shelf.", "good")
	GrowthCore.addXp(player, "street", 15 * GrowthCore.tierOfLot(lotId))
end

function GrowthGifts.returnItem(player: Player, lotId: unknown)
	local data = PlayerData.get(player)
	local lot = if type(lotId) == "string" then Clients.byId[lotId] else nil
	if not data or not lot or not hasOffice(player, data) or not takeLoot(data, lot.id) then
		return
	end
	data.stats.returned += 1
	commit(player)
	notify(player, string.format("You gave it back to %s. Good for you!", lot.name), "good")
	GrowthCore.addXp(player, "craft", 20 * GrowthCore.tierOfLot(lot.id))
	Company.changeReputation(4)
	GrowthCore.fireReturned(player, lot.id)
end

return GrowthGifts
