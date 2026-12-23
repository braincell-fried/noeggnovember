--!strict
-- The town around you, only on this player's screen: passing cars, people on the pavements,
-- birds that take off when you walk up, and a cat. Nothing can be bumped into or blocks a ray,
-- everything is made once and reused, and one Heartbeat connection moves it all.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cities = require(Shared:WaitForChild("Cities"))
local CarShapes = require(Shared:WaitForChild("CarShapes"))
local DayCycle = require(Shared:WaitForChild("DayCycle"))
local PartKit = require(Shared:WaitForChild("PartKit"))
local PersonShape = require(Shared:WaitForChild("PersonShape"))
local PersonRig = require(Shared:WaitForChild("PersonRig"))
local TownRoutes = require(Shared:WaitForChild("TownRoutes"))

local TOUCH = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	or (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
local CARS = if TOUCH then 3 else 5
local PEOPLE = if TOUCH then 3 else 7
local BIRDS = if TOUCH then 3 else 6

local CHECK_SECONDS = 0.5
local HIDE_AT = 200 -- studs from the street
local UNSEEN = 40 -- nothing appears or fades closer than this to the camera
local FADE = 20 -- cars fade in and out over this much of each street end
local ROAD_Y, PAVEMENT_Y = 0.1, 0.22
local ROAD_HALF = 12
local CAR_HALF = 3.6

local random = Random.new(7)

local folder = Instance.new("Folder")
folder.Name = "TownLife"

-- Parts to move this frame, all at once.
local moved: { BasePart } = {}
local places: { CFrame } = {}
local function move(part: BasePart, cframe: CFrame)
	table.insert(moved, part)
	table.insert(places, cframe)
end

-- Makes sure a part can never be bumped into, hit by a ray or touched.
local function harmless(part: BasePart)
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = not TOUCH and part.CastShadow
end

local function newPart(parent: Instance, name: string, size: Vector3, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CastShadow = false
	harmless(part)
	part.Parent = parent
	return part
end

local function facing(dx: number): CFrame
	return CFrame.Angles(0, if dx > 0 then -math.pi / 2 else math.pi / 2, 0)
end

-- Where the town is ----------------------------------------------------------------

local city = "" -- the city being shown, "" = nothing is
local origin = Vector3.zero
local lanes: { TownRoutes.Lane } = {}
local walks: { TownRoutes.Lane } = {}
local eye = Vector3.zero -- the camera, local to the city
local dark = false
local busy = 0

local function along(lane: TownRoutes.Lane, s: number): number
	return if lane.dir > 0 then lane.from + s else lane.to - s
end

local function fromEye(x: number, z: number): number
	return math.sqrt((x - eye.X) ^ 2 + (z - eye.Z) ^ 2)
end

-- Things cars and walkers must not run into: players, people on the road and the van.
type Obstacle = { x: number, z: number, hx: number, hz: number, player: boolean, jumped: boolean }
local obstacles: { Obstacle } = {}
local persons: { Instance } = {}
local van: BasePart? = nil
local lastAt: { [Player]: Vector3 } = {}

local function gather()
	table.clear(obstacles)
	for _, other in Players:GetPlayers() do
		local character = other.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local at = root.Position
			local before = lastAt[other]
			lastAt[other] = at
			-- someone who has just appeared or been moved across the map
			local jumped = before == nil or (at - before).Magnitude > 10
			table.insert(obstacles, { x = at.X - origin.X, z = at.Z - origin.Z, hx = 1, hz = 1, player = true, jumped = jumped })
		else
			lastAt[other] = nil
		end
	end
	for _, model in persons do
		local root = model:IsA("Model") and model.PrimaryPart
		if root then
			local at = root.Position - origin
			if math.abs(at.Z) < ROAD_HALF + 1 then
				table.insert(obstacles, { x = at.X, z = at.Z, hx = 1, hz = 1, player = false, jumped = false })
			end
		end
	end
	local body = van
	if body and body.Parent then
		local at = body.Position - origin
		-- the van lies along the street; its 3.5 stud cab sticks out past the cargo box towards +x
		table.insert(obstacles, { x = at.X + 1.75, z = at.Z, hx = body.Size.X / 2 + 2.1, hz = body.Size.Z / 2, player = false, jumped = false })
	end
end

-- Cars ----------------------------------------------------------------------------

type Car = {
	model: Model,
	kind: string,
	length: number,
	parts: { BasePart },
	offsets: { CFrame },
	paint: { BasePart },
	lamps: { BasePart }, -- headlights
	lane: number,
	s: number, -- distance driven along the lane
	speed: number,
	on: boolean, -- driving now
	see: number, -- transparency now
}

local PAINTS: { [string]: { Color3 } } = {
	rustwood = { Color3.fromRGB(125, 108, 90), Color3.fromRGB(110, 118, 105), Color3.fromRGB(140, 92, 70), Color3.fromRGB(130, 130, 125) },
	maple = { Color3.fromRGB(190, 60, 55), Color3.fromRGB(70, 120, 175), Color3.fromRGB(235, 232, 220), Color3.fromRGB(95, 150, 105) },
	neon = { Color3.fromRGB(255, 80, 170), Color3.fromRGB(50, 210, 230), Color3.fromRGB(255, 205, 60), Color3.fromRGB(150, 90, 240) },
	goldcrest = { Color3.fromRGB(28, 28, 34), Color3.fromRGB(232, 224, 205), Color3.fromRGB(32, 45, 82), Color3.fromRGB(95, 25, 40) },
}

local slots: { Car } = {} -- the cars of the city shown
local spare: { [string]: { Car } } = {} -- built cars waiting to be used again

local function buildCar(kind: CarShapes.Kind): Car
	local model = Instance.new("Model")
	model.Name = "TownCar"
	local car: Car = {
		model = model,
		kind = kind,
		length = CarShapes.length(kind),
		parts = {},
		offsets = {},
		paint = {},
		lamps = {},
		lane = 1,
		s = 0,
		speed = 0,
		on = false,
		see = 0,
	}
	for _, piece in CarShapes.lowDetail(kind, TOUCH) do
		local part = PartKit.make(model, piece, CFrame.identity, Color3.new(1, 1, 1))
		harmless(part)
		table.insert(car.parts, part)
		table.insert(car.offsets, PartKit.offset(piece))
		if piece.role == "paint" then
			table.insert(car.paint, part)
		elseif piece.role == "head" then
			table.insert(car.lamps, part)
		end
	end
	return car
end

local function lightCar(car: Car)
	for _, lamp in car.lamps do
		lamp.Material = if dark then Enum.Material.Neon else Enum.Material.SmoothPlastic
	end
end

local function fade(car: Car, see: number)
	see = math.floor(see * 10 + 0.5) / 10
	if car.see ~= see then
		car.see = see
		for _, part in car.parts do
			part.Transparency = see
		end
	end
end

local function carX(car: Car): number
	return along(lanes[car.lane], car.s)
end

local function moveCar(car: Car)
	local lane = lanes[car.lane]
	local base = CFrame.new(origin + Vector3.new(carX(car), ROAD_Y, lane.z)) * facing(lane.dir)
	for index, part in car.parts do
		move(part, base * car.offsets[index])
	end
	local length = lane.to - lane.from
	fade(car, 1 - math.clamp(math.min(car.s, length - car.s) / FADE, 0, 1))
end

local function park(car: Car)
	car.on = false
	car.speed = 0
	car.s = 0
	car.model.Parent = nil
end

-- Free road in front of a car at s in a lane: studs from its front to the next thing. Below 0
-- means something is beside or inside it.
local function gapAhead(car: Car, s: number): number
	local lane = lanes[car.lane]
	local x = along(lane, s)
	local half = car.length / 2
	local gap = math.huge
	for _, thing in obstacles do
		local ahead = (thing.x - x) * lane.dir
		if math.abs(thing.z - lane.z) < CAR_HALF + thing.hz + 0.8 and ahead > -(half + thing.hx) then
			gap = math.min(gap, ahead - half - thing.hx)
		end
	end
	for _, other in slots do
		if other ~= car and other.on and other.lane == car.lane then
			local ahead = other.s - s
			if ahead > 0 then
				gap = math.min(gap, ahead - half - other.length / 2)
			end
		end
	end
	return gap
end

-- Puts a car on the road at s if there is room and nobody would see it appear.
local function launch(car: Car, s: number): boolean
	local lane = lanes[car.lane]
	local x = along(lane, s)
	if fromEye(x, lane.z) < UNSEEN + car.length / 2 or gapAhead(car, s) < 6 then
		return false
	end
	for _, other in slots do
		if other ~= car and other.on and other.lane == car.lane and math.abs(other.s - s) < (other.length + car.length) / 2 + 6 then
			return false
		end
	end
	car.s = s
	car.speed = TownRoutes.speed(city)
	car.on = true
	car.model.Parent = folder
	moveCar(car)
	return true
end

local function driveCar(car: Car, index: number, dt: number)
	local lane = lanes[car.lane]
	local length = lane.to - lane.from
	if not car.on then
		-- come in at the start of the street
		if index <= TownRoutes.count(CARS, busy) then
			launch(car, 0)
		end
		return
	end
	-- someone was put down right where this car is: take the car away, not the view
	for _, thing in obstacles do
		if thing.jumped and math.abs(thing.x - carX(car)) < car.length / 2 + thing.hx and math.abs(thing.z - lane.z) < CAR_HALF + 0.8 then
			park(car)
			return
		end
	end
	local gap = gapAhead(car, car.s)
	-- with the camera at the far end, wait before the fade instead of vanishing in front of it
	if car.s <= length - FADE and fromEye(along(lane, length), lane.z) < UNSEEN + FADE then
		gap = math.min(gap, length - FADE - car.s + 5)
	end
	car.speed = TownRoutes.nextSpeed(car.speed, gap, dt, TownRoutes.speed(city))
	if car.speed <= 0 then
		return
	end
	car.s += car.speed * dt
	if car.s >= length then
		park(car)
		car.lane = 3 - car.lane -- it comes back the other way
		return
	end
	moveCar(car)
end

local function returnCars()
	for _, car in slots do
		park(car)
		local list = spare[car.kind] or {}
		spare[car.kind] = list
		table.insert(list, car)
	end
	table.clear(slots)
end

local function dressCars()
	returnCars()
	local kinds = TownRoutes.kinds(city)
	local paints = PAINTS[city]
	for index = 1, CARS do
		local kind = kinds[(index - 1) % #kinds + 1] :: CarShapes.Kind
		local list = spare[kind]
		local car = (list and table.remove(list)) or buildCar(kind)
		car.lane = (index - 1) % 2 + 1
		for _, part in car.paint do
			part.Color = paints[(index - 1) % #paints + 1]
		end
		lightCar(car)
		slots[index] = car
	end
	-- spread the first ones along the street; the rest drive in from the ends
	for index = 1, TownRoutes.count(CARS, busy) do
		local car = slots[index]
		local length = lanes[car.lane].to - lanes[car.lane].from
		for try = 0, 11 do
			local s = length * ((index / (CARS + 1) + try * 0.083) % 1)
			if s > FADE and s < length - FADE and launch(car, s) then
				break
			end
		end
	end
end

-- Passers-by ----------------------------------------------------------------------

type Walker = {
	rig: PersonRig.Rig,
	figure: PersonShape.Figure,
	line: number,
	s: number,
	speed: number, -- how fast this one likes to walk
	walked: number,
	clock: number,
	on: boolean,
}

local SHIRTS: { [string]: { Color3 } } = {
	rustwood = { Color3.fromRGB(115, 105, 90), Color3.fromRGB(95, 100, 110), Color3.fromRGB(125, 95, 80), Color3.fromRGB(100, 112, 88) },
	maple = { Color3.fromRGB(210, 90, 80), Color3.fromRGB(90, 145, 200), Color3.fromRGB(240, 215, 120), Color3.fromRGB(110, 175, 125) },
	neon = { Color3.fromRGB(255, 90, 180), Color3.fromRGB(60, 220, 235), Color3.fromRGB(255, 225, 70), Color3.fromRGB(175, 110, 250) },
	goldcrest = { Color3.fromRGB(45, 45, 60), Color3.fromRGB(235, 228, 215), Color3.fromRGB(125, 40, 60), Color3.fromRGB(185, 150, 80) },
}

local NAMES = { "Passer Ada", "Passer Bram", "Passer Cleo", "Passer Dov", "Passer Edie", "Passer Fitz", "Passer Gwen" }

local walkers: { Walker } = {}

local function buildWalkers()
	for index = 1, PEOPLE do
		local figure = PersonShape.figure(NAMES[index], { low = true })
		local rig = PersonRig.build(NAMES[index], figure, false)
		rig.model.Name = "Walker"
		rig.root:Destroy() -- nothing looks for it, and only the body is moved
		for _, part in rig.parts do
			harmless(part)
		end
		walkers[index] = {
			rig = rig,
			figure = figure,
			line = (index - 1) % 4 + 1,
			s = 0,
			speed = random:NextNumber(3.5, 5.5),
			walked = 0,
			clock = random:NextNumber(0, 20),
			on = false,
		}
	end
end

local function moveWalker(walker: Walker, speed: number)
	local lane = walks[walker.line]
	local base = CFrame.new(origin + Vector3.new(along(lane, walker.s), PAVEMENT_Y + 3, lane.z)) * facing(lane.dir)
	local pose = if speed > 0
		then PersonShape.pose("walk", walker.walked / speed, speed)
		else PersonShape.pose("idle", walker.clock, 0)
	PersonRig.place(walker.figure, base, pose, walker.rig.parts, moved, places)
end

-- Sends a walker to a spot of the pavement out of the camera's near view.
local function arrive(walker: Walker): boolean
	local lane = walks[walker.line]
	local length = lane.to - lane.from
	-- near the camera but not too near, where they can be seen walking
	local near = math.clamp(eye.X + random:NextNumber(UNSEEN + 5, 110) * (if random:NextNumber() < 0.5 then -1 else 1), lane.from, lane.to)
	if fromEye(near, lane.z) < UNSEEN then
		return false
	end
	walker.s = math.clamp((near - lane.from) * lane.dir + (if lane.dir < 0 then length else 0), 0, length)
	walker.on = true
	walker.rig.model.Parent = folder
	moveWalker(walker, 0)
	return true
end

local function leave(walker: Walker)
	walker.on = false
	walker.rig.model.Parent = nil
end

local function stepWalker(walker: Walker, index: number, dt: number)
	walker.clock += dt
	if index > TownRoutes.count(PEOPLE, busy) then
		if walker.on and fromEye(along(walks[walker.line], walker.s), walks[walker.line].z) > UNSEEN + 20 then
			leave(walker)
		end
	elseif not walker.on then
		arrive(walker)
	end
	if not walker.on then
		return
	end
	local lane = walks[walker.line]
	local x = along(lane, walker.s)
	-- wait politely rather than walk through someone
	local speed = walker.speed
	for _, thing in obstacles do
		local ahead = (thing.x - x) * lane.dir
		if thing.player and math.abs(thing.z - lane.z) < 1.8 and ahead > 0 and ahead < 4 then
			speed = 0
		end
	end
	walker.s += speed * dt
	walker.walked += speed * dt
	if walker.s >= lane.to - lane.from then
		-- the end of the street: turn round and take the other line of this pavement
		walker.line += if walker.line % 2 == 1 then 1 else -1
		walker.s = 0
	end
	if fromEye(x, lane.z) < 160 then
		moveWalker(walker, speed)
	end
end

-- Birds ---------------------------------------------------------------------------

type Bird = {
	model: Model,
	body: Part,
	left: Part,
	right: Part,
	at: Vector3, -- local to the city
	velocity: Vector3,
	yaw: number,
	state: "gone" | "ground" | "flying",
	timer: number,
}

local BIRD_COLOURS: { [string]: Color3 } = {
	rustwood = Color3.fromRGB(105, 108, 118),
	maple = Color3.fromRGB(150, 105, 70),
	neon = Color3.fromRGB(235, 238, 240),
	goldcrest = Color3.fromRGB(225, 220, 210),
}

local birds: { Bird } = {}
local flock = Vector3.zero

local function buildBirds()
	for index = 1, BIRDS do
		local model = Instance.new("Model")
		model.Name = "Bird"
		local grey = Color3.fromRGB(110, 110, 120)
		birds[index] = {
			model = model,
			body = newPart(model, "Body", Vector3.new(0.45, 0.45, 0.8), grey),
			left = newPart(model, "Wing", Vector3.new(0.6, 0.08, 0.4), grey),
			right = newPart(model, "Wing", Vector3.new(0.6, 0.08, 0.4), grey),
			at = Vector3.zero,
			velocity = Vector3.zero,
			yaw = 0,
			state = "gone",
			timer = 0,
		}
	end
end

local function playerWithin(x: number, z: number, range: number): Obstacle?
	for _, thing in obstacles do
		if thing.player and (thing.x - x) ^ 2 + (thing.z - z) ^ 2 < range * range then
			return thing
		end
	end
	return nil
end

-- A new patch of pavement for the flock, a little way off.
local function chooseFlock()
	local lane = walks[1]
	local side = if random:NextNumber() < 0.5 then -1 else 1
	local x = math.clamp(eye.X + side * random:NextNumber(UNSEEN + 8, 75), lane.from + 8, lane.to - 8)
	flock = Vector3.new(x, PAVEMENT_Y + 0.22, if random:NextNumber() < 0.5 then -13.8 else 13.8)
end

local function moveBird(bird: Bird, flap: number)
	local base = CFrame.new(origin + bird.at) * CFrame.Angles(0, bird.yaw, 0)
	move(bird.body, base)
	-- folded wings lie along the back, open ones beat
	local reach = if bird.state == "flying" then 0.45 else 0.12
	move(bird.left, base * CFrame.new(-0.2, 0.12, 0) * CFrame.Angles(0, 0, -flap) * CFrame.new(-reach, 0, 0))
	move(bird.right, base * CFrame.new(0.2, 0.12, 0) * CFrame.Angles(0, 0, flap) * CFrame.new(reach, 0, 0))
end

local function hideBird(bird: Bird, seconds: number)
	bird.state = "gone"
	bird.timer = seconds
	bird.model.Parent = nil
end

local function stepBird(bird: Bird, index: number, dt: number)
	bird.timer -= dt
	if bird.state == "gone" then
		if bird.timer > 0 then
			return
		end
		if index == 1 or fromEye(flock.X, flock.Z) < UNSEEN then
			chooseFlock()
		end
		local x = flock.X + ((index - 1) % 3 - 1) * 1.3 + random:NextNumber(-0.3, 0.3)
		local z = flock.Z + (if index > 3 then 0.7 else -0.3)
		if fromEye(x, z) < UNSEEN or playerWithin(x, z, 20) then
			bird.timer = 2
			return
		end
		bird.at = Vector3.new(x, flock.Y, z)
		bird.yaw = random:NextNumber(0, 6.28)
		bird.state = "ground"
		bird.timer = random:NextNumber(0.5, 3)
		bird.model.Parent = folder
		moveBird(bird, 0)
	elseif bird.state == "ground" then
		local near = playerWithin(bird.at.X, bird.at.Z, 11)
		if near then
			local away = Vector3.new(bird.at.X - near.x, 0, bird.at.Z - near.z)
			local flat = if away.Magnitude > 0.1 then away.Unit else Vector3.xAxis
			bird.velocity = flat * random:NextNumber(8, 12) + Vector3.new(random:NextNumber(-3, 3), random:NextNumber(7, 11), random:NextNumber(-3, 3))
			bird.yaw = math.atan2(-bird.velocity.X, -bird.velocity.Z)
			bird.state = "flying"
			bird.timer = 3.5
		elseif bird.timer <= 0 then
			-- a little hop round
			bird.timer = random:NextNumber(0.8, 3)
			bird.yaw += random:NextNumber(-1.5, 1.5)
			moveBird(bird, 0)
		end
	else
		bird.at += bird.velocity * dt
		if bird.timer <= 0 then
			hideBird(bird, random:NextNumber(10, 20))
			return
		end
		moveBird(bird, math.sin(bird.timer * 22 + index) * 0.8)
	end
end

-- The cat -------------------------------------------------------------------------

local cat = Instance.new("Model")
cat.Name = "Cat"
local ginger = Color3.fromRGB(215, 135, 60)
local catParts = {
	newPart(cat, "Body", Vector3.new(0.7, 0.7, 1.5), ginger),
	newPart(cat, "Head", Vector3.new(0.7, 0.65, 0.6), ginger),
	newPart(cat, "Ears", Vector3.new(0.65, 0.25, 0.15), ginger),
	newPart(cat, "Tail", Vector3.new(0.18, 1.1, 0.18), ginger),
}
local catOffsets = {
	CFrame.new(0, 0.65, 0),
	CFrame.new(0, 1.05, -0.85),
	CFrame.new(0, 1.45, -0.85),
	CFrame.new(0, 1.35, 0.85) * CFrame.Angles(math.rad(25), 0, 0),
}
local CAT_COLOURS: { [string]: Color3 } = {
	rustwood = Color3.fromRGB(95, 90, 85),
	maple = ginger,
	neon = Color3.fromRGB(35, 32, 40),
	goldcrest = Color3.fromRGB(240, 235, 225),
}
local CAT_Z = 15.3 -- the back edge of the pavement

local catX, catSide, catDir = 0, 1, 1
local catSitting = false
local catTimer = 0
local catFright = 0 -- seconds left of running away
local catOn = false

local function moveCat()
	local base = CFrame.new(origin + Vector3.new(catX, PAVEMENT_Y, catSide * CAT_Z)) * facing(catDir)
	for index, part in catParts do
		move(part, base * catOffsets[index])
	end
end

local function stepCat(dt: number)
	local lane = walks[1]
	if not catOn then
		local x = math.clamp(eye.X + (if random:NextNumber() < 0.5 then -1 else 1) * random:NextNumber(UNSEEN + 5, 70), lane.from + 4, lane.to - 4)
		if fromEye(x, catSide * CAT_Z) < UNSEEN then
			return
		end
		catX, catOn = x, true
		cat.Parent = folder
		moveCat()
		return
	end
	catTimer -= dt
	local near = playerWithin(catX, catSide * CAT_Z, 7)
	local speed = 0
	if near then
		catDir = if catX >= near.x then 1 else -1
		catSitting, catTimer = false, 3
		catFright = 1.2
	end
	catFright -= dt
	if catFright > 0 then
		speed = 13
	elseif catTimer <= 0 then
		catSitting = not catSitting
		catTimer = random:NextNumber(3, 9)
		if not catSitting and random:NextNumber() < 0.5 then
			catDir = -catDir
		end
		moveCat()
	end
	if not catSitting and speed == 0 then
		speed = 2.2
	end
	if speed > 0 then
		local x = math.clamp(catX + catDir * speed * dt, lane.from + 2, lane.to - 2)
		if x == catX then
			-- cornered at the end of the street: turn back
			catDir = -catDir
		end
		catX = x
		moveCat()
	end
end

-- Running -------------------------------------------------------------------------

local function hour(): number
	local state = ReplicatedStorage:FindFirstChild("GameState")
	local value = state and state:GetAttribute("Hour")
	return if type(value) == "number" then value else 7.8
end

local function leaveCity()
	city = ""
	folder.Parent = nil
	returnCars()
	for _, walker in walkers do
		leave(walker)
	end
	for _, bird in birds do
		hideBird(bird, 0)
	end
	catOn = false
	cat.Parent = nil
	table.clear(lastAt)
end

local function enterCity(id: string)
	city = id
	origin = Cities.byId[id].origin
	lanes = TownRoutes.lanes(id)
	walks = TownRoutes.walks(id)
	local camera = Workspace.CurrentCamera :: Camera
	eye = camera.CFrame.Position - origin
	gather()
	local shirts = SHIRTS[id]
	for index, walker in walkers do
		for _, part in walker.rig.parts do
			if part.Name == "Torso" or part.Name == "LeftArm" or part.Name == "RightArm" then
				part.Color = shirts[(index - 1) % #shirts + 1]
			end
		end
	end
	for _, bird in birds do
		for _, part in { bird.body, bird.left, bird.right } do
			part.Color = BIRD_COLOURS[id]
		end
	end
	for _, part in catParts do
		part.Color = CAT_COLOURS[id]
	end
	catSide = if random:NextNumber() < 0.5 then -1 else 1
	dressCars()
	folder.Parent = Workspace
end

-- Every half second: which city, how busy, is it dark, and what is on the street.
local function check()
	local camera = Workspace.CurrentCamera
	local value = player:GetAttribute("City")
	local id = if type(value) == "string" and Cities.byId[value] and PAINTS[value] then value else ""
	if id ~= "" and camera then
		local data = Cities.byId[id]
		local at = camera.CFrame.Position - data.origin
		local off = math.max(data.streetFrom - at.X, 0, at.X - data.streetTo)
		if math.sqrt(off * off + at.Z * at.Z) > HIDE_AT then
			id = ""
		end
	end

	local now = hour()
	busy = TownRoutes.density(id, now)
	local wasDark = dark
	dark = DayCycle.isDark(now)

	persons = CollectionService:GetTagged("Person")
	van = nil
	local world = Workspace:FindFirstChild("World")
	local cityFolder = world and world:FindFirstChild(id)
	local model = cityFolder and cityFolder:FindFirstChild("Van")
	if model and model:IsA("Model") then
		van = model.PrimaryPart or model:FindFirstChild("Box") :: BasePart?
	end

	if id ~= city then
		if city ~= "" then
			leaveCity()
		end
		if id ~= "" then
			enterCity(id)
		end
	elseif dark ~= wasDark then
		for _, car in slots do
			lightCar(car)
		end
	end
end

local nextCheck = 0

local function step(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera or dt <= 0 then
		return
	end
	dt = math.min(dt, 0.1) -- after a stutter, nothing leaps
	table.clear(moved)
	table.clear(places)

	nextCheck -= dt
	if nextCheck <= 0 then
		nextCheck = CHECK_SECONDS
		check()
	end

	if city ~= "" then
		eye = camera.CFrame.Position - origin
		gather()
		for index, car in slots do
			driveCar(car, index, dt)
		end
		for index, walker in walkers do
			stepWalker(walker, index, dt)
		end
		for index, bird in birds do
			stepBird(bird, index, dt)
		end
		stepCat(dt)
	end

	if #moved > 0 then
		Workspace:BulkMoveTo(moved, places, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

Players.PlayerRemoving:Connect(function(other: Player)
	lastAt[other] = nil
end)

buildWalkers()
buildBirds()
RunService.Heartbeat:Connect(step)
