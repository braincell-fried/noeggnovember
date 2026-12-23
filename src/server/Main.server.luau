--!strict
-- Entry point for the server. Kept tiny: it just starts each system in order.

local Company = require(script.Parent.Company)
local DialogService = require(script.Parent.DialogService)
local Economy = require(script.Parent.Economy)
local JobService = require(script.Parent.JobService)
local StoryService = require(script.Parent.StoryService)
local WorldBuilder = require(script.Parent.WorldBuilder)

local Clients = require(game:GetService("ReplicatedStorage").Shared.Clients)

Economy.start()
Company.start()
DialogService.start()
local world = WorldBuilder.build()
JobService.init()
StoryService.start(world) -- also starts the clients

local clientCount = 0
for _, lot in Clients.lots do
	if lot.kind == "client" then
		clientCount += 1
	end
end
print(string.format("[Game] Ready: %d lots, %d clients", #Clients.lots, clientCount))
