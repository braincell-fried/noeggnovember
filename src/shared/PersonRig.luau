--!strict
-- Turns a PersonShape figure into parts: with joints for people who animate, or plain anchored
-- parts for crowds that are moved all at once.

local PersonShape = require(script.Parent.PersonShape)

export type Rig = { model: Model, root: BasePart, joints: { [string]: Motor6D }, parts: { BasePart } }

local PersonRig = {}

local function colorOf(c: PersonShape.RGB): Color3
	return Color3.fromRGB(c.r, c.g, c.b)
end

local function offsetOf(piece: PersonShape.Piece): CFrame
	return CFrame.new(piece.x, piece.y, piece.z) * CFrame.Angles(math.rad(piece.rx), math.rad(piece.ry), math.rad(piece.rz))
end

-- Paints the eyes, mouth and so on onto the invisible plate in front of the head.
local function paintFace(plate: BasePart, marks: { PersonShape.Mark })
	local gui = Instance.new("SurfaceGui")
	gui.Name = "FaceGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(128, 128)
	gui.LightInfluence = 1
	gui.MaxDistance = 100
	local frames: { [string]: Frame } = {}
	for index, mark in marks do
		local frame = Instance.new("Frame")
		frame.Name = mark.name
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.fromScale(mark.x, mark.y)
		frame.Size = UDim2.fromScale(mark.w, mark.h)
		frame.Rotation = mark.rot
		frame.BackgroundColor3 = colorOf(mark.color)
		frame.BackgroundTransparency = mark.alpha
		frame.BorderSizePixel = 0
		frame.ZIndex = index
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(mark.round / 2, 0)
		corner.Parent = frame
		frames[mark.name] = frame
		frame.Parent = if mark.parent then frames[mark.parent] else gui
	end
	gui.Parent = plate
end

local function makePart(piece: PersonShape.Piece): BasePart
	local part = Instance.new("Part")
	part.Name = piece.name
	part.Size = Vector3.new(piece.sx, piece.sy, piece.sz)
	part.Color = colorOf(piece.color)
	part.Material = Enum.Material.SmoothPlastic
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = piece.face == nil
	if piece.shape == "Cylinder" then
		part.Shape = Enum.PartType.Cylinder
	elseif piece.shape == "Ball" then
		-- a sphere mesh can be stretched into an egg shape; a Ball part cannot
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	end
	local marks = piece.face
	if marks then
		part.Transparency = 1
		paintFace(part, marks)
	end
	return part
end

-- Builds the person around the origin. motors = false: every part is anchored and there is no root
-- joint; move the parts with PersonRig.place. motors = true: move only the root.
function PersonRig.build(name: string, figure: PersonShape.Figure, motors: boolean): Rig
	local model = Instance.new("Model")
	model.Name = name

	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(1, 1, 1)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.Parent = model

	local parts: { BasePart } = {}
	for index, piece in figure.pieces do
		local part = makePart(piece)
		part.Anchored = not motors
		part.Massless = true
		part.CFrame = offsetOf(piece)
		part.Parent = model
		parts[index] = part
	end

	local joints: { [string]: Motor6D } = {}
	if motors then
		-- The first piece of each joint carries it; the joint's other pieces are welded to that one.
		local carriers: { [string]: BasePart } = {}
		local places: { [BasePart]: CFrame } = { [root] = CFrame.identity }
		for index, piece in figure.pieces do
			places[parts[index]] = offsetOf(piece)
			local joint = piece.joint
			if joint and not carriers[joint] then
				carriers[joint] = parts[index]
			end
		end
		for _, joint in figure.joints do
			local child = carriers[joint.name]
			local parent = if joint.parent then carriers[joint.parent] else root
			if child and parent then
				local pivot = CFrame.new(joint.x, joint.y, joint.z)
				local motor = Instance.new("Motor6D")
				motor.Name = joint.name
				motor.Part0 = parent
				motor.Part1 = child
				motor.C0 = places[parent]:ToObjectSpace(pivot)
				motor.C1 = places[child]:ToObjectSpace(pivot)
				motor.Parent = child
				joints[joint.name] = motor
			end
		end
		for index, piece in figure.pieces do
			local part = parts[index]
			local carrier = if piece.joint then carriers[piece.joint] else root
			if carrier and carrier ~= part then
				local weld = Instance.new("Weld")
				weld.Part0 = carrier
				weld.Part1 = part
				weld.C0 = places[carrier]:ToObjectSpace(places[part])
				weld.C1 = CFrame.identity
				weld.Parent = part
			end
		end
	end

	model.PrimaryPart = root
	return { model = model, root = root, joints = joints, parts = parts }
end

-- Works out where every part goes for a person standing at base (the root) in a pose, and appends
-- them to outParts / outPlaces, ready for Workspace:BulkMoveTo. parts is in figure.pieces order.
function PersonRig.place(figure: PersonShape.Figure, base: CFrame, pose: { [string]: PersonShape.Angles }, parts: { BasePart }, outParts: { BasePart }, outPlaces: { CFrame })
	local turned: { [string]: CFrame } = {}
	for _, joint in figure.joints do
		local from = if joint.parent then turned[joint.parent] else CFrame.identity
		local angles = pose[joint.name]
		if angles then
			local pivot = Vector3.new(joint.x, joint.y, joint.z)
			from = from * CFrame.new(pivot) * CFrame.Angles(angles.rx, angles.ry, angles.rz) * CFrame.new(-pivot)
		end
		turned[joint.name] = from
	end
	for index, piece in figure.pieces do
		local part = parts[index]
		if part then
			local from = if piece.joint then turned[piece.joint] else CFrame.identity
			table.insert(outParts, part)
			table.insert(outPlaces, base * from * offsetOf(piece))
		end
	end
end

return PersonRig
