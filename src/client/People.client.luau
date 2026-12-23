--!strict
-- Brings the people to life: breathing, blinking, weight shifts, walking, talking with their
-- hands, looking at whoever is near, waving, and waving things angrily. Only visual, only for
-- people within 90 studs, and if anything is missing they simply stand still.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local shared = ReplicatedStorage:WaitForChild("Shared")
local PersonShape = require(shared:WaitForChild("PersonShape"))

local RANGE = 90 -- animate people closer than this to the camera
local NOTICE = 22 -- heads turn to a player this close
local WAVE_NEAR, WAVE_AGAIN = 13, 40 -- wave when you come this close, at most every 40 s
local WALKING = 0.8 -- studs per second

type Face = { eyes: { Frame }, mouth: Frame?, brows: { Frame }, smile: { Frame } }

type Person = {
	model: Instance,
	root: BasePart?,
	joints: { [string]: Motor6D },
	face: Face?,
	angles: { [string]: Vector3 }, -- the angles on screen now, eased towards the pose
	live: boolean,
	last: Vector3?,
	speed: number,
	walked: number,
	clock: number,
	nextBlink: number,
	closed: boolean,
	mouthOpen: number,
	cross: boolean,
	waveUntil: number,
	waveReady: number,
}

local people: { [Instance]: Person } = {}
local random = Random.new()

-- Finds the root, joints and face. False until they have all arrived.
local function connect(person: Person): boolean
	local model = person.model
	local root = model:FindFirstChild("Root")
	if not root or not root:IsA("BasePart") then
		return false
	end
	local face: Face = { eyes = {}, mouth = nil, brows = {}, smile = {} }
	for _, child in model:GetDescendants() do
		if child:IsA("Motor6D") then
			person.joints[child.Name] = child
		elseif child:IsA("Frame") then
			if child.Name == "EyeL" or child.Name == "EyeR" then
				table.insert(face.eyes, child)
			elseif child.Name == "BrowL" or child.Name == "BrowR" then
				table.insert(face.brows, child)
			elseif child.Name == "SmileL" or child.Name == "SmileR" then
				table.insert(face.smile, child)
			elseif child.Name == "Mouth" then
				face.mouth = child
			end
		end
	end
	if next(person.joints) == nil then
		return false
	end
	person.root = root
	person.face = face
	return true
end

local function add(model: Instance)
	people[model] = {
		model = model,
		root = nil,
		joints = {},
		face = nil,
		angles = {},
		live = false,
		last = nil,
		speed = 0,
		walked = 0,
		clock = random:NextNumber(0, 20),
		nextBlink = random:NextNumber(1, 4),
		-- "unknown" values, so the first frame sets the face right: someone who streamed out in
		-- the middle of a blink or a shout must not come back with that face
		closed = true,
		mouthOpen = -1,
		cross = true,
		waveUntil = 0,
		waveReady = 0,
	}
end

local function setEyes(person: Person, closed: boolean)
	local face = person.face
	if not face or person.closed == closed then
		return
	end
	person.closed = closed
	for _, eye in face.eyes do
		eye.Size = UDim2.fromScale(eye.Size.X.Scale, if closed then 0.035 else 0.19)
	end
end

-- 0 = closed smile, 1..2 = open while speaking.
local function setMouth(person: Person, open: number)
	local face = person.face
	if not face or person.mouthOpen == open then
		return
	end
	person.mouthOpen = open
	if face.mouth then
		face.mouth.Size = UDim2.fromScale(0.17, 0.055 + open * 0.055)
	end
	for _, side in face.smile do
		side.Visible = open == 0
	end
end

local function setCross(person: Person, cross: boolean)
	local face = person.face
	if not face or person.cross == cross then
		return
	end
	person.cross = cross
	for _, brow in face.brows do
		local side = if brow.Name == "BrowL" then -1 else 1
		brow.Rotation = if cross then side * -22 else side * 7
	end
end

