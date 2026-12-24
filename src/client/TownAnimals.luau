--!strict
-- A little flock of birds that takes off when you walk up, and a cat. Client only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Region = require(Shared:WaitForChild("Region"))
local TownRoutes = require(Shared:WaitForChild("TownRoutes"))
local Kit = require(script.Parent.TownKit)
local TownPeople = require(script.Parent.TownPeople)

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
	for index = 1, Kit.BIRDS do
		local model = Instance.new("Model")
		model.Name = "Bird"
		local grey = Color3.fromRGB(110, 110, 120)
		birds[index] = {
			model = model,
			body = Kit.newPart(model, "Body", Vector3.new(0.45, 0.45, 0.8), grey),
			left = Kit.newPart(model, "Wing", Vector3.new(0.6, 0.08, 0.4), grey),
			right = Kit.newPart(model, "Wing", Vector3.new(0.6, 0.08, 0.4), grey),
			at = Vector3.zero,
			velocity = Vector3.zero,
			yaw = 0,
			state = "gone",
			timer = 0,
		}
	end
end

-- A new patch of pavement for the flock, a little way off.
local function chooseFlock()
	local road, s, side = TownPeople.pavement(Kit.UNSEEN + 8, 80, 1.6)
	if road then
		local x, y, z = TownRoutes.walkPoint(road, s, side, 1.6)
		flock = Vector3.new(x, y + 0.22, z)
	else
		flock = nil
	end
end

local function moveBird(bird: Bird, flap: number)
	local base = CFrame.new(bird.at) * CFrame.Angles(0, bird.yaw, 0)
	Kit.move(bird.body, base)
	-- folded wings lie along the back, open ones beat
	local reach = if bird.state == "flying" then 0.45 else 0.12
	Kit.move(bird.left, base * CFrame.new(-0.2, 0.12, 0) * CFrame.Angles(0, 0, -flap) * CFrame.new(-reach, 0, 0))
	Kit.move(bird.right, base * CFrame.new(0.2, 0.12, 0) * CFrame.Angles(0, 0, flap) * CFrame.new(reach, 0, 0))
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
		if index == 1 or not patch or Kit.fromEye(patch.X, patch.Z) < Kit.UNSEEN or Kit.fromEye(patch.X, patch.Z) > 110 then
			chooseFlock()
			patch = flock
		end
		if not patch then
			bird.timer = 2
			return
		end
		local x = patch.X + ((index - 1) % 3 - 1) * 0.8 + Kit.random:NextNumber(-0.2, 0.2)
		local z = patch.Z + (if index > 3 then 0.6 else -0.3)
		if Kit.fromEye(x, z) < Kit.UNSEEN or Kit.playerWithin(x, z, 20) then
			bird.timer = 2
			return
		end
		bird.at = Vector3.new(x, patch.Y, z)
		bird.yaw = Kit.random:NextNumber(0, 6.28)
		bird.state = "ground"
		bird.timer = Kit.random:NextNumber(0.5, 3)
		for _, part in { bird.body, bird.left, bird.right } do
			part.Color = BIRD_COLOURS[Kit.place]
		end
		bird.model.Parent = Kit.folder
		moveBird(bird, 0)
	elseif bird.state == "ground" then
		local near = Kit.playerWithin(bird.at.X, bird.at.Z, 11)
		if Kit.fromEye(bird.at.X, bird.at.Z) > 160 then
			hideBird(bird, 1)
		elseif near then
			local away = Vector3.new(bird.at.X - near.x, 0, bird.at.Z - near.z)
			local flat = if away.Magnitude > 0.1 then away.Unit else Vector3.xAxis
			bird.velocity = flat * Kit.random:NextNumber(8, 12) + Vector3.new(Kit.random:NextNumber(-3, 3), Kit.random:NextNumber(7, 11), Kit.random:NextNumber(-3, 3))
			bird.yaw = math.atan2(-bird.velocity.X, -bird.velocity.Z)
			bird.state = "flying"
			bird.timer = 3.5
		elseif bird.timer <= 0 then
			-- a little hop round
			bird.timer = Kit.random:NextNumber(0.8, 3)
			bird.yaw += Kit.random:NextNumber(-1.5, 1.5)
			moveBird(bird, 0)
		end
	else
		bird.at += bird.velocity * dt
		if bird.timer <= 0 then
			hideBird(bird, Kit.random:NextNumber(10, 20))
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
	Kit.newPart(cat, "Body", Vector3.new(0.7, 0.7, 1.5), ginger),
	Kit.newPart(cat, "Head", Vector3.new(0.7, 0.65, 0.6), ginger),
	Kit.newPart(cat, "Ears", Vector3.new(0.65, 0.25, 0.15), ginger),
	Kit.newPart(cat, "Tail", Vector3.new(0.18, 1.1, 0.18), ginger),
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
		Kit.move(part, base * catOffsets[index])
	end
end

local function hideCat()
	catRoad = nil
	cat.Parent = nil
end

local function stepCat(dt: number)
	local road = catRoad
	if not road then
		local found, s, side = TownPeople.pavement(Kit.UNSEEN + 5, 90, CAT_LINE)
		if not found then
			return
		end
		catRoad, catS, catSide = found, s, side
		for _, part in catParts do
			part.Color = CAT_COLOURS[Kit.place]
		end
		cat.Parent = Kit.folder
		moveCat()
		return
	end
	local at, forward = catAt()
	if Kit.fromEye(at.X, at.Z) > 170 then
		hideCat()
		return
	end
	catTimer -= dt
	local near = Kit.playerWithin(at.X, at.Z, 7)
	local speed = 0
	-- the way to run is chosen once: cornered, it turns and dashes past
	if near and catFright <= 0 then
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
		catTimer = Kit.random:NextNumber(3, 9)
		if not catSitting and Kit.random:NextNumber() < 0.5 then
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

local TownAnimals = {}

function TownAnimals.hide()
	for _, bird in birds do
		hideBird(bird, 0)
	end
	hideCat()
end

function TownAnimals.step(dt: number)
	for index, bird in birds do
		stepBird(bird, index, dt)
	end
	stepCat(dt)
end

buildBirds()

return TownAnimals
