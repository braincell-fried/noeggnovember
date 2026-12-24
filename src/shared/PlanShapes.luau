--!strict
-- Flat rectangles for planning the region: do they overlap each other, a road or the water?
-- Used by RegionLots and CityPlan. Numbers only (no engine calls). World studs.

local Region = require("./Region")

-- A rectangle turned on the ground: middle, its local X direction (ux, uz), half width, half depth.
export type Rect = { x: number, z: number, ux: number, uz: number, hw: number, hd: number }

local PlanShapes = {}

-- The rectangle x0..x1, z0..z1 in the local space of a pose (yaw as in Roblox, -Z looks forward).
function PlanShapes.area(x: number, z: number, yaw: number, x0: number, x1: number, z0: number, z1: number): Rect
	local c, s = math.cos(yaw), math.sin(yaw)
	local mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
	return { x = x + c * mx + s * mz, z = z - s * mx + c * mz, ux = c, uz = -s, hw = (x1 - x0) / 2, hd = (z1 - z0) / 2 }
end

-- World point of local (lx, lz) measured from the middle of the rectangle.
function PlanShapes.point(r: Rect, lx: number, lz: number): (number, number)
	return r.x + r.ux * lx - r.uz * lz, r.z + r.uz * lx + r.ux * lz
end

local function reach(r: Rect, ax: number, az: number): number
	return r.hw * math.abs(r.ux * ax + r.uz * az) + r.hd * math.abs(-r.uz * ax + r.ux * az)
end

function PlanShapes.overlap(a: Rect, b: Rect): boolean
	local dx, dz = b.x - a.x, b.z - a.z
	local far = a.hw + a.hd + b.hw + b.hd
	if math.abs(dx) > far or math.abs(dz) > far then
		return false
	end
	local function apart(ax: number, az: number): boolean
		return math.abs(dx * ax + dz * az) >= reach(a, ax, az) + reach(b, ax, az) - 0.01
	end
	return not (apart(a.ux, a.uz) or apart(-a.uz, a.ux) or apart(b.ux, b.uz) or apart(-b.uz, b.ux))
end

-- Distance from the rectangle to the line segment a-b (0 if they cross).
function PlanShapes.segmentGap(r: Rect, ax: number, az: number, bx: number, bz: number): number
	-- into the rectangle's own space
	local px, pz = (ax - r.x) * r.ux + (az - r.z) * r.uz, -(ax - r.x) * r.uz + (az - r.z) * r.ux
	local qx, qz = (bx - r.x) * r.ux + (bz - r.z) * r.uz, -(bx - r.x) * r.uz + (bz - r.z) * r.ux
	local dx, dz = qx - px, qz - pz
	local lo, hi = 0, 1
	local function clip(p: number, d: number, h: number)
		if math.abs(d) < 1e-9 then
			if math.abs(p) > h then
				lo, hi = 1, 0
			end
			return
		end
		local t0, t1 = (-h - p) / d, (h - p) / d
		lo = math.max(lo, math.min(t0, t1))
		hi = math.min(hi, math.max(t0, t1))
	end
	clip(px, dx, r.hw)
	clip(pz, dz, r.hd)
	if lo <= hi then
		return 0
	end
	local function toBox(x: number, z: number): number
		local ex, ez = math.max(0, math.abs(x) - r.hw), math.max(0, math.abs(z) - r.hd)
		return math.sqrt(ex * ex + ez * ez)
	end
	local best = math.min(toBox(px, pz), toBox(qx, qz))
	local len2 = math.max(dx * dx + dz * dz, 1e-9)
	for _, sx in { -r.hw, r.hw } do
		for _, sz in { -r.hd, r.hd } do
			local t = math.clamp(((sx - px) * dx + (sz - pz) * dz) / len2, 0, 1)
			local ex, ez = sx - px - dx * t, sz - pz - dz * t
			best = math.min(best, math.sqrt(ex * ex + ez * ez))
		end
	end
	return best
