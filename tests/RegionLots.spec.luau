--!strict
-- Tests for RegionLots. Plain Luau, no test framework.

local Region = require("../src/shared/Region")
local Ground = require("../src/shared/RegionGround")
local Shapes = require("../src/shared/PlanShapes")
local SideQuests = require("../src/shared/SideQuests")

local started = os.clock()
local Lots = require("../src/shared/RegionLots")
local took = os.clock() - started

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

check(string.format("placing everything is quick (%.2f s)", took), took < 2.5)

local LOTS: { [string]: { string } } = {
	rustwood = { "door1", "dave", "rosa", "tanya", "door2", "door3", "lucky", "victor" },
	maple = { "maple_linda", "maple_bob", "maple_gus", "maple_hector", "maple_bea", "maple_karl" },
	neon = { "neon_dj", "neon_coral", "neon_marco", "neon_vera", "neon_ray", "neon_mime" },
	goldcrest = { "gold_baron", "gold_ophelia", "gold_max", "gold_duchess", "gold_mortimer", "gold_butler" },
}
local REFUSERS: { [string]: boolean } = { door1 = true, door2 = true, door3 = true, maple_karl = true, neon_mime = true, gold_butler = true, lucky = true }
local CITIES = { "rustwood", "maple", "neon", "goldcrest" }

----------------------------------------------------------------------- walking distance by road

