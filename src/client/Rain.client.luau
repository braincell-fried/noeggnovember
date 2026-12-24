--!strict
-- Rain, only on this player's screen: streaks falling around the camera, ripples on the
-- ground and darker, glossy streets. No rain under a roof, and no falling rain with
-- reduced motion. Two unseen parts carry the particle emitters; nothing else moves.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Region = require(Shared:WaitForChild("Region"))
local RegionGround = require(Shared:WaitForChild("RegionGround"))

local player = Players.LocalPlayer

local DROPS_TOUCH = 220 -- per second
local DROPS_OTHER = 450
local RIPPLES_TOUCH = 50
local RIPPLES_OTHER = 120
local CLOUD_HEIGHT = 22 -- above the camera
local AHEAD = 10 -- more rain in front of the player than behind
local ABOVE = 0.2 -- the ripples lie just above what feet stand on
local SLOPE_REACH = 10 -- studs each way, to tilt them with a hill
local STREET_RANGE = 320 -- streets this near the camera are made wet
local ROAD_GROUP = 128 -- studs per group of road parts (see RoadBuilder)
local ROOF_REACH = 60
local CHECK_SECONDS = 0.2
local FADE_IN = 6 -- seconds for the rain to start or stop
local WET_IN = 8 -- seconds for the street to get wet
local DRY_OUT = 25 -- and to dry again
local DARKEN = 0.3
local SHINE = 0.18

local function touch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
		or (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
end

-- The emitters ------------------------------------------------------------------------

local folder = Instance.new("Folder")
folder.Name = "LookRain"

local function anchor(name: string, size: Vector3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = folder
	return part
end

local cloud = anchor("RainCloud", Vector3.new(56, 1, 56))
local puddle = anchor("RainSplash", Vector3.new(44, 0.05, 44))

local drops = Instance.new("ParticleEmitter")
drops.Name = "Drops"
drops.Enabled = false
drops.EmissionDirection = Enum.NormalId.Bottom
drops.Speed = NumberRange.new(55, 65)
drops.Lifetime = NumberRange.new(0.5, 0.6)
drops.Orientation = Enum.ParticleOrientation.VelocityParallel
drops.Size = NumberSequence.new(0.35)
drops.Squash = NumberSequence.new(2.5) -- above 0 makes them tall and thin
drops.Transparency = NumberSequence.new(0.4)
drops.Color = ColorSequence.new(Color3.fromRGB(190, 210, 235))
drops.LightInfluence = 0.7
drops.Parent = cloud

local ripples = Instance.new("ParticleEmitter")
ripples.Name = "Ripples"
ripples.Enabled = false
ripples.EmissionDirection = Enum.NormalId.Top
ripples.Speed = NumberRange.new(0.01, 0.02)
ripples.Lifetime = NumberRange.new(0.35, 0.5)
ripples.Orientation = Enum.ParticleOrientation.VelocityPerpendicular -- lies flat
ripples.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1.1) })
ripples.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
ripples.Color = ColorSequence.new(Color3.fromRGB(215, 228, 245))
ripples.LightInfluence = 0.7
ripples.Parent = puddle

-- Wet streets -------------------------------------------------------------------------

type Dry = { color: Color3, reflectance: number, wet: number }

-- What each street looked like dry. Kept even while a street is streamed out, so that it is
-- never taken for dry when it comes back wet.
local dry: { [BasePart]: Dry } = setmetatable({}, { __mode = "k" }) :: any

local function paint(street: BasePart, was: Dry, wet: number)
	-- a street that streamed out and in again has its dry look back, so look at the street itself
	local shine = was.reflectance + SHINE * wet
	if was.wet == wet and math.abs((street.Reflectance or 0) - shine) < 0.001 then
		return
	end
	was.wet = wet
	street.Color = if wet > 0 then was.color:Lerp(Color3.new(0, 0, 0), DARKEN * wet) else was.color
	street.Reflectance = shine
end

