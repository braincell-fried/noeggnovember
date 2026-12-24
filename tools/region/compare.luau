--!strict
-- Used by tests/RegionData.test.sh: exact/ works the map out with full numbers, stored/ reads the
-- generated files. Both must give the same answers, everywhere and at 20,000 random points.

local function load(folder: string): (any, any, any, any)
	local r = require
	return r(folder .. "/Region") :: any, r(folder .. "/RegionGround") :: any, r(folder .. "/RegionLots") :: any, r(folder .. "/CityPlan") :: any
end

local ER, EG, EL, EP = load("./exact")
local SR, SG, SL, SP = load("./stored")

local bad: { [string]: number } = {}
local function fail(name: string, detail: string)
	bad[name] = (bad[name] or 0) + 1
	if bad[name] <= 3 then
		print("DIFFERENT " .. name .. " " .. detail)
	end
end

local function same(name: string, a: any, b: any, slack: number)
	if type(a) == "number" and type(b) == "number" then
		if math.abs(a - b) > slack then
			fail(name, `{a} ~= {b}`)
		end
	elseif type(a) == "table" and type(b) == "table" then
		if table.isfrozen(a) ~= table.isfrozen(b) then
			fail(name, "frozen")
		end
		for k, v in a do
			same(name, v, b[k], slack)
		end
		for k in b do
			if a[k] == nil then
				fail(name, "extra " .. tostring(k))
			end
		end
	elseif a ~= b and type(a) ~= "function" then
		fail(name, `{a} ~= {b}`)
	end
end

local SLACK = 0.01
for _, key in { "PAVE", "WATER_Y", "bounds", "water", "beach", "cities", "hills", "hub", "roads", "bridges" } do
	same("Region." .. key, ER[key], SR[key], SLACK)
end
for i, road in ER.roads do
	same("distances", ER.distances(road), SR.distances(SR.roads[i]), SLACK)
	if SR.byId[road.id] ~= SR.roads[i] then
		fail("byId", road.id)
	end
end
for _, key in { "areas", "roadside", "quests", "SIZE" } do
	same("RegionLots." .. key, EL[key], SL[key], SLACK)
end
for id in EL.SIZE do
	same("lot", EL.lot(id), SL.lot(id), SLACK)
end
for i = 1, 4 do
	same("yard", EL.yard(i), SL.yard(i), SLACK)
end
for _, city in { "rustwood", "maple", "neon", "goldcrest" } do
	same("van", EL.van(city), SL.van(city), SLACK)
	same("spawn", EL.spawn(city), SL.spawn(city), SLACK)
	same("honest", EL.giver(city, "honest"), SL.giver(city, "honest"), SLACK)
	same("shady", EL.giver(city, "shady"), SL.giver(city, "shady"), SLACK)
end
for _, key in { "buildings", "towers", "trees", "lamps", "landmarks", "downtown" } do
	same("CityPlan." .. key, EP[key], SP[key], SLACK)
end

local seed = 99
local function random(a: number, b: number): number
	seed = (seed * 48271) % 2147483647
	return a + (b - a) * seed / 2147483647
end
local bounds = ER.bounds
local worst = 0
for i = 1, 20000 do
	local x, z = random(bounds.minX, bounds.maxX), random(bounds.minZ, bounds.maxZ)
	if i % 2 == 0 then
		-- every second point close to a road, where things happen
		local road = ER.roads[math.floor(random(1, #ER.roads + 0.999))]
		local px, pz = ER.at(road, random(0, road.length))
		x, z = px + random(-60, 60), pz + random(-60, 60)
	end
	same("cityAt", ER.cityAt(x, z), SR.cityAt(x, z), 0)
	same("isWater", ER.isWater(x, z), SR.isWater(x, z), 0)
	same("waterDistance", ER.waterDistance(x, z), SR.waterDistance(x, z), SLACK)
	local ea, es, ed = ER.nearestRoad(x, z, 200)
	local sa, ss, sd = SR.nearestRoad(x, z, 200)
	same("nearestRoad.d", ed, sd, SLACK)
	-- where two roads meet both are equally near: there is nothing to compare along them
	if ea and sa and ea.id ~= sa.id and math.abs(ed - sd) < SLACK then
		ea, sa, es, ss = nil, nil, 0, 0
	end
	same("nearestRoad", ea and ea.id, sa and sa.id, 0)
	same("nearestRoad.s", es, ss, SLACK)
	worst = math.max(worst, math.abs(EG.height(x, z) - SG.height(x, z)))
	same("height", EG.height(x, z), SG.height(x, z), SLACK)
	same("standing", EG.standing(x, z), SG.standing(x, z), SLACK)
	same("surface", EG.surface(x, z), SG.surface(x, z), 0)
	same("keepClear", EL.keepClear(x, z, 6), SL.keepClear(x, z, 6), 0)
	if ea and sa then
		local ax, az, dx, dz = ER.at(ea, es + 3)
		local bx, bz, ex, ez = SR.at(sa, ss + 3)
		same("at", { ax, az, dx, dz }, { bx, bz, ex, ez }, SLACK)
		same("roadHeight", EG.roadHeight(ea, es), SG.roadHeight(sa, ss), SLACK)
	end
end

local count = 0
for name, n in bad do
	count += n
	print(`{name}: {n} differences`)
end
print(string.format("compared exact and stored at 20000 points: %d differences, worst height %.5f", count, worst))
if count > 0 then
	error("the stored map differs from the computed one")
end
