--!strict
-- Builds every city out of simple anchored blocks: ground, road, houses, doors, props.
-- Each house is described in its own "local" space, where -Z points at the street, and is
-- placed relative to the middle of its city's street.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local Cities = require(ReplicatedStorage.Shared.Cities)
local CityDecor = require(script.Parent.CityDecor)
local Interiors = require(script.Parent.Interiors)
local Clients = require(ReplicatedStorage.Shared.Clients)
local TreeBuilder = require(script.Parent.TreeBuilder)
local Water = require(script.Parent.Water)

local FRONT_Z = 14 -- local z of the outside of the front wall
local WALL = 1 -- wall thickness
local DOOR_X = -4 -- local x of the middle of the doorway
local DOOR_WIDTH = 5
local DOOR_HEIGHT = 8
local GROUND_DEPTH = 320 -- z size of each city's ground slab
local GROUND_MARGIN = 40 -- ground beyond both ends of the street
local SHORE_Z = -96 -- Neon Bay's ground stops here and the sea begins

local FIELD = Color3.fromRGB(104, 124, 82) -- the countryside between the cities
local FIELD_DEPTH = 1024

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
	vanSpot: Vector3, -- world position of the parked van (on the ground)
	arrival: Vector3, -- where a traveller's feet land
}

export type World = {
	folder: Folder,
	lots: { [string]: Lot },
	cities: { [string]: CityRecord },
}

local WorldBuilder = {}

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

-- Decoration ----------------------------------------------------------------

-- A piece of scenery. Small or leafy pieces can be walked through, and never block
-- a client's view (sight checks ignore anything that can't be queried).
local function deco(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, solid: boolean): Part
	local part = block(parent, name, size, cframe, color)
	part.CanCollide = solid
	part.CanQuery = solid
	part.CanTouch = false
	return part
end

local POLE = Color3.fromRGB(60, 60, 70)
local STONE = Color3.fromRGB(215, 210, 200)

type Build = (parent: Instance, base: CFrame, s: number, color: Color3, city: Cities.City, seed: number) -> ()

local function pointLight(part: BasePart, color: Color3)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 22
	light.Brightness = 1.2
	light.Shadows = false
	light.Parent = part
	CollectionService:AddTag(part, "CityGlow")
end

local props: { [string]: Build } = {
	tree = function(parent, base, s, color, city, seed)
		if city.id == "goldcrest" then
			TreeBuilder.topiary(parent, base, s, color, seed)
		elseif city.id == "rustwood" then
			TreeBuilder.build(parent, base, s, color, "bare", seed)
		else
			-- Pink leaves (more red than green) are the blossom trees.
			TreeBuilder.build(parent, base, s, color, if color.R > color.G then "blossom" else "round", seed)
		end
	end,
	palm = function(parent, base, s, color, _city, seed)
		TreeBuilder.palm(parent, base, s, color, seed)
	end,
	lamp = function(parent, base, s, color, city)
		-- The arm reaches towards the street, which runs through the city's origin.
		local towards = if base.Position.Z > city.origin.Z then -1 else 1
		deco(parent, "Pole", Vector3.new(0.4, 10, 0.4) * s, base * CFrame.new(0, 5 * s, 0), POLE, true).Material =
			Enum.Material.Metal
		deco(parent, "Arm", Vector3.new(0.25, 0.25, 1.6) * s, base * CFrame.new(0, 9.9 * s, towards * 0.65 * s), POLE, false)
		deco(parent, "Shade", Vector3.new(1.8, 0.35, 1.8) * s, base * CFrame.new(0, 9.65 * s, towards * 1.3 * s), POLE, false)
		local bulb = deco(parent, "Bulb", Vector3.new(1.1, 0.7, 1.1) * s, base * CFrame.new(0, 9.15 * s, towards * 1.3 * s), color, false)
		bulb.Material = Enum.Material.Neon
		pointLight(bulb, color)
	end,
	tower = function(parent, base, s, color, city)
		-- A whole tower in the full colour is too loud, so only its top keeps it.
		local body = color:Lerp(if city.id == "goldcrest" then Color3.fromRGB(240, 232, 214) else Color3.fromRGB(45, 38, 85), 0.65)
		local tower = deco(parent, "Tower", Vector3.new(16, 50, 16) * s, base * CFrame.new(0, 25 * s, 0), body, true)
		tower.Material = if city.id == "goldcrest" then Enum.Material.Marble else Enum.Material.Concrete
		deco(parent, "TowerCap", Vector3.new(10, 6, 10) * s, base * CFrame.new(0, 53 * s, 0), color, false)
	end,
	neon = function(parent, base, s, color)
		deco(parent, "Post", Vector3.new(0.5, 6, 0.5) * s, base * CFrame.new(0, 3 * s, 0), POLE, true)
		local glow = deco(parent, "Glow", Vector3.new(6, 3, 0.4) * s, base * CFrame.new(0, 7.5 * s, 0), color, false)
		glow.Material = Enum.Material.Neon
	end,
	fountain = function(parent, base, s, color)
		-- A hollow basin: four rim stones round a floor, so the fish inside can be seen.
		for _, side in { -1, 1 } do
			local long = deco(parent, "Basin", Vector3.new(9, 1.4, 0.7) * s, base * CFrame.new(0, 0.7 * s, side * 4.15 * s), STONE, true)
			long.Material = Enum.Material.Marble
			local short = deco(parent, "Basin", Vector3.new(0.7, 1.4, 7.6) * s, base * CFrame.new(side * 4.15 * s, 0.7 * s, 0), STONE, true)
			short.Material = Enum.Material.Marble
		end
		local tile = deco(parent, "BasinFloor", Vector3.new(7.6, 0.2, 7.6) * s, base * CFrame.new(0, 0.2 * s, 0), Color3.fromRGB(90, 160, 185), false)
		tile.Material = Enum.Material.Slate
		local water = deco(parent, "FountainWater", Vector3.new(7.6, 0.1, 7.6) * s, base * CFrame.new(0, 1.1 * s, 0), color, false)
		water.Material = Enum.Material.Glass
		water.Transparency = 0.35
		deco(parent, "Spout", Vector3.new(1.2, 4, 1.2) * s, base * CFrame.new(0, 2.3 * s, 0), STONE, false).Material =
			Enum.Material.Marble
	end,
	fence = function(parent, base, s, color)
		deco(parent, "Rail", Vector3.new(8, 0.4, 0.3) * s, base * CFrame.new(0, 2.2 * s, 0), color, true)
		deco(parent, "Post", Vector3.new(0.5, 2.8, 0.5) * s, base * CFrame.new(-3.8 * s, 1.4 * s, 0), color, true)
		deco(parent, "Post", Vector3.new(0.5, 2.8, 0.5) * s, base * CFrame.new(3.8 * s, 1.4 * s, 0), color, true)
	end,
}

