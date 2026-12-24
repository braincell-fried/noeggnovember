--!strict
-- Writes the region's ground into Roblox terrain: grass, sand, rock and mud, and water for the
-- river, lake and sea. The heights all come from RegionGround. The ground near the spawn is
-- written at once, the rest in the background in short slices, nearest first.

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Region = require(Shared.Region)
local RegionGround = require(Shared.RegionGround)

local VOXEL = 4 -- Terrain's only resolution
local CHUNK = 64 -- studs per chunk side (16 x 16 columns)
local N = CHUNK // VOXEL
local MARGIN = 128 -- ground beyond the region's edge, so the edge walls do not look onto nothing
local DEPTH = 8 -- solid studs below the lowest point of a chunk
local NEAR = 600 -- written before build() returns
local SLICE = 0.005 -- seconds of work per frame (the roads take 2 ms more)
local VERGE = 3 -- bare ground this far beside a road's asphalt
local SINK = 0.15 -- and a touch lower there, so it never shows through the road
local CELL = 64 -- grid for finding the roads near a point

local WATER_Y = Region.WATER_Y
local bounds = Region.bounds
local MIN_X = math.floor((bounds.minX - MARGIN) / CHUNK) * CHUNK
local MIN_Z = math.floor((bounds.minZ - MARGIN) / CHUNK) * CHUNK
local CHUNKS_X = math.ceil((bounds.maxX + MARGIN - MIN_X) / CHUNK)
local CHUNKS_Z = math.ceil((bounds.maxZ + MARGIN - MIN_Z) / CHUNK)

local rgb = Color3.fromRGB
local Material = Enum.Material

local SURFACE: { [string]: Enum.Material } = {
	grass = Material.Grass,
	dry = Material.LeafyGrass,
	sand = Material.Sand,
	rock = Material.Rock,
	mud = Material.Mud,
}

-- Bright cartoon colours for the terrain.
local COLORS: { { any } } = {
	{ Material.Grass, rgb(96, 142, 70) },
	{ Material.LeafyGrass, rgb(164, 156, 90) },
	{ Material.Sand, rgb(226, 204, 152) },
	{ Material.Rock, rgb(138, 128, 118) },
	{ Material.Mud, rgb(140, 122, 86) },
	{ Material.Ground, rgb(146, 134, 112) },
}

local GroundBuilder = {}

local ready: { [number]: boolean } = {}
local started = false

----------------------------------------------------------------------- road verges

type Segment = { ax: number, az: number, dx: number, dz: number, len2: number, reach: number }
local segments: { [number]: { Segment } } = {}

local function indexRoads()
	for _, road in Region.roads do
		local reach = road.half + VERGE
		for i = 1, #road.points - 1 do
			local a, b = road.points[i], road.points[i + 1]
			local dx, dz = b.x - a.x, b.z - a.z
			local segment = { ax = a.x, az = a.z, dx = dx, dz = dz, len2 = math.max(dx * dx + dz * dz, 1e-9), reach = reach }
			for cx = math.floor((math.min(a.x, b.x) - reach) / CELL), math.floor((math.max(a.x, b.x) + reach) / CELL) do
				for cz = math.floor((math.min(a.z, b.z) - reach) / CELL), math.floor((math.max(a.z, b.z) + reach) / CELL) do
					local key = cx * 4096 + cz
					local list = segments[key]
					if not list then
						list = {}
						segments[key] = list
					end
					table.insert(list :: { Segment }, segment)
				end
			end
		end
	end
end

local function besideRoad(x: number, z: number): boolean
	local list = segments[math.floor(x / CELL) * 4096 + math.floor(z / CELL)]
	if list then
		for _, s in list do
			local t = math.clamp(((x - s.ax) * s.dx + (z - s.az) * s.dz) / s.len2, 0, 1)
			local ex, ez = x - s.ax - s.dx * t, z - s.az - s.dz * t
			if ex * ex + ez * ez < s.reach * s.reach then
				return true
			end
		end
	end
	return false
end

----------------------------------------------------------------------- one chunk

