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

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Region = require(Shared:WaitForChild("Region"))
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
local UNSEEN = 40 -- nothing appears or fades closer than this to the camera
local FADE = 20 -- cars fade in over their first studs, and out before a road ends
local LAUNCH_NEAR, LAUNCH_FAR = 70, 170 -- where new cars come from, studs from the camera
local GONE = 230 -- a car this far off is put away, so that the few there are stay close
local HIDDEN = 200 -- with no road this near, the town is put away
local LOOK_AHEAD = 45 -- how far down its way a driver watches
local SAMPLE = 2.5
local CAR_HALF = 3.6 -- half the width of a car
local PATIENCE = 6 -- seconds a car waits for another before giving up its place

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

-- Where the town is ----------------------------------------------------------------

local CITIES = { "rustwood", "maple", "neon", "goldcrest" }

local showing = false -- is there a road near enough to have any life?
local place = "country" -- the city the camera is in, or the country between them
local eye = Vector3.zero -- the camera
local dark = false
local busy = 0
local hourNow = 7.8

local function fromEye(x: number, z: number): number
	return math.sqrt((x - eye.X) ^ 2 + (z - eye.Z) ^ 2)
end

local function roll(): number
	return random:NextNumber()
end

-- Things cars and walkers must not run into: players, people about and the vans.
type Obstacle = { x: number, z: number, r: number, player: boolean, jumped: boolean }
local obstacles: { Obstacle } = {}
local persons: { Instance } = {}
local vans: { BasePart } = {}
local lastAt: { [Player]: Vector3 } = {}

local function obstacle(x: number, z: number, r: number, player: boolean?, jumped: boolean?)
	table.insert(obstacles, { x = x, z = z, r = r, player = player == true, jumped = jumped == true })
end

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
			obstacle(at.X, at.Z, 1, true, jumped)
		else
			lastAt[other] = nil
		end
	end
	for _, model in persons do
		local root = model:IsA("Model") and model.PrimaryPart
		if root and fromEye(root.Position.X, root.Position.Z) < GONE then
			obstacle(root.Position.X, root.Position.Z, 1)
		end
	end
	for _, body in vans do
		if body.Parent and fromEye(body.Position.X, body.Position.Z) < GONE then
			-- the cargo box and the cab that sticks out past its +x end, as a row of circles
			local at, along = body.Position, body.CFrame.RightVector
			local half, wide = body.Size.X / 2, body.Size.Z / 2
			local x = -half + 1
			while x <= half + 3.5 do
				obstacle(at.X + along.X * x, at.Z + along.Z * x, wide)
				x += 2.5
			end
		end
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
	route: TownRoutes.Route?, -- the way ahead
	s: number, -- distance driven along it
	speed: number,
	on: boolean, -- driving now
	see: number, -- transparency now
	stuck: number, -- seconds spent waiting for another car
	blocker: Car?, -- the car it is waiting for
	rest: number, -- seconds before it comes back
}

local PAINTS: { [string]: { Color3 } } = {
	rustwood = { Color3.fromRGB(125, 108, 90), Color3.fromRGB(110, 118, 105), Color3.fromRGB(140, 92, 70), Color3.fromRGB(130, 130, 125) },
	maple = { Color3.fromRGB(190, 60, 55), Color3.fromRGB(70, 120, 175), Color3.fromRGB(235, 232, 220), Color3.fromRGB(95, 150, 105) },
	neon = { Color3.fromRGB(255, 80, 170), Color3.fromRGB(50, 210, 230), Color3.fromRGB(255, 205, 60), Color3.fromRGB(150, 90, 240) },
	goldcrest = { Color3.fromRGB(28, 28, 34), Color3.fromRGB(232, 224, 205), Color3.fromRGB(32, 45, 82), Color3.fromRGB(95, 25, 40) },
	country = { Color3.fromRGB(200, 70, 55), Color3.fromRGB(70, 110, 165), Color3.fromRGB(225, 220, 205), Color3.fromRGB(230, 175, 60) },
}

local slots: { Car } = {}
local spare: { [string]: { Car } } = {} -- built cars waiting to be used again

