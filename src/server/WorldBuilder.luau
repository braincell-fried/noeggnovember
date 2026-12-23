--!strict
-- Builds the whole street out of simple anchored blocks: road, houses, doors, pedestals.
-- Each house is described in its own "local" space, where -Z points at the street.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Clients = require(ReplicatedStorage.Shared.Clients)

local FRONT_Z = 14 -- local z of the outside of the front wall
local WALL = 1 -- wall thickness
local DOOR_X = -4 -- local x of the middle of the doorway
local DOOR_WIDTH = 5
local DOOR_HEIGHT = 8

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

export type World = {
	folder: Folder,
	lots: { [string]: Lot },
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
	z1: number
): Part?
	if x1 - x0 <= 0.01 or y1 - y0 <= 0.01 or z1 - z0 <= 0.01 then
		return nil
	end
	return block(
		parent,
		"Wall",
		Vector3.new(x1 - x0, y1 - y0, z1 - z0),
		origin * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
		color
	)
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

local function buildLot(parent: Instance, data: Clients.Lot): Lot
	local folder = Instance.new("Folder")
	folder.Name = data.id
	folder.Parent = parent

	local origin = if data.side == "north"
		then CFrame.new(data.x, 0, 16)
		else CFrame.new(data.x, 0, -16) * CFrame.Angles(0, math.pi, 0)

	local width, height, depth = data.houseSize.X, data.houseSize.Y, data.houseSize.Z
	local half = width / 2
	local backZ = FRONT_Z + depth
	local color = data.color

	local function spot(x: number, y: number, z: number): Vector3
		return (origin:PointToWorldSpace(Vector3.new(x, y, z)))
	end

	-- Floor, roof, back and left walls.
	wall(folder, origin, Color3.fromRGB(150, 120, 90), -half, half, 0, 0.2, FRONT_Z, backZ)
	wall(folder, origin, color:Lerp(Color3.new(0, 0, 0), 0.4), -half, half, height, height + 1, FRONT_Z, backZ)
	wall(folder, origin, color, -half, half, 0, height, backZ - WALL, backZ)
	wall(folder, origin, color, -half, -half + WALL, 0, height, FRONT_Z + WALL, backZ - WALL)

	-- Right wall, with a window looking at the car.
	local r0, r1 = half - WALL, half
	wall(folder, origin, color, r0, r1, 0, height, FRONT_Z + WALL, 16)
	wall(folder, origin, color, r0, r1, 0, 3, 16, 22)
	wall(folder, origin, color, r0, r1, 7, height, 16, 22)
	wall(folder, origin, color, r0, r1, 0, height, 22, backZ - WALL)
	glass(folder, Vector3.new(0.2, 4, 6), origin * CFrame.new(half - 0.5, 5, 19))

	-- Front wall.
	local z0, z1 = FRONT_Z, FRONT_Z + WALL
	local doorLeft, doorRight = DOOR_X - DOOR_WIDTH / 2, DOOR_X + DOOR_WIDTH / 2
	if data.kind == "pawn" then
		-- Open counter with a sign.
		wall(folder, origin, color, -half, -half + 2, 0, height, z0, z1)
		wall(folder, origin, color, half - 2, half, 0, height, z0, z1)
		wall(folder, origin, Color3.fromRGB(110, 80, 50), -half + 2, half - 2, 0, 3.5, z0, z1)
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
		wall(folder, origin, color, -half, doorLeft, 0, height, z0, z1)
		wall(folder, origin, color, doorLeft, doorRight, DOOR_HEIGHT, height, z0, z1)
		wall(folder, origin, color, doorRight, winLeft, 0, height, z0, z1)
		wall(folder, origin, color, winLeft, winRight, 0, 3, z0, z1)
		wall(folder, origin, color, winLeft, winRight, 7, height, z0, z1)
		wall(folder, origin, color, winRight, half, 0, height, z0, z1)
		glass(folder, Vector3.new(6, 4, 0.2), origin * CFrame.new(3.5, 5, FRONT_Z + 0.5))
	end

	local door = block(
		folder,
		"Door",
		Vector3.new(DOOR_WIDTH, DOOR_HEIGHT, 0.6),
		origin * CFrame.new(DOOR_X, DOOR_HEIGHT / 2, FRONT_Z + 0.5),
		Color3.fromRGB(100, 65, 40)
	)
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
		wall(folder, origin, Color3.fromRGB(120, 120, 125), half + 3, half + 13, 0, 0.1, 8, 24)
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

function WorldBuilder.build(): World
	local folder = Instance.new("Folder")
	folder.Name = "World"

	block(folder, "Street", Vector3.new(400, 0.1, 24), CFrame.new(30, 0.05, 0), Color3.fromRGB(65, 65, 70))

	local lots: { [string]: Lot } = {}
	for _, data in Clients.lots do
		lots[data.id] = buildLot(folder, data)
	end

	folder.Parent = Workspace
	return { folder = folder, lots = lots }
end

return WorldBuilder
