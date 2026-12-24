--!strict
--!native
-- The patchwork of the open country: slanted plots of wheat, green crops, ploughed soil,
-- meadows and groves, with hedges along their edges. It is all painted into the ground (see
-- RegionGround.column), so it costs no parts. Numbers only (no engine calls).

local Region = require("./Region")

export type Kind = "wheat" | "crop" | "soil" | "meadow" | "grove"
export type Plot = {
	kind: Kind,
	x: number, z: number, -- its middle
	side: boolean, top: boolean, -- has it a hedge along these two edges?
	border: boolean, -- may a city reach into it?
}

local Countryside = {}

local WIDE, DEEP = 168, 132 -- studs per plot
local COS, SIN = math.cos(0.35), math.sin(0.35) -- the plots lie at a slant
local HEDGE, TALL = 5.5, 4 -- a hedge's width and height
local GATE = 10 -- half the gap in the middle of each hedge
local HILL = 16 -- no fields higher up than this
Countryside.WIDE, Countryside.DEEP = WIDE, DEEP

-- A steady "random" number from 0 to 1 for two whole numbers.
local function hash(a: number, b: number): number
	local n = math.sin(a * 127.1 + b * 311.7) * 43758.5453
	return n - math.floor(n)
end

-- Soft patches, 0 to 1, about `size` studs across.
function Countryside.noise(x: number, z: number, size: number): number
	local px, pz = x / size, z / size
	local ix, iz = math.floor(px), math.floor(pz)
	local tx, tz = px - ix, pz - iz
	tx, tz = tx * tx * (3 - 2 * tx), tz * tz * (3 - 2 * tz)
	local top = hash(ix, iz) * (1 - tx) + hash(ix + 1, iz) * tx
	local bottom = hash(ix, iz + 1) * (1 - tx) + hash(ix + 1, iz + 1) * tx
	return top * (1 - tz) + bottom * tz
end

local function wild(x: number, z: number, spare: number): boolean
	local b = Region.bounds
	return x < b.minX or x > b.maxX or z < b.minZ or z > b.maxZ
		or Region.hillHeight(x, z) > HILL
		or Region.cityAt(x, z) ~= nil
		or Region.waterDistance(x, z) < spare
end

local plots: { [number]: Plot | false } = {}

-- The plot in this row and column, or false where the land is left alone.
local function plotOf(row: number, column: number): Plot | false
	local key = row * 4096 + column
	local known = plots[key]
	if known ~= nil then
		return known
	end
	local u, v = (column + 0.5) * WIDE - hash(row, 17) * WIDE, (row + 0.5) * DEEP
	local function world(du: number, dv: number): (number, number)
		return (u + du) * COS - (v + dv) * SIN, (u + du) * SIN + (v + dv) * COS
	end
	local x, z = world(0, 0)
	local plot: Plot | false = false
	local free = not wild(x, z, 40)
	for _, du in { -0.4, 0.4 } do
		for _, dv in { -0.4, 0.4 } do
			local cx, cz = world(du * WIDE, dv * DEEP)
			free = free and not wild(cx, cz, 0)
		end
	end
	if free then
		local border = false
		for du = -0.75, 0.75, 0.25 do
			for dv = -0.75, 0.75, 0.25 do
				border = border or Region.cityAt(world(du * WIDE, dv * DEEP)) ~= nil
			end
		end
		local roll = hash(row * 7 + 3, column * 5 + 1)
		plot = {
			kind = if roll < 0.26 then "wheat" elseif roll < 0.48 then "crop" elseif roll < 0.6 then "soil" elseif roll < 0.78 then "meadow" else "grove",
			x = x, z = z,
			side = hash(row, column * 3 + 11) < 0.7,
			top = hash(row * 3 + 5, column) < 0.75,
			border = border,
		}
	end
	plots[key] = plot
	return plot
end

-- The plot at a point, and where in it the point lies (0..WIDE, 0..DEEP).
function Countryside.plotAt(x: number, z: number): (Plot | false, number, number)
	local u, v = x * COS + z * SIN, z * COS - x * SIN
	local row = math.floor(v / DEEP)
	u += hash(row, 17) * WIDE
	local column = math.floor(u / WIDE)
	return plotOf(row, column), u - column * WIDE, v - row * DEEP
end

-- Every plot of the region.
function Countryside.all(): { Plot }
	local out: { Plot } = {}
	for row = -40, 40 do
		for column = -40, 40 do
			local plot = plotOf(row, column)
			if plot then
				table.insert(out, plot)
			end
		end
	end
	return out
end

-- What grows at a point: the surface (nil: whatever is there anyway) and how far it rises above
-- the ground. `room` is the space to the nearest road, water or building.
function Countryside.cover(x: number, z: number, room: number): (string?, number)
	if room < 8 then
		return nil, 0
	end
	local hub = Region.hub
	local plot, a, b = Countryside.plotAt(x, z)
	if not plot or (x - hub.x) ^ 2 + (z - hub.z) ^ 2 < hub.r * hub.r then
		return nil, 0
	end
	if plot.border and Region.cityAt(x, z) then
		return nil, 0
	end
	if plot.side and a < HEDGE and math.abs(b - DEEP / 2) > GATE or plot.top and b < HEDGE and math.abs(a - WIDE / 2) > GATE then
		return "leaf", TALL
	end
	if room < 14 or a < 14 or a > WIDE - 9 or b < 14 or b > DEEP - 9 then
		return nil, 0
	end
	if plot.kind == "wheat" then
		if b % 42 < 6 then
			return "mud", 0 -- the farmer's tracks
		end
		return "dry", 1.6
	elseif plot.kind == "crop" then
		if b % 16 < 8 then
			return "leaf", 1.2
		end
		return "mud", 0
	elseif plot.kind == "soil" then
		return "mud", if b % 16 < 8 then 0.6 else 0
	end
	return nil, 0
end

return Countryside
