--!strict
-- Puts the furniture from Rooms into a home. Every part is anchored and decorative (no collision,
-- no queries, no touch), so owners see through it and nobody can get stuck on it. Named "Home_...".
-- The ceiling lamps glow: they get a soft light and the "CityGlow" tag, which CityLook switches on at dusk.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Clients = require(ReplicatedStorage.Shared.Clients)
local Rooms = require(ReplicatedStorage.Shared.Rooms)

local Interiors = {}

-- One box from Rooms as a part.
local function makePart(box: Rooms.Box, origin: CFrame): BasePart
	local part: BasePart
	if box.shape == "Wedge" then
		part = Instance.new("WedgePart")
	else
		local plain = Instance.new("Part")
		-- The shape is set before the size: a ball forces its three sides to be equal.
		if box.shape == "Cylinder" then
			plain.Shape = Enum.PartType.Cylinder
		elseif box.shape == "Ball" then
			plain.Shape = Enum.PartType.Ball
		end
		part = plain
	end
	part.Name = "Home_" .. box.name
	part.Size = Vector3.new(box.x1 - box.x0, box.y1 - box.y0, box.z1 - box.z0)
	part.CFrame = origin
		* CFrame.new((box.x0 + box.x1) / 2, (box.y0 + box.y1) / 2, (box.z0 + box.z1) / 2)
		* CFrame.Angles(math.rad(box.rx or 0), math.rad(box.ry or 0), math.rad(box.rz or 0))
	part.Color = Color3.fromRGB(box.color.r, box.color.g, box.color.b)
	part.Material = (Enum.Material :: any)[box.material] or Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

-- Furnishes one house. `origin` is the house's own frame (see WorldBuilder.buildLot), `index` is
-- its place among the city's homes.
function Interiors.build(folder: Folder, origin: CFrame, data: Clients.Lot, index: number)
	if data.kind == "pawn" then
		return
	end
	local boxes = Rooms.furnish(data.city, {
		half = data.houseSize.X / 2,
		height = data.houseSize.Y,
		depth = data.houseSize.Z,
		id = data.id,
		index = index,
		kind = data.kind,
	})
	for _, box in boxes do
		local part = makePart(box, origin)
		part.Parent = folder
		if box.glow then
			local light = Instance.new("PointLight")
			light.Color = part.Color
			light.Range = if data.houseSize.X >= Rooms.MANSION_WIDTH then 28 else 16
			light.Brightness = 0.8
			light.Shadows = false
			light.Parent = part
			CollectionService:AddTag(part, "CityGlow")
		end
	end
end

return Interiors
