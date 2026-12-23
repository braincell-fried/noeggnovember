--!strict
-- The feel of washing: spread jet and mist, water running down the paint, clinging foam,
-- a puddle under the car, wet gloss, arm movement, a tiny washer kick, vibration and a
-- shine sweep when the whole car is done. Only this player sees any of it, nothing here is
-- sent to the server, and any error just switches the extras off.
--
-- A body patch is a thin part whose local Y points out of the paint, so everything that
-- clings to it is placed with the patch's own CFrame and never leaves its rectangle.
-- Foam only sits on patches that are already finished for this step, so it never hides
-- where there is still work to do.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ToolEffects = require(script.Parent.ToolEffects)

local player = Players.LocalPlayer

local UP = Vector3.new(0, 1, 0)
local KICK_NAME = "WashKick"
local UNDO_NAME = "WashKickUndo"
local WATCH_EVERY = 0.1 -- how often patches and gloss are looked at
local DRY_SECONDS = 7
local PUDDLE_MAX = 5 -- widest puddle, studs
local SWEEP_SECONDS = 1.2
local WATER = Color3.fromRGB(180, 215, 250)
local SOAP = Color3.fromRGB(240, 246, 255)

local WashFeel = {}

-- One droplet or foam splat sticking to a patch. u and v are studs from the patch middle.
type Speck = {
	part: Part,
	patch: BasePart?,
	u: number,
	v: number,
	du: number, -- which way is downhill, in the patch's own u/v
	dv: number,
	limitU: number,
	limitV: number,
	speed: number,
	age: number,
	life: number,
}
type Puddle = { part: Part, at: Vector3, size: number }
type Joint = { joint: Instance, part: number, base: CFrame?, last: CFrame? }
type Wet = { base: number, level: number, gain: number, shown: number } -- shown = the shine on the part now
type Sweep = { car: CFrame, from: number, to: number, age: number, patches: { BasePart }, nextSpark: number }

type Session = {
	tool: Tool,
	name: string,
	character: Model,
	touch: boolean,
	spraying: boolean,
	folder: Folder,
	spots: { Attachment }, -- everything we put in Terrain
	connections: { RBXScriptConnection },
	beams: { Beam },
	targets: { Attachment },
	mist: ParticleEmitter?,
	splash: ParticleEmitter?,
	impact: Attachment,
	sparks: { { at: Attachment, emitter: ParticleEmitter } },
	nextSparkSlot: number,
	droplets: { Speck },
	foam: { Speck },
	nextDroplet: number,
	nextFoam: number,
	dropletTimer: number,
	foamTimer: number,
	puddles: { Puddle },
	sweepPart: Part,
	sweep: Sweep?,
	joints: { Joint },
	swingAt: number,
	hitPart: BasePart?,
	hitAt: Vector3,
	hitValid: boolean,
	buzzTimer: number,
}

local session: Session? = nil
local stepConnection: RBXScriptConnection? = nil
local random = Random.new(7)
local clock = 0
local watchTimer = 0
local broken = false

local wet: { [BasePart]: Wet } = {} -- shiny parts, drying
local wetCharacter: Model? = nil
local watched: { [BasePart]: boolean } = {} -- patches near the tool that still need work
local watchedStage = 0
local neighbourCache: { [BasePart]: { BasePart } } = {}
local lastCar: Model? = nil
local paintSoakedAt = -math.huge

local kickBound = false
local beforeKick: CFrame? = nil
local afterKick: CFrame? = nil

local haptics: { [string]: Instance } = {}
local hapticsBroken = false

-- Small helpers ----------------------------------------------------------------

