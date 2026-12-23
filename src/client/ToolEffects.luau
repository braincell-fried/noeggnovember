--!strict
-- How each detailing tool sounds and looks while it is used (only for this player).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local ToolEffects = {}

-- Which sound each tool plays, and whether it loops while held.
ToolEffects.sounds = {
	Sponge = { asset = Config.SOUNDS.SPONGE_LOOP, looping = true },
	Bucket = { asset = Config.SOUNDS.BUCKET_SPLASH, looping = false },
	TireBrush = { asset = Config.SOUNDS.BRUSH_LOOP, looping = true },
	PressureWasher = { asset = Config.SOUNDS.WASHER_LOOP, looping = true },
	FoamCannon = { asset = Config.SOUNDS.FOAM_LOOP, looping = true },
	Polisher = { asset = Config.SOUNDS.POLISHER_LOOP, looping = true },
} :: { [string]: { asset: string, looping: boolean } }

-- Tools that spray a visible stream from the handle to where you aim.
ToolEffects.streams = {
	PressureWasher = { color = Color3.fromRGB(170, 215, 255), width0 = 0.12, width1 = 0.55 },
	FoamCannon = { color = Color3.fromRGB(255, 255, 255), width0 = 0.25, width1 = 1.3 },
} :: { [string]: { color: Color3, width0: number, width1: number } }

-- The fanned-out edges of a spray: how far they wander from the aim spot (studs),
-- how wide they get, and the colour of their mist and splash.
ToolEffects.jets = {
	PressureWasher = { color = Color3.fromRGB(200, 228, 255), width = 0.5, spread = 0.55 },
	FoamCannon = { color = Color3.fromRGB(255, 255, 255), width = 1, spread = 0.9 },
} :: { [string]: { color: Color3, width: number, spread: number } }

-- Makes the particle emitter for a tool (Enabled false: we only use Emit).
function ToolEffects.emitter(toolName: string, parent: Attachment): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Effect"
	emitter.Enabled = false
	emitter.Rate = 0
	if toolName == "Sponge" then
		-- White bubbles floating up.
		emitter.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
		emitter.Size = NumberSequence.new(0.25, 0.4)
		emitter.Lifetime = NumberRange.new(0.4, 0.8)
		emitter.Speed = NumberRange.new(1, 3)
		emitter.Acceleration = Vector3.new(0, 2, 0)
		emitter.SpreadAngle = Vector2.new(60, 60)
	elseif toolName == "Bucket" then
		-- Blue water burst.
		emitter.Color = ColorSequence.new(Color3.fromRGB(110, 170, 255))
		emitter.LightEmission = 0.3
		emitter.Size = NumberSequence.new(0.35, 0.15)
		emitter.Lifetime = NumberRange.new(0.4, 0.8)
		emitter.Speed = NumberRange.new(6, 12)
		emitter.Acceleration = Vector3.new(0, -25, 0)
		emitter.SpreadAngle = Vector2.new(70, 70)
	elseif toolName == "PressureWasher" then
		-- Fine fast splash where the stream lands.
		emitter.Color = ColorSequence.new(Color3.fromRGB(180, 220, 255))
		emitter.LightEmission = 0.3
		emitter.Size = NumberSequence.new(0.2, 0.1)
		emitter.Lifetime = NumberRange.new(0.25, 0.5)
		emitter.Speed = NumberRange.new(8, 14)
		emitter.Acceleration = Vector3.new(0, -30, 0)
		emitter.SpreadAngle = Vector2.new(80, 80)
	elseif toolName == "FoamCannon" then
		-- Big slow foam puffs.
		emitter.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
		emitter.Size = NumberSequence.new(0.6, 1.1)
		emitter.Transparency = NumberSequence.new(0.1, 1)
		emitter.Lifetime = NumberRange.new(0.5, 0.9)
		emitter.Speed = NumberRange.new(0.5, 2)
		emitter.Acceleration = Vector3.new(0, -3, 0)
		emitter.SpreadAngle = Vector2.new(90, 90)
	elseif toolName == "Polisher" then
		-- Little warm sparkles off the wax.
		emitter.Color = ColorSequence.new(Color3.fromRGB(255, 235, 150))
		emitter.LightEmission = 0.8
		emitter.Size = NumberSequence.new(0.18, 0)
		emitter.Lifetime = NumberRange.new(0.3, 0.6)
		emitter.Speed = NumberRange.new(1, 3)
		emitter.SpreadAngle = Vector2.new(80, 80)
	else
		-- Dark droplets.
		emitter.Color = ColorSequence.new(Color3.fromRGB(50, 40, 30))
		emitter.Size = NumberSequence.new(0.2, 0.3)
		emitter.Lifetime = NumberRange.new(0.3, 0.6)
		emitter.Speed = NumberRange.new(2, 5)
		emitter.Acceleration = Vector3.new(0, -15, 0)
		emitter.SpreadAngle = Vector2.new(70, 70)
	end
	emitter.Parent = parent
	return emitter
end

return ToolEffects
