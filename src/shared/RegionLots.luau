--!strict
-- Where everything with a purpose stands: the 26 lots, garage yards, vans, mission givers,
-- spawns, roadside places and side quest spots. Numbers only (no engine calls).
--
-- A pose is {x, y, z, yaw}; its local -Z looks at the road, local +X runs along the road.
--   lot, yard   16 studs from the road's middle, the plot runs back along local +Z
--   roadside    front edge of its plot, 6 studs outside the carriageway, runs back along +Z
--   van         middle of the parked van (long side along X); passengers arrive at local z -7
--   giver, spawn, quest: the spot itself, on the verge beside the pavement
-- Each thing is given a place on the map and takes the best free spot beside a road near it.
-- Its ground is levelled (RegionGround.level), so require this before terrain is written.

local Region = require("./Region")
local Ground = require("./RegionGround")
local Shapes = require("./PlanShapes")

export type Pose = { x: number, y: number, z: number, yaw: number }
export type Area = { name: string, owner: string, rect: Shapes.Rect, y: number, home: boolean }
export type Place = { id: string, kind: "gas" | "plot" | "wash", name: string, pose: Pose }

-- A rectangle in pose-local numbers.
type Box = { x0: number, x1: number, z0: number, z1: number }

local RegionLots = {}

local areas: { Area } = {}
RegionLots.areas = areas -- every reserved rectangle (read only)
local index = Shapes.newIndex()

local function box(x0: number, x1: number, z0: number, z1: number): Box
	return { x0 = x0, x1 = x1, z0 = z0, z1 = z1 }
end

local STEP = 4

type Want = {
	name: string,
	mx: number, -- where it should be, in map studs (as on docs/maps)
	my: number,
	city: string?,
	boxes: { Box },
	off: number?, -- fixed distance from the road's middle
	out: number?, -- or this far outside the carriageway (6 if neither is given)
	anyRoad: boolean?, -- false: only local streets
	home: boolean?, -- keeps well away from the ring road
}

type Candidate = { road: Region.Road, s: number, side: number, score: number }

local function poseAt(road: Region.Road, s: number, side: number, off: number): Pose
	local x, z, dx, dz = Region.at(road, s)
	local nx, nz = -dz * side, dx * side -- away from the road
	return { x = x + nx * off, y = Ground.roadHeight(road, s), z = z + nz * off, yaw = math.atan2(nx, nz) }
end

local function rectOf(pose: Pose, b: Box): Shapes.Rect
	return Shapes.area(pose.x, pose.z, pose.yaw, b.x0, b.x1, b.z0, b.z1)
end

-- Is this spot free, dry, in its city and close to level? Returns how uneven it is, or nil.
local function judge(want: Want, pose: Pose): number?
	local uneven = 0
	for _, b in want.boxes do
		local r = rectOf(pose, b)
		if not Shapes.offRoad(r, -0.2, if want.home then 14 else 1) or Shapes.hits(index, r) then
			return nil
		end
		if not Shapes.dry(r, 16) then
			return nil
		end
		for i = -1, 1 do
			for j = -1, 1 do
				local x, z = Shapes.point(r, r.hw * i, r.hd * j)
				if want.city and Region.cityAt(x, z) ~= want.city and i == 0 and j == 0 then
					return nil
				end
				-- a road close by must be at about the same height
				local road, s, off = Region.nearestRoad(x, z, 44)
				if road and off < road.half + 24 then
					if math.abs(Ground.roadHeight(road, s) - pose.y) > 1.4 then
						return nil
					end
				end
				local rise = math.abs(Ground.height(x, z) - pose.y)
				if rise > 12 then
					return nil
				end
				uneven = math.max(uneven, rise)
			end
		end
	end
	return uneven
end

local function place(want: Want): Pose
	local tx, tz = want.mx - 760, want.my - 2900
	local found: { Candidate } = {}
	for _, limit in { 260, 700 } do
		for _, road in Region.roads do
			if road.id == "roundabout" or (want.anyRoad == false and road.kind ~= "street") then
				continue
			end
			local off = want.off or road.half + (want.out or 6)
			for k = 0, math.floor(road.length / STEP) do
				local s = k * STEP
				local x, z, dx, dz = Region.at(road, s)
				if math.abs(x - tx) < limit and math.abs(z - tz) < limit then
					for _, side in { 1, -1 } do
						-- the middle of the plot should end up near the wanted place
						local b = want.boxes[1]
						local deep = off + (b.z0 + b.z1) / 2
						local cx, cz = x - dz * side * deep, z + dx * side * deep
						local score = math.sqrt((cx - tx) ^ 2 + (cz - tz) ^ 2)
						table.insert(found, { road = road, s = s, side = side, score = score })
					end
				end
			end
		end
		table.sort(found, function(a: Candidate, b: Candidate)
			return a.score < b.score
		end)
		local best: Pose? = nil
		local bestScore = math.huge
		for _, c in found do
			if c.score >= bestScore then
				break
			end
			local pose = poseAt(c.road, c.s, c.side, want.off or c.road.half + (want.out or 6))
			local uneven = judge(want, pose)
			if uneven then
				local score = c.score + uneven * 12
				if score < bestScore then
					best, bestScore = pose, score
				end
			end
		end
		if best then
			for _, b in want.boxes do
				local r = rectOf(best, b)
				table.insert(areas, { name = want.name, owner = want.name, rect = r, y = best.y, home = want.home == true })
				Shapes.add(index, r)
				local yaw = best.yaw
				Ground.level(r.x, r.z, yaw, r.hw + 1, -r.hd - 1, r.hd + 1, best.y)
			end
			local result: Pose = best
			table.freeze(best :: any)
			return result
		end
		table.clear(found)
	end
	error("RegionLots: no room for " .. want.name)
