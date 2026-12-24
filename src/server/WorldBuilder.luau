--!strict
-- Builds the region: first the ground, roads and houses round the spawn, then (while the game is
-- already running) the filler houses, landmarks and the other cities.
-- The clients' houses are built here, each in its own "local" space, where -Z points at the
-- street; RegionLots says where they stand.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Cities = require(ReplicatedStorage.Shared.Cities)
local Clients = require(ReplicatedStorage.Shared.Clients)
local Region = require(ReplicatedStorage.Shared.Region)
local RegionGround = require(ReplicatedStorage.Shared.RegionGround)
local RegionLots = require(ReplicatedStorage.Shared.RegionLots)
local RoadPath = require(ReplicatedStorage.Shared.RoadPath)
local HouseFronts = require(script.Parent.HouseFronts)
local Interiors = require(script.Parent.Interiors)
local Pace = require(script.Parent.Pace)

local FRONT_Z = 14 -- local z of the outside of the front wall
local WALL = 1 -- wall thickness
local DOOR_X = -4 -- local x of the middle of the doorway
local DOOR_WIDTH = 5
local DOOR_HEIGHT = 8
local BOOT_SLICE = 0.03 -- seconds of work per frame before the game starts
local FLOOR_LEFT = 120 -- studs of the first floor that stay under the spawn
-- What the house walls are made of, taking turns along each city.
local WALL_MATERIALS: { [string]: { Enum.Material } } = {
	rustwood = { Enum.Material.Brick, Enum.Material.WoodPlanks },
	maple = { Enum.Material.WoodPlanks, Enum.Material.Plaster },
	neon = { Enum.Material.Plaster, Enum.Material.Concrete },
	goldcrest = { Enum.Material.Marble, Enum.Material.Limestone },
}

export type Lot = {
	data: Clients.Lot,
	cframe: CFrame,
	door: BasePart,
	doorstep: BasePart, -- invisible part in front of the door that holds the prompt
	doorInside: Vector3,
	frontYard: Vector3,
	waypoints: { Vector3 }, -- places inside where the owner wanders
	pedestal: BasePart,
	caseSpots: { BasePart }?, -- mansion only
	isInside: (position: Vector3) -> boolean,
}

export type CityRecord = {
	data: Cities.City,
	folder: Folder,
	van: CFrame, -- the parked van, on the ground (long side along X, -Z to the street)
	arrival: Vector3, -- where a traveller's feet land
	spawn: CFrame, -- where you come back to life, on the ground
}

export type World = {
	folder: Folder,
	lots: { [string]: Lot }, -- a city's lots are here once it is ready (see onCityReady)
	cities: { [string]: CityRecord },
}

local WorldBuilder = {}

local ready: { [string]: boolean } = {} -- the cities whose houses stand
local listeners: { (cityId: string) -> () } = {}

-- A pose of RegionLots as a CFrame.
function WorldBuilder.frameOf(pose: RegionLots.Pose): CFrame
	return CFrame.new(pose.x, pose.y, pose.z) * CFrame.Angles(0, pose.yaw, 0)
end

-- Where each door is when closed, so it can swing back exactly.
local closedDoors: { [BasePart]: CFrame } = {}

