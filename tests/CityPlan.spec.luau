--!strict
-- Tests for CityPlan. Plain Luau, no test framework.

local Region = require("../src/shared/Region")
local Ground = require("../src/shared/RegionGround")
local Shapes = require("../src/shared/PlanShapes")
local Lots = require("../src/shared/RegionLots")

local started = os.clock()
local Plan = require("../src/shared/CityPlan")
local took = os.clock() - started
print(string.format("plan built in %.2f s", took))

local passed = 0
local failed = 0

local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. name)
	end
end

check(string.format("the plan is quick (%.2f s)", took), took < 3)

local houses: { [string]: number } = {}
local flats, barns = 0, 0
for _, b in Plan.buildings do
	if b.style == "flats" then
		flats += 1
		check("flats are in Rustwood", b.city == "rustwood")
	elseif b.style == "barn" then
		barns += 1
		check("barns stand in the open country", Region.cityAt(b.x, b.z) == nil)
	else
		houses[b.city] = (houses[b.city] or 0) + 1
	end
end
local function about(n: number?, want: number): boolean
	return n ~= nil and math.abs((n :: number) - want) <= want * 0.08
end
print(string.format("houses: rust %d maple %d neon %d gold %d, flats %d", houses.rustwood or 0, houses.maple or 0, houses.neon or 0, houses.goldcrest or 0, flats))
check("about 170 houses in Rustwood", about(houses.rustwood, 170))
check("about 150 in Maple", about(houses.maple, 150))
check("about 60 at the edges of Neon Bay", about(houses.neon, 60))
check("about 70 villas in Goldcrest", about(houses.goldcrest, 70))
check("10 blocks of flats", flats == 10)
check("10 to 16 farms (" .. barns .. ")", barns >= 10 and barns <= 16)

local towers: { [string]: { Plan.Building } } = { neon = {}, goldcrest = {} }
for _, b in Plan.towers do
	table.insert(towers[b.city], b)