end

----------------------------------------------------------------------- lots

-- House width and depth per lot: the same numbers as houseSize in Clients.
local SIZE: { [string]: { number } } = {
	door1 = { 24, 20 }, dave = { 24, 20 }, rosa = { 24, 20 }, tanya = { 24, 20 }, door2 = { 24, 20 },
	door3 = { 24, 20 }, lucky = { 24, 20 }, victor = { 48, 30 },
	maple_linda = { 28, 22 }, maple_bob = { 30, 22 }, maple_gus = { 26, 22 }, maple_hector = { 32, 24 },
	maple_bea = { 28, 22 }, maple_karl = { 26, 22 },
	neon_dj = { 28, 22 }, neon_coral = { 30, 22 }, neon_marco = { 28, 22 }, neon_vera = { 36, 24 },
	neon_ray = { 30, 24 }, neon_mime = { 26, 22 },
	gold_baron = { 40, 26 }, gold_ophelia = { 44, 28 }, gold_max = { 46, 28 }, gold_duchess = { 48, 30 },
	gold_mortimer = { 42, 28 }, gold_butler = { 38, 26 },
}
RegionLots.SIZE = SIZE

local lots: { [string]: Pose } = {}

local function lot(id: string, city: string, mx: number, my: number)
	local width, depth = SIZE[id][1], SIZE[id][2]
	local boxes = { box(-width / 2 - 5, width / 2 + 18, 0, 14 + depth + 6) }
	if id == "victor" then
		table.insert(boxes, box(-35, 35, 14 + depth, 14 + depth + 50)) -- the show cars
	end
	lots[id] = place({ name = id, mx = mx, my = my, city = city, boxes = boxes, off = 16, anyRoad = false, home = true })
end

-- Rustwood: the intro houses around the spawn.
lot("rosa", "rustwood", 700, 2880)
lot("dave", "rustwood", 700, 2960)
lot("tanya", "rustwood", 620, 2875)
lot("door1", "rustwood", 850, 2945)
lot("door2", "rustwood", 800, 2990)
lot("door3", "rustwood", 850, 2860)
lot("lucky", "rustwood", 550, 2860)
lot("victor", "rustwood", 440, 2840)
-- Maple Heights: along the street over the hill.
lot("maple_linda", "maple", 650, 735)
lot("maple_bob", "maple", 850, 725)
lot("maple_gus", "maple", 660, 810)
lot("maple_hector", "maple", 860, 810)
lot("maple_bea", "maple", 940, 750)
lot("maple_karl", "maple", 560, 750)
-- Neon Bay: low houses in the north-east blocks, the towers stand south of them.
lot("neon_dj", "neon", 2750, 2700)
lot("neon_coral", "neon", 2900, 2690)
lot("neon_marco", "neon", 2750, 2790)
lot("neon_vera", "neon", 2900, 2780)
lot("neon_ray", "neon", 3080, 2760)
lot("neon_mime", "neon", 3080, 2670)
-- Goldcrest: the flat east side.
lot("gold_baron", "goldcrest", 2990, 820)
lot("gold_ophelia", "goldcrest", 3080, 910)
lot("gold_max", "goldcrest", 2960, 930)
lot("gold_duchess", "goldcrest", 3180, 830)
lot("gold_mortimer", "goldcrest", 3200, 940)
lot("gold_butler", "goldcrest", 3190, 1140)

----------------------------------------------------------------------- yards, vans, givers, spawns

local VAN = box(-9, 9, -9, 5)
local SPOT = box(-4, 4, -4, 4)

local vans: { [string]: Pose } = {}
local givers: { [string]: { [string]: Pose } } = {}
local spawns: { [string]: Pose } = {}
local yards: { Pose } = {}

local function spawn(city: string, mx: number, my: number)
	spawns[city] = place({ name = city .. " spawn", mx = mx, my = my, city = city, boxes = { box(-4, 4, -3, 3) }, out = 9, anyRoad = false })
