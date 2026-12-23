--!strict
-- Everything bought with cash: tool upgrades, polisher, vans, the two businesses and the farm.
-- Each handler checks ownership, level and price, then charges and grants in one go (no waiting
-- in between), so two fast clicks can never pay once and receive twice.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Business = require(ReplicatedStorage.Shared.Business)
local Farm = require(ReplicatedStorage.Shared.Farm)
local Progress = require(ReplicatedStorage.Shared.Progress)
local SaveTypes = require(ReplicatedStorage.Shared.SaveTypes)
local Economy = require(script.Parent.Economy)
local GrowthCore = require(script.Parent.GrowthCore)
local PlayerData = require(script.Parent.PlayerData)

type SaveData = SaveTypes.SaveData

local commit, notify = GrowthCore.commit, GrowthCore.notify
local TOOL_NAMES = SaveTypes.new().tools

local GrowthShop = {}

-- Charges the player, or says why not.
local function pay(player: Player, price: number): boolean
	if Economy.spend(player, price) then
		return true
	end
	notify(player, string.format("You need $%d for that.", price), "bad")
	return false
end

function GrowthShop.upgradeTool(player: Player, toolName: unknown)
	local data = PlayerData.get(player)
	if not data or type(toolName) ~= "string" or TOOL_NAMES[toolName] == nil then
		return
	end
	if toolName == "Polisher" and not data.polisher then
		notify(player, "Buy the polisher first.", "bad")
		return
	end
	local level = data.tools[toolName]
	local price = Progress.toolCost(level)
	if not price then
		notify(player, "That tool is already fully upgraded.", "info")
		return
	end
	if not pay(player, price) then
		return
	end
	data.tools[toolName] = level + 1
	commit(player)
	notify(player, string.format("Tool upgraded to level %d!", level + 1), "good")
	GrowthCore.fireBought(player, "tool")
end

function GrowthShop.buyPolisher(player: Player)
	local data = PlayerData.get(player)
	if not data then
		return
	end
	if data.polisher then
		notify(player, "You already own the polisher.", "info")
		return
	end
	if not pay(player, Progress.POLISHER_COST) then
		return
	end
	data.polisher = true
	commit(player)
	notify(player, "Wax polisher bought! Pro jobs pay more.", "good")
	GrowthCore.fireBought(player, "polisher")
end

function GrowthShop.buyVan(player: Player)
	local data = PlayerData.get(player)
	if not data then
		return
	end
	local price = Progress.vanCost(data.van)
	if not price then
		notify(player, "You already have the best van.", "info")
		return
	end
	-- The next van needs a level in Craft or Street (whichever is higher). Checked before paying.
	local tier = data.van + 1
	local needed = Progress.vanLevel(tier)
	local best = math.max(GrowthCore.levelOf(player, "craft"), GrowthCore.levelOf(player, "street"))
	if best < needed then
		notify(player, string.format("Van %d needs Craft or Street level %d.", tier, needed), "bad")
		return
	end
	if not pay(player, price) then
		return
	end
	data.van += 1
	commit(player)
	notify(player, "New van! Find it parked on your street.", "good")
	GrowthCore.fireBought(player, "van")
	GrowthCore.fireStyle(player)
end

-- Business --------------------------------------------------------------------

-- Cash waiting to be collected right now.
function GrowthShop.pending(data: SaveData): number
	local business = data.business
	return (Business.earned(business.clean, business.shady, business.since, os.time()))
end

function GrowthShop.collectBusiness(player: Player)
	local data = PlayerData.get(player)
	if not data or data.business.clean + data.business.shady < 1 then
		return
	end
	local now = os.time()
	local amount = GrowthShop.pending(data)
	if amount <= 0 then
		-- Only restart the clock if it is broken, so tapping early never loses part of a dollar.
		if data.business.since <= 0 or data.business.since > now then
			data.business.since = now
			commit(player)
		end
		notify(player, "Nothing to collect yet.", "info")
		return
	end
	data.business.since = now
	Economy.addCash(player, amount)
	commit(player)
	notify(player, string.format("Collected $%d from your company.", amount), "good")
end

function GrowthShop.buyBusiness(player: Player, line: unknown)
	local data = PlayerData.get(player)
	if not data or (line ~= "clean" and line ~= "shady") then
		return
	end
	local which: "clean" | "shady" = if line == "clean" then "clean" else "shady"
	local level = if which == "clean" then data.business.clean else data.business.shady
	local price = Business.cost(which, level)
	if not price then
		notify(player, "That business is at the top level.", "info")
		return
	end
	local track: "craft" | "street" = if which == "clean" then "craft" else "street"
	local needed = Business.levelNeeded(which, level)
	if GrowthCore.levelOf(player, track) < needed then
		notify(player, string.format("%s level %d needed.", if track == "craft" then "Craft" else "Street", needed), "bad")
		return
	end
	if data.cash < price then
		notify(player, string.format("You need $%d for that.", price), "bad")
		return
	end
	-- What was earned so far is paid at the OLD level before the level changes.
	local earned = GrowthShop.pending(data)
	if not Economy.spend(player, price) then
		return
	end
	if earned > 0 then
		Economy.addCash(player, earned)
		notify(player, string.format("Your company also handed you $%d.", earned), "good")
	end
	if which == "clean" then
		data.business.clean = level + 1
	else
		data.business.shady = level + 1
	end
	data.business.since = os.time()
	commit(player)
	notify(player, string.format("Business upgraded to level %d!", level + 1), "good")
