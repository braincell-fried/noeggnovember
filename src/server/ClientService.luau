--!strict
-- The clients on the street: knocking, agreeing a price, watching you work, noticing
-- theft, handing the car over, and everything that has to be tidied up afterwards.
-- Only one job runs at a time, for the whole company.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CarBuilder = require(script.Parent.CarBuilder)
local Chase = require(script.Parent.Chase)
local Company = require(script.Parent.Company)
local DialogService = require(script.Parent.DialogService)
local Economy = require(script.Parent.Economy)
local Growth = require(script.Parent.Growth)
local JobService = require(script.Parent.JobService)
local LootShapes = require(script.Parent.LootShapes)
local Npc = require(script.Parent.Npc)
local PlayerData = require(script.Parent.PlayerData)
local PlayerUtil = require(script.Parent.PlayerUtil)
local WorldBuilder = require(script.Parent.WorldBuilder)

local BookingRules = require(ReplicatedStorage.Shared.BookingRules)
local Cities = require(ReplicatedStorage.Shared.Cities)
local Clients = require(ReplicatedStorage.Shared.Clients)
local Config = require(ReplicatedStorage.Shared.Config)
local DayCycle = require(ReplicatedStorage.Shared.DayCycle)
local EntryRules = require(ReplicatedStorage.Shared.EntryRules)
local Pricing = require(ReplicatedStorage.Shared.Pricing)
local Progress = require(ReplicatedStorage.Shared.Progress)
local SaveTypes = require(ReplicatedStorage.Shared.SaveTypes)
local Suspicion = require(ReplicatedStorage.Shared.Suspicion)

local JobState = ReplicatedStorage:WaitForChild("JobState")
local JobEvent = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("JobEvent") :: RemoteEvent
local GameState = ReplicatedStorage:WaitForChild("GameState")

local TICK = 0.1
local SIGHT_RANGE = 40
local SIGHT_HALF_ANGLE = 55
local CHAT_LEAVE_DISTANCE = 12
local CHAT_COOLDOWN = 6
local REFUSE_WAIT = 30
local STASH_TIME = 3
local WALK_SPEED = 6
local CHASE_SPEED = 14

-- The hour and weather the server publishes in GameState (nil until they are set).
local function dayEffects(): DayCycle.Effects
	local hour = GameState:GetAttribute("Hour")
	local weather = GameState:GetAttribute("Weather")
	return DayCycle.effects(
		if type(hour) == "number" then hour else nil,
		if type(weather) == "string" then weather else nil
	)
end

-- A regular has done 3 good jobs for this client (Bookings counts them).
local function isRegular(data: SaveTypes.SaveData, clientId: string): boolean
	return BookingRules.isRegular(data.regulars[clientId])
end

export type Availability = "open" | "early" | "busy"

export type Hooks = {
	availability: (clientId: string, player: Player) -> Availability,
	-- Return true if the story handled this knock itself.
	intercept: (clientId: string, player: Player) -> boolean,
	onAccepted: (clientId: string, player: Player) -> (),
	-- players are the ones who were paid, starter is who agreed the job.
	onFinished: (clientId: string, players: { Player }, starter: Player) -> (),
	-- blamed is false when the owner only got fed up with an unattended car.
	onCaught: (clientId: string, blamed: boolean, culprit: Player?) -> (),
	onStole: (clientId: string, player: Player) -> (),
}

-- One client household.
type Client = {
	data: Clients.Lot,
	record: WorldBuilder.Lot,
	npc: Npc.Npc,
	doorPrompt: ProximityPrompt,
	chatPrompt: ProximityPrompt,
	itemPrompt: ProximityPrompt,
	itemPart: BasePart, -- the valuable on the pedestal
	cooldownUntil: number, -- car still clean
	bannedUntil: number,
	refusedUntil: number,
	restockAt: number, -- when a stolen valuable has been replaced
	epoch: number, -- goes up whenever a job starts or ends, to cancel old delayed actions
	lines: number, -- picks the next line in turn
}

-- The one running job.
type Job = {
	client: Client,
	starter: Player,
	kit: string,
	thieves: { [Player]: boolean }, -- who stashed something during this job
	price: number,
	ended: boolean,
	carrier: Player?, -- who is holding the item
	carried: BasePart?,
	stolen: boolean, -- the item has been stashed
	outside: number, -- seconds the carrier has been out of the house
	awaySince: number?,
	meter: number,
	culprit: Player?, -- last player seen misbehaving
	waypoint: number,
	walking: boolean,
	pauseUntil: number,
	chatPlayer: Player?,
	chatUntil: number,
	chatReadyAt: number,
}

local LOST_AFTER = 4 -- looks without seeing where they went, 0.3 seconds apart