-- Puts a person back to standing still.
local function rest(person: Person)
	for _, motor in person.joints do
		motor.Transform = CFrame.identity
	end
	table.clear(person.angles)
	setEyes(person, false)
	setMouth(person, 0)
	setCross(person, false)
	person.live = false
	person.last = nil
	person.speed = 0
end

local nearby: { Vector3 } = {} -- where the players are, refilled each frame

local function animate(person: Person, root: BasePart, dt: number, now: number, mine: Vector3?)
	local position = root.Position
	person.clock += dt

	-- How fast the server is moving the root. A big jump is a teleport, not a sprint.
	local last = person.last
	person.last = position
	local moved = if last then Vector3.new(position.X - last.X, 0, position.Z - last.Z).Magnitude else 0
	if moved > 6 then
		moved = 0
		person.speed = 0
	end
	person.speed += (moved / dt - person.speed) * math.min(1, dt * 8)
	person.walked += moved

	local angry = person.model:GetAttribute("Angry") == true
	local talking = person.model:GetAttribute("Talking") == true
	local moving = person.speed > WALKING

	-- Wave at the player who walks up.
	if mine and (mine - position).Magnitude < WAVE_NEAR then
		if now >= person.waveReady and not angry and not talking and not moving then
			person.waveUntil = now + 2
		end
		person.waveReady = now + WAVE_AGAIN
	end

	local state: PersonShape.State = if angry
		then "angry"
		elseif moving then "walk"
		elseif talking then "talk"
		elseif now < person.waveUntil then "wave"
		else "idle"
	local speed = if moving then person.speed else 0
	local time = if moving then person.walked / person.speed else person.clock
	local pose = PersonShape.pose(state, time, speed)

	-- Turn the head towards the nearest player, as far as a neck goes.
	local neck = pose.Neck
	if neck and not angry then
		local best: Vector3? = nil
		local bestDistance = NOTICE
		for _, other in nearby do
			local distance = (other - position).Magnitude
			if distance < bestDistance then
				best, bestDistance = other, distance
			end
		end
		if best then
			local to = root.CFrame:PointToObjectSpace(best)
			local yaw = math.atan2(-to.X, -to.Z)
			if math.abs(yaw) < 2 then
				neck.ry += math.clamp(yaw, -1.15, 1.15)
			end
		end
	end

	local ease = if person.live then math.min(1, dt * 14) else 1
	for name, motor in person.joints do
		local target = pose[name]
		if target then
			local goal = Vector3.new(target.rx, target.ry, target.rz)
			local current = person.angles[name]
			local angles = if current then current:Lerp(goal, ease) else goal
			person.angles[name] = angles
			motor.Transform = CFrame.Angles(angles.X, angles.Y, angles.Z)
		end
	end
	person.live = true

	if now >= person.nextBlink + 0.13 then
		person.nextBlink = now + random:NextNumber(2, 5)
	end
	setEyes(person, now >= person.nextBlink)
	setMouth(person, if angry then 2 elseif talking then math.floor(person.clock * 9) % 3 else 0)
	setCross(person, angry)
end

local elapsed = 0

RunService.PreSimulation:Connect(function(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera or dt <= 0 then
		return
	end
	elapsed += dt
	local eye = camera.CFrame.Position
	local mine: Vector3? = nil
	table.clear(nearby)
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			table.insert(nearby, root.Position)
			if player == Players.LocalPlayer then
				mine = root.Position
			end
		end
	end

	for _, person in people do
		if not person.root and not connect(person) then
			continue
		end
		local root = person.root :: BasePart
		if root.Parent == nil then
			person.root = nil
			table.clear(person.joints)
			table.clear(person.angles)
		elseif (root.Position - eye).Magnitude <= RANGE then
			animate(person, root, dt, elapsed, mine)
		elseif person.live then
			rest(person)
		end
	end
end)

CollectionService:GetInstanceAddedSignal("Person"):Connect(add)
CollectionService:GetInstanceRemovedSignal("Person"):Connect(function(model: Instance)
	people[model] = nil
end)
for _, model in CollectionService:GetTagged("Person") do
	add(model)
end