-- The ground, the road and the scenery of one city.
local function buildScenery(folder: Folder, city: Cities.City)
	local length = city.streetTo - city.streetFrom
	local middle = city.origin + Vector3.new((city.streetFrom + city.streetTo) / 2, 0, 0)
	-- Top of the ground is at y = 0.04, just above the template baseplate.
	local south = if city.id == "neon" then SHORE_Z else -GROUND_DEPTH / 2
	local north = GROUND_DEPTH / 2
	local ground = block(
		folder,
		"Ground",
		Vector3.new(length + GROUND_MARGIN * 2, 2, north - south),
		CFrame.new(middle + Vector3.new(0, -0.96, (north + south) / 2)),
		city.ground
	)
	ground.Material = if city.id == "neon" then Enum.Material.Sand else Enum.Material.Grass
	local street = block(folder, "Street", Vector3.new(length, 0.1, 24), CFrame.new(middle + Vector3.new(0, 0.05, 0)), city.street)
	street.Material = Enum.Material.Asphalt
	for _, prop in city.props do
		local build = props[prop.kind]
		if build then
			-- The same spot always grows the same tree.
			local seed = math.floor(prop.x * 73 + prop.z * 179) % 100000
			build(folder, CFrame.new(city.origin + Vector3.new(prop.x, 0, prop.z)), prop.scale, prop.color, city, seed)
		end
	end
	if city.id == "neon" then
		Water.buildSea(folder, city.origin)
	end
end

local function buildLot(parent: Instance, data: Clients.Lot, cityOrigin: Vector3, index: number): Lot
	local folder = Instance.new("Folder")
	folder.Name = data.id
	folder.Parent = parent

	local origin = if data.side == "north"
		then CFrame.new(cityOrigin + Vector3.new(data.x, 0, 16))
		else CFrame.new(cityOrigin + Vector3.new(data.x, 0, -16)) * CFrame.Angles(0, math.pi, 0)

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

	-- Furniture inside (decorative parts only, see Interiors).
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

-- The Studio template's Baseplate shows all around the cities, so make it look like quiet
-- countryside (only while the game runs). It does not reach as far as Goldcrest, so another
-- field carries on from its edge; otherwise that city would float in the sky.
local function dressBaseplate(folder: Folder)
	local base = Workspace:FindFirstChild("Baseplate")
	if not base or not base:IsA("Part") then
		return
	end
	base.Material = Enum.Material.Grass
	base.Color = FIELD
	for _, child in base:GetChildren() do
		if child:IsA("Decal") then -- a Texture is a kind of Decal
			child.Transparency = 1
		end
	end
	local field = base:Clone()
	field.Name = "Countryside"
	field.Size = Vector3.new(base.Size.X, base.Size.Y, FIELD_DEPTH)
	field.CFrame = base.CFrame * CFrame.new(0, 0, -(base.Size.Z + FIELD_DEPTH) / 2)
	field.Parent = folder
end

-- Builds all the cities. It pauses for a frame between cities so the server never
-- freezes for long, so only call it from a script that may wait.
function WorldBuilder.build(): World
	local folder = Instance.new("Folder")
	folder.Name = "World"
	folder.Parent = Workspace
	dressBaseplate(folder)

	local lots: { [string]: Lot } = {}
	local cities: { [string]: CityRecord } = {}
	for index, city in Cities.list do
		if index > 1 then
			task.wait()
		end
		local cityFolder = Instance.new("Folder")
		cityFolder.Name = city.id
		buildScenery(cityFolder, city)
		cityFolder.Parent = folder
		local cityLots: { Clients.Lot } = {}
		for _, data in Clients.lots do
			if data.city == city.id then
				table.insert(cityLots, data)
				lots[data.id] = buildLot(folder, data, city.origin, #cityLots)
			end
		end
		CityDecor.build(cityFolder, city, cityLots)
		local vanSpot = city.origin + city.vanSpot
		cities[city.id] = {
			data = city,
			folder = cityFolder,
			vanSpot = vanSpot,
			-- A few studs from the van, towards the street.
			arrival = vanSpot + Vector3.new(0, 0, if city.vanSpot.Z >= 0 then -7 else 7),
		}
	end

	return { folder = folder, lots = lots, cities = cities }
end

return WorldBuilder