local ClientService = {}

local clients: { [string]: Client } = {}
local job: Job? = nil
local tries: { [string]: number } = {} -- the game day of each lucky try, by user and client
local hooks: Hooks? = nil
type FinishedListener = (
	clientId: string,
	players: { Player },
	stars: number,
	stole: { [Player]: boolean },
	price: number
) -> ()
type SoldListener = (player: Player, value: number, sold: { [string]: number }) -> ()

local startedListeners: { (clientId: string, player: Player) -> () } = {}
local finishedListeners: { FinishedListener } = {}
local stoleListeners: { (clientId: string, player: Player) -> () } = {}
local soldListeners: { SoldListener } = {}

-- The next line of one kind, taken in turn.
local function line(client: Client, kind: string): string
	local list = client.data.lines[kind]
	if not list or #list == 0 then
		return "..."
	end
	client.lines += 1
	return list[client.lines % #list + 1]
end

local function tell(client: Client, player: Player, text: string)
	DialogService.ask(player, { speaker = client.data.name, text = text, options = { "OK" } }, function() end)
end

local function setPrompts(client: Client, working: boolean)
	client.doorPrompt.ActionText = if working then "Hand over the car" else "Knock"
	client.chatPrompt.Enabled = working
	client.itemPrompt.Enabled = working and os.clock() >= client.restockAt
end

-- Puts the valuable back on its pedestal, unless it was stolen a short while ago.
local function restoreItem(client: Client)
	client.itemPart.Transparency = if os.clock() >= client.restockAt then 0 else 1
end

-- Takes the item out of the carrier's hands (if anyone has it).
local function dropCarried(current: Job)
	local carried = current.carried
	if carried then
		carried:Destroy()
		current.carried = nil
	end
	local carrier = current.carrier
	if carrier then
		carrier:SetAttribute("Carrying", nil)
		current.carrier = nil
	end
	current.outside = 0
end

-- Moves anyone still inside out to the front yard, then shuts the door.
function ClientService.closeUp(clientId: string)
	local client = clients[clientId]
	if not client or (job and job.client == client) then
		return
	end
	local record = client.record
	-- Close first, so the door is back in its doorway when we look for people standing there.
	WorldBuilder.setDoorOpen(record, false)
	for _, player in Players:GetPlayers() do
		local root = PlayerUtil.aliveRoot(player)
		local character = player.Character
		-- Also catch someone standing in the doorway itself, or they could end up locked in.
		if root and character then
			local nearDoor = (root.Position - record.door.Position).Magnitude < 3
			if nearDoor or record.isInside(root.Position) then
				character:PivotTo(CFrame.new(record.frontYard + Vector3.new(0, 3, 0)))
			end
		end
	end
end

-- Sends the owner back indoors and closes the door a little later.
local function goHome(client: Client)
	local epoch = client.epoch
	local record = client.record
	client.npc:swing(false)
	local path = { record.doorInside }
	local closeAfter = 6
	local start = client.npc.root.Position
	if not record.isInside(start) then
		path = WorldBuilder.route(start, record.frontYard)
		table.insert(path, record.doorInside)
		WorldBuilder.setDoorOpen(record, true)
		-- After a long chase the walk home takes a while: keep the door open until they are in.
		local distance, last = 0, start
		for _, point in path do
			distance += (point - last).Magnitude
			last = point
		end
		closeAfter = math.max(closeAfter, distance / WALK_SPEED + 1)
	end
	client.npc:walk(path, WALK_SPEED, function()
		if client.epoch == epoch then
			client.npc:face(record.frontYard)
		end
	end)
	task.delay(closeAfter, function()
		if client.epoch == epoch then
			ClientService.closeUp(client.data.id)
		end
	end)
end

local function publishMeter(value: number, name: string)
	GameState:SetAttribute("Suspicion", value)
	GameState:SetAttribute("SuspicionName", name)
end

-- Removes everything that belongs to the running job. Does not pay or punish.
local function clearJob(current: Job)
	current.ended = true
	job = nil
	local client = current.client
	client.epoch += 1
	if JobService.activeClient() == client.data.id then
		JobService.stop()
	end
	dropCarried(current)
	restoreItem(client)
	setPrompts(client, false)
	client.npc:meter(nil)
	client.npc:stop()
	publishMeter(-1, "")
end

-- Dirties the car again after a wait, unless something else has happened to this client.
local function dirtyLater(client: Client, seconds: number)
	local epoch = client.epoch
	task.delay(seconds, function()
		if client.epoch == epoch then
			JobService.makeDirty(client.data.id)
		end
	end)
end

-- Gives up on a job with no result (everyone left, or something broke).
local function abortJob()
	local current = job
	if not current then
		return
	end
	local client = current.client
	clearJob(current)
	JobService.makeDirty(client.data.id)
	goHome(client)
end

-- Hand over --------------------------------------------------------------

local function finishJob(current: Job, player: Player)
	-- Marked first, so a job can only ever be paid once.
	if current.ended or job ~= current then
		return
	end
	current.ended = true

	local client = current.client
	local quality = JobService.quality()
	local payees = JobService.contributors()
	if #payees == 0 then
		payees = { player } -- the people who did the work have left
	end

	local fair = client.data.fair or 0
	local stars = Pricing.stars(quality, current.price, fair)
	local pay, tip = Pricing.payout(quality, current.price, stars)
	local share = Pricing.split(pay + tip, #payees)

	local proKit = current.kit == "pro"
	local stole = table.clone(current.thieves)
	-- Rain adds 10% for the mud. Read once, here, when the car is handed over.
	local weatherPay = dayEffects().pay

	clearJob(current)
	client.cooldownUntil = os.clock() + Config.JOB_COOLDOWN
	JobService.makeClean(client.data.id)
	dirtyLater(client, Config.JOB_COOLDOWN)

	Company.changeReputation(Pricing.reputationChange(stars))
	for _, payee in payees do
		-- Each worker's own bonuses apply to their share. jobPaid uses up the wax, so it comes after.
		local amount = math.floor(share * Growth.payMultiplier(payee, proKit) * weatherPay)
		if amount > 0 and Economy.addCash(payee, amount) then
			JobEvent:FireClient(payee, "JobDone", amount)
		end
		Growth.jobPaid(payee, { city = client.data.city, stars = stars })
	end

	local reviews = (if GameState:GetAttribute("Weather") == "rain" then Clients.reviewsRain else Clients.reviews)[stars]
	local review = reviews[math.random(#reviews)]
	DialogService.notifyAll(
		string.format("%s %s \"%s\"", client.data.name, string.rep("★", stars), review),
		if stars >= 3 then "good" else "bad"
	)
	print(string.format(
		"[Job] Handed over: %s, %d%%, %d stars, paid %d to %d player(s)",
		client.data.name,
		quality,
		stars,
		share,
		#payees
	))

	goHome(client)
	local h = hooks
	if h then
		h.onFinished(client.data.id, payees, current.starter)
	end
	for _, listener in finishedListeners do
		task.spawn(listener, client.data.id, payees, stars, stole, current.price)
	end
end

local function handOver(current: Job, player: Player)
	if current.ended then
		return
	end
	local client = current.client
	if JobService.quality() <= 0 and #JobService.contributors() == 0 then
		tell(client, player, "You haven't done anything yet! The car is exactly as filthy.")
		return
	end
	if JobService.isComplete() then
		finishJob(current, player)
		return
	end
	DialogService.ask(player, {
		speaker = client.data.name,
		text = string.format("It's only %d%% done. Hand it over anyway?", JobService.quality()),
		options = { "Hand it over", "Keep working" },
	}, function(choice)
		if choice ~= 1 then
			return
		end
		if job ~= current or not PlayerUtil.isNear(player, client.record.doorstep.Position, Config.HANDOVER_DISTANCE) then
			return
		end
		finishJob(current, player)
	end)
end

-- Starting a job -----------------------------------------------------------

-- Is this player below the level of the client's city?
local function tooSmallFor(client: Client, player: Player): boolean
	return not EntryRules.mayWork(client.data.city, Growth.levelOf(player, "craft"), Growth.levelOf(player, "street"))
end

-- Why this client will not take a new job from this player right now, or nil if they will.
-- A lucky trial overlooks the city's level and the client's own needs, nothing else.
local function refusalFor(client: Client, player: Player, trial: boolean?): string?
	local h = hooks
	if not h then
		return "..."
	end
	if PlayerUtil.cityOf(player) ~= client.data.city then
		return "One second, I'm still finding my glasses. Knock again!" -- Travel notes a new city once a second
	end
	local availability = h.availability(client.data.id, player)
	local now = os.clock()
	local needs = client.data.needs
	if availability == "early" then
		return line(client, "early")
	elseif not trial and tooSmallFor(client, player) then
		local need = (EntryRules.LEVEL :: { [string]: number })[client.data.city]
		return string.format("%s (Craft or Street level %d needed)", line(client, "tooSmall"), need)
	elseif not trial and needs and Growth.levelOf(player, needs.track) < needs.level then
		return string.format(
			"%s (%s level %d needed)",
			line(client, "locked"),
			if needs.track == "craft" then "Craft" else "Street",
			needs.level
		)
	elseif now < client.bannedUntil then
		return line(client, "banned")
	elseif availability == "busy" or job then
		return line(client, "busy")
	elseif now < client.cooldownUntil then
		return "My car is still sparkling! Try me again in a minute."
	elseif now < client.refusedUntil then
		return "Not after that price. Give me a minute."
	elseif client.data.id ~= "victor" and Company.heatOf(player) >= Config.HEAT_REFUSE then
		return "I've heard about you. Not today."
	end
	return nil
end

local function accept(client: Client, player: Player, price: number, trial: boolean?)
	-- Everything is checked again: the dialog may have been open for a while.
	if not PlayerUtil.isNear(player, client.record.doorstep.Position, Config.HANDOVER_DISTANCE) then
		return
	end
	local refusal = refusalFor(client, player, trial)
	if refusal then
		tell(client, player, refusal)
		return
	end
	local kit = Company.kit()
	if not JobService.start(client.data.id, client.data.name, kit) then
		DialogService.notify(player, "The job could not start. Try again.", "bad")
		return
	end
	client.epoch += 1
	job = {
		client = client,
		starter = player,
		kit = kit,
		thieves = {},
		price = price,
		ended = false,
		carrier = nil,
		carried = nil,
		stolen = false,
		outside = 0,
		awaySince = nil,
		meter = 0,
		culprit = nil,
		waypoint = 1,
		walking = false,
		pauseUntil = os.clock() + 2,
		chatPlayer = nil,
		chatUntil = 0,
		chatReadyAt = 0,
	}
	client.npc:stop()
	client.npc:swing(false)
	client.npc:place(client.record.doorInside)
	WorldBuilder.setDoorOpen(client.record, true)
	restoreItem(client)
	setPrompts(client, true)
	publishMeter(0, client.data.name)
	print("[Job] Started: " .. client.data.name)
	local h = hooks
	if h then
		h.onAccepted(client.data.id, player)
	end
	for _, listener in startedListeners do
		task.spawn(listener, client.data.id, player)
	end
end

-- One job for half the fair price, with nothing to quote.
local function offerTrial(client: Client, player: Player)
	local price = EntryRules.trialPrice(client.data.fair or 0)
	DialogService.ask(player, {
		speaker = client.data.name,
		text = (string.gsub(line(client, "lucky"), "%$PRICE", "$" .. price)),
		options = { string.format("Try it ($%d)", price), "Not now" },
	}, function(choice)
		if choice == 1 then
			accept(client, player, price, true)
		end
	end)
end

local function offer(client: Client, player: Player)
	-- The lucky break. Only asked when nothing else stands in the way, so no try is wasted.
	if client.data.kind == "client" and tooSmallFor(client, player) and not refusalFor(client, player, true) then
		local key = player.UserId .. ":" .. client.data.id
		if EntryRules.tryLuck(tries, key, EntryRules.day(os.clock()), math.random(), Company.reputation()) then
			offerTrial(client, player)
			return
		end
	end
	local refusal = refusalFor(client, player)
	if refusal then
		tell(client, player, refusal)
		return
	end
	local fair = client.data.fair or 0
	local greeting = line(client, "offer")
	local data = PlayerData.get(player)
	if client.data.id == "victor" and client.data.lines.badGreet and GameState:GetAttribute("Path") == "bad" then
		greeting = line(client, "badGreet")
	elseif data and data.introDone then
		-- After the story intro only: a regular gets a warm line, otherwise the time and weather greet you.
		local hour = GameState:GetAttribute("Hour")
		local weather = GameState:GetAttribute("Weather")
		local kind = if type(hour) == "number" and type(weather) == "string" then DayCycle.greeting(hour, weather) else nil
		if isRegular(data, client.data.id) then
			greeting = line(client, "regular")
		elseif kind then
			greeting = line(client, kind)
		end
	end
	greeting = (string.gsub(greeting, "%$PRICE", "$" .. fair))

	if not Company.pricingUnlocked() then
		DialogService.ask(player, {
			speaker = client.data.name,
			text = greeting,
			options = { string.format("Take the job ($%d)", fair), "Not now" },
		}, function(choice)
			if choice == 1 then
				accept(client, player, fair)
			end
		end)
		return
	end

	local low, high, step = Pricing.quoteRange(fair)
	DialogService.ask(player, {
		speaker = client.data.name,
		-- Some greetings already name the fair price.
		text = greeting .. (if string.find(greeting, "$" .. fair, 1, true) then " Or name your price." else " What's your price?"),
		quote = { min = low, max = high, step = step, suggested = math.clamp(low + math.floor((fair - low) / step) * step, low, high) },
	}, function(quote)
		if not Pricing.isValidQuote(fair, quote) then
			return
		end
		local answer, amount = Pricing.answer(fair, Company.reputation(), quote)
		if answer == "accept" then
			accept(client, player, amount)
		elseif answer == "counter" then
			DialogService.ask(player, {
				speaker = client.data.name,
				text = string.format("$%d? Too steep. I'll do $%d.", quote, amount),
				options = { string.format("Accept $%d", amount), "Decline" },
			}, function(choice)
				if choice == 1 then
					accept(client, player, amount)
				end
			end)
		else
			client.refusedUntil = os.clock() + REFUSE_WAIT
			tell(client, player, string.format("$%d?! I could buy a new car. Goodbye.", quote))
		end
	end)
end

local function onDoor(client: Client, player: Player)
	local current = job
	if current and current.client == client then
		handOver(current, player)
		return
	end
	local h = hooks
	if h and h.intercept(client.data.id, player) then
		return
	end
	offer(client, player)
end

-- Chat and theft ------------------------------------------------------------

local function onChat(client: Client, player: Player)
	local current = job
	local now = os.clock()
	if not current or current.client ~= client or current.chatPlayer or now < current.chatReadyAt then
		return
	end
	current.chatPlayer = player
	current.chatUntil = now + Config.CHAT_TIME
	current.walking = false
	client.npc:stop()
	client.npc:say(line(client, "chat"), Config.CHAT_TIME)
end

local function onTake(client: Client, player: Player)
	local current = job
	local root = PlayerUtil.aliveRoot(player)
	local item = client.data.item
	if not current or current.client ~= client or not root or not item then
		return
	end
	if current.carrier or current.stolen then
		return
	end
	-- The button also reaches through the walls, so being close is not enough.
	if not client.record.isInside(root.Position) then
		DialogService.notify(player, "You have to go inside to reach that.", "info")
		return
	end
	local part = Instance.new("Part")
	part.Name = "CarriedItem"
	part.Size = item.size
	part.Color = item.color
	part.Material = Enum.Material.SmoothPlastic
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CFrame = root.CFrame * CFrame.new(0, 0, -1.2)
	LootShapes.dress(part, item.name)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = part
	weld.Parent = part
	part.Parent = root.Parent

	current.carrier = player
	current.carried = part
	current.outside = 0
	client.itemPart.Transparency = 1
	client.itemPrompt.Enabled = false
	player:SetAttribute("Carrying", item.name)
end

-- Has the carrier got away with it, or lost the item?
local function updateCarried(current: Job, dt: number)
	local carrier = current.carrier
	if not carrier then
		return
	end
	local client = current.client
	local root = PlayerUtil.aliveRoot(carrier)
	local carried = current.carried
	if not root or not carried or not carried:IsDescendantOf(Workspace) then
		-- Died, left or respawned: the item goes back.
		dropCarried(current)
		restoreItem(client)
		client.itemPrompt.Enabled = true
		return
	end
	if client.record.isInside(root.Position) then
		current.outside = 0
		return
	end
	current.outside += dt
	local item = client.data.item
	if current.outside < STASH_TIME or not item then
		return
	end
	dropCarried(current)
	current.stolen = true
	client.restockAt = os.clock() + Config.ITEM_RESTOCK
	current.thieves[carrier] = true
	local city = Cities.byId[client.data.city]
	Growth.addLoot(carrier, client.data.id)
	Growth.addXp(carrier, "street", Progress.stealXp(city.tier))
	DialogService.notify(carrier, string.format("You stashed the %s.", item.name), "info")
	local h = hooks
	if h then
		h.onStole(client.data.id, carrier)
	end
	for _, listener in stoleListeners do
		task.spawn(listener, client.data.id, carrier)
	end
end

-- The meter is full.
local function caught(current: Job)
	if current.ended or job ~= current then
		return
	end
	local client = current.client
	local culprit = current.culprit
	-- Nobody was seen doing anything wrong: the owner is annoyed, not robbed.
	local blamed = culprit ~= nil
	if culprit and not PlayerUtil.aliveRoot(culprit) then
		culprit = nil
	end
	local npc = client.npc
	local record = client.record
	local wasInside = record.isInside(npc.root.Position)

	clearJob(current)
	local ban = if client.data.id == "victor" or not blamed then Config.MISSION_BAN else Config.CAUGHT_BAN
	client.bannedUntil = os.clock() + ban
	dirtyLater(client, ban)
	Company.changeReputation(if blamed then -15 else -5)

	local shout = if blamed then line(client, "caught") else "Hello? Is anyone actually cleaning my car?"
	npc:say(shout, 4)
	print((if blamed then "[Job] Caught: " else "[Job] Abandoned: ") .. client.data.name)

	local h = hooks
	if h then
		h.onCaught(client.data.id, blamed, current.culprit)
	end

	if not culprit then
		DialogService.notifyAll(client.data.name .. " got tired of waiting. The job is off for now.", "bad")
		goHome(client)
		return
	end

	Company.addHeat(culprit, 35)
	DialogService.notifyAll(string.format("%s caught %s! The job is off.", client.data.name, culprit.DisplayName), "bad")

	local epoch = client.epoch
	local target: Player = culprit
	npc:swing(true)
	-- Their footsteps count from the first moment, also while the owner is still indoors.
	local trail: Chase.Trail = {}
	local chasing = true
	local latest = os.clock() + Config.CHASE_TIME * 2
	task.spawn(function()
		while chasing and client.epoch == epoch and os.clock() < latest do
			local root = PlayerUtil.aliveRoot(target)
			if root then
				Chase.note(trail, root.Position)
			end
			task.wait(0.15)
		end
	end)
	local function follow()
		local deadline = os.clock() + Config.CHASE_TIME
		task.spawn(function()
			local lost = 0
			while client.epoch == epoch and os.clock() < deadline and lost < LOST_AFTER do
				local root = PlayerUtil.aliveRoot(target)
				if not root then
					break
				end
				lost = if Chase.step(npc, trail, root.Position, CHASE_SPEED) then 0 else lost + 1
				task.wait(0.3)
			end
			chasing = false
			if client.epoch == epoch then
				npc:stop()
				goHome(client)
			end
		end)
	end
	if wasInside then
		-- Out through the doorway first, so they don't walk through the wall.
		WorldBuilder.setDoorOpen(record, true)
		npc:walk({ record.doorInside, record.frontYard }, CHASE_SPEED, function()
			if client.epoch == epoch then
				follow()
			end
		end)
	else
		follow()
	end
end

-- The watching loop -----------------------------------------------------------

-- Walks the owner around the house, or keeps them facing whoever is chatting.
local function updateOwner(current: Job, now: number)
	local client = current.client
	local npc = client.npc
	local chatter = current.chatPlayer
	if chatter then
		local root = PlayerUtil.aliveRoot(chatter)
		local far = not root or (root.Position - npc.root.Position).Magnitude > CHAT_LEAVE_DISTANCE
		if not root or far or now >= current.chatUntil then
			current.chatPlayer = nil
			current.chatReadyAt = now + CHAT_COOLDOWN
			current.pauseUntil = now
		else
			npc:face(root.Position)
		end
		return
	end
	if current.walking or now < current.pauseUntil then
		return
	end
	current.waypoint = current.waypoint % #client.record.waypoints + 1
	local index = current.waypoint
	current.walking = true
	npc:walk({ client.record.waypoints[index] }, WALK_SPEED, function()
		if job ~= current then
			return
		end
		current.walking = false
		current.pauseUntil = os.clock() + 2 + math.random() * 2
		-- The second spot is by the window: look at the car.
		local centre = JobService.carCentre(client.data.id)
		if index == 2 and centre then
			npc:face(centre)
		elseif index == 3 then
			-- From the back of the house they glance back at the front door.
			npc:face(client.record.doorInside)
		end
	end)
end

local GLASS_LIMIT = 8 -- most window panes one sight check will look through

-- Can the owner see this root part? Only walls and doors block the view.
-- Window glass does not block it, and at night the owner sees less far.
local function canSee(client: Client, root: BasePart): boolean
	local eye = client.npc:eye()
	local look = client.npc:look()
	local position = root.Position
	local effects = dayEffects()
	if
		not Suspicion.canSee(
			{ x = eye.X, y = eye.Y, z = eye.Z },
			{ x = look.X, z = look.Z },
			{ x = position.X, y = position.Y, z = position.Z },
			SIGHT_RANGE * effects.sight,
			SIGHT_HALF_ANGLE
		)
	then
		return false
	end
	local house = client.record.pedestal.Parent
	local ignore: { Instance } = { client.itemPart }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local car = JobService.carModel(client.data.id)
	if car then
		table.insert(ignore, car)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	-- Glass panes in their own house are skipped one by one. Roblox still hits them (CanCollide is on).
	for _ = 1, GLASS_LIMIT do
		local hit = Workspace:Raycast(eye, position - eye, params)
		if hit == nil then
			return true
		end
		if hit.Instance.Name ~= "Glass" or house == nil or not hit.Instance:IsDescendantOf(house) then
			return false
		end
		table.insert(ignore, hit.Instance)
		params.FilterDescendantsInstances = ignore
	end
	return false
end

local function updateSuspicion(current: Job, now: number, dt: number)
	local client = current.client
	local centre = JobService.carCentre(client.data.id)
	local seenInside, seenCarrying, someoneNear = false, false, false
	local heat = 0
	-- How quickly the worst-behaved (least street-wise) person on view is noticed.
	local factor: number? = nil

	for _, player in Players:GetPlayers() do
		local root = PlayerUtil.aliveRoot(player)
		if not root then
			continue
		end
		if centre and (root.Position - centre).Magnitude <= Config.AWAY_DISTANCE then
			someoneNear = true
		end
		if not canSee(client, root) then
			continue
		end
		heat = math.max(heat, Company.heatOf(player))
		local carrying = current.carrier == player
		local inside = current.chatPlayer ~= player and client.record.isInside(root.Position)
		if carrying then
			seenCarrying = true
			current.culprit = player
		elseif inside then
			current.culprit = player
		end
		seenInside = seenInside or inside
		if carrying or inside then
			local own = Progress.suspicionFactor(Growth.levelOf(player, "street"))
			factor = math.max(factor or 0, own)
		end
	end

	if someoneNear then
		current.awaySince = nil
	elseif not current.awaySince then
		current.awaySince = now
	end
	local since = current.awaySince
	local away = since ~= nil and now - since >= Config.AWAY_GRACE
	if away and not seenInside and not seenCarrying then
		current.culprit = nil -- the car being left alone fills the meter now, not something seen earlier
	end

	local nextMeter = Suspicion.step(
		current.meter,
		{ seenInside = seenInside, seenCarrying = seenCarrying, away = away, heat = heat },
		dt
	)
	if nextMeter > current.meter then
		nextMeter = current.meter + (nextMeter - current.meter) * (factor or 1)
	end
	current.meter = nextMeter
	if current.meter <= 0 then
		current.culprit = nil
	end
	local shown = math.floor(current.meter)
	client.npc:meter(shown)
	publishMeter(shown, client.data.name)
	if Suspicion.isCaught(current.meter) then
		caught(current)
	end
end

local function tick(dt: number)
	local current = job
	if not current then
		return
	end
	if #Players:GetPlayers() == 0 or JobService.activeClient() ~= current.client.data.id then
		abortJob()
		return
	end
	local now = os.clock()
	updateCarried(current, dt)
	if job ~= current then
		return
	end
	updateOwner(current, now)
	updateSuspicion(current, now, dt)
end

-- Public -------------------------------------------------------------------

function ClientService.npcOf(clientId: string): Npc.Npc?
	local client = clients[clientId]
	return if client then client.npc else nil
end

-- Changes whenever a job starts or ends for this client.
function ClientService.epoch(clientId: string): number
	local client = clients[clientId]
	return if client then client.epoch else 0
end

-- Other systems can follow what happens in jobs.
function ClientService.onJobStarted(listener: (clientId: string, player: Player) -> ())
	table.insert(startedListeners, listener)
end

-- price is what was agreed for the whole job.
function ClientService.onJobFinished(listener: FinishedListener)
	table.insert(finishedListeners, listener)
end

function ClientService.onStolen(listener: (clientId: string, player: Player) -> ())
	table.insert(stoleListeners, listener)
end

-- sold is what was in the stash: client id -> how many of their item.
function ClientService.onSold(listener: SoldListener)
	table.insert(soldListeners, listener)
end

-- Could a job for this client be booked right now? (Story and level rules are not checked.)
function ClientService.canBook(clientId: string): boolean
	local client = clients[clientId]
	local now = os.clock()
	return client ~= nil
		and (job == nil or job.client ~= client)
		and now >= client.bannedUntil
		and now >= client.refusedUntil
		and now >= client.cooldownUntil
end

-- Sells the player's whole stash (to Lucky or a shady giver). Returns what it paid.
function ClientService.sellLoot(player: Player): number
	local data = PlayerData.get(player)
	local sold = if data then table.clone(data.loot) else {}
	local paid = Growth.sellLoot(player)
	if paid > 0 then
		DialogService.notify(player, string.format("Sold your loot for $%d.", paid), "good")
		for _, listener in soldListeners do
			task.spawn(listener, player, paid, sold)
		end
	end
	return paid
end

local carFolder = Instance.new("Folder")
carFolder.Name = "Jobs"
local readyCities: { [string]: boolean } = {} -- the cars are there
local wantedCities: { [string]: boolean } = {} -- somebody is there or on the way

-- Builds the clients' cars in one city. Each car is about 160 parts, so a city gets its cars
-- just before the first visitor arrives instead of when the server starts.
function ClientService.prepareCity(cityId: string)
	wantedCities[cityId] = true
	-- A city that is still being built gets its cars when its houses stand.
	if readyCities[cityId] or not WorldBuilder.isReady(cityId) then
		return
	end
	readyCities[cityId] = true
	for id, client in clients do
		local data, record = client.data, client.record
		if data.city == cityId then
			local carX = data.houseSize.X / 2 + 8
			local place = record.cframe * CFrame.new(carX, 0, 16) -- on the driveway, nose to the street
			local model, body, tires =
				CarBuilder.build(place, data.carColor or Color3.new(0.5, 0.5, 0.5), carFolder, id)
			model.Name = "Car_" .. id
			JobService.prepare(id, model, body, tires)
		end
	end
end

local function setupClient(data: Clients.Lot, record: WorldBuilder.Lot)
	local npc = Npc.new(data.name, record.doorInside, {
		shirt = data.color:Lerp(Color3.new(0, 0, 0), 0.25),
		hair = if data.id == "rosa" then Color3.fromRGB(210, 210, 215) else Color3.fromRGB(70, 45, 30),
		purse = if data.id == "rosa" then Color3.fromRGB(140, 40, 90) else nil,
	})
	npc:face(record.frontYard)

	local item = data.item
	local size = if item then item.size else Vector3.one
	local itemPart = Instance.new("Part")
	itemPart.Name = "Valuable_" .. data.id
	itemPart.Size = size
	itemPart.Color = if item then item.color else Color3.new(1, 1, 1)
	itemPart.Material = Enum.Material.SmoothPlastic
	itemPart.Anchored = true
	itemPart.CanCollide = false
	itemPart.CanQuery = false
	itemPart.CFrame = record.pedestal.CFrame * CFrame.new(0, record.pedestal.Size.Y / 2 + size.Y / 2, 0)
	itemPart.Parent = record.pedestal.Parent
	if item then
		LootShapes.dress(itemPart, item.name)
	end

	local client: Client = {
		data = data,
		record = record,
		npc = npc,
		doorPrompt = PlayerUtil.makePrompt(record.doorstep, "Knock", data.name, 0),
		chatPrompt = PlayerUtil.makePrompt(npc.root, "Chat", data.name, 0),
		itemPrompt = PlayerUtil.makePrompt(itemPart, "Take the " .. (if item then item.name else "item"), "", 1.5),
		itemPart = itemPart,
		cooldownUntil = 0,
		bannedUntil = 0,
		refusedUntil = 0,
		restockAt = 0,
		epoch = 0,
		lines = 0,
	}
	-- A different key and a different spot on screen, so the chat prompt never hides the door prompt.
	client.chatPrompt.KeyboardKeyCode = Enum.KeyCode.F
	client.chatPrompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	client.chatPrompt.UIOffset = Vector2.new(0, 80)
	setPrompts(client, false)
	clients[data.id] = client

	PlayerUtil.onPrompt(client.doorPrompt, function(player)
		onDoor(client, player)
	end)
	PlayerUtil.onPrompt(client.chatPrompt, function(player)
		onChat(client, player)
	end)
	PlayerUtil.onPrompt(client.itemPrompt, function(player)
		onTake(client, player)
	end)
end

function ClientService.start(world: WorldBuilder.World, newHooks: Hooks)
	hooks = newHooks
	publishMeter(-1, "")

	carFolder.Parent = Workspace
	WorldBuilder.onCityReady(function(cityId)
		for _, data in Clients.lots do
			if data.kind == "client" and data.city == cityId then
				setupClient(data, world.lots[data.id])
			end
		end
		if wantedCities[cityId] then
			ClientService.prepareCity(cityId)
		end
	end)
	-- Everyone starts in the first city; Travel asks for the others when somebody goes there.
	ClientService.prepareCity(Cities.list[1].id)

	Company.setKitApplier(function(kit)
		if JobState:GetAttribute("Kit") ~= kit then
			JobService.setKit(kit) -- refused while a job is running
		end
	end)

	-- Giving a stolen thing back makes that client forgive the company.
	Growth.onReturned(function(_player, lotId)
		local client = clients[lotId]
		if not client then
			return
		end
		client.refusedUntil = 0
		if client.bannedUntil > os.clock() then
			client.bannedUntil = 0
			JobService.makeDirty(lotId)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		local current = job
		if not current then
			return
		end
		current.thieves[player] = nil
		if current.carrier == player then
			dropCarried(current)
			restoreItem(current.client)
			current.client.itemPrompt.Enabled = true
		end
		if current.culprit == player then
			current.culprit = nil
		end
		if current.chatPlayer == player then
			current.chatPlayer = nil
		end
		-- The leaving player may still be listed at this moment.
		for _, other in Players:GetPlayers() do
			if other ~= player then
				return
			end
		end
		abortJob()
	end)

	-- One permanent loop drives the running job. An error ends the job instead of jamming it.
	task.spawn(function()
		while true do
			local dt = task.wait(TICK)
			local ok, problem = pcall(tick, dt)
			if not ok then
				warn("[Job] Tick failed, job reset: " .. tostring(problem))
				pcall(abortJob)
			end
		end
	end)
end

return ClientService
