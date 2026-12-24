--!strict
-- Phone calls and regulars. Clients you did a good job for may ring and book a visit, and
-- street-path players get calls asking for a particular item. The server keeps the open
-- calls in its own table; the player attributes are only there so the phone can show them.
-- Calls are not saved: leaving drops yours.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ClientService = require(script.Parent.ClientService)
local Company = require(script.Parent.Company)
local DialogService = require(script.Parent.DialogService)
local Economy = require(script.Parent.Economy)
local Growth = require(script.Parent.Growth)
local JobService = require(script.Parent.JobService)
local PlayerData = require(script.Parent.PlayerData)
local PlayerUtil = require(script.Parent.PlayerUtil)

local BookingRules = require(ReplicatedStorage.Shared.BookingRules)
local Cities = require(ReplicatedStorage.Shared.Cities)
local Clients = require(ReplicatedStorage.Shared.Clients)
local Config = require(ReplicatedStorage.Shared.Config)
local EntryRules = require(ReplicatedStorage.Shared.EntryRules)
local SaveTypes = require(ReplicatedStorage.Shared.SaveTypes)

type Call = {
	kind: BookingRules.Kind,
	clientId: string, -- who to visit, or whose item is wanted
	giver: string, -- who is on the phone
	deadline: number, -- os.clock()
	held: boolean, -- waiting for someone else's job to end
	started: boolean, -- visit only: the job started in time
}

local Bookings = {}

local calls: { [Player]: Call } = {}
local nextCallAt: { [number]: number } = {} -- by user id, so rejoining does not reset the wait
local takenAt: { [string]: number } = {} -- when each client's item was last stolen
local jobStarter: Player? = nil
local started = false

local function publish(player: Player)
	local call = calls[player]
	player:SetAttribute("CallKind", if call then call.kind else nil)
	player:SetAttribute("CallClient", if call then call.clientId else nil)
	player:SetAttribute("CallGiver", if call and call.kind == "wish" then call.giver else nil)
	-- No time limit is shown once you have arrived.
	player:SetAttribute(
		"CallUntil",
		if call and not call.started then Workspace:GetServerTimeNow() + (call.deadline - os.clock()) else nil
	)
end

local function drop(player: Player, grumble: string?)
	local call = calls[player]
	if not call then
		return
	end
	calls[player] = nil
	publish(player)
	if grumble then
		DialogService.notify(player, string.format("%s: \"%s\"", call.giver, grumble), "info")
	end
end

-- Is some other player already being asked about this client?
local function taken(clientId: string): boolean
	for _, call in calls do
		if call.clientId == clientId then
			return true
		end
	end
	return false
end

local function giverOf(cityId: string): string
	local giver = Cities.byId[cityId].shady
	return if giver then giver.name else "Lucky"
end

