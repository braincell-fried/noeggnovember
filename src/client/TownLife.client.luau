--!strict
-- The town and the roads around you, only on this player's screen: passing cars, people on
-- the pavements, birds that take off when you walk up, and a cat. Nothing can be bumped into
-- or blocks a ray, everything is made once and reused, and one Heartbeat connection moves it
-- all with one BulkMoveTo. The parts live in TownKit, TownCars, TownPeople and TownAnimals.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Region = require(Shared:WaitForChild("Region"))
local DayCycle = require(Shared:WaitForChild("DayCycle"))
local TownRoutes = require(Shared:WaitForChild("TownRoutes"))
local Kit = require(script.Parent:WaitForChild("TownKit"))
local TownCars = require(script.Parent:WaitForChild("TownCars"))
local TownPeople = require(script.Parent:WaitForChild("TownPeople"))
local TownAnimals = require(script.Parent:WaitForChild("TownAnimals"))

local CHECK_SECONDS = 0.5
local LAUNCH_NEAR, LAUNCH_FAR = 70, 170 -- where new cars come from, studs from the camera
local HIDDEN = 200 -- with no road this near, the town is put away
local CITIES = { "rustwood", "maple", "neon", "goldcrest" }

local showing = false -- is there a road near enough to have any life?

local function hour(): number
	local state = ReplicatedStorage:FindFirstChild("GameState")
	local value = state and state:GetAttribute("Hour")
	return if type(value) == "number" then value else 7.8
end

local function hideAll()
	showing = false
	Kit.folder.Parent = nil
	TownCars.hide()
	TownPeople.hide()
	TownAnimals.hide()
	Kit.forgetAll()
end

-- Every half second: where we are, how busy it is, is it dark, and where things may appear.
local function check()
	local now = hour()
	Kit.place = Region.cityAt(Kit.eye.X, Kit.eye.Z) or "country"
	Kit.busy = TownRoutes.density(Kit.place, now)
	local wasDark = Kit.dark
	Kit.dark = DayCycle.isDark(now)
	if Kit.dark ~= wasDark then
		TownCars.lights()
	end

	Kit.persons = CollectionService:GetTagged("Person")
	table.clear(Kit.vans)
	local world = Workspace:FindFirstChild("World")
	for _, id in CITIES do
		local cityFolder = world and world:FindFirstChild(id)
		local model = cityFolder and cityFolder:FindFirstChild("Van")
		if model and model:IsA("Model") then
			local body = model.PrimaryPart or model:FindFirstChild("Box") :: BasePart?
			if body then
				table.insert(Kit.vans, body)
			end
		end
	end

	local road = Region.nearestRoad(Kit.eye.X, Kit.eye.Z, HIDDEN)
	if not road then
		if showing then
			hideAll()
		end
		return
	end
	if not showing then
		showing = true
		Kit.folder.Parent = Workspace
	end

	local near = TownRoutes.spots(Kit.eye.X, Kit.eye.Z, LAUNCH_NEAR, LAUNCH_FAR)
	local main: { TownRoutes.Spot } = {}
	for _, spot in near do
		if spot.road == road then
			table.insert(main, spot)
		end
	end
	TownCars.setSpots(near, main)
	local paved = TownRoutes.spots(Kit.eye.X, Kit.eye.Z, Kit.UNSEEN, 110)
	for index = #paved, 1, -1 do
		local x, z = Region.at(paved[index].road, paved[index].s)
		if not Region.cityAt(x, z) then
			table.remove(paved, index)
		end
	end
	TownPeople.setSpots(paved)
end

local nextCheck = 0

local function step(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera or dt <= 0 then
		return
	end
	dt = math.min(dt, 0.1) -- after a stutter, nothing leaps
	table.clear(Kit.moved)
	table.clear(Kit.places)
	Kit.eye = camera.CFrame.Position

	nextCheck -= dt
	if nextCheck <= 0 then
		nextCheck = CHECK_SECONDS
		check()
	end

	if showing then
		Kit.gather()
		-- walkers first: a car must see where they are
		TownPeople.step(dt)
		TownCars.step(dt)
		TownAnimals.step(dt)
	end

	if #Kit.moved > 0 then
		Workspace:BulkMoveTo(Kit.moved, Kit.places, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

Players.PlayerRemoving:Connect(function(other: Player)
	Kit.forget(other)
end)

RunService.Heartbeat:Connect(step)
