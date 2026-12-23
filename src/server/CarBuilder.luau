--!strict
-- Builds a client's car from the shapes in CarShapes (one of seven kinds), covers its
-- paint and windows with small "dirt patches", and puts a grimy disc (tyre patch) on
-- each of the four wheels.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CarShapes = require(ReplicatedStorage.Shared.CarShapes)
local Config = require(ReplicatedStorage.Shared.Config)
local PartKit = require(ReplicatedStorage.Shared.PartKit)

local DIRT_TAG: string = Config.DIRT_TAG
local TIRE_TAG: string = Config.TIRE_TAG

local DIRT_COLOR = Color3.fromRGB(110, 85, 55)
local TIRE_GRIME_COLOR = Color3.fromRGB(80, 60, 40)

local CarBuilder = {}

-- Makes one patch: named by its number, tagged, and the thing a tool's ray hits.
local function makePatch(spot: CarShapes.PatchSpot, base: CFrame, color: Color3, tag: string, folder: Folder, list: { BasePart }, round: boolean)
	local patch = Instance.new("Part")
	patch.Name = tostring(#list + 1)
	if round then
		patch.Shape = Enum.PartType.Cylinder -- the long axis is X, so it faces sideways
	end
	patch.Size = Vector3.new(spot.sx, spot.sy, spot.sz)
	patch.CFrame = base * CFrame.new(spot.x, spot.y, spot.z) * CFrame.Angles(math.rad(spot.rx), math.rad(spot.ry), math.rad(spot.rz))
	patch.Color = color
	patch.Material = Enum.Material.SmoothPlastic
	patch.Transparency = 0
	patch.Anchored = true
	patch.CanCollide = false
	patch.CanTouch = false
	patch.CanQuery = true
	patch.CastShadow = false
	patch.Parent = folder
	CollectionService:AddTag(patch, tag)
	table.insert(list, patch)
end

-- Builds a car at `position` (position.Y is the ground height) inside `parent`.
-- `clientId` picks the kind of car and the number plate (a sedan if left out).
-- Returns the car Model, the ordered body dirt patches and the 4 tire patches.
function CarBuilder.build(position: Vector3, bodyColor: Color3, parent: Instance, clientId: string?): (Model, { BasePart }, { BasePart })
	local kind = CarShapes.kindOf(clientId or "")
	local base = CFrame.new(position)

	local model = Instance.new("Model")
	model.Name = "DirtyCar"
	model:SetAttribute("CarType", kind)

	local dirtFolder = Instance.new("Folder")
	dirtFolder.Name = "Dirt"
	dirtFolder.Parent = model

	local tireFolder = Instance.new("Folder")
	tireFolder.Name = "Tires"
	tireFolder.Parent = model

	local body: BasePart? = nil
	for _, piece in CarShapes.full(kind, CarShapes.plateOf(clientId or "")) do
		local part = PartKit.make(model, piece, base, bodyColor)
		if piece.name == "Body" then
			body = part
		end
	end

	local patches: { BasePart } = {}
	for _, spot in CarShapes.patches(kind) do
		makePatch(spot, base, DIRT_COLOR, DIRT_TAG, dirtFolder, patches, false)
	end
	local tirePatches: { BasePart } = {}
	for _, spot in CarShapes.tyres(kind) do
		makePatch(spot, base, TIRE_GRIME_COLOR, TIRE_TAG, tireFolder, tirePatches, true)
	end

	-- Finish the model: the body is the "main" part, and the car streams in as one piece.
	model.PrimaryPart = body
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model.Parent = parent

	return model, patches, tirePatches
end

return CarBuilder
