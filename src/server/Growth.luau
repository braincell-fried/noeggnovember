--!strict
-- Player growth: the public face used by the rest of the server, plus the playtime clock and
-- the "While you were away" message. The work is split over GrowthCore (XP, levels, events),
-- GrowthShop (buying, business, farm) and GrowthGifts (gifts, skins, loot).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Farm = require(ReplicatedStorage.Shared.Farm)
local Gifts = require(ReplicatedStorage.Shared.Gifts)
local Progress = require(ReplicatedStorage.Shared.Progress)
local SaveTypes = require(ReplicatedStorage.Shared.SaveTypes)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Actions = require(script.Parent.Actions)
local DialogService = require(script.Parent.DialogService)
local Economy = require(script.Parent.Economy)
local GrowthCore = require(script.Parent.GrowthCore)
local GrowthGifts = require(script.Parent.GrowthGifts)
local GrowthShop = require(script.Parent.GrowthShop)
local PlayerData = require(script.Parent.PlayerData)
local PlayerUtil = require(script.Parent.PlayerUtil)

type SaveData = SaveTypes.SaveData

export type Reward = {
	cash: number?,
	xp: number?,
	boxes: number?,
	rareBoxes: number?,
	skin: string?,
}

local RESYNC_SECONDS = 60

local Growth = {}

-- XP, levels and events (see GrowthCore).
Growth.addXp = GrowthCore.addXp
Growth.levelOf = GrowthCore.levelOf
Growth.onStyleChanged = GrowthCore.onStyleChanged
Growth.onBought = GrowthCore.onBought
Growth.onReturned = GrowthCore.onReturned
Growth.onFarmChanged = GrowthCore.onFarmChanged

-- Farm, used by the garage yards too.
Growth.plantSeed = GrowthShop.plantSeed
Growth.harvest = GrowthShop.harvest

-- Loot.
Growth.addLoot = GrowthGifts.addLoot
Growth.lootValue = GrowthGifts.lootValue
Growth.sellLoot = GrowthGifts.sellLoot

-- How hard this player's tool hits (1 = not upgraded).
function Growth.toolPower(player: Player, toolName: string): number
	local data = PlayerData.get(player)
	return Progress.toolPower(if data then data.tools[toolName] or 0 else 0)
end

-- What to multiply this player's share of a job by. Read it BEFORE jobPaid uses up the wax.
function Growth.payMultiplier(player: Player, proKit: boolean): number
	local data = PlayerData.get(player)
	if not data then
		return 1
	end
	local bonus = Progress.payBonus(GrowthCore.levelOf(player, "craft")) + data.waxBoost
	return 1 + bonus + (if proKit then Progress.PRO_PAY else 0)
end

-- Call once per contributor after a job has been paid.
function Growth.jobPaid(player: Player, job: { city: string, stars: number })
	local data = PlayerData.get(player)
	if not data then
		return
	end
	data.stats.jobs += 1
	data.waxBoost = 0
	if job.stars == 5 then
		data.stats.fiveStars += 1
		if data.stats.fiveStars % 5 == 0 then
			data.gifts.boxes += 1
			GrowthCore.notify(player, "5 five-star jobs: you earned a gift box!", "good")
		end
	end
	GrowthCore.commit(player)
	GrowthCore.addXp(player, "craft", Progress.jobXp(job.stars, GrowthCore.tierOfCity(job.city)))
end

-- A count in a mission reward: a whole number above zero, or 0.
local function positive(value: number?): number
	if value and value > 0 and value < math.huge then
		return math.floor(value)
	end
	return 0
end

-- Pays out a mission reward. The XP goes to the mission's track.
function Growth.grantReward(player: Player, reward: Reward, track: ("craft" | "street")?)
	local data = PlayerData.get(player)
	if not data then
		return
	end
	local cash = positive(reward.cash)
	data.gifts.boxes += positive(reward.boxes)
	data.gifts.rareBoxes += positive(reward.rareBoxes)
	local skin = if reward.skin then Skins.byId[reward.skin] else nil
	if skin then
		if data.skins.owned[skin.id] then
			local level = math.max(GrowthCore.levelOf(player, "craft"), GrowthCore.levelOf(player, "street"))
			cash += Gifts.cash(skin.rarity, level)
		else
			data.skins.owned[skin.id] = true
			GrowthCore.notify(player, "New skin: " .. skin.name, "good")
		end
	end
	if cash > 0 then
		Economy.addCash(player, cash)
	end
	GrowthCore.commit(player)
	GrowthCore.addXp(player, track or "craft", positive(reward.xp))
end

-- The tool skin the player is wearing, or nil.
function Growth.toolSkin(player: Player): Skins.SkinDef?
	local data = PlayerData.get(player)
	return if data then Skins.byId[data.skins.tool] else nil
end

-- Playtime -----------------------------------------------------------------------