local nodes: { { x: number, z: number, half: number, links: { number }, cost: { number } } } = {}
for _, road in Region.roads do
	for i, p in road.points do
		table.insert(nodes, { x = p.x, z = p.z, half = road.half, links = {}, cost = {} })
		if i > 1 then
			local a, b = nodes[#nodes - 1], nodes[#nodes]
			local d = math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
			table.insert(a.links, #nodes)
			table.insert(a.cost, d)
			table.insert(b.links, #nodes - 1)
			table.insert(b.cost, d)
		end
	end
end
for i, a in nodes do
	for j = i + 1, #nodes do
		local b = nodes[j]
		local dx, dz = a.x - b.x, a.z - b.z
		if math.abs(dx) < 36 and math.abs(dz) < 36 then
			local d = math.sqrt(dx * dx + dz * dz)
			if d < a.half + b.half + 4 then
				table.insert(a.links, j)
				table.insert(a.cost, d)
				table.insert(b.links, i)
				table.insert(b.cost, d)
			end
		end
	end
end

local function nearestNode(x: number, z: number): (number, number)
	local best, found = math.huge, 1
	for i, n in nodes do
		local d = math.sqrt((n.x - x) ^ 2 + (n.z - z) ^ 2)
		if d < best then
			best, found = d, i
		end
	end
	return found, best
end

-- Walking distance from one pose to each of the others, along the roads.
local function walks(from: Lots.Pose): (Lots.Pose) -> number
	local far: { number } = table.create(#nodes, math.huge)
	local done: { boolean } = table.create(#nodes, false)
	local start, off = nearestNode(from.x, from.z)
	far[start] = off
	local open = { start }
	while #open > 0 do
		local at = 1
		for i = 2, #open do
			if far[open[i]] < far[open[at]] then
				at = i
			end
		end
		local node = open[at]
		open[at] = open[#open]
		open[#open] = nil
		if not done[node] then
			done[node] = true
			for k, other in nodes[node].links do
				local d = far[node] + nodes[node].cost[k]
				if d < far[other] and d < 1500 then
					far[other] = d
					table.insert(open, other)
				end
			end
		end
	end
	return function(to: Lots.Pose): number
		local node, last = nearestNode(to.x, to.z)
		return far[node] + last
	end
end

----------------------------------------------------------------------- what must exist

local count = 0
for _, city in CITIES do
	for _, id in LOTS[city] do
		check("lot " .. id, Lots.lot(id) ~= nil and Region.cityAt(Lots.lot(id).x, Lots.lot(id).z) == city)
		count += 1
	end
	check("van " .. city, Region.cityAt(Lots.van(city).x, Lots.van(city).z) == city)
	check("spawn " .. city, Region.cityAt(Lots.spawn(city).x, Lots.spawn(city).z) == city)
	for _, track in { "honest", "shady" } do
		local pose = Lots.giver(city, track :: any)
		if city == "rustwood" then
			check("Rustwood has no giver", pose == nil)
		else
			check(track .. " giver in " .. city, pose ~= nil and Region.cityAt((pose :: Lots.Pose).x, (pose :: Lots.Pose).z) == city)
		end
	end
end
check("26 lots", count == 26)
for i = 1, 4 do
	local pose = Lots.yard(i)
	check("yard " .. i, pose ~= nil and Region.cityAt(pose.x, pose.z) == "rustwood")
end
local kinds: { [string]: number } = {}
local seen: { [string]: boolean } = {}
for _, place in Lots.roadside do
	kinds[place.kind] = (kinds[place.kind] or 0) + 1
	check("roadside id is new: " .. place.id, not seen[place.id] and place.name ~= "")
	seen[place.id] = true
end
check("5 gas, 6 plots, 4 washes", kinds.gas == 5 and kinds.plot == 6 and kinds.wash == 4)
check("14 quests", #SideQuests.list == 14)
local levels: { number } = {}
for _, quest in SideQuests.list do
	check("quest spot " .. quest.id, Lots.quests[quest.id] ~= nil)
	table.insert(levels, quest.level)
end
table.sort(levels)
check("quest levels run 2 to 28 evenly", levels[1] == 2 and levels[14] == 28 and levels[7] == 14 and levels[8] == 16)

----------------------------------------------------------------------- where they stand

local areas = Lots.areas
local overlaps, road, wet = 0, 0, 0
local names = ""
for i, a in areas do
	if not Shapes.offRoad(a.rect, -0.3) then
		road += 1
		names ..= " road:" .. a.name
	end
	if not Shapes.dry(a.rect, 12) then
		wet += 1
		names ..= " wet:" .. a.name
	end
	for j = i + 1, #areas do
		if areas[j].owner ~= a.owner and Shapes.overlap(a.rect, areas[j].rect) then
			overlaps += 1
			names ..= " " .. a.name .. "/" .. areas[j].name
		end
	end
end
check("nothing on a road" .. names, road == 0)
check("nothing in or at the water" .. names, wet == 0)
check("nothing overlaps" .. names, overlaps == 0)

local function all(): { { name: string, pose: Lots.Pose } }
	local out = {}
	local function put(name: string, pose: Lots.Pose?)
		if pose then
			table.insert(out, { name = name, pose = pose })
		end
	end
	for _, city in CITIES do
		for _, id in LOTS[city] do
			put(id, Lots.lot(id))
		end
		put(city .. " van", Lots.van(city))
		put(city .. " spawn", Lots.spawn(city))
		put(city .. " honest", Lots.giver(city, "honest"))
		put(city .. " shady", Lots.giver(city, "shady"))
	end
	for i = 1, 4 do
		put("yard" .. i, Lots.yard(i))
	end
	for _, place in Lots.roadside do
		put(place.id, place.pose)
	end
	for id, pose in Lots.quests do
		put(id, pose)
	end
	return out
end

local facing, level, step = "", "", ""
for _, entry in all() do
	local p = entry.pose
	-- walking forward (-Z) from the pose reaches a road
	local fx, fz = -math.sin(p.yaw), -math.cos(p.yaw)
	local reached = nil :: number?
	for d = 0, 40 do
		local r, s, off = Region.nearestRoad(p.x + fx * d, p.z + fz * d, 40)
		if r and off <= r.half then
			reached = Ground.roadHeight(r, s)
			break
		end
	end
	if not reached then
		facing ..= " " .. entry.name
	elseif math.abs((reached :: number) - p.y) > 1.2 then
		step ..= " " .. entry.name
	end
	if math.abs(Ground.height(p.x - fx * 4, p.z - fz * 4) - p.y) > 0.6 then
		level ..= " " .. entry.name
	end
end
check("everything faces a road:" .. facing, facing == "")
check("no big step from the road:" .. step, step == "")
check("the ground is level under it:" .. level, level == "")

local bumps = ""
for _, a in areas do
	local y = a.y
	for i = -2, 2 do
		for j = -2, 2 do
			local x, z = Shapes.point(a.rect, a.rect.hw * i / 2.2, a.rect.hd * j / 2.2)
			local r, _, off = Region.nearestRoad(x, z, 24)
			if not (r and off < r.half + Region.PAVE + 2) and math.abs(Ground.height(x, z) - y) > 0.8 then
				if not string.find(bumps, a.name, 1, true) then
					bumps ..= " " .. a.name
				end
			end
		end
	end
end
check("whole lots are flat:" .. bumps, bumps == "")

local rustLevel, ring = true, ""
for _, id in LOTS.rustwood do
	rustLevel = rustLevel and Lots.lot(id).y == 0
end
check("Rustwood lots at y 0", rustLevel)
local ringRoad = Region.byId.ring
for _, a in areas do
	for i = 2, #ringRoad.points do
		local p, q = ringRoad.points[i - 1], ringRoad.points[i]
		if a.home and Shapes.segmentGap(a.rect, p.x, p.z, q.x, q.z) < ringRoad.half + Region.PAVE + 10 then
			ring ..= " " .. a.name
			break
		end
	end
end
check("homes keep clear of the ring road:" .. ring, ring == "")

----------------------------------------------------------------------- walking

for _, city in CITIES do
	local lonely = ""
	for _, id in LOTS[city] do
		if not REFUSERS[id] then
			local walk = walks(Lots.lot(id))
			local nearest = math.huge
			for _, other in LOTS[city] do
				if other ~= id and not REFUSERS[other] then
					nearest = math.min(nearest, walk(Lots.lot(other)))
				end
			end
			if nearest > 330 then
				lonely ..= string.format(" %s(%.0f)", id, nearest)
			end
		end
	end
	check("clients of " .. city .. " have a neighbour within 330:" .. lonely, lonely == "")
end

local fromSpawn = walks(Lots.spawn("rustwood"))
for _, id in { "rosa", "dave", "tanya", "door1", "door2", "door3" } do
	local d = fromSpawn(Lots.lot(id))
	check(string.format("%s within 220 of the spawn (%.0f)", id, d), d <= 220)
end
check(string.format("lucky within 420 (%.0f)", fromSpawn(Lots.lot("lucky"))), fromSpawn(Lots.lot("lucky")) <= 420)
check(string.format("victor within 700 (%.0f)", fromSpawn(Lots.lot("victor"))), fromSpawn(Lots.lot("victor")) <= 700)

----------------------------------------------------------------------- keepClear

check("no building on a road", not Lots.keepClear(Region.hub.x + Region.hub.r, Region.hub.z, 4))
check("no building in the river", not Lots.keepClear(Region.water.river[40].x, Region.water.river[40].z, 4))
local rosa = Lots.lot("rosa")
check("no building on a lot", not Lots.keepClear(rosa.x + math.sin(rosa.yaw) * 20, rosa.z + math.cos(rosa.yaw) * 20, 4))
check("open country is free", Lots.keepClear(900, -600, 8) or Lots.keepClear(930, -640, 8))

print(string.format("%d passed, %d failed", passed, failed))
