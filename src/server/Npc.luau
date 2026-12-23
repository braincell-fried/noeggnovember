--!strict
-- A blocky computer-controlled person. Every part is anchored; one shared loop moves
-- only the people who are walking or swinging, so standing still costs nothing.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

export type Look = {
	shirt: Color3,
	hair: Color3,
	purse: Color3?, -- carried in the right hand
}

type Piece = {
	part: BasePart,
	offset: CFrame, -- position relative to the root
	pivot: Vector3?, -- arms only: the shoulder they swing around
}

type Data = {
	model: Model,
	root: BasePart,
	pieces: { Piece },
	position: Vector3, -- where the feet are
	facing: Vector3, -- flat direction
	points: { Vector3 }?,
	nextPoint: number,
	speed: number,
	onDone: (() -> ())?,
	swinging: boolean,
	clock: number,
	bubble: TextLabel,
	bubbleGui: BillboardGui,
	bubbleId: number,
	meterGui: BillboardGui,
	meterFill: Frame,
}

local ROOT_HEIGHT = 3 -- root centre above the feet
local SKIN = Color3.fromRGB(235, 190, 150)

local Npc = {}
Npc.__index = Npc

export type Npc = typeof(setmetatable({} :: Data, Npc))

-- The people who need updating each frame.
local active: { [Npc]: boolean } = {}

-- Moves every part to match the person's position, facing and arm swing.
local function place(self: Npc)
	local centre = self.position + Vector3.new(0, ROOT_HEIGHT, 0)
	local base = CFrame.lookAt(centre, centre + self.facing)
	local angle = if self.swinging then math.sin(self.clock * 14) * 1.4 else 0

	self.root.CFrame = base
	for _, piece in self.pieces do
		local offset = piece.offset
		local pivot = piece.pivot
		if pivot and angle ~= 0 then
			local turn = CFrame.new(pivot) * CFrame.Angles(angle, 0, 0) * CFrame.new(-pivot)
			offset = turn * offset
		end
		piece.part.CFrame = base * offset
	end
end

-- Turns toward a flat direction (ignores tiny ones).
local function turnTo(self: Npc, direction: Vector3)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude > 0.05 then
		self.facing = flat.Unit
	end
end

local function step(self: Npc, dt: number)
	self.clock += dt
	local points = self.points
	if points then
		local target = points[self.nextPoint]
		local flat = Vector3.new(target.X, 0, target.Z)
		local offset = flat - Vector3.new(self.position.X, 0, self.position.Z)
		local travel = self.speed * dt
		if offset.Magnitude <= travel then
			self.position = flat
			self.nextPoint += 1
			if self.nextPoint > #points then
				self.points = nil
				local done = self.onDone
				self.onDone = nil
				if done then
					task.defer(done)
				end
			end
		else
			turnTo(self, offset)
			self.position += offset.Unit * travel
		end
	end
	place(self)
	if not self.points and not self.swinging then
		active[self] = nil
	end
end

RunService.Heartbeat:Connect(function(dt: number)
	for npc in active do
		step(npc, dt)
	end
end)