local function lightCar(car: Car)
	for _, lamp in car.lamps do
		lamp.Material = if dark then Enum.Material.Neon else Enum.Material.SmoothPlastic
	end
end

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
		route = nil,
		s = 0,
		speed = 0,
		on = false,
		see = 0,
		stuck = 0,
		blocker = nil,
		rest = 0,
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

local function fade(car: Car, see: number)
	see = math.floor(see * 10 + 0.5) / 10
	if car.see ~= see then
		car.see = see
		for _, part in car.parts do
			part.Transparency = see
		end
	end
end

-- The car's middle and nose direction. The middle stays on its way (also round a corner); the
-- nose points along the line between the two ends of the stretch it covers.
local function carPose(car: Car): (Vector3, Vector3)
	local route = car.route :: TownRoutes.Route
	local half = car.length / 2 - 2
	local ax, ay, az = TownRoutes.at(route, car.s - half)
	local bx, by, bz = TownRoutes.at(route, car.s + half)
	local forward = Vector3.new(bx - ax, by - ay, bz - az)
	forward = if forward.Magnitude > 0.01 then forward.Unit else Vector3.xAxis
	local x, _, z = TownRoutes.at(route, car.s)
	return Vector3.new(x, (ay + by) / 2, z), forward
end

local function moveCar(car: Car)
	local middle, forward = carPose(car)
	local base = CFrame.lookAt(middle, middle + forward)
	for index, part in car.parts do
		move(part, base * car.offsets[index])
	end
	-- fade in at the start, out before the road ends and far away
	local route = car.route :: TownRoutes.Route
	local shown = math.min((car.s - car.length / 2) / FADE, (GONE - fromEye(middle.X, middle.Z)) / 40)
	if route.done then
		shown = math.min(shown, (route.points[#route.points].d - car.s - 1) / FADE)
	end
	fade(car, 1 - math.clamp(shown, 0, 1))
end

local function park(car: Car)
	car.on = false
	car.speed = 0
	car.s = 0
	car.stuck = 0
	car.blocker = nil
	car.route = nil
	car.rest = random:NextNumber(0.3, 1.5)
	car.model.Parent = nil
end

-- Other cars as circles along their length, so a driver can see them.
local circles: { [Car]: { Vector3 } } = {}
local CIRCLE = 3.2

local function outline(car: Car)
	local middle, forward = carPose(car)
	local reach = car.length / 2 - 3
	circles[car] = { middle + forward * reach, middle, middle - forward * reach }
end

-- Free road in front of a car: studs from its front bumper to the next thing on its way.
-- Below 0 means something is beside it. Also returns the car in the way, if it is a car.
local function gapAhead(car: Car): (number, Car?)
	local route = car.route :: TownRoutes.Route
	local half = car.length / 2
	local nose = car.s + half
	local finish = route.points[#route.points].d
	local middle = carPose(car)

	-- only what is close enough to matter
	local near: { { x: number, z: number, r: number, other: Car? } } = {}
	local reach = LOOK_AHEAD + car.length + 6
	for _, thing in obstacles do
		if math.abs(thing.x - middle.X) < reach and math.abs(thing.z - middle.Z) < reach then
			table.insert(near, { x = thing.x, z = thing.z, r = thing.r, other = nil })
		end
	end
	for _, other in slots do
		if other ~= car and other.on then
			for _, at in circles[other] do
				if math.abs(at.X - middle.X) < reach and math.abs(at.Z - middle.Z) < reach then
					table.insert(near, { x = at.X, z = at.Z, r = CIRCLE, other = other })
				end
			end
		end
	end
	if #near == 0 then
		return math.huge, nil
	end

	local gap, blocker = math.huge, nil :: Car?
	local k = 0
	while k <= LOOK_AHEAD and k < gap do
		local s = math.min(nose + k, finish)
		local x, _, z = TownRoutes.at(route, s)
		local bx, _, bz = TownRoutes.at(route, s - 2)
		local tx, tz = x - bx, z - bz
		local length = math.sqrt(tx * tx + tz * tz)
		if length > 1e-6 then
			tx, tz = tx / length, tz / length
			for _, thing in near do
				local ahead = (thing.x - x) * tx + (thing.z - z) * tz
				local side = math.abs((thing.x - x) * -tz + (thing.z - z) * tx)
				-- at the nose, people beside the car count too (never push on); cars only in front
				local behind = if k > 0 then SAMPLE / 2 else if thing.other then half else car.length + thing.r
				if side < CAR_HALF + thing.r + 0.5 and ahead <= SAMPLE / 2 and ahead >= -behind then
					local free = k + ahead - thing.r
					if free < gap then
						gap, blocker = free, thing.other
					end
				end
			end
		end
		if nose + k >= finish then
			break
		end
		k += SAMPLE
	end
	return gap, blocker
end

-- Takes a car of the wanted kind for this slot, from the spares if possible.
local function slotCar(index: number, kind: CarShapes.Kind): Car
	local car = slots[index]
	if car and car.kind == kind then
		return car
	end
	if car then
		local list = spare[car.kind] or {}
		spare[car.kind] = list
		table.insert(list, car)
	end
	local list = spare[kind]
	local fresh = (list and table.remove(list)) or buildCar(kind)
	fresh.rest = if car then car.rest else 0
	slots[index] = fresh
	return fresh
end

local nearSpots: { TownRoutes.Spot } = {} -- where cars may come from, renewed with each check
local mainSpots: { TownRoutes.Spot } = {} -- the ones on the road right by the camera

-- Sends a car out from a spot nobody would see it appear at.
local function launch(index: number): boolean
	local from = if #mainSpots > 0 and random:NextNumber() < 0.6 then mainSpots else nearSpots
	if #from == 0 then
		return false
	end
	local spot = from[math.floor(random:NextNumber(0, #from - 0.001)) + 1]
	local road = spot.road
	local x, z, dx, dz = Region.at(road, spot.s)
	if fromEye(x, z) < LAUNCH_NEAR - 20 then
		return false
	end
	-- usually driving towards the camera, so that it is seen passing
	local towards = if (eye.X - x) * dx + (eye.Z - z) * dz > 0 then 1 else -1
	local way = if random:NextNumber() < 0.75 then towards else -towards

	local kinds = TownRoutes.kinds(place)
	local car = slotCar(index, kinds[(index - 1) % #kinds + 1] :: CarShapes.Kind)
	local route = TownRoutes.route(road, spot.s, way, roll)
	car.s = car.length / 2 + 1
	TownRoutes.extend(route, car.s + car.length + LOOK_AHEAD)
	car.route = route
	local middle = carPose(car)
	local clear = fromEye(middle.X, middle.Z) >= UNSEEN + car.length
		and not (route.done and route.points[#route.points].d < car.length + FADE * 2)
	for _, other in slots do
		if clear and other ~= car and other.on then
			local at = circles[other][2]
			clear = (at - middle).Magnitude > (other.length + car.length) / 2 + 12
		end
	end
	if not clear or gapAhead(car) < 8 then
		car.route = nil
		return false
	end
	local paints = PAINTS[place]
	for _, part in car.paint do
		part.Color = paints[(index - 1) % #paints + 1]
	end
	lightCar(car)
	car.on = true
	car.see = -1
	car.speed = TownRoutes.speed(place, road.kind)
	car.model.Parent = folder
	outline(car)
	moveCar(car)
	return true
end

local function driveCar(index: number, dt: number)
	local car = slots[index]
	if not car or not car.on then
		if car then
			car.rest -= dt
		end
		if index <= TownRoutes.count(CARS, busy) and (not car or car.rest <= 0) then
			if not launch(index) and slots[index] then
				slots[index].rest = 0.25
			end
		end
		return
	end
	local route = car.route :: TownRoutes.Route
	local middle = carPose(car)
	-- someone was put down right where this car is: take the car away, not the view
	for _, thing in obstacles do
		if thing.jumped and (thing.x - middle.X) ^ 2 + (thing.z - middle.Z) ^ 2 < (car.length / 2 + 1) ^ 2 then
			park(car)
			return
		end
	end
	if fromEye(middle.X, middle.Z) > GONE then
		park(car)
		return
	end
	TownRoutes.extend(route, car.s + car.length + LOOK_AHEAD)
	local gap, blocker = gapAhead(car)
	if route.done then
		local x, _, z = TownRoutes.at(route, math.huge)
		local finish = route.points[#route.points].d
		-- with the camera at the end of the road, wait before the fade instead of vanishing
		if car.s <= finish - FADE and fromEye(x, z) < UNSEEN + FADE then
			gap = math.min(gap, finish - FADE - car.s + 5)
		end
	end
	local point = route.points[#route.points]
	for _, p in route.points do
		if p.d >= car.s then
			point = p
			break
		end
	end
	car.speed = TownRoutes.nextSpeed(car.speed, gap, dt, TownRoutes.speed(place, point.road.kind))
	car.blocker = if car.speed < 0.5 then blocker else nil
	if car.blocker then
		car.stuck += dt
		-- two cars waiting for each other: one goes, quickly
		if car.stuck > PATIENCE or (car.stuck > 1.5 and (car.blocker :: Car).blocker == car) then
			park(car)
			return
		end
	else
		car.stuck = 0
	end
	if car.speed <= 0 then
		return
	end
	car.s += car.speed * dt
	if route.done and car.s >= route.points[#route.points].d - 1 then
		park(car)
		return
	end
	TownRoutes.trim(route, car.s - car.length)
	outline(car)
	moveCar(car)
end

-- Passers-by ----------------------------------------------------------------------

type Walker = {
	rig: PersonRig.Rig,
	figure: PersonShape.Figure,
	road: Region.Road?,
	s: number,
	side: number, -- which pavement
	dir: number,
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
local walkSpots: { TownRoutes.Spot } = {} -- paved city roads near the camera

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
			road = nil,
			s = 0,
			side = 1,
			dir = 1,
			speed = random:NextNumber(3.5, 5.5),
			walked = 0,
			clock = random:NextNumber(0, 20),
			on = false,
		}
	end
end

-- The line a walker keeps to: one for each way, so two can pass.
local function lineOf(side: number, dir: number): number
	return if side * dir > 0 then TownRoutes.WALK_NEAR else TownRoutes.WALK_FAR
end

local function walkerAt(walker: Walker): (Vector3, Vector3)
	local x, y, z, dx, dz = TownRoutes.walkPoint(walker.road :: Region.Road, walker.s, walker.side, lineOf(walker.side, walker.dir))
	return Vector3.new(x, y, z), Vector3.new(dx * walker.dir, 0, dz * walker.dir)
end

local function moveWalker(walker: Walker, speed: number)
	local at, forward = walkerAt(walker)
	local root = at + Vector3.new(0, 3, 0)
	local base = CFrame.lookAt(root, root + forward)
	local pose = if speed > 0
		then PersonShape.pose("walk", walker.walked / speed, speed)
		else PersonShape.pose("idle", walker.clock, 0)
	PersonRig.place(walker.figure, base, pose, walker.rig.parts, moved, places)
end

-- A random free spot of pavement between `least` and `most` studs from the camera.
local function pavement(least: number, most: number, out: number): (Region.Road?, number, number)
	for _ = 1, 6 do
		if #walkSpots == 0 then
			break
		end
		local spot = walkSpots[math.floor(random:NextNumber(0, #walkSpots - 0.001)) + 1]
		local side = if random:NextNumber() < 0.5 then -1 else 1
		local x, _, z = TownRoutes.walkPoint(spot.road, spot.s, side, out)
		local far = fromEye(x, z)
		if far >= least and far <= most and TownRoutes.walkable(spot.road, spot.s, side, out) then
			return spot.road, spot.s, side
		end
	end
	return nil, 0, 1
end

local function arrive(walker: Walker)
	local road, s, side = pavement(UNSEEN + 5, 110, TownRoutes.WALK_NEAR)
	if not road then
		return
	end
	walker.road, walker.s, walker.side = road, s, side
	walker.dir = if random:NextNumber() < 0.5 then -1 else 1
	local at = walkerAt(walker)
	local city = Region.cityAt(at.X, at.Z)
	if not city or fromEye(at.X, at.Z) < UNSEEN + 2 or not TownRoutes.walkable(road, s, side, lineOf(side, walker.dir)) then
		return
	end
	local shirts = SHIRTS[city]
	local colour = shirts[math.floor(random:NextNumber(0, #shirts - 0.001)) + 1]
	for _, part in walker.rig.parts do
		if part.Name == "Torso" or part.Name == "LeftArm" or part.Name == "RightArm" then
			part.Color = colour
		end
	end
	walker.on = true
	walker.rig.model.Parent = folder
	moveWalker(walker, 0)
end

local function leave(walker: Walker)
	walker.on = false
	walker.road = nil
	walker.rig.model.Parent = nil
end

local function stepWalker(walker: Walker, index: number, dt: number)
	walker.clock += dt
	local wanted = index <= TownRoutes.count(PEOPLE, busy)
	if not walker.on then
		if wanted then
			arrive(walker)
		end
		return
	end
	local road = walker.road :: Region.Road
	local at, forward = walkerAt(walker)
	local far = fromEye(at.X, at.Z)
	if far > 170 or (not wanted and far > UNSEEN + 20) then
		leave(walker)
		return
	end
	-- wait politely rather than walk through someone
	local speed = walker.speed
	for _, thing in obstacles do
		if thing.player then
			local ahead = (thing.x - at.X) * forward.X + (thing.z - at.Z) * forward.Z
			local beside = math.abs((thing.x - at.X) * forward.Z - (thing.z - at.Z) * forward.X)
			if beside < 1.8 and ahead > 0 and ahead < 4 then
				speed = 0
			end
		end
	end
	if speed > 0 then
		local s = walker.s + walker.dir * speed * dt
		if TownRoutes.walkable(road, s + walker.dir * 1.5, walker.side, lineOf(walker.side, walker.dir)) then
			walker.s = s
			walker.walked += speed * dt
		else
			walker.dir = -walker.dir -- a crossing or the end of the pavement: back the other way
		end
	end
	moveWalker(walker, speed)
end

-- Birds ---------------------------------------------------------------------------

type Bird = {
	model: Model,
	body: Part,
	left: Part,
	right: Part,
	at: Vector3,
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
	country = Color3.fromRGB(70, 65, 70),
}

local birds: { Bird } = {}
local flock: Vector3? = nil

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
	local road, s, side = pavement(UNSEEN + 8, 80, 1.6)
	if road then
		local x, y, z = TownRoutes.walkPoint(road, s, side, 1.6)
		flock = Vector3.new(x, y + 0.22, z)
	else
		flock = nil
	end
end

local function moveBird(bird: Bird, flap: number)
	local base = CFrame.new(bird.at) * CFrame.Angles(0, bird.yaw, 0)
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
		local patch = flock
		if index == 1 or not patch or fromEye(patch.X, patch.Z) < UNSEEN or fromEye(patch.X, patch.Z) > 110 then
			chooseFlock()
			patch = flock
		end
		if not patch then
			bird.timer = 2
			return
		end
		local x = patch.X + ((index - 1) % 3 - 1) * 0.8 + random:NextNumber(-0.2, 0.2)
		local z = patch.Z + (if index > 3 then 0.6 else -0.3)
		if fromEye(x, z) < UNSEEN or playerWithin(x, z, 20) then
			bird.timer = 2
			return
		end
		bird.at = Vector3.new(x, patch.Y, z)
		bird.yaw = random:NextNumber(0, 6.28)
		bird.state = "ground"
		bird.timer = random:NextNumber(0.5, 3)
		for _, part in { bird.body, bird.left, bird.right } do
			part.Color = BIRD_COLOURS[place]
		end
		bird.model.Parent = folder
		moveBird(bird, 0)
	elseif bird.state == "ground" then
		local near = playerWithin(bird.at.X, bird.at.Z, 11)
		if fromEye(bird.at.X, bird.at.Z) > 160 then
			hideBird(bird, 1)
		elseif near then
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
	country = ginger,
}
local CAT_LINE = 3.5 -- the back edge of the pavement

local catRoad: Region.Road? = nil
local catS, catSide, catDir = 0, 1, 1
local catSitting = false
local catTimer = 0
local catFright = 0 -- seconds left of running away

local function catAt(): (Vector3, Vector3)
	local x, y, z, dx, dz = TownRoutes.walkPoint(catRoad :: Region.Road, catS, catSide, CAT_LINE)
	return Vector3.new(x, y, z), Vector3.new(dx * catDir, 0, dz * catDir)
end

local function moveCat()
	local at, forward = catAt()
	local base = CFrame.lookAt(at, at + forward)
	for index, part in catParts do
		move(part, base * catOffsets[index])
	end
end

local function hideCat()
	catRoad = nil
	cat.Parent = nil
end

local function stepCat(dt: number)
	local road = catRoad
	if not road then
		local found, s, side = pavement(UNSEEN + 5, 90, CAT_LINE)
		if not found then
			return
		end
		catRoad, catS, catSide = found, s, side
		for _, part in catParts do
			part.Color = CAT_COLOURS[place]
		end
		cat.Parent = folder
		moveCat()
		return
	end
	local at, forward = catAt()
	if fromEye(at.X, at.Z) > 170 then
		hideCat()
		return
	end
	catTimer -= dt
	local near = playerWithin(at.X, at.Z, 7)
	local speed = 0
	if near then
		if (at.X - near.x) * forward.X + (at.Z - near.z) * forward.Z < 0 then
			catDir = -catDir
		end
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
		local s = catS + catDir * speed * dt
		if TownRoutes.walkable(road, s + catDir * 1.5, catSide, CAT_LINE) then
			catS = s
		else
			catDir = -catDir -- cornered: turn back
		end
		moveCat()
	end
end

-- Running -------------------------------------------------------------------------

local function hour(): number
	local state = ReplicatedStorage:FindFirstChild("GameState")
	local value = state and state:GetAttribute("Hour")
	return if type(value) == "number" then value else 7.8
end

local function hideAll()
	showing = false
	folder.Parent = nil
	for _, car in slots do
		park(car)
	end
	for _, walker in walkers do
		leave(walker)
	end
	for _, bird in birds do
		hideBird(bird, 0)
	end
	hideCat()
	table.clear(lastAt)
end

-- Every half second: where we are, how busy it is, is it dark, and where things may appear.
local function check()
	hourNow = hour()
	place = Region.cityAt(eye.X, eye.Z) or "country"
	busy = TownRoutes.density(place, hourNow)
	local wasDark = dark
	dark = DayCycle.isDark(hourNow)
	if dark ~= wasDark then
		for _, car in slots do
			lightCar(car)
		end
	end

	persons = CollectionService:GetTagged("Person")
	table.clear(vans)
	local world = Workspace:FindFirstChild("World")
	for _, id in CITIES do
		local cityFolder = world and world:FindFirstChild(id)
		local model = cityFolder and cityFolder:FindFirstChild("Van")
		if model and model:IsA("Model") then
			local body = model.PrimaryPart or model:FindFirstChild("Box") :: BasePart?
			if body then
				table.insert(vans, body)
			end
		end
	end

	local road = Region.nearestRoad(eye.X, eye.Z, HIDDEN)
	if not road then
		if showing then
			hideAll()
		end
		return
	end
	if not showing then
		showing = true
		folder.Parent = Workspace
	end

	nearSpots = TownRoutes.spots(eye.X, eye.Z, LAUNCH_NEAR, LAUNCH_FAR)
	table.clear(mainSpots)
	for _, spot in nearSpots do
		if spot.road == road then
			table.insert(mainSpots, spot)
		end
	end
	walkSpots = TownRoutes.spots(eye.X, eye.Z, UNSEEN, 110)
	for index = #walkSpots, 1, -1 do
		local spot = walkSpots[index]
		local x, z = Region.at(spot.road, spot.s)
		if not Region.cityAt(x, z) then
			table.remove(walkSpots, index)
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
	eye = camera.CFrame.Position

	nextCheck -= dt
	if nextCheck <= 0 then
		nextCheck = CHECK_SECONDS
		check()
	end

	if showing then
		gather()
		-- walkers first: a car must see where they are
		for index, walker in walkers do
			stepWalker(walker, index, dt)
		end
		for _, walker in walkers do
			if walker.on then
				local at = walkerAt(walker)
				obstacle(at.X, at.Z, 0.8)
			end
		end
		for _, car in slots do
			if car.on then
				outline(car)
			end
		end
		for index = 1, CARS do
			driveCar(index, dt)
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
