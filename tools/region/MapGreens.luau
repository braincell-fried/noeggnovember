--!strict
-- The street lamps and the trees of the plan (the second half of MapCity). Numbers only.
-- Trees stand in parks, along pavements and open roads, in gardens, woods and groves.

local Region = require("./Region")
local Countryside = require("./Countryside")
local Ground = require("./RegionGround")
local Shapes = require("./PlanShapes")
local Lots = require("./RegionLots")

type Tree = { x: number, y: number, z: number, scale: number, style: string, seed: number }
type Landmark = { id: string, kind: string, pose: Lots.Pose, w: number, d: number }
type Plan = { trees: { Tree }, lamps: { Lots.Pose }, landmarks: { Landmark } }

local function poseOf(x: number, y: number, z: number, yaw: number): Lots.Pose
	local p: Lots.Pose = { x = x, y = y, z = z, yaw = yaw }
	return p
end

local function footprint(x: number, z: number, yaw: number, w: number, d: number): Shapes.Rect
	return Shapes.area(x, z, yaw, -w / 2, w / 2, -d / 2, d / 2)
end

local function mapPoint(mx: number, my: number): (number, number)
	return mx - 760, my - 2900
end

-- Fills plan.lamps and plan.trees. `solid` holds what is built; `random` is the plan's generator.
return function(plan: Plan, solid: Shapes.Index, random: (number, number) -> number)
	local lamps, trees, landmarks = plan.lamps, plan.trees, plan.landmarks

	----------------------------------------------------------------------- lamps

	do
		local taken: { Lots.Pose } = {}
		for _, road in Region.roads do
			if road.kind == "ring" or road.id == "roundabout" then
				continue
			end
			local step = if road.kind == "street" then 74 else 96
			local side = 1
			for k = 0, math.floor((road.length - 30) / step) do
				local s = 24 + k * step
				local x, z, dx, dz = Region.at(road, s)
				if not Region.cityAt(x, z) then
					continue
				end
				side = -side
				local nx, nz = -dz * side, dx * side
				local lx, lz = x + nx * (road.half + 2), z + nz * (road.half + 2)
				local r: Shapes.Rect = { x = lx, z = lz, ux = 1, uz = 0, hw = 0.6, hd = 0.6 }
				local crowded = false
				for _, other in taken do
					if (other.x - lx) ^ 2 + (other.z - lz) ^ 2 < 26 * 26 then
						crowded = true
						break
					end
				end
				if not crowded and Shapes.offRoad(r, -Region.PAVE) and not Shapes.hits(solid, r) and #lamps < 320 then
					local pose = poseOf(lx, Ground.roadHeight(road, s) + 0.2, lz, math.atan2(nx, nz))
					table.insert(lamps, pose)
					table.insert(taken, pose)
				end
			end
		end
	end

	----------------------------------------------------------------------- trees

	local planted: { [number]: { Tree } } = {}

	local function plant(x: number, z: number, style: string, scale: number, apart: number): boolean
		for _, lamp in lamps do
			if (lamp.x - x) ^ 2 + (lamp.z - z) ^ 2 < 25 then
				return false
			end
		end
		local cx, cz = math.floor(x / 24), math.floor(z / 24)
		for i = cx - 1, cx + 1 do
			for j = cz - 1, cz + 1 do
				for _, t in planted[i * 4096 + j] or {} do
					if (t.x - x) ^ 2 + (t.z - z) ^ 2 < apart * apart then
						return false
					end
				end
			end
		end
		local r: Shapes.Rect = { x = x, z = z, ux = 1, uz = 0, hw = 2.5, hd = 2.5 }
		local b = Region.bounds
		if x < b.minX + 12 or x > b.maxX - 12 or z < b.minZ + 12 or z > b.maxZ - 12 then
			return false
		end
		if not Shapes.offRoad(r, 0.5) or Shapes.hits(solid, r) or not Shapes.dry(r, 8) then
			return false
		end
		local tree: Tree = { x = x, y = Ground.height(x, z), z = z, scale = scale, style = style, seed = math.floor(random(1, 100000)) }
		table.insert(trees, tree)
		local key = cx * 4096 + cz
		local list = planted[key]
		if not list then
			list = {}
			planted[key] = list
		end
		table.insert(list :: { Tree }, tree)
		return true
	end

	local STYLES: { [string]: { string } } = {
		rustwood = { "dry", "dry", "pine", "round" },
		maple = { "round", "round", "blossom", "pine" },
		neon = { "palm" },
		goldcrest = { "topiary", "round", "topiary" },
	}

	local function pick(city: string): string
		local list = STYLES[city]
		return list[math.floor(random(1, #list + 0.999))]
	end

	-- Tries random spots until `want` more trees stand.
	local function scatter(want: number, apart: number, spot: () -> (number, number, string?))
		local got = 0
		for _ = 1, want * 30 do
			if got >= want then
				break
			end
			local x, z, style = spot()
			if style and plant(x, z, style, random(0.8, 1.35), apart) then
				got += 1
			end
		end
	end

	-- parks
	for _, l in landmarks do
		if l.kind == "park" then
			local r = footprint(l.pose.x, l.pose.z, l.pose.yaw, l.w, l.d)
			local city = Region.cityAt(l.pose.x, l.pose.z) or "maple"
			scatter(math.floor(l.w * l.d / 700), 11, function()
				local x, z = Shapes.point(r, random(-r.hw, r.hw), random(-r.hd, r.hd))
				return x, z, pick(city)
			end)
		end
	end

	-- along the pavements
	for _, road in Region.roads do
		if road.kind == "ring" or road.id == "roundabout" then
			continue
		end
		for k = 0, math.floor(road.length / 34) do
			local s = 10 + k * 34
			local x, z, dx, dz = Region.at(road, math.min(s, road.length))
			local city = Region.cityAt(x, z)
			if city then
				local side = if k % 2 == 0 then 1 else -1
				local off = road.half + Region.PAVE + 3
				plant(x - dz * side * off, z + dx * side * off, if city == "neon" then "palm" else pick(city), random(0.75, 1), 9)
			end
		end
	end

	-- gardens and back lots of each city
	for _, city in { { "rustwood", 130 }, { "maple", 190 }, { "neon", 90 }, { "goldcrest", 140 } } do
		local id, want = city[1] :: string, city[2] :: number
		local c = (Region.cities :: any)[id]
		scatter(want, 10, function()
			local x, z = c.x + random(-640, 640), c.z + random(-620, 620)
			local road = Region.nearestRoad(x, z, 130)
			return x, z, if road and Region.cityAt(x, z) == id then pick(id) else nil
		end)
	end

	-- rows of trees along the open roads, so the drive between cities has something to see
	for _, road in Region.roads do
		if road.kind == "street" and road.city then
			continue
		end
		for k = 0, math.floor(road.length / 46) do
			local x, z, dx, dz = Region.at(road, 20 + k * 46)
			if not Region.cityAt(x, z) and #trees < 930 then
				local side = if k % 2 == 0 then 1 else -1
				local off = road.half + Region.PAVE + random(6, 12)
				-- poplars in long runs, round trees in between
				plant(x - dz * side * off, z + dx * side * off, if k % 14 < 8 then "pine" else "round", random(0.9, 1.3), 9)
			end
		end
	end

	-- the woods on the big hill, and groves and lone trees between the cities
	do
		local wx, wz = mapPoint(1750, 560)
		scatter(130, 10, function()
			local a, d = random(0, 2 * math.pi), math.sqrt(random(0, 1)) * 280
			return wx + d * math.cos(a), wz + d * math.sin(a), if random(0, 1) < 0.7 then "pine" else "round"
		end)
		local b = Region.bounds
		local gx, gz, left = 0, 0, 0
		scatter(math.max(90, 1100 - #trees), 12, function()
			if left <= 0 then
				gx, gz, left = random(b.minX, b.maxX), random(b.minZ, b.maxZ), math.floor(random(2, 9))
			end
			left -= 1
			local x, z = gx + random(-34, 34), gz + random(-34, 34)
			return x, z, if Region.cityAt(x, z) then nil elseif random(0, 1) < 0.45 then "pine" else "round"
		end)
	end

	-- thickets: each grove of the countryside gets a few, with firs between them
	for _, plot in Countryside.all() do
		if plot.kind == "grove" then
			local got = 0
			for _ = 1, 24 do
				local x, z = plot.x + random(-52, 52), plot.z + random(-40, 40)
				if got < 3 and plant(x, z, "thicket", random(0.85, 1.25), 22) then
					got += 1
				elseif got >= 3 and got < 5 and plant(x, z, "pine", random(1, 1.5), 15) then
					got += 1
				end
			end
		end
	end
end