-- Rings the player, if there is anyone who would.
local function ring(player: Player, data: SaveTypes.SaveData)
	local facts: BookingRules.Facts = {
		van = data.van,
		craftLevel = Growth.levelOf(player, "craft"),
		streetLevel = Growth.levelOf(player, "street"),
	}
	local heated = Company.heatOf(player) >= Config.HEAT_REFUSE
	local visits: { Clients.Lot } = {}
	local wishes: { Clients.Lot } = {}
	for _, lot in Clients.lots do
		if lot.kind ~= "client" or taken(lot.id) or not ClientService.canBook(lot.id) then
			continue
		end
		local needs = lot.needs
		local need: BookingRules.Need = {
			vanTier = Cities.byId[lot.city].vanTier,
			track = if needs then needs.track else nil,
			level = if needs then needs.level else nil,
		}
		-- Nobody rings from a city whose doors are still shut to you.
		local shut = not EntryRules.mayWork(lot.city, facts.craftLevel, facts.streetLevel)
		if shut or not BookingRules.canReach(facts, need) or (heated and lot.id ~= "victor") then
			continue
		end
		if (data.regulars[lot.id] or 0) >= 1 then
			table.insert(visits, lot)
		end
		local restocked = os.clock() - (takenAt[lot.id] or -math.huge) >= Config.ITEM_RESTOCK
		if lot.item and restocked and (data.loot[lot.id] or 0) == 0 then
			table.insert(wishes, lot)
		end
	end

	local street = BookingRules.onStreetPath(data.path, data.craftXp, data.streetXp)
	local kind = BookingRules.chooseKind(street, #visits, #wishes, math.random())
	if not kind then
		return
	end
	local lot = BookingRules.pick(if kind == "wish" then wishes else visits, math.random())
	if not lot then
		return
	end

	local giver = if kind == "wish" then giverOf(lot.city) else lot.name
	calls[player] = {
		kind = kind,
		clientId = lot.id,
		giver = giver,
		deadline = os.clock() + BookingRules.TIME_LIMIT,
		held = false,
		started = false,
	}
	nextCallAt[player.UserId] = os.clock() + BookingRules.GAP
	publish(player)

	local words: string
	local item = lot.item
	if kind == "wish" and item then
		words = BookingRules.wishText(item.name)
	else
		local list = lot.lines.call
		words = if list and list[1] then list[1] else "Can you come within 5 minutes?"
	end
	DialogService.notify(player, string.format("Phone, %s: \"%s\"", giver, words), "info")
end

local function updateCall(player: Player, call: Call)
	if call.started then
		-- The job ended without being handed over (abandoned, or you were caught).
		if JobService.activeClient() ~= call.clientId then
			drop(player)
		end
		return
	end
	local now = os.clock()
	if JobService.isActive() and jobStarter ~= player then
		if call.held or now >= call.deadline then
			call.held = true
			call.deadline = now + BookingRules.GRACE
			publish(player)
		end
		return
	end
	call.held = false
	if now >= call.deadline then
		drop(player, if call.kind == "wish" then "Too slow. Never mind." else "Never mind, another day then. Hmph.")
	end
end

local function tick()
	for _, player in Players:GetPlayers() do
		local data = PlayerData.get(player)
		if not data or not data.introDone then
			drop(player)
			continue
		end
		local call = calls[player]
		if call then
			updateCall(player, call)
			continue
		end
		local due = nextCallAt[player.UserId]
		if not due then
			nextCallAt[player.UserId] = os.clock() + BookingRules.FIRST_DELAY
		elseif os.clock() >= due and not JobService.isActive() and not player:GetAttribute("Carrying") then
			ring(player, data)
		end
	end
end

local function onJobStarted(clientId: string, player: Player)
	jobStarter = player
	for caller, call in calls do
		if call.kind == "visit" and call.clientId == clientId then
			call.started = call.held or os.clock() <= call.deadline
			publish(caller)
		end
	end
end

-- Pays the bonus for one finished job (never both kinds) and counts it towards "regular".
local function onJobFinished(
	clientId: string,
	players: { Player },
	stars: number,
	_stole: { [Player]: boolean },
	price: number
)
	-- Work out and clear any booking for this client first, so it can only pay once.
	local onTime: { [Player]: boolean } = {}
	for caller, call in calls do
		if call.kind == "visit" and call.clientId == clientId then
			onTime[caller] = call.started and table.find(players, caller) ~= nil
			drop(caller)
		end
	end

	local name = Clients.byId[clientId].name
	for _, player in players do
		local data = PlayerData.get(player)
		if not data then
			continue
		end
		local before = data.regulars[clientId]
		local count = BookingRules.addJob(before, stars)
		if count > 0 and count ~= before then
			data.regulars[clientId] = count
			PlayerData.changed(player)
			if count == BookingRules.REGULAR_JOBS then
				DialogService.notify(player, name .. " is now one of your regulars.", "good")
			end
		end

		local booked = if onTime[player] then BookingRules.callBonus(price, #players, stars) else 0
		if booked > 0 then
			if Economy.addCash(player, booked) then
				Company.changeReputation(BookingRules.CALL_REPUTATION)
				DialogService.notify(player, string.format("Right on time! %s adds $%d.", name, booked), "good")
			end
		else
			local extra = BookingRules.regularBonus(price, #players, stars, before)
			if extra > 0 and Economy.addCash(player, extra) then
				DialogService.notify(player, string.format("Regular's bonus from %s: $%d", name, extra), "good")
			end
		end
	end
end

local function onSold(player: Player, _value: number, sold: { [string]: number })
	local call = calls[player]
	if not call or call.kind ~= "wish" or (sold[call.clientId] or 0) < 1 then
		return
	end
	local lot = Clients.byId[call.clientId]
	local item = lot.item
	local late = not call.held and os.clock() > call.deadline
	-- It has to be sold in the caller's own city.
	if not item or late or PlayerUtil.cityOf(player) ~= lot.city then
		return
	end
	local bonus = BookingRules.wishBonus(item.value)
	drop(player) -- cleared before paying, so it can only pay once
	if Economy.addCash(player, bonus) then
		DialogService.notify(player, string.format("%s: \"Lovely.\" $%d extra.", call.giver, bonus), "good")
	end
end

-- Call after StoryService.start, which sets up the clients.
function Bookings.start()
	if started then
		return
	end
	started = true
	ClientService.onJobStarted(onJobStarted)
	ClientService.onJobFinished(onJobFinished)
	ClientService.onStolen(function(clientId)
		takenAt[clientId] = os.clock()
	end)
	ClientService.onSold(onSold)
	Players.PlayerRemoving:Connect(function(player)
		calls[player] = nil
		if jobStarter == player then
			jobStarter = nil
		end
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			local ok, problem = pcall(tick)
			if not ok then
				warn("[Bookings] " .. tostring(problem))
			end
		end
	end)
end

return Bookings
