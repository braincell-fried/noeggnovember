--!strict
-- Entry point for the server. Kept tiny: it just starts each system in order.

local Actions = require(script.Parent.Actions)
local Company = require(script.Parent.Company)
local DialogService = require(script.Parent.DialogService)
local Economy = require(script.Parent.Economy)
local FarmYard = require(script.Parent.FarmYard)
local Growth = require(script.Parent.Growth)
local JobService = require(script.Parent.JobService)
local MissionService = require(script.Parent.MissionService)
local PlayerData = require(script.Parent.PlayerData)
local StoryService = require(script.Parent.StoryService)
local Travel = require(script.Parent.Travel)
local WorldBuilder = require(script.Parent.WorldBuilder)

local Clients = require(game:GetService("ReplicatedStorage").Shared.Clients)

Economy.start()
Company.start()
DialogService.start()
Actions.start()
PlayerData.start()
Growth.start()
local world = WorldBuilder.build()
JobService.init()
StoryService.start(world) -- also starts the clients
MissionService.start(world)
Travel.start(world)
FarmYard.start()

local clientCount = 0
for _, lot in Clients.lots do
	if lot.kind == "client" then
		clientCount += 1
	end
end
print(string.format("[Game] Ready: %d lots, %d clients", #Clients.lots, clientCount))
