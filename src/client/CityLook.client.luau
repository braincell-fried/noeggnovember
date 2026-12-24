--!strict
-- The light and air where this player is: sky, haze, glow, colour and water,
-- following the server's hour and weather (GameState attributes "Hour" and "Weather").
-- Between the cities the light is a blend of the nearest ones.
-- Also lights lamps and windows at dark, and only near the camera, to save phones.
-- Client only, so two players in two cities each see their own.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Mood = require(Shared:WaitForChild("Mood"))
local DayCycle = require(Shared:WaitForChild("DayCycle"))
local Region = require(Shared:WaitForChild("Region"))
local TownRoutes = require(Shared:WaitForChild("TownRoutes"))

-- The place's own effects may still be arriving; without them we would make second ones.
if not game:IsLoaded() then
	game.Loaded:Wait()
end

local BLEND_SECONDS = 0.6 -- how fast the light moves to where the camera now is
local CITIES = { "rustwood", "maple", "neon", "goldcrest" }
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

local function set(target: Instance, goal: { [string]: any })
	for key, value in goal do
		(target :: any)[key] = value
	end
end

local function apply(look: DayCycle.CityMood)
	set(Lighting, {
		ClockTime = look.clockTime,
		Brightness = look.brightness,
		Ambient = colour(look.ambient),
		OutdoorAmbient = colour(look.outdoorAmbient),
		ExposureCompensation = look.exposure,
		ShadowSoftness = look.shadowSoftness,
	})
	local air = look.atmosphere
	set(atmosphere, {
		Density = air.density,
		Offset = air.offset,
		Haze = air.haze,
		Glare = air.glare,
		Color = colour(air.color),
		Decay = colour(air.decay),
	})
	set(bloom, { Intensity = look.bloom.intensity, Size = look.bloom.size, Threshold = look.bloom.threshold })
	set(grade, {
		Brightness = look.colour.brightness,
		Contrast = look.colour.contrast,
		Saturation = look.colour.saturation,
		TintColor = colour(look.colour.tint),
	})
	set(sunRays, { Intensity = look.sunRays.intensity, Spread = look.sunRays.spread })
	local water = look.water
	set(Workspace.Terrain, {
		WaterColor = colour(water.color),
		WaterReflectance = water.reflectance,
		WaterTransparency = water.transparency,
		WaterWaveSize = water.waveSize,
		WaterWaveSpeed = water.waveSpeed,
	})
end

-- The hour and weather ---------------------------------------------------------------

local shares: { [string]: number } = {} -- how much of each city's light is on screen
local hour: number? = nil -- nil until the server has a clock: then each city's own hour
local weather: DayCycle.Weather = "clear"
local oldWeather: DayCycle.Weather = "clear"
local blend = 1 -- from the old weather to the new one, 0 to 1
local weatherKnown = false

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

local function cityLook(id: string): DayCycle.CityMood
	local mood = Mood[id]
	local at = hour or mood.clockTime
	local look = DayCycle.look(mood, at, weather)
	if blend < 1 then
		look = DayCycle.mix(DayCycle.look(mood, at, oldWeather), look, blend)
	end
	return look
end

-- Moves the shares towards where the camera is; after travelling they fade over.
local function moveShares(passed: number?)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local target = TownRoutes.cityWeights(eye.X, eye.Z)
	local part = if passed then math.min(1, passed / BLEND_SECONDS) else 1
	for _, id in CITIES do
		local now, goal = shares[id] or 0, target[id] or 0
		now += (goal - now) * part
		shares[id] = if math.abs(goal - now) < 0.01 then goal else now
	end
end

-- The cities' looks mixed by their shares, the biggest last.
local function lookNow(): DayCycle.CityMood
	local ids: { string } = {}
	for _, id in CITIES do
		if (shares[id] or 0) > 0 then
			table.insert(ids, id)
		end
	end
	table.sort(ids, function(a: string, b: string)
		return shares[a] < shares[b]
	end)
	local look: DayCycle.CityMood? = nil
	local total = 0
	for _, id in ids do
		total += shares[id]
		look = if look then DayCycle.mix(look, cityLook(id), shares[id] / total) else cityLook(id)
	end
	return look or cityLook("rustwood")
end

follow()
moveShares(nil)
apply(lookNow())

task.spawn(function()
	while true do
		local passed = task.wait(LOOK_STEP)
		follow()
		blend = math.min(1, blend + passed / WEATHER_SECONDS)
		moveShares(passed)
		apply(lookNow())
	end
end)

-- Lamps ------------------------------------------------------------------------------

type Lamp = { light: PointLight, distance: number }

-- What each glowing part is made of by day.
local function dayMaterial(part: BasePart): Enum.Material
	return if part.Name == "Lantern" then Enum.Material.SmoothPlastic else Enum.Material.Glass
end

-- Is this part in Neon Bay? Asked once for each part.
local inNeon: { [BasePart]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function neonBay(part: BasePart): boolean
	local known = inNeon[part]
	if known == nil then
		known = Region.cityAt(part.Position.X, part.Position.Z) == "neon"
		inNeon[part] = known
	end
	return known == true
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
	local allGlow = at == nil or DayCycle.isDark(at)
	local near: { Lamp } = {}
	for _, part in CollectionService:GetTagged("CityGlow") do
		if not part:IsA("BasePart") then
			continue
		end
		local glowing = allGlow or neonBay(part)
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
