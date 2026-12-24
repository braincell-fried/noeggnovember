--!strict
-- People walking on the pavements near the camera. They turn round at crossings instead of
-- stepping into the road, and wait for players. Client only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Region = require(Shared:WaitForChild("Region"))
local PersonShape = require(Shared:WaitForChild("PersonShape"))
local PersonRig = require(Shared:WaitForChild("PersonRig"))
local TownRoutes = require(Shared:WaitForChild("TownRoutes"))
local Kit = require(script.Parent.TownKit)

local TownPeople = {}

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
	for index = 1, Kit.PEOPLE do
		local figure = PersonShape.figure(NAMES[index], { low = true })
		local rig = PersonRig.build(NAMES[index], figure, false)
		rig.model.Name = "Walker"
		rig.root:Destroy() -- nothing looks for it, and only the body is moved
		for _, part in rig.parts do
			Kit.harmless(part)
		end
		walkers[index] = {
			rig = rig,
			figure = figure,
			road = nil,
			s = 0,
			side = 1,
			dir = 1,
			speed = Kit.random:NextNumber(3.5, 5.5),
			walked = 0,
			clock = Kit.random:NextNumber(0, 20),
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
	PersonRig.place(walker.figure, base, pose, walker.rig.parts, Kit.moved, Kit.places)
end

-- A random free spot of pavement between `least` and `most` studs from the camera.
function TownPeople.pavement(least: number, most: number, out: number): (Region.Road?, number, number)
	for _ = 1, 6 do
		if #walkSpots == 0 then
			break
		end
		local spot = walkSpots[math.floor(Kit.random:NextNumber(0, #walkSpots - 0.001)) + 1]
		local side = if Kit.random:NextNumber() < 0.5 then -1 else 1
		local x, _, z = TownRoutes.walkPoint(spot.road, spot.s, side, out)
		local far = Kit.fromEye(x, z)
		if far >= least and far <= most and TownRoutes.walkable(spot.road, spot.s, side, out) then
			return spot.road, spot.s, side
		end
	end
	return nil, 0, 1
end

local function arrive(walker: Walker)
	local road, s, side = TownPeople.pavement(Kit.UNSEEN + 5, 110, TownRoutes.WALK_NEAR)
	if not road then
		return
	end
	walker.road, walker.s, walker.side = road, s, side
	walker.dir = if Kit.random:NextNumber() < 0.5 then -1 else 1
	local at = walkerAt(walker)
	local city = Region.cityAt(at.X, at.Z)
	if not city or Kit.fromEye(at.X, at.Z) < Kit.UNSEEN + 2 or not TownRoutes.walkable(road, s, side, lineOf(side, walker.dir)) then
		return
	end
	local shirts = SHIRTS[city]
	local colour = shirts[math.floor(Kit.random:NextNumber(0, #shirts - 0.001)) + 1]
	for _, part in walker.rig.parts do
		if part.Name == "Torso" or part.Name == "LeftArm" or part.Name == "RightArm" then
			part.Color = colour
		end
	end
	walker.on = true
	walker.rig.model.Parent = Kit.folder
	moveWalker(walker, 0)
end

local function leave(walker: Walker)
	walker.on = false
	walker.road = nil
	walker.rig.model.Parent = nil
end

local function stepWalker(walker: Walker, index: number, dt: number)
	walker.clock += dt
	local wanted = index <= TownRoutes.count(Kit.PEOPLE, Kit.busy)
	if not walker.on then
		if wanted then
			arrive(walker)
		end
		return
	end
	local road = walker.road :: Region.Road
	local at, forward = walkerAt(walker)
	local far = Kit.fromEye(at.X, at.Z)
	if far > 170 or (not wanted and far > Kit.UNSEEN + 20) then
		leave(walker)
		return
	end
	-- wait politely rather than walk through someone
	local speed = walker.speed
	for _, thing in Kit.obstacles do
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

-- Paved city roads near the camera, for walkers, birds and the cat.
function TownPeople.setSpots(spots: { TownRoutes.Spot })
	walkSpots = spots
end

function TownPeople.hide()
	for _, walker in walkers do
		leave(walker)
	end
end

-- Moves the walkers and marks where they are, so that cars see them.
function TownPeople.step(dt: number)
	for index, walker in walkers do
		stepWalker(walker, index, dt)
	end
	for _, walker in walkers do
		if walker.on then
			local at = walkerAt(walker)
			Kit.obstacle(at.X, at.Z, 0.8)
		end
	end
end

buildWalkers()

return TownPeople
