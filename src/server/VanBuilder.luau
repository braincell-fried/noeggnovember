--!strict
-- The company van: three sizes built from blocks, wedges and cylinders, painted with the owner's skin,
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
local HUB = Color3.fromRGB(190, 195, 205)
local LAMP = Color3.fromRGB(255, 246, 205)
local TAIL = Color3.fromRGB(200, 30, 34)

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

	-- Adds one anchored part. Details can't be bumped into or block a ray; `solid` parts can.
	local function add(part: BasePart, name: string, size: Vector3, offset: Vector3, color: Color3, solid: boolean?): BasePart
		part.Name = name
		part.Size = size
		part.CFrame = CFrame.new(position + offset)
		part.Color = color
		part.Material = Enum.Material.SmoothPlastic
		part.Anchored = true
		part.CanCollide = solid == true
		part.CanQuery = solid == true
		part.CanTouch = false
		part.CastShadow = solid == true
		part.Parent = model
		return part
	end
	local function make(name: string, size: Vector3, offset: Vector3, color: Color3, solid: boolean?): BasePart
		return add(Instance.new("Part"), name, size, offset, color, solid)
	end
	-- A cylinder lies along x; `sideways` turns its round face to the sides of the van.
	local function round(name: string, size: Vector3, offset: Vector3, color: Color3, sideways: boolean?, solid: boolean?): BasePart
		local part = Instance.new("Part")
		part.Shape = Enum.PartType.Cylinder
		add(part, name, size, offset, color, solid)
		if sideways then
			part.CFrame = CFrame.new(position + offset) * CFrame.Angles(0, math.pi / 2, 0)
		end
		return part
	end

	local cab = 3.5
	local length = shape.box + cab
	local half = shape.width / 2
	local boxX = -cab / 2
	local boxFront = shape.box / 2 - cab / 2 -- where the cargo box ends and the cab starts
	local front = length / 2
	local bottom = 1.2
	local top = bottom + shape.height
	local waist = bottom + shape.height * 0.4 -- bottom of the cab windows
	local cabTop = bottom + shape.height * 0.8
	local slope = 1.3 -- how far the windscreen leans

	local box = make("Box", Vector3.new(shape.box, shape.height, shape.width), Vector3.new(boxX, bottom + shape.height / 2, 0), paint, true)
	box.Material = material
	local nose = make("Cab", Vector3.new(cab, waist - bottom, shape.width), Vector3.new(boxFront + cab / 2, (bottom + waist) / 2, 0), paint, true)
	nose.Material = material
	local roof = make("CabRoof", Vector3.new(cab - slope, cabTop - waist, shape.width), Vector3.new(boxFront + (cab - slope) / 2, (waist + cabTop) / 2, 0), paint, true)
	roof.Material = material
	-- The sloped windscreen: a wedge turned so that it falls away towards the front.
	local screen = add(Instance.new("WedgePart"), "Windscreen", Vector3.new(shape.width - 0.3, cabTop - waist, slope), Vector3.zero, GLASS, true)
	screen.Material = Enum.Material.Glass
	screen.CFrame = CFrame.new(position + Vector3.new(front - slope / 2, (waist + cabTop) / 2, 0)) * CFrame.Angles(0, -math.pi / 2, 0)

	-- Cab door: window, seam, handle and mirror on each side.
	for _, side in { -1, 1 } do
		local window = make("Window", Vector3.new(cab - slope - 0.5, cabTop - waist - 0.45, 0.1), Vector3.new(boxFront + (cab - slope) / 2 + 0.1, (waist + cabTop) / 2, side * half), GLASS)
		window.Material = Enum.Material.Glass
		make("Seam", Vector3.new(0.08, cabTop - bottom - 0.3, 0.06), Vector3.new(boxFront + 0.15, (bottom + cabTop) / 2, side * half), TYRE)
		make("Handle", Vector3.new(0.5, 0.14, 0.1), Vector3.new(boxFront + 0.7, waist - 0.35, side * (half + 0.02)), TYRE)
		make("Mirror", Vector3.new(0.2, 0.7, 0.45), Vector3.new(front - slope - 0.1, waist + 0.5, side * (half + 0.22)), TYRE)
	end

	-- Front face and back doors.
	make("Bumper", Vector3.new(0.35, 0.6, shape.width + 0.1), Vector3.new(front + 0.05, bottom + 0.2, 0), TYRE)
	make("Bumper", Vector3.new(0.35, 0.6, shape.width + 0.1), Vector3.new(-front - 0.05, bottom + 0.2, 0), TYRE)
	make("Grille", Vector3.new(0.12, 0.55, shape.width * 0.45), Vector3.new(front, waist - 0.55, 0), TYRE)
	make("DoorSeam", Vector3.new(0.06, shape.height - 0.6, 0.08), Vector3.new(-front, bottom + shape.height / 2 + 0.1, 0), TYRE)
	make("DoorHandle", Vector3.new(0.12, 0.14, 1), Vector3.new(-front - 0.02, bottom + shape.height * 0.45, 0), TYRE)
	for _, side in { -1, 1 } do
		make("HeadLight", Vector3.new(0.14, 0.45, 0.8), Vector3.new(front, waist - 0.5, side * (half - 0.65)), LAMP)
		make("TailLight", Vector3.new(0.14, 1, 0.45), Vector3.new(-front, bottom + 1.3, side * (half - 0.35)), TAIL)
	end

	make("Stripe", Vector3.new(length + 0.06, 0.4, shape.width + 0.06), Vector3.new(0, bottom + 0.9, 0), accent)
	for _, x in { -length / 2 + 1.8, length / 2 - 1.8 } do
		-- A dark arch over the wheels, then the tyres and hubs.
		make("Arch", Vector3.new(3, 0.3, shape.width + 0.2), Vector3.new(x, bottom + 1.28, 0), TYRE)
		for _, z in { -half, half } do
			round("Wheel", Vector3.new(0.9, 2.4, 2.4), Vector3.new(x, bottom, z), TYRE, true, true)
		end
		local hub = round("Hub", Vector3.new(shape.width + 1, 1.2, 1.2), Vector3.new(x, bottom, 0), HUB, true)
		hub.Material = Enum.Material.Metal
	end
	if tier >= 2 then
		for _, side in { -1, 1 } do
			make("RoofRack", Vector3.new(shape.box - 1, 0.25, 0.25), Vector3.new(boxX, top + 0.5, side * (half - 0.6)), accent)
		end
		for _, x in { -shape.box / 2 + 1, 0, shape.box / 2 - 1 } do
			make("RackBar", Vector3.new(0.25, 0.5, shape.width - 1), Vector3.new(boxX + x, top + 0.25, 0), accent)
		end
	end
	if tier >= 3 then
		local bar = make("LightBar", Vector3.new(0.6, 0.45, shape.width - 1.5), Vector3.new(boxFront + 1, cabTop + 0.22, 0), accent)
		bar.Material = Enum.Material.Neon
		round("Tank", Vector3.new(3.6, 1.5, 1.5), Vector3.new(boxX, top + 1.35, 0), paint).Material = material
		make("Reel", Vector3.new(1, 1, 1), Vector3.new(boxX - 2.6, top + 1.1, 0), TYRE)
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