local function isTouch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
		or (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
end

-- A part that nothing can touch, stand on or aim at.
local function decor(name: string, color: Color3, material: Enum.Material, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Color = color
	part.Material = material
	part.Transparency = 1
	part.Parent = parent
	return part
end

local function isPatch(part: BasePart): boolean
	return CollectionService:HasTag(part, Config.DIRT_TAG) or CollectionService:HasTag(part, Config.TIRE_TAG)
end

local function isBodyPatch(part: BasePart): boolean
	return CollectionService:HasTag(part, Config.DIRT_TAG)
end

local function currentStage(): (Config.StageConfig?, number, number)
	local state = ReplicatedStorage:FindFirstChild("JobState")
	if not state then
		return nil, 0, 0
	end
	local kitName = state:GetAttribute("Kit")
	local stage = state:GetAttribute("Stage")
	local count = state:GetAttribute("StageCount")
	local kit = if type(kitName) == "string" then Config.KITS[kitName] else nil
	if not kit or type(stage) ~= "number" or type(count) ~= "number" then
		return nil, 0, 0
	end
	return kit.stages[stage], stage, count
end

local function sameColour(a: Color3, b: Color3): boolean
	local step = 1.5 / 255
	return math.abs(a.R - b.R) < step and math.abs(a.G - b.G) < step and math.abs(a.B - b.B) < step
end

-- Is this patch finished for the step being done now? Read only from how it looks.
local function isDone(patch: BasePart): boolean
	local stage = currentStage()
	if not stage then
		return false
	end
	local look = stage.look
	if look.fade then
		return patch.Transparency >= 0.99
	end
	return patch.Transparency < 0.5 and sameColour(patch.Color, look.to)
end

-- White foam blobs would look like "still to do" in a step that washes white foam off.
local function foamFits(): boolean
	local stage = currentStage()
	if not stage then
		return false
	end
	local from = stage.look.from
	return math.min(from.R, from.G, from.B) < 0.85
end

-- Patches that one hit on this patch also cleans.
local function neighbours(patch: BasePart, radius: number): { BasePart }
	local list = neighbourCache[patch]
	if list then
		return list
	end
	local found: { BasePart } = {}
	local folder = patch.Parent
	if folder and radius > 0 then
		for _, child in folder:GetChildren() do
			if child:IsA("BasePart") and (child.Position - patch.Position).Magnitude <= radius then
				table.insert(found, child)
			end
		end
	else
		table.insert(found, patch)
	end
	neighbourCache[patch] = found
	return found
end

-- Vibration --------------------------------------------------------------------

-- One HapticEffect per feeling. If the device or engine refuses once, never try again.
local function buzz(kind: string)
	if hapticsBroken then
		return
	end
	local ok = pcall(function()
		local effect = haptics[kind] :: any
		if not effect then
			effect = Instance.new("HapticEffect")
			haptics[kind] = effect
			effect.Type = if kind == "done"
				then Enum.HapticEffectType.GameplayCollision
				elseif kind == "clean" then Enum.HapticEffectType.UIClick
				else Enum.HapticEffectType.UIHover
			effect.Parent = Workspace
		end
		effect:Play()
	end)
	if not ok then
		hapticsBroken = true
	end
end

-- Wet gloss --------------------------------------------------------------------

-- Shine goes in 8 steps, so a part is only touched when it really changes.
local function shine(part: BasePart, entry: Wet)
	local shown = entry.base + entry.gain * math.ceil(entry.level * 8) / 8
	if shown ~= entry.shown then
		entry.shown = shown
		part.Reflectance = shown
	end
end

local function soak(part: BasePart, gain: number)
	local entry = wet[part]
	if not entry then
		local base = (part.Reflectance :: number?) or 0
		entry = { base = base, level = 0, gain = gain, shown = base }
		wet[part] = entry
	end
	entry.level = 1
	entry.gain = math.max(entry.gain, gain)
	shine(part, entry)
	wetCharacter = player.Character
end

-- The painted parts of the car (everything solid-looking directly in its model).
local function soakPaint(car: Model, gain: number, near: ((BasePart) -> boolean)?)
	for _, child in car:GetChildren() do
		if child:IsA("BasePart") and child.Transparency < 0.2 and (not near or near(child)) then
			soak(child, gain)
		end
	end
end

local function dry(dt: number)
	for part, entry in wet do
		entry.level -= dt / DRY_SECONDS
		if entry.level <= 0 or not part.Parent then
			part.Reflectance = entry.base
			wet[part] = nil
		else
			shine(part, entry)
		end
	end
end

local function dryNow()
	for part, entry in wet do
		part.Reflectance = entry.base
	end
	table.clear(wet)
end

-- Droplets and foam --------------------------------------------------------------

local function hide(speck: Speck)
	speck.patch = nil
	speck.part.Transparency = 1
end

local function placeSpeck(speck: Speck, patch: BasePart, flat: boolean)
	local frame = patch.CFrame
	local normal = frame.UpVector
	local at = patch.Position
		+ frame.RightVector * speck.u
		+ frame.ZVector * speck.v
		+ normal * (patch.Size.Y / 2 + 0.04)
	if flat then
		-- A foam splat: a thin round disc lying on the paint.
		speck.part.CFrame = CFrame.fromMatrix(at, normal, frame.ZVector)
	else
		-- A droplet: a short streak pointing downhill.
		local down = frame.RightVector * speck.du + frame.ZVector * speck.dv
		local along = if down.Magnitude > 0.01 then down.Unit else frame.ZVector
		speck.part.CFrame = CFrame.fromMatrix(at, normal:Cross(along), normal, along)
	end
end

-- Takes the next speck from a pool (the oldest is reused) and sticks it on a patch.
local function stick(current: Session, patch: BasePart, isFoam: boolean)
	if not isBodyPatch(patch) then
		return
	end
	local pool = if isFoam then current.foam else current.droplets
	local index = if isFoam then current.nextFoam else current.nextDroplet
	local speck = pool[index]
	if isFoam then
		current.nextFoam = index % #pool + 1
	else
		current.nextDroplet = index % #pool + 1
	end

	local half = if isFoam then random:NextNumber(0.14, 0.26) else 0.11
	local frame = patch.CFrame
	local normal = frame.UpVector
	local down = -UP + normal * normal.Y
	local du, dv = down:Dot(frame.RightVector), down:Dot(frame.ZVector)
	local steep = math.sqrt(du * du + dv * dv)
	speck.patch = patch
	speck.limitU = math.max(0, patch.Size.X / 2 - half)
	speck.limitV = math.max(0, patch.Size.Z / 2 - half)
	speck.u = random:NextNumber(-1, 1) * speck.limitU
	speck.v = random:NextNumber(-1, 1) * speck.limitV
	if steep > 0.2 then
		speck.du, speck.dv = du / steep, dv / steep
		speck.speed = steep * (if isFoam then 0.1 else random:NextNumber(0.5, 1.1))
	else
		speck.du, speck.dv, speck.speed = 0, 0, 0 -- flat roof or bonnet: it stays put
	end
	speck.age = 0
	speck.life = if isFoam then random:NextNumber(5, 8) else random:NextNumber(0.9, 1.6)
	if isFoam then
		speck.part.Size = Vector3.new(0.08, half * 2, half * 2)
		speck.part.Transparency = 0.1
	else
		speck.part.Transparency = 0.3
	end
	placeSpeck(speck, patch, isFoam)
end

local function moveSpecks(pool: { Speck }, dt: number, isFoam: boolean)
	for _, speck in pool do
		local patch = speck.patch
		if not patch then
			continue
		end
		speck.age += dt
		if speck.age >= speck.life or not patch.Parent then
			hide(speck)
			continue
		end
		if speck.speed > 0 then
			local u = math.clamp(speck.u + speck.du * speck.speed * dt, -speck.limitU, speck.limitU)
			local v = math.clamp(speck.v + speck.dv * speck.speed * dt, -speck.limitV, speck.limitV)
			if u ~= speck.u or v ~= speck.v then
				speck.u, speck.v = u, v
				placeSpeck(speck, patch, isFoam)
			end
		end
		local left = speck.life - speck.age
		if left < 0.5 then
			speck.part.Transparency = 1 - left * (if isFoam then 1.8 else 1.4)
		end
	end
end

-- Puddle -------------------------------------------------------------------------

local function showPuddle(puddle: Puddle)
	local size = puddle.size
	if size <= 0.05 then
		puddle.size = 0
		puddle.part.Transparency = 1
		return
	end
	puddle.part.Size = Vector3.new(0.04, size, size)
	puddle.part.Transparency = 0.55
end

-- Water or soap lands on the ground under where the player is working.
local function pour(current: Session, part: BasePart, position: Vector3, amount: number, color: Color3)
	local spot = position
	local car: Instance? = nil
	if isPatch(part) and part.Parent then
		car = part.Parent.Parent
		local body = if car and car:IsA("Model") then car.PrimaryPart else nil
		if body then
			local out = position - body.Position
			local flat = Vector3.new(out.X, 0, out.Z)
			if flat.Magnitude > 0.1 then
				spot = position + flat.Unit * 0.8 -- just outside the side being washed
			end
		end
	end

	-- Grow a puddle that is close; otherwise start one in a free (or the smallest) slot.
	local best: Puddle? = nil
	for _, puddle in current.puddles do
		if puddle.size > 0 and (Vector3.new(spot.X, puddle.at.Y, spot.Z) - puddle.at).Magnitude < 3 then
			best = puddle
			break
		end
	end
	if not best then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		-- The car being washed is skipped, so water never "lands" on its roof.
		local ignore: { Instance } = { current.character, current.folder }
		if car then
			table.insert(ignore, car)
		end
		if lastCar and lastCar ~= car then
			table.insert(ignore, lastCar)
		end
		params.FilterDescendantsInstances = ignore
		local ground = Workspace:Raycast(spot + Vector3.new(0, 0.5, 0), Vector3.new(0, -12, 0), params)
		-- Only the ground counts: anything higher than the player's knees is not it.
		local root = current.character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not ground or (root and ground.Position.Y > root.Position.Y - 1.5) then
			return
		end
		local free = current.puddles[1]
		for _, puddle in current.puddles do
			if puddle.size < free.size then
				free = puddle
			end
		end
		local index = table.find(current.puddles, free) or 1
		free.size = 0.8
		free.at = Vector3.new(spot.X, ground.Position.Y + 0.02 + index * 0.012, spot.Z)
		free.part.CFrame = CFrame.new(free.at) * CFrame.Angles(0, 0, math.pi / 2)
		best = free
	end
	if best then
		best.size = math.min(PUDDLE_MAX, best.size + amount)
		best.part.Color = color
		showPuddle(best)
	end
end

-- Sparkles -----------------------------------------------------------------------

local function sparkle(current: Session, position: Vector3, count: number)
	local spark = current.sparks[current.nextSparkSlot]
	current.nextSparkSlot = current.nextSparkSlot % #current.sparks + 1
	spark.at.WorldPosition = position
	spark.emitter:Emit(count)
end

-- Arm movement --------------------------------------------------------------------

-- Extra rotation for one joint (1 shoulder, 2 elbow, 3 wrist) while using a tool.
local function armPose(name: string, joint: number, t: number, swing: number): CFrame
	local x, y, z = 0, 0, 0
	if name == "Sponge" then
		-- Round scrubbing circles.
		if joint == 1 then
			x, y = math.sin(t * 9) * 0.16, math.cos(t * 9) * 0.2
		elseif joint == 2 then
			x = math.sin(t * 9 + 1) * 0.12
		end
	elseif name == "TireBrush" then
		-- Short fast back and forth.
		if joint == 1 then
			y = math.sin(t * 17) * 0.12
		elseif joint == 2 then
			x = math.sin(t * 17 + 0.6) * 0.2
		end
	elseif name == "PressureWasher" then
		-- A slow aim drift with a little recoil shake.
		if joint == 1 then
			x, y = math.sin(t * 41) * 0.015, math.sin(t * 1.7) * 0.08
		elseif joint == 3 then
			x = math.sin(t * 33) * 0.03
		end
	elseif name == "FoamCannon" then
		-- A wide, lazy sweep.
		if joint == 1 then
			x, y = math.sin(t * 4.4) * 0.05, math.sin(t * 2.2) * 0.25
		end
	elseif name == "Polisher" then
		-- Small quick circles.
		if joint == 1 then
			x, y = math.sin(t * 14) * 0.07, math.cos(t * 14) * 0.09
		elseif joint == 3 then
			z = math.sin(t * 28) * 0.08
		end
	elseif name == "Bucket" then
		-- One throw: back, then up and forward. swing goes from 0 to 1.
		if joint == 1 then
			x = math.sin(swing * math.pi * 2) * -0.35 + math.sin(swing * math.pi) * 0.25
		elseif joint == 3 then
			x = math.sin(swing * math.pi) * 0.5
		end
	end
	return CFrame.Angles(x, y, z)
end

local function findJoints(character: Model): { Joint }
	local list: { Joint } = {}
	-- Newer characters have an AnimationConstraint where older ones have a Motor6D, next to other
	-- constraints, so the joint is chosen by its class. (R6 torsos hold several: name needed.)
	local function add(partName: string, number: number, jointName: string?)
		local part = character:FindFirstChild(partName)
		if not part then
			return
		end
		for _, child in part:GetChildren() do
			if (child:IsA("Motor6D") or child:IsA("AnimationConstraint")) and (not jointName or child.Name == jointName) then
				table.insert(list, { joint = child, part = number, base = nil, last = nil })
				return
			end
		end
	end
	add("RightUpperArm", 1)
	add("RightLowerArm", 2)
	add("RightHand", 3)
	add("Torso", 1, "Right Shoulder") -- older R6 characters
	return list
end

local function sameFrame(a: CFrame, b: CFrame): boolean
	return (a.Position - b.Position).Magnitude < 0.001
		and a.LookVector:Dot(b.LookVector) > 0.999999
		and a.UpVector:Dot(b.UpVector) > 0.999999
end

-- Adds the pose on top of the animation. If nothing reset the joint since our last write,
-- we build on the same base again, so the turning can never pile up.
local function moveArm(current: Session, active: boolean)
	local swing = (clock - current.swingAt) / 0.5
	for _, entry in current.joints do
		local joint = entry.joint :: any
		local now: CFrame = joint.Transform
		local base = now
		if entry.last and entry.base and sameFrame(now, entry.last) then
			base = entry.base
		end
		local moving = if current.name == "Bucket" then swing < 1 else active
		if moving then
			local made = base * armPose(current.name, entry.part, clock, swing)
			joint.Transform = made
			entry.base, entry.last = base, made
		elseif entry.last then
			joint.Transform = base
			entry.base, entry.last = nil, nil
		end
	end
end

-- Camera kick -----------------------------------------------------------------------

-- Runs before the camera script: take our last shake back out so it never adds up.
local function undoKick()
	local camera = Workspace.CurrentCamera
	if camera and beforeKick and afterKick and sameFrame(camera.CFrame, afterKick) then
		camera.CFrame = beforeKick
	end
	beforeKick, afterKick = nil, nil
end

local function kick()
	local camera = Workspace.CurrentCamera
	if not camera or GuiService.ReducedMotionEnabled then
		return
	end
	local before = camera.CFrame
	local t = os.clock()
	-- At most 0.0018 rad each way, about 0.15 degrees together.
	local after = before * CFrame.Angles(math.sin(t * 47) * 0.0018, math.sin(t * 31) * 0.0018, 0)
	camera.CFrame = after
	beforeKick, afterKick = before, after
end

local function setKick(on: boolean)
	on = on and not GuiService.ReducedMotionEnabled
	if on == kickBound then
		return
	end
	kickBound = on
	if on then
		RunService:BindToRenderStep(UNDO_NAME, Enum.RenderPriority.Camera.Value - 1, undoKick)
		RunService:BindToRenderStep(KICK_NAME, Enum.RenderPriority.Camera.Value + 2, kick)
	else
		RunService:UnbindFromRenderStep(KICK_NAME)
		RunService:UnbindFromRenderStep(UNDO_NAME)
		undoKick()
	end
end

-- Jet ------------------------------------------------------------------------------

local function setJet(current: Session, on: boolean)
	for _, beam in current.beams do
		beam.Enabled = on
	end
	if current.mist then
		current.mist.Enabled = on
	end
	if current.splash then
		current.splash.Enabled = on
	end
end

-- Keeps the side streams fanned out around the spot being sprayed.
local function aimJet(current: Session)
	local jet = ToolEffects.jets[current.name]
	if not jet then
		return
	end
	local nozzle: Attachment? = nil
	local handle = current.tool:FindFirstChild("Handle")
	if handle then
		nozzle = handle:FindFirstChild("DetailNozzle") :: Attachment?
	end
	if not nozzle then
		return
	end
	local forward = current.hitAt - nozzle.WorldPosition
	local side = forward:Cross(UP)
	side = if side.Magnitude > 0.001 then side.Unit else Vector3.new(1, 0, 0)
	local up = side:Cross(forward)
	up = if up.Magnitude > 0.001 then up.Unit else UP
	for index, target in current.targets do
		local angle = clock * 23 + index * math.pi
		target.WorldPosition = current.hitAt
			+ side * (math.cos(angle) * jet.spread)
			+ up * (math.sin(angle * 1.3) * jet.spread)
		current.beams[index].Attachment0 = nozzle
		current.beams[index].Enabled = true
	end
	local mist = current.mist
	if mist then
		if mist.Parent ~= nozzle then
			mist.Parent = nozzle
		end
		mist.Enabled = true
	end
	-- Splash thrown back off the surface.
	local back = nozzle.WorldPosition - current.hitAt
	if back.Magnitude > 0.1 then
		current.impact.WorldCFrame = CFrame.lookAt(current.hitAt, current.hitAt + back)
	end
	if current.splash then
		current.splash.Enabled = true
	end
end

-- Session ---------------------------------------------------------------------------

local function terrainSpot(list: { Attachment }, name: string): Attachment
	local spot = Instance.new("Attachment")
	spot.Name = "WashFeel_" .. name
	spot.Parent = Workspace.Terrain
	table.insert(list, spot)
	return spot
end

local function emitter(color: Color3, size: number, life: number, speed: number, fall: number): ParticleEmitter
	local made = Instance.new("ParticleEmitter")
	made.Enabled = false
	made.Rate = 0
	made.Color = ColorSequence.new(color)
	made.Size = NumberSequence.new(size, size * 0.3)
	made.Transparency = NumberSequence.new(0.35, 1)
	made.Lifetime = NumberRange.new(life * 0.6, life)
	made.Speed = NumberRange.new(speed * 0.5, speed)
	made.Acceleration = Vector3.new(0, fall, 0)
	made.SpreadAngle = Vector2.new(35, 35)
	made.EmissionDirection = Enum.NormalId.Front
	return made
end

local function makePool(count: number, name: string, color: Color3, material: Enum.Material, folder: Folder): { Speck }
	local pool: { Speck } = {}
	for index = 1, count do
		local part = decor(name, color, material, folder)
		if name == "Foam" then
			part.Shape = Enum.PartType.Cylinder
		else
			part.Size = Vector3.new(0.07, 0.04, 0.22)
		end
		pool[index] = {
			part = part,
			patch = nil,
			u = 0,
			v = 0,
			du = 0,
			dv = 0,
			limitU = 0,
			limitV = 0,
			speed = 0,
			age = 0,
			life = 0,
		}
	end
	return pool
end

local endSession: () -> ()
local onJobEvent: (unknown, unknown) -> ()

local function beginSession(tool: Tool, toolName: string, character: Model): Session
	local touch = isTouch()
	local folder = Instance.new("Folder")
	folder.Name = "WashFeel"
	folder.Parent = Workspace

	local spots: { Attachment } = {}
	local impact = terrainSpot(spots, "Impact")

	local sparks = {}
	for index = 1, 4 do
		local at = terrainSpot(spots, "Spark")
		local made = emitter(Color3.fromRGB(255, 250, 200), 0.22, 0.45, 2, 0)
		made.LightEmission = 1
		made.SpreadAngle = Vector2.new(180, 180)
		made.Parent = at
		sparks[index] = { at = at, emitter = made }
	end

	local beams: { Beam } = {}
	local targets: { Attachment } = {}
	local mist: ParticleEmitter? = nil
	local splash: ParticleEmitter? = nil
	local jet = ToolEffects.jets[toolName]
	if jet then
		for index = 1, 2 do
			local target = terrainSpot(spots, "Jet")
			local beam = Instance.new("Beam")
			beam.Name = "SprayEdge"
			beam.Color = ColorSequence.new(jet.color)
			beam.Transparency = NumberSequence.new(0.5, 0.85)
			beam.Width0 = 0.05
			beam.Width1 = jet.width
			beam.FaceCamera = true
			beam.Enabled = false
			beam.Attachment1 = target
			beam.Parent = target
			beams[index] = beam
			targets[index] = target
		end
		local cloud = emitter(jet.color, 0.35, 0.5, 6, -4)
		cloud.Rate = if touch then 10 else 22
		cloud.SpreadAngle = Vector2.new(12, 12)
		cloud.Transparency = NumberSequence.new(0.75, 1)
		mist = cloud
		local hitSplash = emitter(jet.color, 0.18, 0.4, 10, -30)
		hitSplash.Rate = if touch then 18 else 40
		hitSplash.SpreadAngle = Vector2.new(65, 65)
		hitSplash.Parent = impact
		splash = hitSplash
		-- The mist waits in the folder until the nozzle is there.
		cloud.Parent = impact
	end

	local puddles: { Puddle } = {}
	for index = 1, 3 do
		local part = decor("Puddle", SOAP, Enum.Material.Glass, folder)
		part.Shape = Enum.PartType.Cylinder
		puddles[index] = { part = part, at = Vector3.zero, size = 0 }
	end

	local sweepPart = decor("Shine", Color3.fromRGB(255, 255, 240), Enum.Material.Neon, folder)

	local current: Session = {
		tool = tool,
		name = toolName,
		character = character,
		touch = touch,
		spraying = false,
		folder = folder,
		spots = spots,
		connections = {},
		beams = beams,
		targets = targets,
		mist = mist,
		splash = splash,
		impact = impact,
		sparks = sparks,
		nextSparkSlot = 1,
		droplets = makePool(if touch then 12 else 22, "Droplet", WATER, Enum.Material.Glass, folder),
		foam = makePool(if touch then 8 else 14, "Foam", SOAP, Enum.Material.SmoothPlastic, folder),
		nextDroplet = 1,
		nextFoam = 1,
		dropletTimer = 0,
		foamTimer = 0,
		puddles = puddles,
		sweepPart = sweepPart,
		sweep = nil,
		joints = findJoints(character),
		swingAt = -math.huge,
		hitPart = nil,
		hitAt = Vector3.zero,
		hitValid = false,
		buzzTimer = 0,
	}

	-- Putting the tool away (menu, dialog, death, respawn) removes everything at once.
	table.insert(
		current.connections,
		tool.AncestryChanged:Connect(function()
			if session == current and tool.Parent ~= current.character then
				endSession()
			end
		end)
	)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		table.insert(
			current.connections,
			humanoid.Died:Connect(function()
				if session == current then
					endSession()
					dryNow()
				end
			end)
		)
	end
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local jobEvent = remotes and remotes:FindFirstChild("JobEvent")
	if jobEvent and jobEvent:IsA("RemoteEvent") then
		table.insert(current.connections, jobEvent.OnClientEvent:Connect(onJobEvent))
	end
	return current
end

function endSession()
	local current = session
	if not current then
		return
	end
	session = nil
	setKick(false)
	moveArm(current, false)
	for _, entry in current.joints do
		if entry.last and entry.base then
			(entry.joint :: any).Transform = entry.base
		end
	end
	for _, connection in current.connections do
		connection:Disconnect()
	end
	if current.mist then
		current.mist:Destroy()
	end
	for _, spot in current.spots do
		spot:Destroy()
	end
	current.folder:Destroy()
	for _, effect in haptics do
		effect:Destroy()
	end
	table.clear(haptics)
	table.clear(watched)
	table.clear(neighbourCache)
end

-- Clears what is lying around (the job was handed over).
local function mopUp(current: Session)
	for _, speck in current.droplets do
		hide(speck)
	end
	for _, speck in current.foam do
		hide(speck)
	end
	for _, puddle in current.puddles do
		puddle.size = 0
		showPuddle(puddle)
	end
	table.clear(watched)
end

-- The whole car is done: a band of light runs from nose to tail and leaves it gleaming.
local function startSweep(current: Session)
	local car = lastCar
	local body = car and car.PrimaryPart
	local dirt = car and car:FindFirstChild("Dirt")
	if not car or not car.Parent or not body or not dirt then
		return
	end
	local frame = body.CFrame
	local patches: { BasePart } = {}
	local lowest = Vector3.one * math.huge
	local highest = -lowest
	for _, child in dirt:GetChildren() do
		if child:IsA("BasePart") then
			local at = frame:PointToObjectSpace(child.Position)
			table.insert(patches, child)
			lowest = Vector3.new(math.min(lowest.X, at.X), math.min(lowest.Y, at.Y), math.min(lowest.Z, at.Z))
			highest = Vector3.new(math.max(highest.X, at.X), math.max(highest.Y, at.Y), math.max(highest.Z, at.Z))
		end
	end
	if #patches == 0 then
		return
	end
	if GuiService.ReducedMotionEnabled then
		-- No moving light: just the shine and a few sparkles.
		soakPaint(car, 0.3)
		for index = 1, #current.sparks do
			sparkle(current, patches[random:NextInteger(1, #patches)].Position, 4 + index)
		end
		return
	end
	local front, back = lowest.Z, highest.Z
	local side = math.max(-lowest.X, highest.X)
	local low, high = lowest.Y, highest.Y
	current.sweepPart.Size = Vector3.new(side * 2 + 0.6, high - low + 1, 0.12)
	current.sweepPart.CFrame = frame * CFrame.new(0, (low + high) / 2, front - 1)
	current.sweepPart.Transparency = 0.65
	current.sweep = {
		car = frame * CFrame.new(0, (low + high) / 2, 0),
		from = front - 1,
		to = back + 1,
		age = 0,
		patches = patches,
		nextSpark = 0,
	}
end

local function moveSweep(current: Session, dt: number)
	local sweep = current.sweep
	local car = lastCar
	if not sweep or not car then
		return
	end
	sweep.age += dt
	local done = math.min(1, sweep.age / SWEEP_SECONDS)
	local z = sweep.from + (sweep.to - sweep.from) * done
	current.sweepPart.CFrame = sweep.car * CFrame.new(0, 0, z)
	-- Paint behind the light starts to gleam.
	soakPaint(car, 0.3, function(part: BasePart): boolean
		return sweep.car:PointToObjectSpace(part.Position).Z <= z
	end)
	if sweep.age >= sweep.nextSpark then
		sweep.nextSpark = sweep.age + 0.08
		for _ = 1, 12 do
			local patch = sweep.patches[random:NextInteger(1, #sweep.patches)]
			if math.abs(sweep.car:PointToObjectSpace(patch.Position).Z - z) < 1.2 then
				sparkle(current, patch.Position, 3)
				break
			end
		end
	end
	if done >= 1 then
		current.sweep = nil
		current.sweepPart.Transparency = 1
	end
end

function onJobEvent(kind: unknown, value: unknown)
	local current = session
	if not current or broken then
		return
	end
	if kind == "StepDone" then
		table.clear(watched)
		buzz("done")
		local _, _, count = currentStage()
		if type(value) == "number" and value >= count and count > 0 then
			startSweep(current)
		end
	elseif kind == "JobDone" then
		mopUp(current)
	end
end

-- Every frame ---------------------------------------------------------------------

-- Ten times a second: which nearby patches just came clean?
local function checkPatches(current: Session)
	local _, stage = currentStage()
	if stage ~= watchedStage then
		watchedStage = stage
		table.clear(watched)
	end
	local pops = 0
	for patch in watched do
		if not patch.Parent then
			watched[patch] = nil
		elseif isDone(patch) then
			watched[patch] = nil
			if pops < 4 then
				pops += 1
				sparkle(current, patch.Position, 3)
				if current.name == "FoamCannon" or current.name == "Sponge" then
					stick(current, patch, foamFits())
				elseif current.name == "PressureWasher" or current.name == "Bucket" then
					stick(current, patch, false)
				end
			end
		end
	end
	if pops > 0 then
		buzz("clean")
	end
	-- Foam must never sit on a patch that needs work again (next step, new job).
	for _, speck in current.foam do
		if speck.patch and not isDone(speck.patch) then
			hide(speck)
		end
	end
end

-- Things that happen over and over while the tool is working.
local function work(current: Session, dt: number)
	local part = current.hitPart
	if not part or not part.Parent then
		return
	end
	local name = current.name
	if name == "PressureWasher" or name == "FoamCannon" then
		aimJet(current)
	end
	if name == "PressureWasher" or name == "Sponge" then
		current.dropletTimer -= dt
		if current.dropletTimer <= 0 then
			current.dropletTimer = if name == "Sponge" then 0.2 else 0.07
			stick(current, part, false)
		end
	end
	if (name == "FoamCannon" or name == "Sponge") and current.hitValid then
		current.foamTimer -= dt
		if current.foamTimer <= 0 then
			current.foamTimer = 0.2
			local near = neighbours(part, Config.TOOLS[name].radius)
			local pick = near[random:NextInteger(1, #near)]
			if pick.Parent and isDone(pick) and foamFits() then
				stick(current, pick, true)
			end
		end
	end
	if name == "PressureWasher" then
		pour(current, part, current.hitAt, dt * 1.2, WATER)
		current.buzzTimer -= dt
		if current.buzzTimer <= 0 then
			current.buzzTimer = 0.2
			buzz("spray")
		end
	elseif name == "FoamCannon" or name == "Sponge" then
		pour(current, part, current.hitAt, dt * (if name == "Sponge" then 0.4 else 1.1), SOAP)
	end
end

local function step(dt: number)
	clock += dt
	watchTimer -= dt
	local tick = watchTimer <= 0
	if tick then
		watchTimer = WATCH_EVERY
		-- A new character means the old shine must go at once.
		if wetCharacter and player.Character ~= wetCharacter then
			dryNow()
		end
		dry(WATCH_EVERY)
	end

	local current = session
	if current and current.tool.Parent ~= current.character then
		endSession()
		current = nil
	end
	if current then
		if current.spraying then
			work(current, dt)
		end
		moveArm(current, current.spraying)
		moveSpecks(current.droplets, dt, false)
		moveSpecks(current.foam, dt, true)
		moveSweep(current, dt)
		if tick then
			checkPatches(current)
			-- The puddle drains away once nothing is pouring into it.
			if not current.spraying then
				for _, puddle in current.puddles do
					if puddle.size > 0 then
						puddle.size -= WATCH_EVERY * 0.6
						showPuddle(puddle)
					end
				end
			end
		end
	elseif next(wet) == nil and stepConnection then
		stepConnection:Disconnect()
		stepConnection = nil
	end
end

-- Runs a piece of this file; the first error turns the extras off for good.
local function safely(action: () -> ())
	if broken then
		return
	end
	local ok, problem = pcall(action)
	if not ok then
		broken = true
		warn("[WashFeel] turned off: " .. tostring(problem))
		pcall(endSession)
		pcall(dryNow)
		if stepConnection then
			stepConnection:Disconnect()
			stepConnection = nil
		end
	end
end

-- Public -----------------------------------------------------------------------------

-- The tool started working. Safe to call every frame.
function WashFeel.start(tool: Tool, toolName: string)
	safely(function()
		local character = player.Character
		if not character or tool.Parent ~= character then
			return
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then
			return
		end
		local current = session
		if current and (current.tool ~= tool or current.character ~= character) then
			endSession()
			current = nil
		end
		local live: Session = current or beginSession(tool, toolName, character)
		session = live
		if toolName == "Bucket" then
			live.swingAt = clock
		end
		live.spraying = true
		setKick(toolName == "PressureWasher")
		if not stepConnection then
			stepConnection = RunService.PreSimulation:Connect(function(dt: number)
				safely(function()
					step(dt)
				end)
			end)
		end
	end)
end

-- Where the tool is landing. valid = it is a patch this tool works on.
function WashFeel.hit(part: BasePart, position: Vector3, valid: boolean)
	safely(function()
		local current = session
		if not current then
			return
		end
		current.hitPart = part
		current.hitAt = position
		current.hitValid = valid
		if not valid then
			return
		end
		local name = current.name
		local near = neighbours(part, Config.TOOLS[name].radius)
		if isPatch(part) and part.Parent then
			local car = part.Parent.Parent
			if car and car:IsA("Model") then
				-- the whole car only needs a look a few times a second
				local due = car ~= lastCar or clock - paintSoakedAt > 0.3
				lastCar = car
				if due and (name == "PressureWasher" or name == "Bucket") then
					paintSoakedAt = clock
					soakPaint(car, 0.16)
				end
			end
		end
		local _, stage = currentStage()
		if stage ~= watchedStage then
			watchedStage = stage
			table.clear(watched)
		end
		for _, patch in near do
			if not isDone(patch) then
				watched[patch] = true
			end
			if name ~= "TireBrush" then
				soak(patch, 0.1)
			end
		end
		if name == "Bucket" then
			-- One big splash: water everywhere at once.
			for _ = 1, 8 do
				stick(current, near[random:NextInteger(1, #near)], false)
			end
			pour(current, part, position, 1.6, WATER)
			buzz("done")
		end
	end)
end

-- The tool stopped. Drips, foam and puddle carry on and fade by themselves.
function WashFeel.stop()
	safely(function()
		local current = session
		if current and current.spraying then
			current.spraying = false
			setJet(current, false)
			setKick(false)
		end
	end)
end

return WashFeel