end
spawn("rustwood", 740, 2915)

for i = 1, 4 do
	yards[i] = place({ name = "yard" .. i, mx = 480 - i * 40, my = 2950, city = "rustwood", boxes = { box(-16, 16, 0, 34) }, off = 16, anyRoad = false, home = true })
end

local function van(city: string, mx: number, my: number)
	vans[city] = place({ name = city .. " van", mx = mx, my = my, city = city, boxes = { VAN }, out = 14, anyRoad = false })
end
van("rustwood", 660, 2915)
van("maple", 760, 760)
van("neon", 2830, 2730)
van("goldcrest", 3060, 860)

spawn("maple", 730, 760)
spawn("neon", 2830, 2760)
spawn("goldcrest", 3040, 860)

local function giver(city: string, track: string, mx: number, my: number)
	givers[city] = givers[city] or {}
	givers[city][track] = place({ name = city .. " " .. track, mx = mx, my = my, city = city, boxes = { box(-5, 5, -5, 5) }, out = 11, anyRoad = false })
end
giver("maple", "honest", 800, 770)
giver("maple", "shady", 700, 750)
giver("neon", "honest", 2850, 2740)
giver("neon", "shady", 2790, 2750)
giver("goldcrest", "honest", 3090, 860)
giver("goldcrest", "shady", 3010, 870)

----------------------------------------------------------------------- roadside places

local FOOT: { [string]: Box } = {
	gas = box(-24, 24, 0, 36),
	plot = box(-22, 22, 0, 34),
	wash = box(-20, 20, 0, 32),
}

local roadside: { Place } = {}
RegionLots.roadside = roadside

local function beside(kind: "gas" | "plot" | "wash", name: string, mx: number, my: number)
	local n = 1
	for _, other in roadside do
		n += if other.kind == kind then 1 else 0
	end
	local id = kind .. "_" .. n
	local pose = place({ name = id, mx = mx, my = my, boxes = { FOOT[kind] } })
	table.insert(roadside, { id = id, kind = kind, name = name, pose = pose })
end

beside("gas", "Hub Fuel", 1990, 1770)
beside("gas", "Maple Pumps", 1230, 1370)
beside("gas", "Last Drop East", 3340, 2160)
beside("gas", "River Road Gas", 1390, 2380)
beside("gas", "North Ring Fuel", 1080, 200)
beside("plot", "Millfield Plot", 1420, 1270)
beside("plot", "Roundabout Corner", 2230, 1700)
beside("plot", "Harbour Road Plot", 2360, 2150)
beside("plot", "Westfield Plot", 250, 1750)
beside("plot", "Ringside Acre", 1750, 2330)
beside("plot", "Goldcrest Gate", 3290, 1650)
beside("wash", "Splash Palace (closed)", 1700, 1480)
beside("wash", "Old Suds Station", 1530, 2210)
beside("wash", "The Rusty Brush", 2620, 2300)
beside("wash", "Bubble Barn", 230, 2250)

----------------------------------------------------------------------- side quest spots

local quests: { [string]: Pose } = {}
RegionLots.quests = quests

local function quest(id: string, mx: number, my: number)
	quests[id] = place({ name = id, mx = mx, my = my, boxes = { SPOT }, out = 9 })
end

quest("lost_sock", 520, 2930)
quest("pigeon_boss", 900, 3100)
quest("scrap_derby", 420, 3330)
quest("gnome_escape", 330, 600)
quest("bake_off", 1100, 1020)
quest("duck_parade", 720, 1220)
quest("tractor_trouble", 1600, 1800)
quest("glow_thief", 2500, 3400)
quest("surf_van", 2900, 3710)
quest("ice_cream_chase", 3150, 2870)
quest("ufo_field", 1500, 190)
quest("golden_poodle", 2550, 780)
quest("duchess_hat", 3200, 1210)
quest("midnight_gala", 2500, 1500)

----------------------------------------------------------------------- questions

function RegionLots.lot(id: string): Pose
	return lots[id]
end

function RegionLots.yard(i: number): Pose
	return yards[i]
end

function RegionLots.van(city: string): Pose
	return vans[city]
end

function RegionLots.giver(city: string, track: "honest" | "shady"): Pose?
	local pair = givers[city]
	return if pair then pair[track] else nil
end

function RegionLots.spawn(city: string): Pose
	return spawns[city]
end

-- True if a building of this radius may stand here: off roads and water and every reserved area.
function RegionLots.keepClear(x: number, z: number, radius: number): boolean
	local r: Shapes.Rect = { x = x, z = z, ux = 1, uz = 0, hw = radius, hd = radius }
	return Shapes.offRoad(r, 1) and Shapes.dry(r, 4) and not Shapes.hits(index, r)
end

return RegionLots
