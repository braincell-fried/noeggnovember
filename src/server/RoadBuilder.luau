--!strict
-- Lays the region's roads as parts along Region.roads: asphalt, raised pavements in the cities,
-- dashed middle lines, bridges with parapets and piers, and the street lamps of CityPlan.
-- Heights come from RegionGround (road surface = roadHeight, pavement 0.2 higher).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Region = require(Shared.Region)
local RegionGround = require(Shared.RegionGround)
local Pace = require(script.Parent.Pace)

local LONGEST = 60 -- studs of road in one part, where it is level and straight
local LONGEST_HILL = 28
local BEND = 0.5 -- how far a part's middle may be from the curve
local DIP = 0.1 -- the same, up and down
local THICK, DECK = 1.2, 2.2 -- road parts, and on bridges
local CURB = 0.2 -- pavement above the road
local SPARE = BEND -- extra asphalt each side, as the straight parts cut the curve
local LAYER = 0.016 -- height step between roads that cross, so their tops never flicker
local STEP = 0.005 -- the same between parts of one road that overlap in a bend
local DASH = 8
local PIER_EVERY = 28
local GROUP = 128 -- studs per Model, for streaming
local NEAR = 330 -- laid before build() returns
local BOOT_SLICE = 0.03 -- seconds of work per frame before the game starts
local SLICE = 0.002 -- and after that (the ground takes 5 ms of each frame at the same time)
local CELL = 64

local rgb = Color3.fromRGB
local Material = Enum.Material

local ASPHALT = rgb(96, 96, 106)
local LINE = rgb(240, 236, 220)
local LINE_GOLD = rgb(245, 200, 80)
local STONE = rgb(182, 170, 150)
local CAP = rgb(214, 204, 184)
local POLE = rgb(62, 62, 74)

type Style = { color: Color3, material: Enum.Material, lamp: Color3 }
local STYLES: { [string]: Style } = {
	rustwood = { color = rgb(164, 154, 138), material = Material.Concrete, lamp = rgb(255, 190, 110) },
	maple = { color = rgb(212, 202, 182), material = Material.Pavement, lamp = rgb(255, 224, 160) },
	neon = { color = rgb(150, 144, 170), material = Material.Pavement, lamp = rgb(120, 235, 255) },
	goldcrest = { color = rgb(234, 224, 198), material = Material.Limestone, lamp = rgb(255, 214, 130) },
}
local COUNTRY: Style = { color = rgb(180, 174, 160), material = Material.Concrete, lamp = rgb(255, 224, 160) }

local RoadBuilder = {}

----------------------------------------------------------------------- which road is where

type Segment = { road: Region.Road, s: number, ax: number, az: number, dx: number, dz: number, len: number }
local segments: { [number]: { Segment } } = {}

local function indexRoads()
	for _, road in Region.roads do
		local sums = Region.distances(road)
		local reach = road.half + 8
		for i = 1, #road.points - 1 do
			local a, b = road.points[i], road.points[i + 1]
			local dx, dz = b.x - a.x, b.z - a.z
			local segment = { road = road, s = sums[i], ax = a.x, az = a.z, dx = dx, dz = dz, len = math.max(sums[i + 1] - sums[i], 1e-6) }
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

