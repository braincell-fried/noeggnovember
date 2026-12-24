--!strict
-- Small moving things, only on this player's screen: dust, petals, sparks or leaves drifting
-- around the camera, and fish in the river, the lake, the sea, the ponds and the fountains. Every part is made once and
-- reused, and one Heartbeat connection moves them all.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Mood = require(Shared:WaitForChild("Mood"))
local Region = require(Shared:WaitForChild("Region"))
local TownRoutes = require(Shared:WaitForChild("TownRoutes"))

local AIR_TOUCH = 8
local AIR_OTHER = 18
local AIR_NEAR = 5 -- never closer than this to the camera
local AIR_FAR = 34
local FISH_TOUCH = 4
local FISH_OTHER = 8
local FISH_RANGE = 130
local CHECK_SECONDS = 0.25

local random = Random.new(5)

local folder = Instance.new("Folder")
folder.Name = "LookLife"
local airFolder = Instance.new("Folder")
airFolder.Name = "Air"
local fishFolder = Instance.new("Folder")
fishFolder.Name = "Fish"

local function newPart(parent: Instance, name: string, size: Vector3, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = parent
	return part
end

-- Air --------------------------------------------------------------------------------

type AirLook = {
	size: Vector3,
	colours: { Color3 },
	material: Enum.Material,
	see: number, -- transparency
	fall: number, -- studs per second downwards (negative rises)
	spin: number,
}

local airLooks: { [string]: AirLook } = {
	dust = {
		size = Vector3.new(0.12, 0.12, 0.12),
		colours = { Color3.fromRGB(225, 200, 160), Color3.fromRGB(200, 180, 145) },
		material = Enum.Material.SmoothPlastic,
		see = 0.45,
		fall = 0.15,
		spin = 0.4,
	},
	petals = {
		size = Vector3.new(0.3, 0.05, 0.22),
		colours = { Color3.fromRGB(255, 185, 205), Color3.fromRGB(245, 150, 180), Color3.fromRGB(255, 220, 230) },
		material = Enum.Material.SmoothPlastic,
		see = 0,
		fall = 1.1,
		spin = 2.2,
	},
	sparks = {
		size = Vector3.new(0.1, 0.1, 0.1),
		colours = { Color3.fromRGB(255, 90, 200), Color3.fromRGB(90, 230, 255), Color3.fromRGB(180, 130, 255) },
		material = Enum.Material.Neon,
		see = 0.15,
		fall = -0.7,
		spin = 1,
	},
	leaves = {
		size = Vector3.new(0.4, 0.05, 0.28),
		colours = { Color3.fromRGB(215, 160, 60), Color3.fromRGB(175, 120, 45), Color3.fromRGB(150, 160, 70) },
		material = Enum.Material.SmoothPlastic,
		see = 0,
		fall = 1.3,
		spin = 1.8,
	},
}

type Mote = { part: Part, at: Vector3, drift: Vector3, phase: number }

local motes: { Mote } = {}
local airKind = ""

local function touch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
		or (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
end

for _ = 1, if touch() then AIR_TOUCH else AIR_OTHER do
	table.insert(motes, {
		part = newPart(airFolder, "Mote", Vector3.new(0.1, 0.1, 0.1), Color3.new(1, 1, 1)),
		at = Vector3.zero,
		drift = Vector3.zero,
		phase = random:NextNumber(0, 6.28),
	})
end

-- A fresh spot somewhere around the camera.
local function scatter(mote: Mote, eye: Vector3)
	local angle = random:NextNumber(0, 6.28)
	local distance = random:NextNumber(AIR_NEAR + 2, AIR_FAR - 6)
	mote.at = eye + Vector3.new(math.cos(angle) * distance, random:NextNumber(-3, 10), math.sin(angle) * distance)
	mote.drift = Vector3.new(random:NextNumber(-0.8, 0.8), random:NextNumber(-0.2, 0.2), random:NextNumber(-0.8, 0.8))
end

local function dressAir(kind: string, eye: Vector3)
	local look = airLooks[kind]
	if not look then
		return
	end
	airKind = kind
	for index, mote in motes do
		mote.part.Size = look.size
		mote.part.Material = look.material
		mote.part.Color = look.colours[(index - 1) % #look.colours + 1]
		mote.part.Transparency = look.see
		scatter(mote, eye)
	end
end

-- Fish -------------------------------------------------------------------------------

type Loop = { centre: Vector3, radius: number, speed: number, size: number, phase: number }

type Fish = {
	model: Model,
	body: Part,
	tail: Part,
	fin: Part,
	size: number,
	loop: Loop?,
}

local KOI = {
	Color3.fromRGB(240, 120, 40),
	Color3.fromRGB(245, 240, 230),
	Color3.fromRGB(225, 60, 45),
	Color3.fromRGB(250, 190, 50),
}

local fish: { Fish } = {}
for index = 1, if touch() then FISH_TOUCH else FISH_OTHER do
	local color = KOI[(index - 1) % #KOI + 1]
	local model = Instance.new("Model")
	model.Name = "Koi"
	table.insert(fish, {
		model = model,
		body = newPart(model, "Body", Vector3.new(0.4, 0.35, 1), color),
		tail = newPart(model, "Tail", Vector3.new(0.08, 0.4, 0.45), color),
		fin = newPart(model, "Fin", Vector3.new(0.06, 0.25, 0.35), Color3.fromRGB(250, 245, 235)),
		size = 0,
		loop = nil,
	})
end

-- Circles in the river, the lake and the sea, a little under the surface.
local waterLoops: { Loop } = {}
for index, spot in TownRoutes.fishLoops() do
	table.insert(waterLoops, {
		centre = Vector3.new(spot.x, Region.WATER_Y - 0.6, spot.z),
		radius = spot.radius,
		speed = (2 + index % 3 * 0.5) * (if index % 2 == 0 then 1 else -1),
		size = 1.7,
		phase = index * 2.4,
	})
end

-- Ponds and fountains are found in the landmarks that have arrived on this device.
type Seen = { children: number, loops: { Loop } }
local ponds: { [Instance]: Seen } = {}

local function loopsIn(landmark: Instance): { Loop }
	local found: { Loop } = {}
	for _, part in landmark:GetDescendants() do
		if part:IsA("Part") and (part.Name == "Pond" or part.Name == "Water") and part.Shape == Enum.PartType.Cylinder then
			-- a standing drum: its length is up and down
			local at, across = part.Position, part.Size.Y
			local top = at.Y + part.Size.X / 2
			local y = if part.Transparency > 0.1 then top - 0.25 else top + 0.02
			for k = 0, 2 do
				table.insert(found, {
					centre = Vector3.new(at.X, y, at.Z),
					radius = across * (0.24 + 0.07 * k),
					speed = if k == 1 then -1.1 else 1.3,
					size = 0.8,
					phase = k * 2.1 + at.X,
				})
			end
		end
	end
	return found
end

local function pondLoops(): { Loop }
	local all: { Loop } = {}
	local world = Workspace:FindFirstChild("World")
	local folder = world and world:FindFirstChild("Landmarks")
	if folder then
		for _, landmark in folder:GetChildren() do
			local kind = landmark:GetAttribute("Kind")
			if kind == "park" or kind == "mall" or kind == "square" then
				local seen = ponds[landmark]
				local children = #landmark:GetChildren()
				if not seen or seen.children ~= children then
					seen = { children = children, loops = loopsIn(landmark) }
					ponds[landmark] = seen
				end
				for _, loop in (seen :: Seen).loops do
					table.insert(all, loop)
				end
			end
		end
	end
	return all
end

-- Gives the fish to the loops nearest the camera; the rest are put away.
local function assignFish(eye: Vector3)
	local near: { Loop } = {}
	for _, list in { waterLoops, pondLoops() } do
		for _, loop in list do
			if (loop.centre - eye).Magnitude <= FISH_RANGE then
				table.insert(near, loop)
			end
		end
	end
	table.sort(near, function(a: Loop, b: Loop)
		local da, db = (a.centre - eye).Magnitude, (b.centre - eye).Magnitude
		if da == db then
			return a.phase < b.phase
		end
		return da < db
	end)
	for index, one in fish do
		local loop = near[index]
		one.loop = loop
		if loop and one.size ~= loop.size then
			one.size = loop.size
			one.body.Size = Vector3.new(0.4, 0.35, 1) * loop.size
			one.tail.Size = Vector3.new(0.08, 0.4, 0.45) * loop.size
			one.fin.Size = Vector3.new(0.06, 0.25, 0.35) * loop.size
		end
		one.model.Parent = if loop then fishFolder else nil
	end
end

-- Running ----------------------------------------------------------------------------

-- Dust and petals do not float about in the rain.
local function raining(): boolean
	local gameState = ReplicatedStorage:FindFirstChild("GameState")
	return gameState ~= nil and gameState:GetAttribute("Weather") == "rain"
end

-- Nothing drifts in front of the player's eyes while cleaning, talking or in a menu.
local function busy(): boolean
	if player:GetAttribute("InMenu") == true or player:GetAttribute("InDialog") == true then
		return true
	end
	local character = player.Character
	if character then
		for _, child in character:GetChildren() do
			if child:IsA("Tool") and child:GetAttribute("DetailTool") ~= nil then
				return true
			end
		end
	end
	return false
end

local moved: { BasePart } = {}
local places: { CFrame } = {}
local clock = 0
local swim = 0
local nextCheck = 0

local function move(part: BasePart, cframe: CFrame)
	table.insert(moved, part)
	table.insert(places, cframe)
end

local function step(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local reduced = GuiService.ReducedMotionEnabled
	clock += dt
	swim += dt * (if reduced then 0.4 else 1)

	nextCheck -= dt
	if nextCheck <= 0 then
		nextCheck = CHECK_SECONDS
		local city = player:GetAttribute("City")
		local id = if type(city) == "string" then city else ""
		assignFish(eye)
		local mood = Mood[id]
		if mood and mood.air ~= airKind then
			dressAir(mood.air, eye)
		end
		airFolder.Parent = if reduced or airKind == "" or busy() or raining() then nil else folder
	end

	table.clear(moved)
	table.clear(places)

	local look = airLooks[airKind]
	if airFolder.Parent and look then
		for _, mote in motes do
			local sway = math.sin(clock * 1.3 + mote.phase) * 0.5
			mote.at += (mote.drift + Vector3.new(sway, -look.fall, sway * 0.6)) * dt
			local away = mote.at - eye
			local distance = away.Magnitude
			if distance > AIR_FAR or away.Y < -6 or away.Y > 14 then
				scatter(mote, eye)
			elseif distance < AIR_NEAR then
				local out = if distance > 0.01 then away / distance else Vector3.new(1, 0, 0)
				mote.at = eye + out * AIR_NEAR
			end
			local turn = clock * look.spin + mote.phase
			move(mote.part, CFrame.new(mote.at) * CFrame.Angles(turn, turn * 0.7, math.sin(turn) * 0.6))
		end
	end

	for _, one in fish do
		local loop = one.loop
		if loop then
			-- speed is in studs per second, so small loops turn faster than big ones
			local angle = loop.phase + swim * loop.speed / loop.radius
			local turning = math.sign(loop.speed)
			local spot = loop.centre + Vector3.new(math.cos(angle) * loop.radius, math.sin(swim + loop.phase) * 0.08, math.sin(angle) * loop.radius)
			local ahead = Vector3.new(-math.sin(angle) * turning, 0, math.cos(angle) * turning)
			local body = CFrame.lookAt(spot, spot + ahead)
			local wag = math.sin(swim * 7 + loop.phase) * 0.5
			local size = loop.size
			move(one.body, body)
			move(one.tail, body * CFrame.new(0, 0, 0.5 * size) * CFrame.Angles(0, wag, 0) * CFrame.new(0, 0, 0.2 * size))
			move(one.fin, body * CFrame.new(0, 0.26 * size, 0.05 * size))
		end
	end

	if #moved > 0 then
		Workspace:BulkMoveTo(moved, places, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

fishFolder.Parent = folder
folder.Parent = Workspace
RunService.Heartbeat:Connect(step)