end
check("150 towers in Neon Bay", #towers.neon == 150)
check("26 towers in Goldcrest", #towers.goldcrest == 26)
local mx, mz = Plan.downtown.x, Plan.downtown.z
local low, high = math.huge, 0
local rings = { { 0, 0 }, { 0, 0 }, { 0, 0 } }
for _, b in towers.neon do
	low, high = math.min(low, b.h), math.max(high, b.h)
	local d = math.sqrt((b.x - mx) ^ 2 + (b.z - mz) ^ 2)
	local ring = rings[if d < 180 then 1 elseif d < 320 then 2 else 3]
	ring[1] += b.h
	ring[2] += 1
end
local function mean(i: number): number
	return rings[i][1] / math.max(rings[i][2], 1)
end
print(string.format("neon heights %.0f..%.0f, means by ring %.0f %.0f %.0f", low, high, mean(1), mean(2), mean(3)))
check("heights 40 to 190", low >= 40 and high <= 190 and high >= 175)
check("the skyline rises towards the middle", mean(1) > mean(2) + 25 and mean(2) > mean(3) + 20)

print("trees " .. #Plan.trees .. ", lamps " .. #Plan.lamps .. ", landmarks " .. #Plan.landmarks)
check("about 1450 trees and thickets", about(#Plan.trees, 1450))
check("lamps", #Plan.lamps >= 150 and #Plan.lamps <= 340)

local kinds: { [string]: number } = {}
for _, l in Plan.landmarks do
	kinds[l.kind] = (kinds[l.kind] or 0) + 1
end
check("3 malls", kinds.mall == 3)
for _, kind in { "factory", "school", "market", "railway", "pier", "wheel", "marina", "highway", "square", "hall" } do
	check("a " .. kind, kinds[kind] == 1)
end
check("4 parks", kinds.park == 4)

----------------------------------------------------------------------- nothing overlaps

local solid = Shapes.newIndex()
for _, a in Lots.areas do
	Shapes.add(solid, a.rect)
end
local onRoad, wet, hit, floating = 0, 0, 0, 0
local function footprint(x: number, z: number, yaw: number, w: number, d: number): Shapes.Rect
	return Shapes.area(x, z, yaw, -w / 2, w / 2, -d / 2, d / 2)
end
local parks = {}
for _, l in Plan.landmarks do
	local r = footprint(l.pose.x, l.pose.z, l.pose.yaw, l.w, l.d)
	if l.kind == "pier" or l.kind == "marina" then
		check(l.kind .. " reaches the sea", not Shapes.dry(r, 0))
	else
		if not Shapes.dry(r, 6) then
			wet += 1
			print("wet landmark " .. l.id)
		end
	end
	if not Shapes.offRoad(r, 0) then
		onRoad += 1
		print("landmark on a road " .. l.id)
	end
	if Shapes.hits(solid, r) then
		hit += 1
		print("landmark overlaps " .. l.id)
	end
	if l.kind == "park" then
		table.insert(parks, r)
	else
		Shapes.add(solid, r)
	end
end
local forHouses = Shapes.newIndex()
for _, r in parks do
	Shapes.add(forHouses, r)
end
local notFacing = 0
for _, list in { Plan.buildings, Plan.towers } do
	for _, b in list do
		local r = footprint(b.x, b.z, b.yaw, b.w, b.d)
		if not Shapes.offRoad(r, 0) then
			onRoad += 1
		end
		if not Shapes.dry(r, 6) then
			wet += 1
		end
		if Shapes.hits(solid, r) or Shapes.hits(forHouses, r) then
			hit += 1
		end
		Shapes.add(solid, r)
		-- the front sits on level ground, at the height of the pad
		local fx, fz = -math.sin(b.yaw), -math.cos(b.yaw)
		for _, side in { -1, 0, 1 } do
			local x = b.x + fx * b.d / 2 + math.cos(b.yaw) * side * b.w * 0.45
			local z = b.z + fz * b.d / 2 - math.sin(b.yaw) * side * b.w * 0.45
			if math.abs(Ground.height(x, z) - b.y) > 1.5 then
				floating += 1
				break
			end
		end
		local road = Region.nearestRoad(b.x, b.z, 140)
		if not road then
			notFacing += 1
		end
	end
end
for _, t in Plan.trees do
	local r: Shapes.Rect = { x = t.x, z = t.z, ux = 1, uz = 0, hw = 1.5, hd = 1.5 }
	if not Shapes.offRoad(r, 0) then
		onRoad += 1
	end
	if not Shapes.dry(r, 2) then
		wet += 1
	end
	if Shapes.hits(solid, r) then
		hit += 1
	end
	if math.abs(Ground.height(t.x, t.z) - t.y) > 0.6 then
		floating += 1
	end
end
for _, p in Plan.lamps do
	local r: Shapes.Rect = { x = p.x, z = p.z, ux = 1, uz = 0, hw = 0.5, hd = 0.5 }
	if not Shapes.offRoad(r, -Region.PAVE) then
		onRoad += 1
	end
	if Shapes.hits(solid, r) then
		hit += 1
	end
end
local crowded = 0
for i, t in Plan.trees do
	for j = i + 1, #Plan.trees do
		local o = Plan.trees[j]
		if math.abs(o.x - t.x) < 6 and (o.x - t.x) ^ 2 + (o.z - t.z) ^ 2 < 36 then
			crowded += 1
		end
	end
	for _, p in Plan.lamps do
		if math.abs(p.x - t.x) < 3 and (p.x - t.x) ^ 2 + (p.z - t.z) ^ 2 < 9 then
			crowded += 1
		end
	end
end
check("trees and lamps keep apart (" .. crowded .. ")", crowded == 0)
check("nothing on a road (" .. onRoad .. ")", onRoad == 0)
check("nothing in the water (" .. wet .. ")", wet == 0)
check("nothing overlaps (" .. hit .. ")", hit == 0)
check("nothing floats or sinks (" .. floating .. ")", floating == 0)
check("every building is near a road (" .. notFacing .. ")", notFacing == 0)

local rust = true
for _, b in Plan.buildings do
	rust = rust and (b.city ~= "rustwood" or b.y == 0)
end
check("Rustwood stands at y 0", rust)

----------------------------------------------------------------------- not too much in one place

-- Visible parts within 500 studs of any road point, at the budgets of the builders.
local cost: { { number } } = {}
local function add(x: number, z: number, parts: number)
	table.insert(cost, { x, z, parts })
end
for _, b in Plan.buildings do
	add(b.x, b.z, if b.style == "flats" then 10 elseif b.style == "gold" then 16 else 9)
end
for _, b in Plan.towers do
	add(b.x, b.z, 14)
end
for _, t in Plan.trees do
	add(t.x, t.z, 4)
end
for _, p in Plan.lamps do
	add(p.x, p.z, 4)
end
for _, l in Plan.landmarks do
	add(l.pose.x, l.pose.z, if l.kind == "mall" then 260 elseif l.kind == "park" then 60 else 120)
end
-- a home with its car and person is about 250 parts, a garage yard about 60
for id in Lots.SIZE do
	local p = Lots.lot(id)
	add(p.x, p.z, 250)
end
for i = 1, 4 do
	add(Lots.yard(i).x, Lots.yard(i).z, 60)
end
local worst, total, worstAt = 0, 0, ""
for _, c in cost do
	total += c[3]
end
for _, road in Region.roads do
	for i = 1, #road.points, 8 do
		local p = road.points[i]
		local n = 0
		for _, c in cost do
			local dx, dz = c[1] - p.x, c[2] - p.z
			if dx * dx + dz * dz < 250000 then
				n += c[3]
			end
		end
		if n > worst then
			worst = n
			worstAt = string.format("%s map %.0f,%.0f", road.id, p.x + 760, p.z + 2900)
		end
	end
end
print(string.format("parts of plan and homes: %d in all, %d at the busiest point (%s)", total, worst, worstAt))
check("room for roads, pavements and traffic under 5,500", worst <= 5000)
check("under the world budget", total <= 25000)

print(string.format("%d passed, %d failed", passed, failed))
