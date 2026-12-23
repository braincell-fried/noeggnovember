--!strict
-- The light and air of the city this player is in: sky, haze, glow, colour and water.
-- Also switches lamps on only when the camera is near them, to save phones.
-- Client only, so two players in two cities each see their own.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local Mood = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Mood"))

-- The place's own effects may still be arriving; without them we would make second ones.
if not game:IsLoaded() then
	game.Loaded:Wait()
end

local TRAVEL_SECONDS = 1.5
local LIGHT_DISTANCE = 110
local LIGHT_CHECK = 0.5
local LIGHTS_TOUCH = 14
local LIGHTS_OTHER = 28

local function onTouch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
		or (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
end

local function colour(c: { r: number, g: number, b: number }): Color3
	return Color3.fromRGB(c.r, c.g, c.b)
end

-- One effect of each kind ----------------------------------------------------------

-- Takes over an effect of this class if the place already has one, so there are never two.
-- Any extra ones are removed (only on this player's screen).
local function only(class: string, name: string): any
	local found: Instance? = nil
	for _, child in Lighting:GetChildren() do
		if child.ClassName == class then
			if not found then
				found = child
			else
				child:Destroy()
			end
		end
	end
	local effect: any = found or Instance.new(class :: any)
	effect.Name = name
	effect.Parent = Lighting
	return effect
end

local atmosphere: Atmosphere = only("Atmosphere", "LookAtmosphere")
local bloom: BloomEffect = only("BloomEffect", "LookBloom")
local grade: ColorCorrectionEffect = only("ColorCorrectionEffect", "LookColour")
local sunRays: SunRaysEffect = only("SunRaysEffect", "LookSunRays")

-- A soft blur far away, on computers and consoles only (phones have better uses for it).
local function refreshDepth()
	local existing = Lighting:FindFirstChildOfClass("DepthOfFieldEffect")
	if onTouch() then
		if existing then
			existing.Enabled = false
		end
		return
	end
	local depth: DepthOfFieldEffect = only("DepthOfFieldEffect", "LookDepth")
	depth.NearIntensity = 0
	depth.FarIntensity = 0.1
	depth.FocusDistance = 30
	depth.InFocusRadius = 80
	depth.Enabled = true
end
refreshDepth()
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshDepth)

-- Settings that are the same in every city ------------------------------------------

Lighting.GlobalShadows = true
Lighting.EnvironmentDiffuseScale = 1
Lighting.EnvironmentSpecularScale = 1

-- Not every client may have this one yet. (Lighting > LightingStyle and
-- PrioritizeLightingQuality can only be set by hand in Studio; scripts are not allowed to.)
pcall(function()
	Lighting.AmbientOcclusionIntensity = 1
end)

-- The city's look --------------------------------------------------------------------

local tweenInfo = TweenInfo.new(TRAVEL_SECONDS)

local function set(target: Instance, goal: { [string]: any }, instantly: boolean)
	if instantly then
		for key, value in goal do
			(target :: any)[key] = value
		end
	else
		TweenService:Create(target, tweenInfo, goal):Play()
	end
end

local function apply(city: string, instantly: boolean)
	local mood = Mood[city]
	if not mood then
		return
	end
	set(Lighting, {
		ClockTime = mood.clockTime,
		Brightness = mood.brightness,
		Ambient = colour(mood.ambient),
		OutdoorAmbient = colour(mood.outdoorAmbient),
		ExposureCompensation = mood.exposure,
		ShadowSoftness = mood.shadowSoftness,
	}, instantly)
	local air = mood.atmosphere
	set(atmosphere, {
		Density = air.density,
		Offset = air.offset,
		Haze = air.haze,
		Glare = air.glare,
		Color = colour(air.color),
		Decay = colour(air.decay),
	}, instantly)
	set(bloom, { Intensity = mood.bloom.intensity, Size = mood.bloom.size, Threshold = mood.bloom.threshold }, instantly)
	set(grade, {
		Brightness = mood.colour.brightness,
		Contrast = mood.colour.contrast,
		Saturation = mood.colour.saturation,
		TintColor = colour(mood.colour.tint),
	}, instantly)
	set(sunRays, { Intensity = mood.sunRays.intensity, Spread = mood.sunRays.spread }, instantly)
	local water = mood.water
	set(Workspace.Terrain, {
		WaterColor = colour(water.color),
		WaterReflectance = water.reflectance,
		WaterTransparency = water.transparency,
		WaterWaveSize = water.waveSize,
		WaterWaveSpeed = water.waveSpeed,
	}, instantly)
end

-- The first look appears at once (Rustwood until the server says where we are); after
-- that, travelling fades from one city to the next.
local shown: string? = nil

local function onCity()
	local city = player:GetAttribute("City")
	if type(city) ~= "string" or city == shown or not Mood[city] then
		return
	end
	apply(city, shown == nil)
	shown = city
end

player:GetAttributeChangedSignal("City"):Connect(onCity)
onCity()
if not shown then
	apply("rustwood", true)
end

-- Lamps ------------------------------------------------------------------------------

type Lamp = { light: PointLight, distance: number }

-- Only the nearest lamps shine. Tagged parts stream in and out, so look again each time.
local function cullLights()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local near: { Lamp } = {}
	for _, part in CollectionService:GetTagged("CityGlow") do
		local light = part:FindFirstChildOfClass("PointLight")
		if light and part:IsA("BasePart") then
			local distance = (part.Position - eye).Magnitude
			if distance <= LIGHT_DISTANCE then
				table.insert(near, { light = light, distance = distance })
			else
				light.Enabled = false
			end
		end
	end
	table.sort(near, function(a: Lamp, b: Lamp)
		return a.distance < b.distance
	end)
	local limit = if onTouch() then LIGHTS_TOUCH else LIGHTS_OTHER
	for index, lamp in near do
		lamp.light.Enabled = index <= limit
	end
end

task.spawn(function()
	while true do
		cullLights()
		task.wait(LIGHT_CHECK)
	end
end)
