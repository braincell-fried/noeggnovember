--!strict
-- Passing cars on the roads near the camera: they keep right, turn at crossings, brake for
-- people, vans and each other, and fade where a road ends. Client only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Region = require(Shared:WaitForChild("Region"))
local CarShapes = require(Shared:WaitForChild("CarShapes"))
local PartKit = require(Shared:WaitForChild("PartKit"))
local TownRoutes = require(Shared:WaitForChild("TownRoutes"))
local Kit = require(script.Parent.TownKit)

local FADE = 20 -- cars fade in over their first studs, and out before a road ends
local LAUNCH_NEAR = 70 -- new cars appear no nearer than about this
local LOOK_AHEAD = 45 -- how far down its way a driver watches
local SAMPLE = 2.5
local CAR_HALF = 3.6 -- half the width of a car
local PATIENCE = 6 -- seconds a car waits for another before giving up its place

local function roll(): number
	return Kit.random:NextNumber()
end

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
		lamp.Material = if Kit.dark then Enum.Material.Neon else Enum.Material.SmoothPlastic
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
	for _, piece in CarShapes.lowDetail(kind, Kit.TOUCH) do
		local part = PartKit.make(model, piece, CFrame.identity, Color3.new(1, 1, 1))
		Kit.harmless(part)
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
		Kit.move(part, base * car.offsets[index])
	end
	-- fade in at the start, out before the road ends and far away
	local route = car.route :: TownRoutes.Route
	local shown = math.min((car.s - car.length / 2) / FADE, (Kit.GONE - Kit.fromEye(middle.X, middle.Z)) / 40)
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
	car.rest = Kit.random:NextNumber(0.3, 1.5)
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
	for _, thing in Kit.obstacles do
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
	local from = if #mainSpots > 0 and Kit.random:NextNumber() < 0.6 then mainSpots else nearSpots
	if #from == 0 then
		return false
	end
	local spot = from[math.floor(Kit.random:NextNumber(0, #from - 0.001)) + 1]
	local road = spot.road
	local x, z, dx, dz = Region.at(road, spot.s)
	if Kit.fromEye(x, z) < LAUNCH_NEAR - 20 then
		return false
	end
	-- usually driving towards the camera, so that it is seen passing
	local towards = if (Kit.eye.X - x) * dx + (Kit.eye.Z - z) * dz > 0 then 1 else -1
	local way = if Kit.random:NextNumber() < 0.75 then towards else -towards

	local kinds = TownRoutes.kinds(Kit.place)
	local car = slotCar(index, kinds[(index - 1) % #kinds + 1] :: CarShapes.Kind)
	local route = TownRoutes.route(road, spot.s, way, roll)
	car.s = car.length / 2 + 1
	TownRoutes.extend(route, car.s + car.length + LOOK_AHEAD)
	car.route = route
	local middle = carPose(car)
	local clear = Kit.fromEye(middle.X, middle.Z) >= Kit.UNSEEN + car.length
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
	local paints = PAINTS[Kit.place]
	for _, part in car.paint do
		part.Color = paints[(index - 1) % #paints + 1]
	end
	lightCar(car)
	car.on = true
	car.see = -1
	car.speed = TownRoutes.speed(Kit.place, road.kind)
	car.model.Parent = Kit.folder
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
		if index <= TownRoutes.count(Kit.CARS, Kit.busy) and (not car or car.rest <= 0) then
			if not launch(index) and slots[index] then
				slots[index].rest = 0.25
			end
		end
		return
	end
	local route = car.route :: TownRoutes.Route
	local middle = carPose(car)
	-- someone was put down right where this car is: take the car away, not the view
	for _, thing in Kit.obstacles do
		if thing.jumped and (thing.x - middle.X) ^ 2 + (thing.z - middle.Z) ^ 2 < (car.length / 2 + 1) ^ 2 then
			park(car)
			return
		end
	end
	if Kit.fromEye(middle.X, middle.Z) > Kit.GONE then
		park(car)
		return
	end
	TownRoutes.extend(route, car.s + car.length + LOOK_AHEAD)
	local gap, blocker = gapAhead(car)
	if route.done then
		local x, _, z = TownRoutes.at(route, math.huge)
		local finish = route.points[#route.points].d
		-- with the camera at the end of the road, wait before the fade instead of vanishing
		if car.s <= finish - FADE and Kit.fromEye(x, z) < Kit.UNSEEN + FADE then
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
	car.speed = TownRoutes.nextSpeed(car.speed, gap, dt, TownRoutes.speed(Kit.place, point.road.kind))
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

local TownCars = {}

-- Where cars may come from: all the spots, and the ones on the road right by the camera.
function TownCars.setSpots(near: { TownRoutes.Spot }, main: { TownRoutes.Spot })
	nearSpots, mainSpots = near, main
end

function TownCars.lights()
	for _, car in slots do
		lightCar(car)
	end
end

function TownCars.hide()
	for _, car in slots do
		park(car)
	end
end

function TownCars.step(dt: number)
	for _, car in slots do
		if car.on then
			outline(car)
		end
	end
	for index = 1, Kit.CARS do
		driveCar(index, dt)
	end
end

return TownCars
