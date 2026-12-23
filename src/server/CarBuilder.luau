--!strict
-- Builds a placeholder car out of simple blocks, covers its visible surfaces with
-- small "dirt patches", and puts a grimy disc (tire patch) on each of the four wheels.
--
-- Car layout (X = width, Y = up, Z = length). Front of the car faces -Z.
--   Body  : 7 wide, 2.5 tall, 14 long, bottom 1 stud above the ground
--   Cabin : 6 wide, 2 tall, 7 long, sitting on the body, shifted 1.5 toward the back
--   Wheels: 4 cylinders tucked into the body sides

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local PATCH_SIZE = Config.PATCH_SIZE
local DIRT_TAG: string = Config.DIRT_TAG
local TIRE_TAG: string = Config.TIRE_TAG

local PATCH_OFFSET = 0.06 -- how far a patch floats off the surface (avoids flicker)
local PATCH_THICKNESS = 0.1
local EDGE_INSET = 0.15 -- keeps patches off the edges so neighbouring faces never overlap
local DIRT_COLOR = Color3.fromRGB(110, 85, 55)
local TIRE_GRIME_COLOR = Color3.fromRGB(80, 60, 40)
local TIRE_DISC_X = 3.71 -- just outside the body side patches (they sit at 3.51 to 3.61)

local CarBuilder = {}

