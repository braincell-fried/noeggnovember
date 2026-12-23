--!strict
-- What the whole company (everyone on this server) shares: reputation and unlocks.
-- It also keeps each player's "heat": how much trouble they are known for.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerData = require(script.Parent.PlayerData)

local Config = require(ReplicatedStorage.Shared.Config)

local GameState = ReplicatedStorage:WaitForChild("GameState")

local Company = {}

local reputation = Config.START_REPUTATION
local washer = false
local pricing = false
local heat: { [Player]: number } = {}
local started = false
local applyKit: ((kit: string) -> ())? = nil

local function publishHeat(player: Player)
	player:SetAttribute("Heat", math.ceil(heat[player] or 0))
end

function Company.reputation(): number
	return reputation
end

function Company.changeReputation(delta: number)
	reputation = math.clamp(reputation + delta, 0, 100)
	GameState:SetAttribute("Reputation", reputation)
end

function Company.hasWasher(): boolean
	return washer
end

function Company.grantWasher()
	washer = true
	GameState:SetAttribute("HasWasher", true)
end

-- The best tools the company can use: "pro" needs the washer and someone here with a polisher.
function Company.kit(): string
	if not washer then
		return "basic"
	end
	for _, player in Players:GetPlayers() do
		local data = PlayerData.get(player)
		if data and data.polisher then
			return "pro"
		end
	end
	return "washer"
end

-- Who to tell which kit to hand out (it may ignore this while a job is running).
function Company.setKitApplier(apply: (kit: string) -> ())
	applyKit = apply
end

function Company.refreshKit()
	if applyKit then
		applyKit(Company.kit())
	end
end

function Company.pricingUnlocked(): boolean
	return pricing
end

function Company.unlockPricing()
	pricing = true
	GameState:SetAttribute("PricingUnlocked", true)
end

function Company.heatOf(player: Player): number
	return heat[player] or 0
end

function Company.addHeat(player: Player, amount: number)
	if player.Parent ~= Players then
		return
	end
	heat[player] = math.clamp((heat[player] or 0) + amount, 0, 100)
	publishHeat(player)
end

function Company.start()
	if started then
		return
	end
	started = true
	GameState:SetAttribute("Reputation", reputation)
	GameState:SetAttribute("HasWasher", washer)
	GameState:SetAttribute("PricingUnlocked", pricing)

	Players.PlayerAdded:Connect(publishHeat)
	Players.PlayerRemoving:Connect(function(player)
		heat[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		publishHeat(player)
	end

	-- One permanent loop lets heat cool off, once a second. It also notices when the kit
	-- should change (someone joined, left or bought the polisher, or a job has ended).
	task.spawn(function()
		while true do
			task.wait(1)
			Company.refreshKit()
			for player, value in heat do
				local cooled = value - Config.HEAT_DECAY
				heat[player] = if cooled > 0 then cooled else nil
				publishHeat(player)
			end
		end
	end)
end

return Company