-- A new UTC day starts the playtime gifts again. Gifts already earned but not taken
-- yesterday are handed over first, because nothing in this game expires.
local function rollDay(data: SaveData): boolean
	local today = Gifts.dayOf(os.time())
	-- Only move forwards, so a slightly slow server clock can't hand out a day twice.
	if today <= data.gifts.day then
		return false
	end
	while Gifts.playtimeReady(data.gifts.seconds, data.gifts.claimed) do
		GrowthGifts.grantPlaytime(data)
	end
	data.gifts.day = today
	data.gifts.seconds = 0
	data.gifts.claimed = 0
	return true
end

local function tickPlayer(player: Player, passed: number)
	local data = PlayerData.get(player)
	if not data then
		return
	end
	local changed = rollDay(data)
	local wasReady = Gifts.playtimeReady(data.gifts.seconds, data.gifts.claimed)
	local before = data.gifts.seconds
	data.gifts.seconds = math.min(before + passed, 86400)
	if not wasReady and Gifts.playtimeReady(data.gifts.seconds, data.gifts.claimed) then
		changed = true
		GrowthCore.notify(player, "A playtime gift is ready in your phone!", "good")
	end
	if changed or data.gifts.seconds // RESYNC_SECONDS ~= before // RESYNC_SECONDS then
		PlayerData.changed(player)
	end
end

-- 1500 -> "1,500"
local function withCommas(amount: number): string
	local text = tostring(math.floor(amount))
	while true do
		local replaced, count = string.gsub(text, "^(%d+)(%d%d%d)", "%1,%2")
		text = replaced
		if count == 0 then
			return text
		end
	end
end

-- While you were away --------------------------------------------------------------

local function awayText(data: SaveData): string?
	local parts = {}
	local earned = GrowthShop.pending(data)
	if earned > 0 then
		table.insert(parts, string.format("Your company earned $%s. Collect it on your phone.", withCommas(earned)))
	end
	local ready = 0
	for i, id in data.farm.plots do
		if Farm.isReady(id, data.farm.planted[i], os.time()) then
			ready += 1
		end
	end
	if ready > 0 then
		table.insert(parts, if ready == 1 then "A plant is ready in your garage." else string.format("%d plants are ready in your garage.", ready))
	end
	if #parts == 0 then
		return nil
	end
	return "While you were away... " .. table.concat(parts, " ")
end

local function welcomeBack(player: Player, data: SaveData)
	if not data.introDone then
		return
	end
	local text = awayText(data)
	if not text then
		return
	end
	-- Wait until their character stands in the world, without talking over another dialog.
	for _ = 1, 60 do
		task.wait(1)
		if player.Parent ~= Players or PlayerData.get(player) ~= data then
			return
		end
		if PlayerUtil.aliveRoot(player) and not DialogService.isOpen(player) then
			DialogService.ask(player, { speaker = "Your company", text = text, options = { "Nice!" } }, function() end)
			return
		end
	end
end

local function onLoaded(player: Player, data: SaveData)
	rollDay(data)
	GrowthCore.publish(player)
	GrowthCore.fireStyle(player)
	welcomeBack(player, data)
end

local started = false

function Growth.start()
	if started then
		return
	end
	started = true

	Actions.register("upgradeTool", GrowthShop.upgradeTool)
	Actions.register("buyPolisher", GrowthShop.buyPolisher)
	Actions.register("buyVan", GrowthShop.buyVan)
	Actions.register("buyBusiness", GrowthShop.buyBusiness)
	Actions.register("collectBusiness", GrowthShop.collectBusiness)
	Actions.register("buyPlot", GrowthShop.buyPlot)
	Actions.register("plant", GrowthShop.plant)
	Actions.register("harvest", GrowthShop.harvest)
	Actions.register("harvestAll", GrowthShop.harvestAll)
	Actions.register("useWax", GrowthShop.useWax)
	Actions.register("sellWax", GrowthShop.sellWax)
	Actions.register("openGift", GrowthGifts.openGift)
	Actions.register("claimPlaytime", GrowthGifts.claimPlaytime)
	Actions.register("equip", GrowthGifts.equip)
	Actions.register("unequip", GrowthGifts.unequip)
	Actions.register("trophy", GrowthGifts.trophy)
	Actions.register("returnItem", GrowthGifts.returnItem)
	-- The menu can ask for a fresh copy of the data (the router already limits how often).
	Actions.register("sync", PlayerData.changed)

	PlayerData.onLoaded(onLoaded)

	-- One permanent loop counts time played. A wait is never exactly one second, so the
	-- left-over fraction is carried into the next round.
	task.spawn(function()
		local carry = 0
		while true do
			carry += task.wait(1)
			local passed = math.floor(carry)
			carry -= passed
			for _, player in Players:GetPlayers() do
				tickPlayer(player, passed)
			end
		end
	end)
end

return Growth
