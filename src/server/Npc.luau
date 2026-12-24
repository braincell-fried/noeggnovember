--!strict
-- A computer-controlled person. The server only moves an invisible anchored root; the limbs hang
-- on joints and every player's game animates them (People.client). Standing still costs nothing.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local PersonRig = require(ReplicatedStorage.Shared.PersonRig)
local PersonShape = require(ReplicatedStorage.Shared.PersonShape)
local Region = require(ReplicatedStorage.Shared.Region)
local RegionGround = require(ReplicatedStorage.Shared.RegionGround)

export type Look = {
	shirt: Color3,
	hair: Color3,
	purse: Color3?, -- carried in the right hand
}

type Data = {
	model: Model,
	root: BasePart,
	position: Vector3, -- where the feet are
	facing: Vector3, -- flat direction
	points: { Vector3 }?,
	nextPoint: number,
	speed: number,
	onDone: (() -> ())?,
	bubble: TextLabel,
	bubbleGui: BillboardGui,
	bubbleId: number,
	meterGui: BillboardGui,
	meterFill: Frame,
}

local ROOT_HEIGHT = 3 -- root centre above the feet
local WADE = Region.WATER_Y - 2.5 -- in deep water they keep their head up

local Npc = {}
Npc.__index = Npc

export type Npc = typeof(setmetatable({} :: Data, Npc))

-- The people who are walking.
local active: { [Npc]: boolean } = {}

-- Puts a position on whatever feet stand on there: road, pavement, garden or slope.
local function onGround(at: Vector3): Vector3
	return Vector3.new(at.X, math.max(RegionGround.standing(at.X, at.Z), WADE), at.Z)
end

local function rootPlace(self: Npc): CFrame
	local centre = self.position + Vector3.new(0, ROOT_HEIGHT, 0)
	return CFrame.lookAt(centre, centre + self.facing)
end

-- Only the root moves; the joints carry the rest along.
local function place(self: Npc)
	self.root.CFrame = rootPlace(self)
end

-- Turns toward a flat direction (ignores tiny ones).
local function turnTo(self: Npc, direction: Vector3)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude > 0.05 then
		self.facing = flat.Unit
	end
end

local function step(self: Npc, dt: number)
	local points = self.points
	if points then
		local target = points[self.nextPoint]
		local flat = Vector3.new(target.X, 0, target.Z)
		local offset = flat - Vector3.new(self.position.X, 0, self.position.Z)
		local travel = self.speed * dt
		if offset.Magnitude <= travel then
			self.position = onGround(flat)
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
			self.position = onGround(self.position + offset.Unit * travel)
		end
	end
	place(self)
	if not self.points then
		active[self] = nil
	end
end

RunService.Heartbeat:Connect(function(dt: number)
	for npc in active do
		step(npc, dt)
	end
end)

local function rgb(c: Color3): PersonShape.RGB
	return { r = math.round(c.R * 255), g = math.round(c.G * 255), b = math.round(c.B * 255) }
end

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
	local figure = PersonShape.figure(name, {
		shirt = rgb(look.shirt),
		hair = rgb(look.hair),
		purse = if look.purse then rgb(look.purse) else nil,
	})
	local rig = PersonRig.build(name, figure, true)
	local model, root = rig.model, rig.root
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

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

	local self: Npc = setmetatable({
		model = model,
		root = root,
		position = onGround(position),
		facing = Vector3.new(0, 0, -1),
		points = nil :: { Vector3 }?,
		nextPoint = 1,
		speed = 0,
		onDone = nil :: (() -> ())?,
		bubble = bubble,
		bubbleGui = bubbleGui,
		bubbleId = 0,
		meterGui = meterGui,
		meterFill = fill,
	}, Npc)
	-- Put every limb in place once; from now on only the root is moved.
	local parts: { BasePart }, places: { CFrame } = {}, {}
	root.CFrame = rootPlace(self)
	PersonRig.place(figure, root.CFrame, {}, rig.parts, parts, places)
	for index, part in parts do
		part.CFrame = places[index]
	end
	CollectionService:AddTag(model, "Person")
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

-- Jumps straight to a position (its height is that of the ground there).
function Npc.place(self: Npc, position: Vector3)
	self.position = onGround(position)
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
	self.model:SetAttribute("Talking", true)
	task.delay(seconds, function()
		if self.bubbleId == id then
			self.bubbleGui.Enabled = false
			self.model:SetAttribute("Talking", false)
		end
	end)
end

-- Angry arm waving (each player's game draws it).
function Npc.swing(self: Npc, on: boolean)
	self.model:SetAttribute("Angry", on)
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