-- Wets the streets round `eye`. `wet` 0 puts every street back exactly as it was.
local function paintStreets(wet: number, eye: Vector3)
	if wet <= 0 then
		for street, was in dry do
			paint(street, was, 0)
		end
		table.clear(dry)
		return
	end
	local world = Workspace:FindFirstChild("World")
	local roads = world and world:FindFirstChild("Roads")
	if not roads then
		return
	end
	for cx = math.floor((eye.X - STREET_RANGE) / ROAD_GROUP), math.floor((eye.X + STREET_RANGE) / ROAD_GROUP) do
		for cz = math.floor((eye.Z - STREET_RANGE) / ROAD_GROUP), math.floor((eye.Z + STREET_RANGE) / ROAD_GROUP) do
			local group = roads:FindFirstChild("R" .. cx .. "_" .. cz)
			if group then
				for _, street in group:GetChildren() do
					if street.Name == "Street" and street:IsA("BasePart") then
						local was = dry[street]
						if not was then
							was = { color = street.Color, reflectance = street.Reflectance or 0, wet = 0 } -- "or 0": the test mock
							dry[street] = was
						end
						paint(street, was :: Dry, wet)
					end
				end
			end
		end
	end
end

-- The ripple plate, lying on whatever is under it: road, bridge, hill or water.
local function onGround(x: number, z: number): CFrame
	local function top(px: number, pz: number): number
		return math.max(RegionGround.standing(px, pz), Region.WATER_Y)
	end
	-- the two slopes, never more than a steep hill
	local function slope(rise: number): number
		return math.atan(math.clamp(rise / (2 * SLOPE_REACH), -0.3, 0.3)) or 0
	end
	local tiltX = slope(top(x, z + SLOPE_REACH) - top(x, z - SLOPE_REACH))
	local tiltZ = slope(top(x + SLOPE_REACH, z) - top(x - SLOPE_REACH, z))
	return CFrame.new(x, top(x, z) + ABOVE, z) * CFrame.Angles(-tiltX, 0, tiltZ)
end

-- Running -----------------------------------------------------------------------------

local rain = 0 -- how hard it is raining, 0 to 1
local wet = 0
local painted = 0
local sheltered = false
local falling = false
local nextCheck = 0
local mapped = false -- are the heights of the ground worked out yet?

local function underRoof(eye: Vector3): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { folder }
	if player.Character then
		table.insert(ignore, player.Character)
	end
	params.FilterDescendantsInstances = ignore
	return Workspace:Raycast(eye, Vector3.new(0, ROOF_REACH, 0), params) ~= nil
end

local function approach(value: number, target: number, step: number): number
	if value < target then
		return math.min(target, value + step)
	end
	return math.max(target, value - step)
end

local function step(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local gameState = ReplicatedStorage:FindFirstChild("GameState")
	local target = if gameState and gameState:GetAttribute("Weather") == "rain" then 1 else 0
	rain = approach(rain, target, dt / FADE_IN)
	wet = approach(wet, target, dt / (if target == 1 then WET_IN else DRY_OUT))

	-- nothing to do on a dry day
	if rain == 0 and wet == 0 and painted == 0 and not falling then
		return
	end

	local eye = camera.CFrame.Position
	nextCheck -= dt
	local check = nextCheck <= 0
	if check then
		nextCheck = CHECK_SECONDS
		sheltered = underRoof(eye)
		-- streets change a little at a time, a few times a second is plenty
		if wet ~= painted or wet > 0 then
			paintStreets(math.floor(wet * 50 + 0.5) / 50, eye)
			painted = wet
		end
	end

	local on = rain > 0 and not sheltered and not GuiService.ReducedMotionEnabled
	if on then
		local look = camera.CFrame.LookVector
		local forward = Vector3.new(look.X, 0, look.Z) * AHEAD
		cloud.CFrame = CFrame.new(eye + forward + Vector3.new(0, CLOUD_HEIGHT, 0))
		if mapped then
			puddle.CFrame = onGround(eye.X + forward.X, eye.Z + forward.Z)
		end
		drops.Rate = rain * (if touch() then DROPS_TOUCH else DROPS_OTHER)
		ripples.Rate = if not mapped then 0 else rain * (if touch() then RIPPLES_TOUCH else RIPPLES_OTHER)
	end
	if on ~= falling then
		falling = on
		drops.Enabled = on
		ripples.Enabled = on
		if not on and rain > 0 then
			-- stepped indoors: remove the drops already in the air
			pcall(function()
				drops:Clear()
				ripples:Clear()
			end)
		end
	end
end

folder.Parent = Workspace
RunService.Heartbeat:Connect(step)

-- The heights of the ground take a while to work out on a phone: a little per frame, long
-- before the first drop.
task.spawn(function()
	while not RegionGround.prepare(0.003) do
		task.wait()
	end
	mapped = true
end)
