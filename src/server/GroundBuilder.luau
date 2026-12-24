--!strict
--!native
-- Writes the region's ground into Roblox terrain: grass, sand, rock, mud, crops, hedges and
-- paving, and water for the river, lake and sea. The heights all come from RegionGround. The ground near the spawn is
-- written before the game starts, then the rest of Rustwood and then everything else, nearest
-- first and a little per frame.

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Countryside = require(Shared.Countryside)
local Region = require(Shared.Region)
local RegionGround = require(Shared.RegionGround)
local RegionLots = require(Shared.RegionLots)
local Pace = require(script.Parent.Pace)

local VOXEL = 4 -- Terrain's only resolution
local CHUNK = 64 -- studs per chunk side (16 x 16 columns)
local N = CHUNK // VOXEL
local MARGIN = 128 -- ground beyond the region's edge, so the edge walls do not look onto nothing
local DEPTH = 8 -- solid studs below the lowest point of a chunk
local NEAR = 330 -- written before build() returns (20 seconds on foot)
local BOOT_SLICE = 0.03 -- seconds of work per frame before the game starts
local SLICE = 0.005 -- and after that (the roads take 2 ms more)
local VERGE = Region.PAVE - 3 -- bare ground up to this far inside a road's flat strip
local SINK = 0.15 -- and a touch lower there, so it never shows through the road
local PAVED = 16 -- studs of paving round a tower
local TILE = 8 -- grid for the paving
local FLOOR_GAP = 0.35 -- the ground under floors and gardens is this much lower: terrain is not exact
local RIM = 30 -- height of the hills beyond the edge walls, which hide the end of the world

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
	dry = Material.Ground,
	sand = Material.Sand,
	rock = Material.Rock,
	mud = Material.Mud,
	leaf = Material.LeafyGrass,
}

-- Bright cartoon colours for the terrain.
local COLORS: { { any } } = {
	{ Material.Grass, rgb(96, 142, 70) },
	{ Material.LeafyGrass, rgb(70, 116, 52) }, -- hedges and crops
	{ Material.Sand, rgb(226, 204, 152) },
	{ Material.Rock, rgb(138, 128, 118) },
	{ Material.Mud, rgb(140, 122, 86) },
	{ Material.Ground, rgb(164, 150, 98) }, -- straw and dry grass
	{ Material.Pavement, rgb(134, 128, 158) }, -- between Neon Bay's towers
	{ Material.Limestone, rgb(222, 212, 188) }, -- between Goldcrest's
}

local GroundBuilder = {}

local ready: { [number]: boolean } = {}
local started = false

----------------------------------------------------------------------- paving round the towers

local paving: { [number]: Enum.Material } = {}

local function tileKey(x: number, z: number): number
	return math.floor(x / TILE) * 4096 + math.floor(z / TILE)
end

local function layPaving(towers: { any })
	for _, t in towers do
		local material = if t.style == "tower_gold" then Material.Limestone else Material.Pavement
		local c, s = math.cos(t.yaw), math.sin(t.yaw)
		local hw, hd = t.w / 2 + PAVED, t.d / 2 + PAVED
		local reach = math.sqrt(hw * hw + hd * hd)
		for x = t.x - reach, t.x + reach, TILE do
			for z = t.z - reach, t.z + reach, TILE do
				local dx, dz = x - t.x, z - t.z
				if math.abs(c * dx - s * dz) < hw and math.abs(s * dx + c * dz) < hd then
					paving[tileKey(x, z)] = material
				end
			end
		end
	end
end

----------------------------------------------------------------------- under floors

type Floor = { x: number, z: number, cos: number, sin: number, x0: number, x1: number, z0: number, z1: number }
local floors: { [number]: { Floor } } = {}

