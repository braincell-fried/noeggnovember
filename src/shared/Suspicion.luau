--!strict
-- Suspicion: the 0 to 100 meter that rises when someone sees you misbehave.
-- It also holds the sight test used to decide if someone can see you.
-- This file makes no engine calls, so it can be tested outside Studio.

-- What is happening right now, for one step of the meter.
export type Input = {
	seenInside: boolean,
	seenCarrying: boolean,
	away: boolean,
	heat: number,
}

-- The shape of this module, so every function has a typed signature.
type SuspicionModule = {
	step: (value: number, input: Input, dt: number) -> number,
	isCaught: (value: number) -> boolean,
	canSee: (
		eye: { x: number, y: number, z: number },
		forward: { x: number, z: number },
		target: { x: number, y: number, z: number },
		range: number,
		halfAngleDeg: number
	) -> boolean,
}

-- Targets this close to the eye are always seen, whatever way they face.
local CLOSE_RANGE = 0.5

-- Keeps x between lo and hi. NaN is treated as lo.
local function clampOr(x: number, lo: number, hi: number): number
	if x ~= x then
		return lo
	end
	return math.clamp(x, lo, hi)
end

-- Moves the meter by one step of time.
-- Rates per second: 60 when carried loot is seen, 22 when seen inside, 6 when the owner is away, -8 (cooling) otherwise.
-- Rising rates grow with heat: heat 100 doubles them. The result stays between 0 and 100.
-- A zero or negative step (or NaN) leaves the value where it is, only clamped.
local function step(value: number, input: Input, dt: number): number
	-- A NaN value starts from 0.
	local base = value
	if base ~= base then
		base = 0
	end

	if dt ~= dt or dt <= 0 then
		return clampOr(base, 0, 100)
	end

	local rate: number
	if input.seenCarrying then
		rate = 60
	elseif input.seenInside then
		rate = 22
	elseif input.away then
		rate = 6
	else
		rate = -8
	end

	if rate > 0 then
		local heat = clampOr(input.heat, 0, 100)
		rate = rate * (1 + heat / 100)
	end

	return clampOr(base + rate * dt, 0, 100)
end

-- True once the meter reaches 100. A NaN value is not caught.
local function isCaught(value: number): boolean
	return value >= 100
end

-- True when the target can be seen from the eye, looking at the ground plane (x and z only).
-- Rules, in order:
--   1. Any NaN, a NaN range or a NaN angle gives false.
--   2. A target within 0.5 studs is always seen.
--   3. A target further than range is not seen.
--   4. A zero-length or bad forward direction gives false.
--   5. Otherwise the target must be inside the cone of half-angle halfAngleDeg.
-- The forward vector does not need to be a unit vector.
local function canSee(
	eye: { x: number, y: number, z: number },
	forward: { x: number, z: number },
	target: { x: number, y: number, z: number },
	range: number,
	halfAngleDeg: number
): boolean
	if range ~= range or halfAngleDeg ~= halfAngleDeg then
		return false
	end

	local dx = target.x - eye.x
	local dz = target.z - eye.z
	local dist = math.sqrt(dx * dx + dz * dz)
	if dist ~= dist or dist == math.huge then
		return false
	end

	if dist <= CLOSE_RANGE then
		return true
	end

	if dist > range then
		return false
	end

	local fx = forward.x
	local fz = forward.z
	local fLength = math.sqrt(fx * fx + fz * fz)
	if fLength ~= fLength or fLength == 0 or fLength == math.huge then
		return false
	end

	-- The cosine of the angle between where we look and where the target is.
	-- Inside the cone when this is at least the cosine of the half-angle.
	local cosine = (fx * dx + fz * dz) / (fLength * dist)
	local cosLimit = math.cos(math.rad(halfAngleDeg))
	return cosine >= cosLimit
end

local Suspicion: SuspicionModule = {
	step = step,
	isCaught = isCaught,
	canSee = canSee,
}

return Suspicion
