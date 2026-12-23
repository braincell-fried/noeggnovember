--!strict
-- Turns a car piece (plain numbers from CarShapes) into a real part. Used by the server
-- for the clients' cars and by the client for passing traffic.

local CarShapes = require(script.Parent.CarShapes)

type Piece = CarShapes.Piece

-- Colour and material of everything that is not paint.
local LOOKS: { [string]: { color: Color3, material: Enum.Material } } = {
	trim = { color = Color3.fromRGB(42, 44, 48), material = Enum.Material.SmoothPlastic },
	glass = { color = Color3.fromRGB(62, 92, 116), material = Enum.Material.Glass },
	tyre = { color = Color3.fromRGB(24, 24, 27), material = Enum.Material.SmoothPlastic },
	rim = { color = Color3.fromRGB(196, 202, 210), material = Enum.Material.Metal },
	head = { color = Color3.fromRGB(255, 246, 205), material = Enum.Material.SmoothPlastic },
	tail = { color = Color3.fromRGB(200, 30, 34), material = Enum.Material.SmoothPlastic },
	plate = { color = Color3.fromRGB(245, 242, 225), material = Enum.Material.SmoothPlastic },
}

local PartKit = {}

-- Where a piece sits relative to the car, so movers can do base * offset.
function PartKit.offset(piece: Piece): CFrame
	return CFrame.new(piece.x, piece.y, piece.z) * CFrame.Angles(math.rad(piece.rx), math.rad(piece.ry), math.rad(piece.rz))
end

-- The lettering of a number plate, on the face that points away from the car.
local function letter(part: BasePart, text: string, front: boolean)
	local gui = Instance.new("SurfaceGui")
	gui.Face = if front then Enum.NormalId.Front else Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(30, 35, 55)
	label.Text = text
	label.Parent = gui
	gui.Parent = part
end

-- Makes one anchored part. Only `solid` pieces can be bumped into or hit by rays.
function PartKit.make(parent: Instance, piece: Piece, base: CFrame, paint: Color3): BasePart
	local part: BasePart
	if piece.shape == "Wedge" then
		part = Instance.new("WedgePart")
	else
		local block = Instance.new("Part")
		if piece.shape == "Cylinder" then
			block.Shape = Enum.PartType.Cylinder
		end
		part = block
	end
	part.Name = piece.name
	part.Size = Vector3.new(piece.sx, piece.sy, piece.sz)
	part.CFrame = base * PartKit.offset(piece)
	local look = LOOKS[piece.role]
	part.Color = if look then look.color else paint
	part.Material = if look then look.material else Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = piece.solid
	part.CanQuery = piece.solid
	part.CanTouch = false
	part.CastShadow = piece.solid or math.max(piece.sx, piece.sy, piece.sz) >= 3
	local text = piece.text
	if text then
		letter(part, text, piece.z < 0)
	end
	part.Parent = parent
	return part
end

return PartKit
