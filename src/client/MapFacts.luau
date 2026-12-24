--!strict
-- What the phone map reads from the game: where players are, and who would hire this one.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cities = require(Shared:WaitForChild("Cities"))
local Clients = require(Shared:WaitForChild("Clients"))
local EntryRules = require(Shared:WaitForChild("EntryRules"))
local Progress = require(Shared:WaitForChild("Progress"))
local SaveTypes = require(Shared:WaitForChild("SaveTypes"))

local player = Players.LocalPlayer

local MapFacts = {}

function MapFacts.rootOf(who: Player): BasePart?
	local character = who.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

function MapFacts.levels(save: SaveTypes.SaveData?): (number, number)
	if not save then
		return 1, 1
	end
	return Progress.levelOf(save.craftXp), Progress.levelOf(save.streetXp)
end

function MapFacts.myCity(): string
	local value = player:GetAttribute("City")
	return if type(value) == "string" and Cities.byId[value] then value else "rustwood"
end

-- Is this client willing to hire this player? If not, why.
function MapFacts.willHire(save: SaveTypes.SaveData?, lot: Clients.Lot): (boolean, string)
	local craft, street = MapFacts.levels(save)
	local reasons: { string } = {}
	local open = true
	if not EntryRules.mayWork(lot.city, craft, street) then
		open = false
		local need = (EntryRules.LEVEL :: { [string]: number })[lot.city]
		table.insert(reasons, string.format("Needs level %d (Craft or Street).", need))
	end
	local needs = lot.needs
	if needs and (if needs.track == "craft" then craft else street) < needs.level then
		open = false
		table.insert(reasons, string.format("Needs %s level %d.", if needs.track == "craft" then "Craft" else "Street", needs.level))
	end
	if not EntryRules.mayWork(lot.city, craft, street) then
		table.insert(reasons, "A lucky knock may win a trial.")
	end
	return open, table.concat(reasons, "\n")
end

return MapFacts
