--!strict
-- The light and air of the city this player is in: sky, haze, glow, colour and water,
-- following the server's hour and weather (GameState attributes "Hour" and "Weather").
-- Also lights lamps and windows at dark, and only near the camera, to save phones.
-- Client only, so two players in two cities each see their own.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Mood = require(Shared:WaitForChild("Mood"))
local DayCycle = require(Shared:WaitForChild("DayCycle"))

-- The place's own effects may still be arriving; without them we would make second ones.
if not game:IsLoaded() then
	game.Loaded:Wait()
end

local TRAVEL_SECONDS = 1.5
local LOOK_STEP = 0.25 -- how often the light follows the clock
local WEATHER_SECONDS = 8 -- a change of weather is eased over this long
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

local function apply(look: DayCycle.CityMood, instantly: boolean)
	set(Lighting, {
		ClockTime = look.clockTime,
		Brightness = look.brightness,
		Ambient = colour(look.ambient),
		OutdoorAmbient = colour(look.outdoorAmbient),
		ExposureCompensation = look.exposure,
		ShadowSoftness = look.shadowSoftness,
	}, instantly)
	local air = look.atmosphere
	set(atmosphere, {
		Density = air.density,
		Offset = air.offset,
		Haze = air.haze,
		Glare = air.glare,
		Color = colour(air.color),
		Decay = colour(air.decay),
	}, instantly)
	set(bloom, { Intensity = look.bloom.intensity, Size = look.bloom.size, Threshold = look.bloom.threshold }, instantly)
	set(grade, {
		Brightness = look.colour.brightness,
		Contrast = look.colour.contrast,
		Saturation = look.colour.saturation,
		TintColor = colour(look.colour.tint),
	}, instantly)
	set(sunRays, { Intensity = look.sunRays.intensity, Spread = look.sunRays.spread }, instantly)
	local water = look.water
	set(Workspace.Terrain, {
		WaterColor = colour(water.color),
		WaterReflectance = water.reflectance,
		WaterTransparency = water.transparency,
		WaterWaveSize = water.waveSize,
		WaterWaveSpeed = water.waveSpeed,
	}, instantly)
end

-- The hour and weather ---------------------------------------------------------------

local shown: string? = nil -- the city on screen
local hour: number? = nil -- nil until the server has a clock: then each city's own hour
local weather: DayCycle.Weather = "clear"
local oldWeather: DayCycle.Weather = "clear"
local blend = 1 -- from the old weather to the new one, 0 to 1
local weatherKnown = false
local travelling = 0 -- seconds left of the fade to a new city

-- Follows the server's two attributes. The hour is eased forwards (also past midnight).
local function follow()
	local gameState = ReplicatedStorage:FindFirstChild("GameState")
	if not gameState then
		return
	end
	local target = gameState:GetAttribute("Hour")
	if type(target) == "number" then
		local now = hour
		if not now then
			hour = target
		else
			local ahead = (target - now) % 24
			-- more than half a day "ahead" means the clock was set back: just jump
			if ahead > 12 or ahead < 0.002 then
				hour = target
			else
				hour = (now + ahead * 0.5) % 24
			end
		end
	end
	local sky = gameState:GetAttribute("Weather")
	if sky == "clear" or sky == "cloudy" or sky == "rain" then
		if sky ~= weather then
			oldWeather = weather
			weather = sky
			blend = if weatherKnown then 0 else 1
		end
		weatherKnown = true
	end
end

local function lookNow(city: string): DayCycle.CityMood
	local mood = Mood[city]
	local at = hour or mood.clockTime
	local look = DayCycle.look(mood, at, weather)
	if blend < 1 then
		look = DayCycle.mix(DayCycle.look(mood, at, oldWeather), look, blend)
	end
	return look
end

-- The first look appears at once (Rustwood until the server says where we are); after
-- that, travelling fades from one city to the next.
local function onCity()
	local city = player:GetAttribute("City")
	if type(city) ~= "string" or city == shown or not Mood[city] then
		return
	end
	if shown then
		travelling = TRAVEL_SECONDS
	end
	apply(lookNow(city), shown == nil)
	shown = city
end

follow()
player:GetAttributeChangedSignal("City"):Connect(onCity)
onCity()
if not shown then
	apply(lookNow("rustwood"), true)
end

task.spawn(function()
	while true do
		local passed = task.wait(LOOK_STEP)
		follow()
		blend = math.min(1, blend + passed / WEATHER_SECONDS)
		if travelling > 0 then
			travelling -= passed -- leave the fade to finish
		else
			apply(lookNow(shown or "rustwood"), true)
		end
	end
end)

-- Lamps ------------------------------------------------------------------------------

type Lamp = { light: PointLight, distance: number }

-- What each glowing part is made of by day.
local function dayMaterial(part: BasePart): Enum.Material
	return if part.Name == "Lantern" then Enum.Material.SmoothPlastic else Enum.Material.Glass
end

-- Lamps and windows glow when it is dark (in Neon Bay always), and only the nearest
-- lamps cast light. Tagged parts stream in and out, so look again each time.
local function cullLights()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local at = hour
	local glowing = at == nil or shown == "neon" or DayCycle.isDark(at)
	local near: { Lamp } = {}
	for _, part in CollectionService:GetTagged("CityGlow") do
		if not part:IsA("BasePart") then
			continue
		end
		local material = if glowing then Enum.Material.Neon else dayMaterial(part)
		if part.Material ~= material then
			part.Material = material
		end
		local light = part:FindFirstChildOfClass("PointLight")
		if light then
			local distance = (part.Position - eye).Magnitude
			if glowing and distance <= LIGHT_DISTANCE then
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