-- Makes one anchored block with the given look and puts it in `parent`.
local function makeBlock(
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	parent: Instance
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanTouch = false
	part.Parent = parent
	return part
end

-- Covers one flat rectangle with dirt patches.
--   centre  : middle of the rectangle, ON the surface
--   normal  : unit direction pointing out of the surface
--   uAxis   : unit direction along one side of the rectangle (must be 90 degrees to normal)
--   uLength : rectangle length along uAxis
--   wLength : rectangle length along the other side (uAxis x normal)
-- Tiles shrink slightly so they fit the rectangle exactly (no overhang).
local function tileRectangle(
	dirtFolder: Folder,
	patches: { BasePart },
	centre: Vector3,
	normal: Vector3,
	uAxis: Vector3,
	uLength: number,
	wLength: number
)
	local wAxis = uAxis:Cross(normal)

	local usableU = uLength - 2 * EDGE_INSET
	local usableW = wLength - 2 * EDGE_INSET
	if usableU <= 0 or usableW <= 0 then
		return
	end

	local countU = math.ceil(usableU / PATCH_SIZE)
	local countW = math.ceil(usableW / PATCH_SIZE)
	local tileU = usableU / countU
	local tileW = usableW / countW

	-- Orientation: local X = uAxis, local Y = normal (the thin side), local Z = wAxis.
	-- uAxis x normal = wAxis, so this is a valid right-handed rotation.
	for i = 1, countU do
		local uOffset = -usableU / 2 + (i - 0.5) * tileU
		for j = 1, countW do
			local wOffset = -usableW / 2 + (j - 0.5) * tileW
			local position = centre + uAxis * uOffset + wAxis * wOffset + normal * PATCH_OFFSET

			local patch = Instance.new("Part")
			patch.Name = tostring(#patches + 1)
			patch.Size = Vector3.new(tileU, PATCH_THICKNESS, tileW)
			patch.CFrame = CFrame.fromMatrix(position, uAxis, normal)
			patch.Color = DIRT_COLOR
			patch.Material = Enum.Material.SmoothPlastic
			patch.Transparency = 0
			patch.Anchored = true
			patch.CanCollide = false
			patch.CanTouch = false
			patch.CanQuery = true
			patch.CastShadow = false
			patch.Parent = dirtFolder
			CollectionService:AddTag(patch, DIRT_TAG)
			table.insert(patches, patch)
		end
	end
end

-- Builds a car at `position` (position.Y is the ground height) inside `parent`.
-- Returns the car Model, the ordered body dirt patches and the 4 tire patches.
function CarBuilder.build(position: Vector3, bodyColor: Color3, parent: Instance): (Model, { BasePart }, { BasePart })
	local model = Instance.new("Model")
	model.Name = "DirtyCar"

	local dirtFolder = Instance.new("Folder")
	dirtFolder.Name = "Dirt"
	dirtFolder.Parent = model

	local tireFolder = Instance.new("Folder")
	tireFolder.Name = "Tires"
	tireFolder.Parent = model

	-- Sizes of the main blocks.
	local bodySize = Vector3.new(7, 2.5, 14)
	local cabinSize = Vector3.new(6, 2, 7)
	local bodyCentre = Vector3.new(position.X, position.Y + 1.0 + bodySize.Y / 2, position.Z)
	local bodyTopY = bodyCentre.Y + bodySize.Y / 2
	local cabinCentre = Vector3.new(position.X, bodyTopY + cabinSize.Y / 2, position.Z + 1.5)

	-- Body and cabin.
	local body = makeBlock("Body", bodySize, CFrame.new(bodyCentre), bodyColor, model)
	makeBlock("Cabin", cabinSize, CFrame.new(cabinCentre), bodyColor:Lerp(Color3.new(1, 1, 1), 0.25), model)

	-- Wheels: cylinders lie along the X axis by default, which is what we want.
	-- The outer face sits a hair inside the body side so it never flickers against it.
	local wheelX = bodySize.X / 2 - 0.5 - 0.05
	local wheelZ = 4.5
	for _, sideX in { -wheelX, wheelX } do
		for _, offsetZ in { -wheelZ, wheelZ } do
			local wheel = makeBlock(
				"Wheel",
				Vector3.new(1, 2, 2), -- width 1, diameter 2 (radius 1)
				CFrame.new(position.X + sideX, position.Y + 1, position.Z + offsetZ),
				Color3.fromRGB(20, 20, 20),
				model
			)
			wheel.Shape = Enum.PartType.Cylinder
		end
	end

	-- Dirt patches. Directions used below:
	local right = Vector3.new(1, 0, 0)
	local up = Vector3.new(0, 1, 0)
	local back = Vector3.new(0, 0, 1)

	local patches: { BasePart } = {}

	-- Body sides, front and back (the lower edge is above the wheels' hidden part, all visible).
	local bodyHalf = bodySize / 2
	tileRectangle(dirtFolder, patches, bodyCentre + right * bodyHalf.X, right, back, bodySize.Z, bodySize.Y)
	tileRectangle(dirtFolder, patches, bodyCentre - right * bodyHalf.X, -right, back, bodySize.Z, bodySize.Y)
	tileRectangle(dirtFolder, patches, bodyCentre - back * bodyHalf.Z, -back, right, bodySize.X, bodySize.Y)
	tileRectangle(dirtFolder, patches, bodyCentre + back * bodyHalf.Z, back, right, bodySize.X, bodySize.Y)

	-- Body top: only the hood (in front of the cabin) and the trunk (behind it).
	-- The strip under the cabin is skipped because nobody can see or reach it.
	local bodyFrontZ = bodyCentre.Z - bodyHalf.Z
	local bodyBackZ = bodyCentre.Z + bodyHalf.Z
	local cabinFrontZ = cabinCentre.Z - cabinSize.Z / 2
	local cabinBackZ = cabinCentre.Z + cabinSize.Z / 2

	local hoodLength = cabinFrontZ - bodyFrontZ
	local hoodCentre = Vector3.new(bodyCentre.X, bodyTopY, bodyFrontZ + hoodLength / 2)
	tileRectangle(dirtFolder, patches, hoodCentre, up, right, bodySize.X, hoodLength)

	local trunkLength = bodyBackZ - cabinBackZ
	local trunkCentre = Vector3.new(bodyCentre.X, bodyTopY, cabinBackZ + trunkLength / 2)
	tileRectangle(dirtFolder, patches, trunkCentre, up, right, bodySize.X, trunkLength)

	-- Cabin: top, left, right, front, back.
	local cabinHalf = cabinSize / 2
	tileRectangle(dirtFolder, patches, cabinCentre + up * cabinHalf.Y, up, right, cabinSize.X, cabinSize.Z)
	tileRectangle(dirtFolder, patches, cabinCentre + right * cabinHalf.X, right, back, cabinSize.Z, cabinSize.Y)
	tileRectangle(dirtFolder, patches, cabinCentre - right * cabinHalf.X, -right, back, cabinSize.Z, cabinSize.Y)
	tileRectangle(dirtFolder, patches, cabinCentre - back * cabinHalf.Z, -back, right, cabinSize.X, cabinSize.Y)
	tileRectangle(dirtFolder, patches, cabinCentre + back * cabinHalf.Z, back, right, cabinSize.X, cabinSize.Y)

	-- Tire patches: one grimy disc per wheel, like a hubcap, floating just outside the
	-- body side patches so a ray from the side hits it first.
	local tirePatches: { BasePart } = {}
	for _, sideSign in { -1, 1 } do
		for _, offsetZ in { -wheelZ, wheelZ } do
			local disc = Instance.new("Part")
			disc.Name = tostring(#tirePatches + 1)
			disc.Shape = Enum.PartType.Cylinder -- the cylinder's long axis is X, so it faces sideways
			disc.Size = Vector3.new(0.1, 1.8, 1.8)
			disc.CFrame = CFrame.new(position.X + sideSign * TIRE_DISC_X, position.Y + 1, position.Z + offsetZ)
			disc.Color = TIRE_GRIME_COLOR
			disc.Material = Enum.Material.SmoothPlastic
			disc.Transparency = 0
			disc.Anchored = true
			disc.CanCollide = false
			disc.CanTouch = false
			disc.CanQuery = true
			disc.CastShadow = false
			disc.Parent = tireFolder
			CollectionService:AddTag(disc, TIRE_TAG)
			table.insert(tirePatches, disc)
		end
	end

	-- Finish the model: the body is the "main" part, and the car streams in as one piece.
	model.PrimaryPart = body
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model.Parent = parent

	return model, patches, tirePatches
end

return CarBuilder
