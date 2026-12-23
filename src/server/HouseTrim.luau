--!strict
-- Turns the boxes of the Facade grammar into parts on a house. Looks only.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Facade = require(ReplicatedStorage.Shared.Facade)

local HouseTrim = {}

local function place(parent: Instance, base: CFrame, style: Facade.Style, boxes: { Facade.Box })
	for _, box in boxes do
		local part = Instance.new("Part")
		part.Name = if box.glow then "LitWindow" else box.name
		part.Size = Vector3.new(box.x1 - box.x0, box.y1 - box.y0, box.z1 - box.z0)
		part.CFrame = base * CFrame.new((box.x0 + box.x1) / 2, (box.y0 + box.y1) / 2, (box.z0 + box.z1) / 2)
		part.Color = Color3.fromRGB(box.color.r, box.color.g, box.color.b)
		local material: Enum.Material = (Enum.Material :: any)[box.material]
		if box.glow and (style == "neon" or style == "gold") then
			material = Enum.Material.Neon
		end
		part.Material = material
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = math.max(part.Size.X, part.Size.Y, part.Size.Z) >= 10
		if box.glow then
			CollectionService:AddTag(part, "CityGlow")
		end
		part.Parent = parent
	end
end

-- `base` is the house's own origin, on the ground (-z faces the street).
function HouseTrim.build(parent: Instance, base: CFrame, style: Facade.Style, spec: Facade.Spec)
	place(parent, base, style, Facade.build(style, spec))
	place(parent, base, style, Facade.sides(style, spec))
end

return HouseTrim
