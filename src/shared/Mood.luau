--!strict
-- The light and air of each city, as plain numbers (no engine calls, so it can be tested
-- outside Studio). Colours are { r, g, b } from 0 to 255. CityLook and Life read this.

export type Colour = { r: number, g: number, b: number }

export type AirKind = "dust" | "petals" | "sparks" | "leaves"

export type CityMood = {
	clockTime: number,
	brightness: number,
	ambient: Colour,
	outdoorAmbient: Colour,
	exposure: number,
	shadowSoftness: number,
	atmosphere: { density: number, offset: number, haze: number, glare: number, color: Colour, decay: Colour },
	bloom: { intensity: number, size: number, threshold: number },
	colour: { brightness: number, contrast: number, saturation: number, tint: Colour },
	sunRays: { intensity: number, spread: number },
	water: { color: Colour, reflectance: number, transparency: number, waveSize: number, waveSpeed: number },
	air: AirKind,
}

local function rgb(r: number, g: number, b: number): Colour
	return { r = r, g = g, b = b }
end

local Mood: { [string]: CityMood } = {
	-- A hazy golden morning, a little faded.
	rustwood = {
		clockTime = 7.8,
		brightness = 2,
		ambient = rgb(95, 85, 75),
		outdoorAmbient = rgb(140, 125, 105),
		exposure = 0,
		shadowSoftness = 0.35,
		atmosphere = { density = 0.34, offset = 0.1, haze = 2, glare = 0.4, color = rgb(215, 190, 150), decay = rgb(150, 115, 85) },
		bloom = { intensity = 0.35, size = 24, threshold = 1.6 },
		colour = { brightness = 0.02, contrast = 0.02, saturation = -0.12, tint = rgb(255, 240, 215) },
		sunRays = { intensity = 0.09, spread = 0.8 },
		water = { color = rgb(110, 130, 120), reflectance = 0.25, transparency = 0.6, waveSize = 0.08, waveSpeed = 6 },
		air = "dust",
	},
	-- A clean sunny afternoon with pink petals.
	maple = {
		clockTime = 13.6,
		brightness = 2.4,
		ambient = rgb(110, 110, 115),
		outdoorAmbient = rgb(140, 145, 150),
		exposure = 0,
		shadowSoftness = 0.2,
		atmosphere = { density = 0.26, offset = 0.2, haze = 0.6, glare = 0.1, color = rgb(200, 220, 240), decay = rgb(130, 160, 200) },
		bloom = { intensity = 0.3, size = 20, threshold = 1.8 },
		colour = { brightness = 0.01, contrast = 0.06, saturation = 0.14, tint = rgb(255, 252, 245) },
		sunRays = { intensity = 0.05, spread = 0.6 },
		water = { color = rgb(70, 160, 190), reflectance = 0.3, transparency = 0.75, waveSize = 0.1, waveSpeed = 8 },
		air = "petals",
	},
	-- Just after sunset: a purple sky, still light enough to see dirt on a car.
	neon = {
		clockTime = 18.2,
		brightness = 2,
		ambient = rgb(120, 100, 150),
		outdoorAmbient = rgb(135, 110, 175),
		exposure = 0.2,
		shadowSoftness = 0.4,
		atmosphere = { density = 0.3, offset = 0.15, haze = 1.4, glare = 0.2, color = rgb(160, 115, 200), decay = rgb(255, 120, 130) },
		bloom = { intensity = 0.75, size = 28, threshold = 1.1 },
		colour = { brightness = 0.03, contrast = 0.07, saturation = 0.12, tint = rgb(240, 228, 255) },
		sunRays = { intensity = 0.04, spread = 0.7 },
		water = { color = rgb(45, 105, 160), reflectance = 0.5, transparency = 0.7, waveSize = 0.15, waveSpeed = 9 },
		air = "sparks",
	},
	-- Warm late-afternoon gold with long soft shadows.
	goldcrest = {
		clockTime = 16.7,
		brightness = 2.5,
		ambient = rgb(110, 95, 80),
		outdoorAmbient = rgb(145, 128, 105),
		exposure = 0.05,
		shadowSoftness = 0.65,
		atmosphere = { density = 0.28, offset = 0.2, haze = 1.2, glare = 0.5, color = rgb(240, 205, 150), decay = rgb(210, 140, 80) },
		bloom = { intensity = 0.45, size = 24, threshold = 1.5 },
		colour = { brightness = 0.01, contrast = 0.08, saturation = 0.08, tint = rgb(255, 238, 208) },
		sunRays = { intensity = 0.12, spread = 0.75 },
		water = { color = rgb(80, 170, 180), reflectance = 0.35, transparency = 0.8, waveSize = 0.05, waveSpeed = 6 },
		air = "leaves",
	},
}

for _, mood in Mood do
	table.freeze(mood)
end

return table.freeze(Mood)