local function makeBillboard(name: string, size: UDim2, height: number, parent: BasePart): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = name
	gui.Size = size
	gui.StudsOffsetWorldSpace = Vector3.new(0, height, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 90
	gui.Enabled = false
	gui.Parent = parent
	return gui
end

function Npc.new(name: string, position: Vector3, look: Look): Npc
	local model = Instance.new("Model")
	model.Name = name
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local function make(partName: string, size: Vector3, color: Color3): Part
		local part = Instance.new("Part")
		part.Name = partName
		part.Size = size
		part.Color = color
		part.Material = Enum.Material.SmoothPlastic
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Parent = model
		return part
	end

	local root = make("Root", Vector3.new(1, 1, 1), look.shirt)
	root.Transparency = 1

	local pieces: { Piece } = {}
	local function add(partName: string, size: Vector3, color: Color3, offset: Vector3, pivot: Vector3?)
		table.insert(pieces, { part = make(partName, size, color), offset = CFrame.new(offset), pivot = pivot })
	end

	local trousers = Color3.fromRGB(60, 60, 75)
	add("Torso", Vector3.new(2, 2, 1), look.shirt, Vector3.new(0, 0, 0))
	add("Head", Vector3.new(1.3, 1.3, 1.3), SKIN, Vector3.new(0, 1.65, 0))
	add("Hair", Vector3.new(1.45, 0.5, 1.45), look.hair, Vector3.new(0, 2.45, 0.05))
	add("LeftLeg", Vector3.new(0.9, 2, 0.9), trousers, Vector3.new(-0.5, -2, 0))
	add("RightLeg", Vector3.new(0.9, 2, 0.9), trousers, Vector3.new(0.5, -2, 0))
	add("LeftArm", Vector3.new(0.7, 2, 0.7), look.shirt, Vector3.new(-1.4, 0, 0), Vector3.new(-1.4, 0.8, 0))
	add("RightArm", Vector3.new(0.7, 2, 0.7), look.shirt, Vector3.new(1.4, 0, 0), Vector3.new(1.4, 0.8, 0))
	if look.purse then
		add("Purse", Vector3.new(0.6, 0.8, 1), look.purse, Vector3.new(1.5, -1.3, 0), Vector3.new(1.4, 0.8, 0))
	end

	-- Speech bubble.
	local bubbleGui = makeBillboard("Bubble", UDim2.fromOffset(220, 70), 5, root)
	local bubble = Instance.new("TextLabel")
	bubble.Size = UDim2.fromScale(1, 1)
	bubble.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	bubble.TextColor3 = Color3.fromRGB(25, 25, 30)
	bubble.Font = Enum.Font.GothamMedium
	bubble.TextScaled = true
	bubble.TextWrapped = true
	local textLimit = Instance.new("UITextSizeConstraint")
	textLimit.MaxTextSize = 18
	textLimit.Parent = bubble
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.2, 0)
	corner.Parent = bubble
	bubble.Parent = bubbleGui

	-- Suspicion meter over the head.
	local meterGui = makeBillboard("Meter", UDim2.fromOffset(80, 10), 3.5, root)
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
	back.BorderSizePixel = 0
	back.Parent = meterGui
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Color3.fromRGB(230, 60, 50)
	fill.BorderSizePixel = 0
	fill.Parent = back

	model.PrimaryPart = root
	local self: Npc = setmetatable({
		model = model,
		root = root :: BasePart,
		pieces = pieces,
		position = Vector3.new(position.X, 0, position.Z),
		facing = Vector3.new(0, 0, -1),
		points = nil :: { Vector3 }?,
		nextPoint = 1,
		speed = 0,
		onDone = nil :: (() -> ())?,
		swinging = false,
		clock = 0,
		bubble = bubble,
		bubbleGui = bubbleGui,
		bubbleId = 0,
		meterGui = meterGui,
		meterFill = fill,
	}, Npc)
	place(self)
	model.Parent = Workspace
	return self
end

-- Walks through the points in order. A new walk (or stop) cancels the old one,
-- and the old onDone is then never called.
function Npc.walk(self: Npc, points: { Vector3 }, speed: number, onDone: (() -> ())?)
	if #points == 0 then
		return
	end
	self.points = table.clone(points)
	self.nextPoint = 1
	self.speed = speed
	self.onDone = onDone
	active[self] = true
end

-- Jumps straight to a position.
function Npc.place(self: Npc, position: Vector3)
	self.position = Vector3.new(position.X, 0, position.Z)
	place(self)
end

function Npc.face(self: Npc, position: Vector3)
	turnTo(self, position - self.position)
	place(self)
end

function Npc.stop(self: Npc)
	self.points = nil
	self.onDone = nil
end

function Npc.say(self: Npc, text: string, seconds: number)
	self.bubbleId += 1
	local id = self.bubbleId
	self.bubble.Text = text
	self.bubbleGui.Enabled = true
	task.delay(seconds, function()
		if self.bubbleId == id then
			self.bubbleGui.Enabled = false
		end
	end)
end

-- Arm and purse swinging.
function Npc.swing(self: Npc, on: boolean)
	self.swinging = on
	if on then
		active[self] = true
	else
		place(self)
	end
end

-- Shows the suspicion meter (0 to 100), or hides it with nil.
function Npc.meter(self: Npc, value: number?)
	if value == nil or value <= 0 then
		self.meterGui.Enabled = false
		return
	end
	self.meterFill.Size = UDim2.fromScale(math.clamp(value / 100, 0, 1), 1)
	self.meterGui.Enabled = true
end

function Npc.eye(self: Npc): Vector3
	return self.root.Position + Vector3.new(0, 1.8, 0)
end

function Npc.look(self: Npc): Vector3
	return self.facing
end

function Npc.destroy(self: Npc)
	active[self] = nil
	self.model:Destroy()
end

return Npc