local function block(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanTouch = false -- nothing here uses touch events, so don't pay for them
	part.Parent = parent
	return part
end

-- A part you cannot see, touch or hit with a ray.
local function ghost(parent: Instance, name: string, size: Vector3, cframe: CFrame): Part
	local part = block(parent, name, size, cframe, Color3.new(1, 1, 1))
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	return part
end

-- A box given by its local x, y and z edges.
local function wall(
	parent: Instance,
	origin: CFrame,
	color: Color3,
	x0: number,
	x1: number,
	y0: number,
	y1: number,
	z0: number,
	z1: number,
	material: Enum.Material?
): Part?
	if x1 - x0 <= 0.01 or y1 - y0 <= 0.01 or z1 - z0 <= 0.01 then
		return nil
	end
	local part = block(
		parent,
		"Wall",
		Vector3.new(x1 - x0, y1 - y0, z1 - z0),
		origin * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
		color
	)
	if material then
		part.Material = material
	end
	return part
end

-- Writes text on the street-facing side of a part.
local function addSign(part: BasePart, text: string)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.GothamBlack
	label.TextColor3 = Color3.fromRGB(255, 225, 90)
	label.Parent = gui
	gui.Parent = part
end

-- Window glass: you can see (and raycast) through it, but not walk through it.
local function glass(parent: Instance, size: Vector3, cframe: CFrame)
	local pane = block(parent, "Glass", size, cframe, Color3.fromRGB(180, 220, 255))
	pane.Material = Enum.Material.Glass
	pane.Transparency = 0.7
	pane.CanQuery = false
end

-- Simple parked cars behind the mansion, just for show.
local function buildDisplayCars(parent: Instance, origin: CFrame, backZ: number)
	local colors = {
		Color3.fromRGB(200, 40, 40),
		Color3.fromRGB(40, 90, 200),
		Color3.fromRGB(240, 200, 40),
		Color3.fromRGB(30, 30, 35),
		Color3.fromRGB(240, 240, 245),
	}
	for i = 0, 19 do
		local x = -30 + (i % 7) * 10
		local z = backZ + 10 + math.floor(i / 7) * 16
		local color = colors[i % #colors + 1]
		block(parent, "DisplayBody", Vector3.new(6, 2, 12), origin * CFrame.new(x, 1.5, z), color)
		block(parent, "DisplayCabin", Vector3.new(5, 1.6, 6), origin * CFrame.new(x, 3.3, z + 1), color)
		block(parent, "DisplayBase", Vector3.new(6.4, 0.5, 10), origin * CFrame.new(x, 0.25, z), Color3.new(0.1, 0.1, 0.1))
	end
end

-- One client's house on its lot. `origin` is the middle of the lot's street side, `index` its
-- place among the city's homes. `pause` is called between the big steps.
local function buildLot(parent: Instance, data: Clients.Lot, origin: CFrame, index: number, pause: () -> ()): Lot
	local folder = Instance.new("Folder")
	folder.Name = data.id
	folder.Parent = parent

	local width, height, depth = data.houseSize.X, data.houseSize.Y, data.houseSize.Z
	local half = width / 2
	local backZ = FRONT_Z + depth
	local color = data.color
	local materials = WALL_MATERIALS[data.city]
	local skin = materials[(index - 1) % #materials + 1]
	-- Textured materials look darker than smooth plastic, so the paint is a little brighter.
	-- (Brighter, not mixed with white: that would wash purple out to pink.) Goldcrest's marble
	-- is a light material and needs no help.
	local boost = if data.city == "goldcrest" then 1 else math.min(1.12, 1 / math.max(color.R, color.G, color.B, 0.01))
	local paint = Color3.new(color.R * boost, color.G * boost, color.B * boost)

	local function spot(x: number, y: number, z: number): Vector3
		return (origin:PointToWorldSpace(Vector3.new(x, y, z)))
	end

	-- The garden, a little above the terrain, so the ground is flat whatever the terrain does.
	local function garden(x0: number, x1: number, z0: number, z1: number)
		local size = Vector3.new(x1 - x0, 2, z1 - z0)
		local part = block(folder, "Garden", size, origin * CFrame.new((x0 + x1) / 2, -0.96, (z0 + z1) / 2), Cities.byId[data.city].ground)
		part.Material = Enum.Material.Grass
	end
	garden(-half - 5, half + 18, 0, backZ + 6)
	if data.id == "victor" then
		garden(-35, 35, backZ + 6, backZ + 50) -- the show cars
	end

	-- Floor, roof, back and left walls. The floor stops just inside the outer faces of the
	-- walls, or its edge would flicker against them.
	wall(folder, origin, Color3.fromRGB(170, 138, 105), -half + 0.05, half - 0.05, 0, 0.2, FRONT_Z + 0.05, backZ - 0.05, Enum.Material.WoodPlanks)
	wall(folder, origin, color:Lerp(Color3.new(0, 0, 0), 0.3), -half, half, height, height + 1, FRONT_Z, backZ, Enum.Material.RoofShingles)
	wall(folder, origin, paint, -half, half, 0, height, backZ - WALL, backZ, skin)
	wall(folder, origin, paint, -half, -half + WALL, 0, height, FRONT_Z + WALL, backZ - WALL, skin)

	-- Right wall, with a window looking at the car.
	local r0, r1 = half - WALL, half
	wall(folder, origin, paint, r0, r1, 0, height, FRONT_Z + WALL, 16, skin)
	wall(folder, origin, paint, r0, r1, 0, 3, 16, 22, skin)
	wall(folder, origin, paint, r0, r1, 7, height, 16, 22, skin)
	wall(folder, origin, paint, r0, r1, 0, height, 22, backZ - WALL, skin)
	glass(folder, Vector3.new(0.2, 4, 6), origin * CFrame.new(half - 0.5, 5, 19))

	-- Front wall.
	local z0, z1 = FRONT_Z, FRONT_Z + WALL
	local doorLeft, doorRight = DOOR_X - DOOR_WIDTH / 2, DOOR_X + DOOR_WIDTH / 2
	if data.kind == "pawn" then
		-- Open counter with a sign.
		wall(folder, origin, paint, -half, -half + 2, 0, height, z0, z1, skin)
		wall(folder, origin, paint, half - 2, half, 0, height, z0, z1, skin)
		wall(folder, origin, Color3.fromRGB(110, 80, 50), -half + 2, half - 2, 0, 3.5, z0, z1, Enum.Material.WoodPlanks)
		local sign = block(
			folder,
			"Sign",
			Vector3.new(14, 2.5, 0.5),
			origin * CFrame.new(0, height - 1.25, FRONT_Z - 0.25),
			Color3.fromRGB(40, 20, 60)
		)
		addSign(sign, "PAWN")
	else
		local winLeft, winRight = 0.5, 6.5
		wall(folder, origin, paint, -half, doorLeft, 0, height, z0, z1, skin)
		wall(folder, origin, paint, doorLeft, doorRight, DOOR_HEIGHT, height, z0, z1, skin)
		wall(folder, origin, paint, doorRight, winLeft, 0, height, z0, z1, skin)
		wall(folder, origin, paint, winLeft, winRight, 0, 3, z0, z1, skin)
		wall(folder, origin, paint, winLeft, winRight, 7, height, z0, z1, skin)
		wall(folder, origin, paint, winRight, half, 0, height, z0, z1, skin)
		glass(folder, Vector3.new(6, 4, 0.2), origin * CFrame.new(3.5, 5, FRONT_Z + 0.5))
	end

	local door = block(
		folder,
		"Door",
		Vector3.new(DOOR_WIDTH, DOOR_HEIGHT, 0.6),
		origin * CFrame.new(DOOR_X, DOOR_HEIGHT / 2, FRONT_Z + 0.5),
		Color3.fromRGB(125, 84, 54)
	)
	door.Material = Enum.Material.Wood
	if data.kind == "pawn" then
		door.Transparency = 1
		door.CanCollide = false
		door.CanQuery = false
	end
	closedDoors[door] = door.CFrame

	local doorstep = ghost(folder, "Doorstep", Vector3.new(5, 4, 1), origin * CFrame.new(DOOR_X, 3, FRONT_Z - 1.5))

	local pedestal = block(
		folder,
		"Pedestal",
		Vector3.new(2, 3, 2),
		origin * CFrame.new(-5, 1.5, backZ - 4),
		Color3.fromRGB(230, 230, 230)
	)

	local caseSpots: { BasePart }? = nil
	if data.id == "victor" then
		-- Things worth photographing inside the mansion.
		local spots: { BasePart } = {
			block(folder, "Painting", Vector3.new(5, 4, 0.3), origin * CFrame.new(8, 6, backZ - 1.2), Color3.fromRGB(180, 60, 90)),
			block(folder, "Safe", Vector3.new(3, 3, 3), origin * CFrame.new(half - 3, 1.7, backZ - 3), Color3.fromRGB(70, 75, 80)),
			block(folder, "Alarm", Vector3.new(0.3, 2, 2), origin * CFrame.new(-half + 1.2, 5, 30), Color3.fromRGB(220, 220, 90)),
		}
		for _, part in spots do
			part.CanCollide = false
		end
		caseSpots = spots
		buildDisplayCars(folder, origin, backZ)
	end

	-- Driveway under the car.
	if data.carColor then
		wall(folder, origin, Color3.fromRGB(150, 150, 152), half + 3, half + 13, 0, 0.1, 8, 24, Enum.Material.Concrete)
	end

	-- A name plate so players know who lives where.
	if data.kind == "client" then
		local plate = block(
			folder,
			"NamePlate",
			Vector3.new(6, 1.2, 0.2),
			origin * CFrame.new(DOOR_X, DOOR_HEIGHT + 1, FRONT_Z - 0.1),
			Color3.fromRGB(50, 45, 40)
		)
		plate.CanCollide = false
		addSign(plate, data.name)
	end

	-- The outside in the city's style and the furniture (decorative parts only).
	pause()
	HouseFronts.build(folder, data, origin, index)
	pause()
	Interiors.build(folder, origin, data, index)

	local function isInside(position: Vector3): boolean
		local p = origin:PointToObjectSpace(position)
		return math.abs(p.X) < half and p.Z > FRONT_Z + 0.5 and p.Z < backZ and p.Y < height
	end

	return {
		data = data,
		cframe = origin,
		door = door,
		doorstep = doorstep,
		doorInside = spot(DOOR_X, 0, FRONT_Z + 3.5),
		frontYard = spot(DOOR_X, 0, FRONT_Z - 5),
		-- The second one is beside the side window, facing the car.
		waypoints = { spot(-2, 0, 21), spot(half - 3, 0, 19), spot(2, 0, backZ - 4) },
		pedestal = pedestal,
		caseSpots = caseSpots,
		isInside = isInside,
	}
end

-- Opens or closes a lot's front door by swinging it on its hinge.
function WorldBuilder.setDoorOpen(record: Lot, open: boolean)
	if record.data.kind == "pawn" then
		return
	end
	local door = record.door
	local closed = closedDoors[door]
	if not closed then
		return
	end
	if open then
		local hinge = closed * CFrame.new(-DOOR_WIDTH / 2, 0, 0)
		door.CFrame = hinge * CFrame.Angles(0, -math.pi / 2, 0) * CFrame.new(DOOR_WIDTH / 2, 0, 0)
	else
		door.CFrame = closed
	end
	door.CanCollide = not open
	door.CanQuery = not open
end

-- A path for somebody on foot, along the pavements if it is far. The last point is `to`.
function WorldBuilder.route(from: Vector3, to: Vector3): { Vector3 }
	local path: { Vector3 } = {}
	for _, point in RoadPath.between(from.X, from.Z, to.X, to.Z) do
		table.insert(path, Vector3.new(point.x, to.Y, point.z))
	end
	return path
end

-- The whole region ------------------------------------------------------------

-- Runs one builder. If it is missing or breaks, the game goes on without it.
local function attempt(name: string, run: (builder: any) -> ()): boolean
	local ok, why = pcall(function()
		local module = script.Parent:FindFirstChild(name)
		if not module then
			error("it is not in the game")
		end
		run((require :: any)(module))
	end)
	if not ok then
		warn(string.format("[World] %s failed: %s", name, tostring(why)))
	end
	return ok
end

-- Invisible walls round the region. (A part can be at most 2048 studs long.)
local function buildEdge(folder: Folder)
	local b = Region.bounds
	local thick, bottom, top = 8, -60, 240
	local function side(x0: number, x1: number, z0: number, z1: number)
		local size = Vector3.new(x1 - x0, top - bottom, z1 - z0)
		local part = ghost(folder, "Edge", size, CFrame.new((x0 + x1) / 2, (top + bottom) / 2, (z0 + z1) / 2))
		part.CanCollide = true
	end
	for n = 0, 2 do
		local z0, z1 = b.minZ + (b.maxZ - b.minZ) * n / 3, b.minZ + (b.maxZ - b.minZ) * (n + 1) / 3
		side(b.minX - thick, b.minX, z0, z1)
		side(b.maxX, b.maxX + thick, z0, z1)
	end
	for n = 0, 1 do
		local x0, x1 = b.minX + (b.maxX - b.minX) * n / 2, b.minX + (b.maxX - b.minX) * (n + 1) / 2
		side(x0 - thick, x1 + thick, b.minZ - thick, b.minZ)
		side(x0 - thick, x1 + thick, b.maxZ, b.maxZ + thick)
	end
end

local function buildCity(world: World, cityId: string, pause: () -> ())
	local index = 0
	for _, data in Clients.lots do
		if data.city == cityId then
			index += 1
			world.lots[data.id] =
				buildLot(world.folder, data, WorldBuilder.frameOf(RegionLots.lot(data.id)), index, pause)
			pause()
		end
	end
	ready[cityId] = true
	for _, listener in listeners do
		task.spawn(listener, cityId)
	end
end

-- Do this city's houses stand yet?
function WorldBuilder.isReady(cityId: string): boolean
	return ready[cityId] == true
end

-- Calls `listener` once for every city as soon as its houses stand (at once if they do already).
function WorldBuilder.onCityReady(listener: (cityId: string) -> ())
	table.insert(listeners, listener)
	for _, city in Cities.list do
		if ready[city.id] then
			listener(city.id)
		end
	end
end

-- Builds the first city with its ground and roads, and starts the rest in the background.
-- It waits between frames, so only call it from a script that may wait.
function WorldBuilder.build(): World
	local folder = Instance.new("Folder")
	folder.Name = "World"
	folder.Parent = Workspace

	-- Something to stand on for whoever joins before the ground is there.
	local floor = block(folder, "FirstFloor", Vector3.new(2048, 4, 2048), CFrame.new(0, -2.5, 0), Color3.fromRGB(104, 124, 82))
	floor.Material = Enum.Material.Grass

	local world: World = { folder = folder, lots = {}, cities = {} }
	for _, city in Cities.list do
		local cityFolder = Instance.new("Folder")
		cityFolder.Name = city.id
		cityFolder.Parent = folder
		local van = WorldBuilder.frameOf(RegionLots.van(city.id))
		world.cities[city.id] = {
			data = city,
			folder = cityFolder,
			van = van,
			arrival = van:PointToWorldSpace(Vector3.new(0, 0, -7)), -- between the van and the street
			spawn = WorldBuilder.frameOf(RegionLots.spawn(city.id)),
		}
	end

	-- The heights of the whole region, a little per frame so the server does not freeze.
	while not RegionGround.prepare(BOOT_SLICE) do
		task.wait()
	end

	local home = Cities.list[1].id
	local near = world.cities[home].spawn.Position
	local grounded: ((x: number, z: number) -> boolean)? = nil
	attempt("GroundBuilder", function(builder)
		builder.build(near)
		grounded = builder.isReady
	end)
	if grounded then
		-- A small piece stays, hidden just under the ground: on a player's device the new
		-- ground may arrive a moment after the floor goes.
		floor.Size = Vector3.new(FLOOR_LEFT, 4, FLOOR_LEFT)
		floor.CFrame = CFrame.new(near.X, near.Y - 2.8, near.Z)
		floor.CanQuery = false
	end
	attempt("RoadBuilder", function(builder)
		builder.build(folder, near)
	end)
	buildEdge(folder)
	buildCity(world, home, Pace.new(BOOT_SLICE))

	-- The game starts now; the rest appears while people play, the first city's streets first.
	task.spawn(function()
		task.wait()
		for _, name in { "CityBuilder", "Landmarks", "Roadside" } do
			attempt(name, function(builder)
				builder.build(folder, near)
			end)
			task.wait()
		end
		for _, city in Cities.list do
			if city.id ~= home then
				-- Nobody may travel to a city before its ground is there to land on.
				local at = world.cities[city.id].arrival
				local isGround = grounded
				while isGround and not isGround(at.X, at.Z) do
					task.wait(0.1)
				end
				local ok, why = pcall(buildCity, world, city.id, function()
					task.wait()
				end)
				if not ok then
					warn(string.format("[World] %s failed: %s", city.name, tostring(why)))
				end
			end
		end
	end)
	return world
end

return WorldBuilder
