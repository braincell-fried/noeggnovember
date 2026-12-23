--!strict
-- The company van: three sizes built from simple blocks, painted with the owner's skin,
-- with their garage icon and slogan on the side. It only builds; Travel decides which to show.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Skins = require(ReplicatedStorage.Shared.Skins)

export type Style = {
	tier: number, -- 1 to 3
	skin: Skins.SkinDef?, -- van paint
	sign: Skins.SkinDef?, -- icon and sign colours
	slogan: Skins.SkinDef?,
}

local PLAIN = Color3.fromRGB(225, 225, 220)
local TRIM = Color3.fromRGB(80, 90, 110)
local GLASS = Color3.fromRGB(170, 215, 245)
local TYRE = Color3.fromRGB(25, 25, 28)

local VanBuilder = {}

-- Sizes per tier: length of the box, its height and the van's width.
local SHAPES = {
	{ box = 7, height = 4, width = 5.5 },
	{ box = 9, height = 5, width = 6 },
	{ box = 11, height = 6, width = 6.5 },
}

-- Builds a van standing on the ground at `position`, lying along the street (cab towards +x).
function VanBuilder.build(parent: Instance, position: Vector3, style: Style): Model
	local tier = math.clamp(style.tier, 1, 3)
	local shape = SHAPES[tier]
	local skin = style.skin
	local paint = if skin then skin.color else PLAIN
	local accent = if skin and skin.accent then skin.accent else TRIM
	local material = if skin and skin.material then skin.material else Enum.Material.SmoothPlastic

	local model = Instance.new("Model")
	model.Name = "Van"

	local function make(name: string, size: Vector3, offset: Vector3, color: Color3): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.CFrame = CFrame.new(position + offset)
		part.Color = color
		part.Material = Enum.Material.SmoothPlastic
		part.Anchored = true
		part.CanTouch = false
		part.Parent = model
		return part
	end

	local cab = 3.5
	local length = shape.box + cab
	local boxX = -cab / 2
	local cabX = shape.box / 2
	local bottom = 1.2

	local box = make(
		"Box",
		Vector3.new(shape.box, shape.height, shape.width),
		Vector3.new(boxX, bottom + shape.height / 2, 0),
		paint
	)
	box.Material = material
	local front = make(
		"Cab",
		Vector3.new(cab, shape.height * 0.75, shape.width),
		Vector3.new(cabX, bottom + shape.height * 0.375, 0),
		paint
	)
	front.Material = material
	make(
		"Windscreen",
		Vector3.new(0.2, shape.height * 0.3, shape.width - 0.6),
		Vector3.new(cabX + cab / 2 + 0.1, bottom + shape.height * 0.5, 0),
		GLASS
	)
	make(
		"Stripe",
		Vector3.new(length + 0.1, 0.5, shape.width + 0.1),
		Vector3.new(0, bottom + 0.8, 0),
		accent
	)
	for _, x in { -length / 2 + 1.8, length / 2 - 1.8 } do
		for _, z in { -shape.width / 2, shape.width / 2 } do
			local wheel = make("Wheel", Vector3.new(0.9, 2.4, 2.4), Vector3.zero, TYRE)
			wheel.Shape = Enum.PartType.Cylinder
			-- Turn the cylinder so its round face points sideways.
			wheel.CFrame = CFrame.new(position + Vector3.new(x, bottom, z)) * CFrame.Angles(0, math.pi / 2, 0)
		end
	end
	if tier >= 2 then
		make(
			"RoofRack",
			Vector3.new(shape.box - 1, 0.3, shape.width - 1),
			Vector3.new(boxX, bottom + shape.height + 0.5, 0),
			accent
		)
	end
	if tier >= 3 then
		local bar = make(
			"LightBar",
			Vector3.new(0.6, 0.5, shape.width - 1.5),
			Vector3.new(cabX, bottom + shape.height * 0.75 + 0.25, 0),
			accent
		)
		bar.Material = Enum.Material.Neon
		make("Tank", Vector3.new(3, 1.2, 2.5), Vector3.new(boxX, bottom + shape.height + 1.2, 0), paint)
	end

	-- The same lettering on both long sides.
	local sign = style.sign
	local slogan = style.slogan
	local background = if sign then sign.color else Color3.fromRGB(40, 70, 110)
	local ink = if sign and sign.accent then sign.accent else Color3.new(1, 1, 1)
	local icon = if sign and sign.text then sign.text .. " " else ""
	local words = icon .. (if slogan and slogan.text then slogan.text else "Detail Crew")
	for _, side in { -1, 1 } do
		local panel = make(
			"Sign",
			Vector3.new(shape.box - 0.8, shape.height * 0.4, 0.2),
			Vector3.new(boxX, bottom + shape.height * 0.62, side * (shape.width / 2 + 0.1)),
			background
		)
		local gui = Instance.new("SurfaceGui")
		-- Front faces -z (the street, for a van parked north of it); Back faces +z.
		gui.Face = if side < 0 then Enum.NormalId.Front else Enum.NormalId.Back
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.Font = Enum.Font.GothamBlack
		text.TextScaled = true
		text.TextWrapped = true
		text.TextColor3 = ink
		text.Text = words
		text.Parent = gui
		gui.Parent = panel
	end

	model.PrimaryPart = box
	model.Parent = parent
	return model
end

return VanBuilder