local function closed(road: Region.Road): boolean
	local a, b = road.points[1], road.points[#road.points]
	return a.x == b.x and a.z == b.z
end

-- Is this point on the asphalt of another road (or of a far-off stretch of the same one)?
local function onOtherRoad(x: number, z: number, own: Region.Road, s: number, spare: number): boolean
	local list = segments[math.floor(x / CELL) * 4096 + math.floor(z / CELL)]
	if not list then
		return false
	end
	for _, seg in list do
		if seg.road == own then
			local gap = math.abs(seg.s - s)
			if closed(own) then
				gap = math.min(gap, own.length - gap)
			end
			if gap < 80 then
				continue
			end
		end
		local t = math.clamp(((x - seg.ax) * seg.dx + (z - seg.az) * seg.dz) / (seg.len * seg.len), 0, 1)
		local ex, ez = x - seg.ax - seg.dx * t, z - seg.az - seg.dz * t
		local reach = seg.road.half + spare
		if ex * ex + ez * ez < reach * reach then
			return true
		end
	end
	return false
end

-- A number per road, different from every road it touches.
local function layers(breathe: () -> ()): { [Region.Road]: number }
	local order: { Region.Road } = table.clone(Region.roads)
	local rank: { [string]: number } = { street = 1, main = 2, ring = 3 }
	table.sort(order, function(a: Region.Road, b: Region.Road): boolean
		if rank[a.kind] ~= rank[b.kind] then
			return rank[a.kind] < rank[b.kind]
		end
		return a.id < b.id
	end)
	local touching: { [Region.Road]: { [Region.Road]: boolean } } = {}
	for _, road in order do
		touching[road] = {}
	end
	for _, road in order do
		breathe()
		for _, p in road.points do
			local list = segments[math.floor(p.x / CELL) * 4096 + math.floor(p.z / CELL)]
			for _, seg in list or {} do
				if seg.road ~= road then
					local t = math.clamp(((p.x - seg.ax) * seg.dx + (p.z - seg.az) * seg.dz) / (seg.len * seg.len), 0, 1)
					local ex, ez = p.x - seg.ax - seg.dx * t, p.z - seg.az - seg.dz * t
					local reach = road.half + seg.road.half + 2 * Region.PAVE
					if ex * ex + ez * ez < reach * reach then
						touching[road][seg.road] = true
						touching[seg.road][road] = true
					end
				end
			end
		end
	end
	local layer: { [Region.Road]: number } = {}
	for _, road in order do
		local used: { [number]: boolean } = {}
		for other in touching[road] do
			if layer[other] then
				used[layer[other]] = true
			end
		end
		local n = 0
		while used[n] do
			n += 1
		end
		layer[road] = n
	end
	return layer
end

----------------------------------------------------------------------- cutting a road into straight pieces

type Piece = {
	road: Region.Road,
	s0: number, s1: number,
	from: Vector3, to: Vector3,
	walk: boolean, bridge: boolean,
	lift: number,
	turn0: number, turn1: number, -- signed bend at each end, positive to the right
	rivals: { Segment }?, -- other roads that may cross its edges (see rivalsOf)
}

local function onBridge(road: Region.Road, s: number): boolean
	for _, span in Region.bridges do
		if span.road == road.id and s >= span.from and s <= span.to then
			return true
		end
	end
	return false
end

local function cut(road: Region.Road, layer: number): { Piece }
	-- stations every 5 studs: the road's points and the middles between them
	local sums = Region.distances(road)
	local s: { number }, at: { Vector3 }, walk: { boolean }, bridge: { boolean } = {}, {}, {}, {}
	local function station(distance: number)
		local x, z = Region.at(road, math.min(distance, road.length - 1e-6))
		table.insert(s, distance)
		table.insert(at, Vector3.new(x, RegionGround.roadHeight(road, math.min(distance, road.length - 1e-6)), z))
	end
	station(0)
	for i = 1, #road.points - 1 do
		local a, b = road.points[i], road.points[i + 1]
		-- the same rule as RegionGround.standing, one road segment at a time
		local deck = onBridge(road, (sums[i] + sums[i + 1]) / 2)
		local paved = road.kind == "street" or deck or Region.cityAt((a.x + b.x) / 2, (a.z + b.z) / 2) ~= nil
		for _, distance in { (sums[i] + sums[i + 1]) / 2, sums[i + 1] } do
			station(distance)
			walk[#s - 1], bridge[#s - 1] = paved, deck -- flags of the stretch ending here
		end
	end

	-- is the straight line from station a to station b close enough to the curve?
	local function straight(a: number, b: number): boolean
		local from, to = at[a], at[b]
		if s[b] - s[a] > (if math.abs(to.Y - from.Y) < 0.1 then LONGEST else LONGEST_HILL) then
			return false
		end
		local dx, dz = to.X - from.X, to.Z - from.Z
		local len2 = dx * dx + dz * dz
		for i = a + 1, b - 1 do
			local p = at[i]
			local t = ((p.X - from.X) * dx + (p.Z - from.Z) * dz) / len2
			local side = math.abs((p.X - from.X) * dz - (p.Z - from.Z) * dx) / math.sqrt(len2)
			if side > BEND or math.abs(from.Y + (to.Y - from.Y) * t - p.Y) > DIP then
				return false
			end
		end
		return true
	end

	local pieces: { Piece } = {}
	local a = 1
	while a < #s do
		local b = a + 1
		while b < #s and walk[b] == walk[a] and bridge[b] == bridge[a] and straight(a, b + 1) do
			b += 1
		end
		table.insert(pieces, {
			road = road, s0 = s[a], s1 = s[b], from = at[a], to = at[b],
			walk = walk[a], bridge = bridge[a], lift = layer * LAYER, turn0 = 0, turn1 = 0,
		})
		a = b
	end

	local count = #pieces
	for i, piece in pieces do
		-- three levels in turn: in tight bends a part can also reach the one after next
		local level = (i - 1) % 3
		if i == count and level == 0 and closed(road) then
			level = 1 -- so the last does not match the first
		end
		piece.lift += level * STEP
		local nextPiece = pieces[i + 1] or (if closed(road) then pieces[1] else nil)
		if nextPiece then
			local u, v = piece.to - piece.from, nextPiece.to - nextPiece.from
			local turn = math.atan2(u.X * v.Z - u.Z * v.X, u.X * v.X + u.Z * v.Z)
			piece.turn1, nextPiece.turn0 = turn, turn
		end
	end
	return pieces
end

----------------------------------------------------------------------- parts

local groups: { [number]: Model } = {}
local folder: Folder

local function groupAt(x: number, z: number): Model
	local cx, cz = math.floor(x / GROUP), math.floor(z / GROUP)
	local key = cx * 4096 + cz
	local model = groups[key]
	if not model then
		model = Instance.new("Model")
		model.Name = "R" .. cx .. "_" .. cz
		model.Parent = folder
		groups[key] = model
	end
	return model
end

-- `solid` parts are walked on; the rest are decoration that nothing bumps into.
local function make(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, solid: boolean): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = solid
	part.CanQuery = solid
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = groupAt(cframe.Position.X, cframe.Position.Z)
	return part
end

-- A box along a piece: from t0 to t1 studs from its start, `side` studs right of the road's middle,
-- its top `top` studs above the road surface.
local function strip(piece: Piece, name: string, t0: number, t1: number, side: number, width: number, top: number, thick: number, color: Color3, material: Enum.Material, solid: boolean)
	local along = piece.to - piece.from
	local direction = along.Unit
	local flat = Vector3.new(direction.X, 0, direction.Z).Unit
	local right = Vector3.new(-flat.Z, 0, flat.X)
	local middle = piece.from + direction * ((t0 + t1) / 2) + right * side + Vector3.new(0, top, 0)
	local frame = CFrame.lookAt(middle, middle + direction) * CFrame.new(0, -thick / 2, 0)
	make(name, Vector3.new(width, thick, t1 - t0), frame, color, material, solid)
end

-- How much longer a strip from `inner` to `outer` studs beside the middle must be to close a bend.
local function reachPast(turn: number, side: number, inner: number, outer: number): number
	local t = math.tan(math.abs(turn) / 2)
	if side ~= 0 and (turn > 0) == (side > 0) then
		return -inner * t + 0.05 -- the inside of the bend
	end
	return outer * t + 0.05
end

-- The stretches of other roads close enough to cut into this piece's pavements.
local function rivalsOf(piece: Piece): { Segment }
	local known = piece.rivals
	if known then
		return known
	end
	local out: { Segment } = {}
	local seen: { [Segment]: boolean } = {}
	local own = piece.road
	local x, z = (piece.from.X + piece.to.X) / 2, (piece.from.Z + piece.to.Z) / 2
	local reach = piece.s1 - piece.s0 + own.half + 12 -- generous: from the middle to past any corner
	for cx = math.floor((x - reach) / CELL), math.floor((x + reach) / CELL) do
		for cz = math.floor((z - reach) / CELL), math.floor((z + reach) / CELL) do
			for _, seg in segments[cx * 4096 + cz] or {} do
				if seen[seg] then
					continue
				end
				seen[seg] = true
				if seg.road == own then
					local gap = math.min(math.abs(seg.s - piece.s0), math.abs(seg.s - piece.s1))
					if closed(own) then
						gap = math.min(gap, own.length - gap)
					end
					if gap < 80 then
						continue
					end
				end
				local t = math.clamp(((x - seg.ax) * seg.dx + (z - seg.az) * seg.dz) / (seg.len * seg.len), 0, 1)
				local ex, ez = x - seg.ax - seg.dx * t, z - seg.az - seg.dz * t
				if ex * ex + ez * ez < (reach + seg.road.half) ^ 2 then
					table.insert(out, seg)
				end
			end
		end
	end
	piece.rivals = out
	return out
end

-- A strip beside the road, broken wherever another road's asphalt is in the way.
local function beside(piece: Piece, name: string, side: number, offset: number, width: number, top: number, thick: number, color: Color3, material: Enum.Material)
	local along = piece.to - piece.from
	local length = along.Magnitude
	local direction = along.Unit
	local flat = Vector3.new(direction.X, 0, direction.Z).Unit
	local right = Vector3.new(-flat.Z, 0, flat.X)
	local inner, outer = offset - width / 2, offset + width / 2
	local first = -reachPast(piece.turn0, side, inner, outer)
	local last = length + reachPast(piece.turn1, side, inner, outer)
	local rivals = rivalsOf(piece)
	if #rivals == 0 then
		if last - first >= 1 then
			strip(piece, name, first, last, side * offset, width, top, thick, color, material, true)
		end
		return
	end
	local function free(t: number): boolean
		for _, lateral in { inner + 0.1, offset, outer - 0.1 } do
			local p = piece.from + direction * t + right * (side * lateral)
			for _, seg in rivals do
				local k = math.clamp(((p.X - seg.ax) * seg.dx + (p.Z - seg.az) * seg.dz) / (seg.len * seg.len), 0, 1)
				local ex, ez = p.X - seg.ax - seg.dx * k, p.Z - seg.az - seg.dz * k
				if ex * ex + ez * ez < (seg.road.half - 0.2) ^ 2 then
					return false
				end
			end
		end
		return true
	end
	local steps = math.max(1, math.ceil((last - first) / 0.5))
	local from: number? = nil
	local to = first
	for k = 0, steps do
		local t = first + (last - first) * k / steps
		if free(t) then
			from = from or t
			to = t
		end
		if from and (k == steps or not free(t)) then
			if to - from >= 1 then
				strip(piece, name, from, to, side * offset, width, top, thick, color, material, true)
			end
			from = nil
		end
	end
end

local function layPiece(piece: Piece)
	local road = piece.road
	local length = (piece.to - piece.from).Magnitude
	local thick = if piece.bridge then DECK else THICK
	local e0 = reachPast(piece.turn0, 0, 0, road.half + SPARE)
	local e1 = reachPast(piece.turn1, 0, 0, road.half + SPARE)
	strip(piece, "Street", -e0, length + e1, 0, (road.half + SPARE) * 2, piece.lift, thick, ASPHALT, Material.Asphalt, true)

	local mx, mz = (piece.from.X + piece.to.X) / 2, (piece.from.Z + piece.to.Z) / 2
	local style = STYLES[Region.cityAt(mx, mz) or ""] or COUNTRY

	if piece.walk then
		local pave = Region.PAVE
		for _, side in { -1, 1 } do
			beside(piece, "Pavement", side, road.half + pave / 2, pave, CURB + piece.lift, if piece.bridge then DECK else THICK + CURB, style.color, style.material)
		end
	end
	if piece.bridge then
		for _, side in { -1, 1 } do
			local offset = road.half + Region.PAVE + 0.4
			beside(piece, "Parapet", side, offset, 0.8, 2.3 + piece.lift, 2.6, STONE, Material.Slate)
			beside(piece, "Parapet", side, offset, 1.2, 2.7 + piece.lift, 0.4, CAP, Material.Limestone)
		end
	end

	-- dashes down the middle, closer together on the big roads
	local every = if road.kind == "street" then 44 else 28
	local k = math.ceil((piece.s0 - DASH / 2) / every)
	while k * every + DASH / 2 < piece.s1 do
		local s = k * every + DASH / 2
		local t = (s - piece.s0) / math.max(piece.s1 - piece.s0, 1e-6) * length
		local t0, t1 = math.max(0, t - DASH / 2), math.min(length, t + DASH / 2)
		local p = piece.from:Lerp(piece.to, t / length)
		if t1 - t0 > 3 and not onOtherRoad(p.X, p.Z, road, s, 2) then
			local color = if road.kind == "ring" then LINE_GOLD else LINE
			local width = if road.kind == "street" then 0.5 else 0.8
			strip(piece, "Line", t0, t1, 0, width, piece.lift + 0.05, 0.1, color, Material.SmoothPlastic, false)
		end
		k += 1
	end
end

-- A stone pier under a bridge, down to the river bed.
local function layPier(road: Region.Road, s: number)
	local x, z, dx, dz = Region.at(road, s)
	local under = RegionGround.roadHeight(road, s) - DECK + 0.3
	local bed = RegionGround.height(x, z) - 1.5
	if under - bed < 3 or onOtherRoad(x, z, road, s, road.half + 4) then
		return
	end
	local width = (road.half + Region.PAVE) * 2 - 3
	local middle = Vector3.new(x, (under + bed) / 2, z)
	make("Pier", Vector3.new(width, under - bed, 3.5), CFrame.lookAt(middle, middle + Vector3.new(dx, 0, dz)), STONE, Material.Slate, true)
end

-- Post, arm and glowing bulb. The pose looks along -Z at the road, so the arm reaches that way.
local function layLamp(pose: { x: number, y: number, z: number, yaw: number })
	local base = CFrame.new(pose.x, pose.y, pose.z) * CFrame.Angles(0, pose.yaw, 0)
	local style = STYLES[Region.cityAt(pose.x, pose.z) or ""] or COUNTRY
	make("LampPost", Vector3.new(0.5, 10.4, 0.5), base * CFrame.new(0, 4.8, 0), POLE, Material.Metal, false)
	make("LampArm", Vector3.new(0.4, 0.4, 2.4), base * CFrame.new(0, 10, -1.1), POLE, Material.Metal, false)
	local bulb = make("Bulb", Vector3.new(1.2, 0.6, 1.4), base * CFrame.new(0, 9.6, -2), style.lamp, Material.Neon, false)
	local light = Instance.new("PointLight")
	light.Color = style.lamp
	light.Range = 22
	light.Brightness = 1.2
	light.Shadows = false
	light.Parent = bulb
	CollectionService:AddTag(bulb, "CityGlow")
end

----------------------------------------------------------------------- everything

local started = false

type Job = { rank: number, run: () -> () } -- a piece of work waiting for its turn

-- Builds the roads around `near` before returning, then the rest of Rustwood, then everything
-- else. It waits between frames.
function RoadBuilder.build(parent: Instance, near: Vector3)
	if started then
		return
	end
	started = true

	local CityPlan = require(Shared.CityPlan)
	require(Shared.RegionLots) -- levels the ground under its buildings, which the piers stand on

	folder = Instance.new("Folder")
	folder.Name = "Roads"
	folder.Parent = parent
	indexRoads()
	local breathe = Pace.new(BOOT_SLICE)
	local layer = layers(breathe)

	local first: { () -> () } = {}
	local later: { Job } = {}
	local function job(x: number, z: number, run: () -> ())
		local far = math.sqrt((x - near.X) ^ 2 + (z - near.Z) ^ 2)
		if far < NEAR + LONGEST then
			table.insert(first, run)
		else
			local home = Region.cityAt(x, z) == "rustwood"
			table.insert(later, { rank = if home then far - 10000 else far, run = run })
		end
	end
	for _, road in Region.roads do
		breathe()
		for _, piece in cut(road, layer[road]) do
			job((piece.from.X + piece.to.X) / 2, (piece.from.Z + piece.to.Z) / 2, function()
				layPiece(piece)
			end)
		end
	end
	for _, span in Region.bridges do
		local road = Region.byId[span.road]
		local count = math.floor((span.to - span.from) / PIER_EVERY)
		for k = 1, count do
			local s = span.from + (span.to - span.from) * k / (count + 1)
			local x, z = Region.at(road, s)
			job(x, z, function()
				layPier(road, s)
			end)
		end
	end
	for _, pose in CityPlan.lamps do
		job(pose.x, pose.z, function()
			layLamp(pose)
		end)
	end

	for _, run in first do
		run()
		breathe()
	end
	table.sort(later, function(a: Job, b: Job): boolean
		return a.rank < b.rank
	end)
	task.spawn(function()
		task.wait()
		local pause = Pace.new(SLICE)
		for _, entry in later do
			entry.run()
			pause()
		end
	end)
end

return RoadBuilder