end

-- Farm -------------------------------------------------------------------------

function GrowthShop.buyPlot(player: Player)
	local data = PlayerData.get(player)
	if not data then
		return
	end
	local count = #data.farm.plots
	local price = Farm.plotCost(count)
	if not price or count >= Farm.MAX_PLOTS then
		notify(player, "Your garage is full of plant beds.", "info")
		return
	end
	if not pay(player, price) then
		return
	end
	table.insert(data.farm.plots, "")
	table.insert(data.farm.planted, 0)
	commit(player)
	GrowthCore.fireFarm(player)
end

-- A plot number that exists (whole, 1 to the number of plots), or nil.
local function plotIndex(data: SaveData, value: unknown): number?
	if type(value) == "number" and value % 1 == 0 and value >= 1 and value <= #data.farm.plots then
		return value
	end
	return nil
end

function GrowthShop.plantSeed(player: Player, index: number, seedId: string)
	local data = PlayerData.get(player)
	if not data then
		return
	end
	local i = plotIndex(data, index)
	local seed = Farm.seed(seedId)
	if not i or not seed or data.farm.plots[i] ~= "" then
		return
	end
	if GrowthCore.levelOf(player, "craft") < seed.craftLevel then
		notify(player, string.format("Craft level %d needed.", seed.craftLevel), "bad")
		return
	end
	if not pay(player, seed.cost) then
		return
	end
	data.farm.plots[i] = seed.id
	data.farm.planted[i] = os.time()
	commit(player)
	GrowthCore.fireFarm(player)
end

-- The menu sends "3:honey": plot number, then seed id.
function GrowthShop.plant(player: Player, arg: unknown)
	if type(arg) ~= "string" then
		return
	end
	local index, seedId = string.match(arg, "^(%d):([%a_]+)$")
	if index and seedId then
		GrowthShop.plantSeed(player, tonumber(index) :: number, seedId)
	end
end

-- Picks plot i if it is ready. Returns the seed name, or nil.
local function pick(data: SaveData, i: number): string?
	local id = data.farm.plots[i]
	local seed = Farm.seed(id)
	if not seed or not Farm.isReady(id, data.farm.planted[i], os.time()) then
		return nil
	end
	data.farm.plots[i] = ""
	data.farm.planted[i] = 0
	data.farm.jars[id] = (data.farm.jars[id] or 0) + 1
	return seed.name
end

function GrowthShop.harvest(player: Player, arg: unknown)
	local data = PlayerData.get(player)
	local i = data and plotIndex(data, arg)
	if not data or not i then
		return
	end
	local name = pick(data, i)
	if name then
		commit(player)
		GrowthCore.fireFarm(player)
		notify(player, string.format("Harvested 1 jar of %s wax.", name), "good")
	end
end

function GrowthShop.harvestAll(player: Player)
	local data = PlayerData.get(player)
	if not data then
		return
	end
	local jars = 0
	for i = 1, #data.farm.plots do
		if pick(data, i) then
			jars += 1
		end
	end
	if jars > 0 then
		commit(player)
		GrowthCore.fireFarm(player)
		notify(player, string.format("Harvested %d jar(s) of wax.", jars), "good")
	end
end

-- Takes one jar out of the pantry. Returns false if there is none.
local function takeJar(data: SaveData, seedId: string): boolean
	local have = data.farm.jars[seedId] or 0
	if have < 1 then
		return false
	end
	data.farm.jars[seedId] = if have > 1 then have - 1 else nil
	return true
end

function GrowthShop.useWax(player: Player, seedId: unknown)
	local data = PlayerData.get(player)
	local seed = if type(seedId) == "string" then Farm.seed(seedId) else nil
	if not data or not seed then
		return
	end
	if data.waxBoost > 0 then
		notify(player, "Your next job is already waxed. Finish it first.", "info")
		return
	end
	if not takeJar(data, seed.id) then
		return
	end
	data.waxBoost = seed.boost
	commit(player)
	notify(player, string.format("Next job pays +%d%%.", math.floor(seed.boost * 100 + 0.5)), "good")
end

function GrowthShop.sellWax(player: Player, seedId: unknown)
	local data = PlayerData.get(player)
	local seed = if type(seedId) == "string" then Farm.seed(seedId) else nil
	if not data or not seed or not takeJar(data, seed.id) then
		return
	end
	Economy.addCash(player, seed.sell)
	commit(player)
	notify(player, string.format("Sold the wax for $%d.", seed.sell), "good")
end

return GrowthShop