end

----------------------------------------------------------------------- roads

local CELL = 64
type Seg = { road: Region.Road, ax: number, az: number, bx: number, bz: number }
local grid: { [number]: { Seg } } = {}

for _, road in Region.roads do
	for i = 1, #road.points - 1 do
		local a, b = road.points[i], road.points[i + 1]
		local seg: Seg = { road = road, ax = a.x, az = a.z, bx = b.x, bz = b.z }
		for cx = math.floor(math.min(a.x, b.x) / CELL), math.floor(math.max(a.x, b.x) / CELL) do
			for cz = math.floor(math.min(a.z, b.z) / CELL), math.floor(math.max(a.z, b.z) / CELL) do
				local key = cx * 4096 + cz
				local list = grid[key]
				if not list then
					list = {}
					grid[key] = list
				end
				table.insert(list :: { Seg }, seg)
			end
		end
	end
end

-- True if every road and its pavement stays at least `extra` studs away from the rectangle.
-- `ringExtra` is the space wanted beside the ring road (the noisy one).
function PlanShapes.offRoad(r: Rect, extra: number, ringExtra: number?): boolean
	local widest = 23 + Region.PAVE + math.max(extra, ringExtra or extra)
	local far = math.sqrt(r.hw * r.hw + r.hd * r.hd) + widest
	for cx = math.floor((r.x - far) / CELL), math.floor((r.x + far) / CELL) do
		for cz = math.floor((r.z - far) / CELL), math.floor((r.z + far) / CELL) do
			local list = grid[cx * 4096 + cz]
			if list then
				for _, seg in list do
					local road = seg.road
					local want = road.half + Region.PAVE + (if road.kind == "ring" then ringExtra or extra else extra)
					if PlanShapes.segmentGap(r, seg.ax, seg.az, seg.bx, seg.bz) < want then
						return false
					end
				end
			end
		end
	end
	return true
end

-- True if water stays at least `margin` studs away (checked on points about 12 studs apart).
function PlanShapes.dry(r: Rect, margin: number): boolean
	local nx, nz = math.max(1, math.ceil(r.hw / 6)), math.max(1, math.ceil(r.hd / 6))
	-- far from all water: nothing to check point by point
	if Region.waterDistance(r.x, r.z) >= margin + math.sqrt(r.hw * r.hw + r.hd * r.hd) then
		return true
	end
	for i = 0, nx do
		for j = 0, nz do
			local x, z = PlanShapes.point(r, r.hw * (2 * i / nx - 1), r.hd * (2 * j / nz - 1))
			if Region.waterDistance(x, z) < margin then
				return false
			end
		end
	end
	return true
end

----------------------------------------------------------------------- a set of rectangles

export type Index = { cells: { [number]: { Rect } } }

function PlanShapes.newIndex(): Index
	return { cells = {} }
end

local function cellsOf(r: Rect, visit: (number) -> ())
	local ex, ez = reach(r, 1, 0), reach(r, 0, 1)
	for cx = math.floor((r.x - ex) / CELL), math.floor((r.x + ex) / CELL) do
		for cz = math.floor((r.z - ez) / CELL), math.floor((r.z + ez) / CELL) do
			visit(cx * 4096 + cz)
		end
	end
end

function PlanShapes.add(index: Index, r: Rect)
	cellsOf(r, function(key)
		local list = index.cells[key]
		if not list then
			list = {}
			index.cells[key] = list
		end
		table.insert(list :: { Rect }, r)
	end)
end

function PlanShapes.hits(index: Index, r: Rect): boolean
	local found = false
	cellsOf(r, function(key)
		local list = index.cells[key]
		if list and not found then
			for _, other in list do
				if PlanShapes.overlap(r, other) then
					found = true
					return
				end
			end
		end
	end)
	return found
end

return PlanShapes