local function writeChunk(cx: number, cz: number)
	local x0, z0 = MIN_X + cx * CHUNK, MIN_Z + cz * CHUNK
	local heights: { number } = table.create(N * N, 0)
	local tops: { Enum.Material } = table.create(N * N, Material.Grass)
	local low: number, high: number = math.huge, -math.huge
	local wet = false
	for ix = 0, N - 1 do
		local x = x0 + ix * VOXEL + VOXEL / 2
		for iz = 0, N - 1 do
			local z = z0 + iz * VOXEL + VOXEL / 2
			local i = ix * N + iz + 1
			local y = RegionGround.height(x, z)
			-- shore columns carry water too, so that the water hugs the bank
			if y < WATER_Y + 2 then
				wet = true
			end
			if y > WATER_Y + 3 and besideRoad(x, z) then
				y -= SINK
				tops[i] = Material.Ground
			else
				tops[i] = SURFACE[RegionGround.surface(x, z)]
			end
			heights[i] = y
			if y < low then
				low = y
			end
			if y > high then
				high = y
			end
		end
	end

	local highest: number = if wet then math.max(high, WATER_Y) else high
	local bottom: number = math.floor((low - DEPTH) / VOXEL) * VOXEL
	local top: number = math.ceil(highest / VOXEL) * VOXEL
	local layers: number = (top - bottom) // VOXEL

	local materials: { { { Enum.Material } } } = {}
	local solid: { { { number } } } = {}
	local liquid: { { { number } } } = {}
	for ix = 1, N do
		local materialPlane: { { Enum.Material } } = {}
		local solidPlane: { { number } } = {}
		local liquidPlane: { { number } } = {}
		for iy = 1, layers do
			materialPlane[iy] = table.create(N, Material.Air)
			solidPlane[iy] = table.create(N, 0)
			if wet then
				liquidPlane[iy] = table.create(N, 0)
			end
		end
		for iz = 1, N do
			local i = (ix - 1) * N + iz
			local height, material = heights[i], tops[i]
			local shore = wet and height < WATER_Y + 2
			for iy = 1, layers do
				local floor = bottom + (iy - 1) * VOXEL
				local filled = math.clamp((height - floor) / VOXEL, 0, 1)
				if filled > 0 then
					materialPlane[iy][iz] = material
					solidPlane[iy][iz] = filled
				end
				-- a voxel can hold ground and water at once, unless the ground fills it
				if shore and filled < 1 then
					liquidPlane[iy][iz] = math.clamp((WATER_Y - floor) / VOXEL, 0, 1)
				end
			end
		end
		materials[ix], solid[ix], liquid[ix] = materialPlane, solidPlane, liquidPlane
	end

	local region = Region3.new(Vector3.new(x0, bottom, z0), Vector3.new(x0 + CHUNK, top, z0 + CHUNK))
	if wet then
		-- only the channel call can put water and ground in one voxel
		Workspace.Terrain:WriteVoxelChannels(region, VOXEL, {
			SolidMaterial = materials,
			SolidOccupancy = solid,
			LiquidOccupancy = liquid,
		})
	else
		Workspace.Terrain:WriteVoxels(region, VOXEL, materials, solid)
	end
	ready[cx * 4096 + cz] = true
end

----------------------------------------------------------------------- the whole region

-- The template's flat Baseplate (or the strips an older build cut it into) would hide the river.
local function removeBaseplate()
	for _, child in Workspace:GetChildren() do
		if child:IsA("BasePart") and (child.Name == "Baseplate" or child.Name == "BaseplateStrip") then
			child:Destroy()
		end
	end
end

-- Has the ground at this point been written yet? False outside the region.
function GroundBuilder.isReady(x: number, z: number): boolean
	local cx, cz = math.floor((x - MIN_X) / CHUNK), math.floor((z - MIN_Z) / CHUNK)
	if cx < 0 or cx >= CHUNKS_X or cz < 0 or cz >= CHUNKS_Z then
		return false
	end
	return ready[cx * 4096 + cz] == true
end

-- Writes the ground around `near` and all of Rustwood before returning, then the rest.
function GroundBuilder.build(near: Vector3)
	if started then
		return
	end
	started = true

	-- these two level the ground under the buildings, so they must be loaded first
	require(Shared.RegionLots)
	require(Shared.CityPlan)

	Workspace.Terrain.Decoration = false -- grass blades would poke through floors and pavements
	for _, entry in COLORS do
		Workspace.Terrain:SetMaterialColor(entry[1], entry[2])
	end
	indexRoads()

	local first: { { any } } = {}
	local later: { { any } } = {}
	for cx = 0, CHUNKS_X - 1 do
		for cz = 0, CHUNKS_Z - 1 do
			local x, z = MIN_X + (cx + 0.5) * CHUNK, MIN_Z + (cz + 0.5) * CHUNK
			local far = math.sqrt((x - near.X) ^ 2 + (z - near.Z) ^ 2)
			local now = far < NEAR + CHUNK * 0.75 or Region.cityAt(x, z) == "rustwood"
			table.insert(if now then first else later, { far, cx, cz })
		end
	end
	local function closer(a: { any }, b: { any }): boolean
		return a[1] < b[1]
	end
	table.sort(first, closer)
	table.sort(later, closer)

	for _, chunk in first do
		writeChunk(chunk[2], chunk[3])
	end
	removeBaseplate()

	task.spawn(function()
		task.wait()
		local slice = os.clock()
		local last = 0
		for _, chunk in later do
			local before = os.clock()
			-- stop early when the next chunk would run past the slice
			if before - slice + last > SLICE then
				task.wait()
				slice = os.clock()
				before = slice
			end
			writeChunk(chunk[2], chunk[3])
			last = os.clock() - before
		end
	end)
end

return GroundBuilder