-- Everything with a floor of its own, in the numbers of its pose, 2 studs in from its edge.
local function listFloors(landmarks: { any })
	local function add(p: { x: number, z: number, yaw: number }, x0: number, x1: number, z0: number, z1: number)
		local floor: Floor = { x = p.x, z = p.z, cos = math.cos(p.yaw), sin = math.sin(p.yaw), x0 = x0 + 2, x1 = x1 - 2, z0 = z0 + 2, z1 = z1 - 2 }
		local reach = math.max(-x0, x1, -z0, z1) * 1.5
		for cx = math.floor((p.x - reach) / CHUNK), math.floor((p.x + reach) / CHUNK) do
			for cz = math.floor((p.z - reach) / CHUNK), math.floor((p.z + reach) / CHUNK) do
				local list = floors[cx * 4096 + cz] or {}
				floors[cx * 4096 + cz] = list
				table.insert(list, floor)
			end
		end
	end
	for id, size in RegionLots.SIZE do
		local half, back = size[1] / 2, 14 + size[2]
		add(RegionLots.lot(id), -half - 5, half + 18, 0, back + 6) -- see WorldBuilder's gardens
		if id == "victor" then
			add(RegionLots.lot(id), -35, 35, back + 2, back + 50)
		end
	end
	for i = 1, 4 do
		add(RegionLots.yard(i), -16, 16, 0, 34)
	end
	for _, place in RegionLots.roadside do
		add(place.pose, -19, 19, 1, 31)
	end
	local floored = { mall = true, school = true, square = true, hall = true, factory = true, market = true }
	for _, l in landmarks do
		if floored[l.kind] then
			add(l.pose, -l.w / 2, l.w / 2, -l.d / 2, l.d / 2)
		end
	end
end

local function underFloor(x: number, z: number): boolean
	for _, f in floors[math.floor(x / CHUNK) * 4096 + math.floor(z / CHUNK)] or {} do
		local dx, dz = x - f.x, z - f.z
		local lx, lz = f.cos * dx - f.sin * dz, f.sin * dx + f.cos * dz
		if lx > f.x0 and lx < f.x1 and lz > f.z0 and lz < f.z1 then
			return true
		end
	end
	return false
end

-- Hills outside the walls, except where water runs out of the region.
local function rim(x: number, z: number, y: number): number
	local out = math.max(bounds.minX - x, x - bounds.maxX, bounds.minZ - z, z - bounds.maxZ) - 12
	if out <= 0 or y < WATER_Y + 4 then
		return 0
	end
	local t = math.min(1, out / (MARGIN - 28))
	return RIM * t * t * (3 - 2 * t) * (0.45 + 0.55 * Countryside.noise(x, z, 90))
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
			local y, surface, outside = RegionGround.column(x, z)
			-- shore columns carry water too, so that the water hugs the bank
			if y < WATER_Y + 2 then
				wet = true
			end
			if y > WATER_Y + 3 and outside < -VERGE then
				y -= SINK
				tops[i] = Material.Mud
			else
				tops[i] = SURFACE[surface]
				if surface == "sand" or surface == "grass" or surface == "dry" then
					tops[i] = if y > WATER_Y + 4 then paving[tileKey(x, z)] or tops[i] else tops[i]
				end
				y += rim(x, z, y)
				if underFloor(x, z) then
					y -= FLOOR_GAP
				end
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

-- Writes the ground around `near` before returning, then the rest. It waits between frames.
function GroundBuilder.build(near: Vector3)
	if started then
		return
	end
	started = true

	local CityPlan = require(Shared.CityPlan)

	-- Grass blades would poke through floors and pavements. Roblox may not let scripts change this
	-- (then it must be off in Studio, as it is in a new place), so a refusal may not stop the rest.
	pcall(function()
		Workspace.Terrain.Decoration = false
	end)
	for _, entry in COLORS do
		Workspace.Terrain:SetMaterialColor(entry[1], entry[2])
	end
	layPaving(CityPlan.towers)
	listFloors(CityPlan.landmarks)

	type Chunk = { rank: number, cx: number, cz: number }
	local first: { Chunk } = {}
	local later: { Chunk } = {}
	for cx = 0, CHUNKS_X - 1 do
		for cz = 0, CHUNKS_Z - 1 do
			local x, z = MIN_X + (cx + 0.5) * CHUNK, MIN_Z + (cz + 0.5) * CHUNK
			local far = math.sqrt((x - near.X) ^ 2 + (z - near.Z) ^ 2)
			if far < NEAR + CHUNK * 0.75 then
				table.insert(first, { rank = far, cx = cx, cz = cz })
			else
				local home = Region.cityAt(x, z) == "rustwood"
				table.insert(later, { rank = if home then far - 10000 else far, cx = cx, cz = cz })
			end
		end
	end
	local function closer(a: Chunk, b: Chunk): boolean
		return a.rank < b.rank
	end
	table.sort(first, closer)
	table.sort(later, closer)

	local breathe = Pace.new(BOOT_SLICE)
	for _, chunk in first do
		writeChunk(chunk.cx, chunk.cz)
		breathe()
	end
	removeBaseplate()

	task.spawn(function()
		task.wait()
		local pause = Pace.new(SLICE)
		for _, chunk in later do
			writeChunk(chunk.cx, chunk.cz)
			pause()
		end
	end)
end

return GroundBuilder
