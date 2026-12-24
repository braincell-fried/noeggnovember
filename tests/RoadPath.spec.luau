-- Tests for RoadPath: from any house to any other in its city, on the pavements and not through houses.
-- Run from inside tests/: luau RoadPath.spec.luau

local Region = require("../src/shared/Region")
local RegionLots = require("../src/shared/RegionLots")
local CityPlan = require("../src/shared/CityPlan")
local Shapes = require("../src/shared/PlanShapes")
local RoadPath = require("../src/shared/RoadPath")

local passed, failed = 0, 0
local function check(name: string, ok: boolean, extra: any?)
	if ok then
		passed += 1
	else
		failed += 1
		print("FAILED: " .. name .. (if extra ~= nil then "  [" .. tostring(extra) .. "]" else ""))
	end
end

local houses = Shapes.newIndex()
for _, b in CityPlan.buildings do
	Shapes.add(houses, Shapes.area(b.x, b.z, b.yaw, -b.w / 2, b.w / 2, -b.d / 2, b.d / 2))
end
local lots: { string } = {}
for id, size in RegionLots.SIZE do
	local p = RegionLots.lot(id)
	-- the house itself: from its front wall to its back wall
	Shapes.add(houses, Shapes.area(p.x, p.z, p.yaw, -size[1] / 2, size[1] / 2, 14, 14 + size[2]))
	table.insert(lots, id)
end
table.sort(lots)

-- a point on a lot, in world studs
local function on(id: string, x: number, z: number): (number, number)
	local p = RegionLots.lot(id)
	local c, s = math.cos(p.yaw), math.sin(p.yaw)
	return p.x + c * x + s * z, p.z - s * x + c * z
end

local walks, through, long, broken = 0, 0, 0, 0
for _, from in lots do
	for _, to in lots do
		local ax, az = on(from, -4, 9)
		local bx, bz = on(to, -4, 9)
		if from == to or Region.cityAt(ax, az) ~= Region.cityAt(bx, bz) then
			continue
		end
		walks += 1
		local path = RoadPath.between(ax, az, bx, bz)
		local direct = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
		local length, x, z = 0, ax, az
		for _, q in path do
			local d = math.sqrt((q.x - x) ^ 2 + (q.z - z) ^ 2)
			length += d
			for k = 0, math.ceil(d) do
				local t = k / math.max(1, math.ceil(d))
				if Shapes.hits(houses, { x = x + (q.x - x) * t, z = z + (q.z - z) * t, ux = 1, uz = 0, hw = 0.5, hd = 0.5 }) then
					through += 1
				end
			end
			x, z = q.x, q.z
		end
		if x ~= bx or z ~= bz then
			broken += 1
		end
		if length > direct * 3 + 260 then
			long += 1
		end
	end
end
check("all pairs of houses in a city", walks > 100, walks)
check("every walk ends at its goal", broken == 0, broken)
check("never through a house", through == 0, through .. " studs inside houses")
check("no silly detours", long == 0, long)

local near = RoadPath.between(0, 0, 10, 10)
check("close by you just walk over", #near == 1 and near[1].x == 10 and near[1].z == 10)
check("the start itself is no trouble", #RoadPath.between(5, 5, 5, 5) == 1)
local a, b = RoadPath.between(0, 0, 200, -100), RoadPath.between(0, 0, 200, -100)
local same = #a == #b
for i, q in a do
	same = same and q.x == b[i].x and q.z == b[i].z
end
check("the same walk every time", same)
local far = RoadPath.between(-700, 1300, 2800, -2800)
check("the far corners of the region", #far >= 1 and far[#far].x == 2800 and far[#far].z == -2800, #far)

print(string.format("%d passed, %d failed", passed, failed))
