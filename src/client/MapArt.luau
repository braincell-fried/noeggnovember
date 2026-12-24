--!strict
-- The drawing on the Map tab (see MenuMap): land, water, roads, places and the small marks,
-- made of frames from the shared region data. North (world -Z) is up. Everything is placed
-- by share of the whole region, so zooming only has to resize the sheet it is drawn on.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")

local MapArt = {}

-- What lies on top of what.
MapArt.Z = {
	city = 1, green = 2, sand = 3, water = 4, street = 5, main = 6, ring = 7, name = 8,
	place = 9, quest = 10, closed = 11, open = 12, goal = 13, mate = 14, you = 15, pin = 16,
}
local Z = MapArt.Z

local ROAD_PIECES = 140 -- the roads are straightened until this many strips are enough
local MATES = 7

local WHITE = Color3.fromRGB(255, 255, 255)
local DARK = Color3.fromRGB(20, 20, 26)
local SEA = Color3.fromRGB(72, 160, 214)
local SAND = Color3.fromRGB(236, 218, 160)
local GREEN = Color3.fromRGB(88, 148, 80)
local GOLD = Color3.fromRGB(255, 214, 90)

local CITY_LAND: { [string]: Color3 } = {
	rustwood = Color3.fromRGB(150, 140, 108),
	maple = Color3.fromRGB(156, 196, 120),
	neon = Color3.fromRGB(176, 164, 190),
	goldcrest = Color3.fromRGB(202, 192, 148),
}

export type Place = {
	key: string,
	mark: GuiObject,
	x: number,
	y: number,
	z: number,
	name: string,
	words: string,
}

export type World = {
	width: number,
	height: number,
	minX: number,
	minZ: number,
	at: (x: number, z: number) -> UDim2,
	lot: (id: string) -> Vector3, -- a client's house
	quest: (id: string) -> Vector3,
	spawn: (city: string) -> Vector3,
	giver: (city: string, track: string) -> Vector3?,
	city: (id: string) -> { x: number, z: number },
	cityAt: (x: number, z: number) -> string?,
	places: { Place }, -- roadside places, vans and landmarks
	extras: { GuiObject }, -- other marks that change size with the zoom
	mates: { TextLabel },
	you: Frame,
	arrow: TextLabel,
	goal: TextLabel,
	pin: Frame,
}

----------------------------------------------------------------------- marks

local function corner(target: GuiObject, share: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(share, 0)
	c.Parent = target
end

local function block(parent: Instance, name: string, color: Color3, z: number): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.ZIndex = z
	f.Parent = parent
	return f
end

-- Marks keep their size in pixels; "Full" is the size zoomed in, "From" the first zoom that shows them.
local function sized(mark: GuiObject, size: number, from: number?)
	mark.AnchorPoint = Vector2.new(0.5, 0.5)
	mark.Size = UDim2.fromOffset(size, size)
	mark:SetAttribute("Full", size)
	if from then
		mark:SetAttribute("From", from)
	end
end

function MapArt.fit(mark: GuiObject, zoom: number)
	-- City names shrink in the overview, where the whole region has to fit under them.
	if mark:IsA("TextLabel") and string.sub(mark.Name, 1, 5) == "Name_" then
		mark.Size = if zoom == 1 then UDim2.fromOffset(84, 15) else UDim2.fromOffset(104, 18)
		mark.TextSize = if zoom == 1 then 10 else 12
		return
	end
	local full = mark:GetAttribute("Full")
	if type(full) == "number" then
		local size = if zoom == 1 then math.floor(full * 0.65) else full
		mark.Size = UDim2.fromOffset(size, size)
		if mark:IsA("TextLabel") then
			mark.TextSize = math.max(8, math.floor(size * 0.75))
		end
	end
	local from = mark:GetAttribute("From")
	if type(from) == "number" then
		mark.Visible = zoom >= from
	end
end

-- A round dot.
function MapArt.dot(parent: Instance, name: string, at: UDim2, size: number, color: Color3, z: number): Frame
	local f = block(parent, name, color, z)
	f.Position = at
	sized(f, size)
	corner(f, 0.5)
	return f
end

-- A small tag with a letter on it.
function MapArt.sign(parent: Instance, name: string, at: UDim2, text: string, color: Color3, ink: Color3, z: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundColor3 = color
	label.BorderSizePixel = 0
	label.Position = at
	label.Font = Enum.Font.GothamBlack
	label.TextColor3 = ink
	label.TextSize = 12
	label.Text = text
	label.ZIndex = z
	sized(label, 16)
	corner(label, 0.3)
	label.Parent = parent
	return label
end

----------------------------------------------------------------------- shapes

type Point = { x: number, z: number }

-- Fewer points for the same line: keeps only those further than `slack` from the straight way.
local function straighten(line: { Point }, slack: number): { Point }
	local keep: { boolean } = {}
	local function split(a: number, b: number)
		local p, q = line[a], line[b]
		local dx, dz = q.x - p.x, q.z - p.z
		local len2 = dx * dx + dz * dz
		local worst, at = slack, 0
		for i = a + 1, b - 1 do
			local t = if len2 > 0 then math.clamp(((line[i].x - p.x) * dx + (line[i].z - p.z) * dz) / len2, 0, 1) else 0
			local ex, ez = line[i].x - p.x - dx * t, line[i].z - p.z - dz * t
			local far = math.sqrt(ex * ex + ez * ez)
			if far > worst then
				worst, at = far, i
			end
		end
		if at > 0 then
			keep[at] = true
			split(a, at)
			split(at, b)
		end
	end
	-- A closed line starts where it ends, so cut it in half first.
	local half = math.ceil(#line / 2)
	keep[1], keep[half], keep[#line] = true, true, true
	split(1, half)
	split(half, #line)
	local out: { Point } = {}
	for i, p in line do
		if keep[i] then
			table.insert(out, p)
		end
	end
	return out
end

function MapArt.draw(content: Frame): World
	local Cities = require(Shared:WaitForChild("Cities"))
	local CityPlan = require(Shared:WaitForChild("CityPlan"))
	local Region = require(Shared:WaitForChild("Region"))
	local RegionLots = require(Shared:WaitForChild("RegionLots"))
	local Clients = require(Shared:WaitForChild("Clients"))

	local bounds: { minX: number, maxX: number, minZ: number, maxZ: number } = Region.bounds
	local width, height = bounds.maxX - bounds.minX, bounds.maxZ - bounds.minZ
	local function at(x: number, z: number): UDim2
		return UDim2.fromScale((x - bounds.minX) / width, (z - bounds.minZ) / height)
	end
	local function span(w: number, h: number): UDim2
		return UDim2.fromScale(w / width, h / height)
	end

	-- A frame covering a world rectangle.
	local function cover(name: string, x0: number, z0: number, x1: number, z1: number, color: Color3, z: number): Frame
		local f = block(content, name, color, z)
		f.Position = at(x0, z0)
		f.Size = span(x1 - x0, z1 - z0)
		return f
	end

	local function box(points: { Point }): (number, number, number, number)
		local xs: { number }, zs: { number } = {}, {}
		for i, p in points do
			xs[i], zs[i] = p.x, p.z
		end
		table.sort(xs)
		table.sort(zs)
		return xs[1], zs[1], xs[#xs], zs[#zs]
	end

	-- A straight strip from a to b, a little long so that bends have no gaps.
	local function strip(name: string, a: Point, b: Point, thick: number, color: Color3, z: number)
		local dx, dz = b.x - a.x, b.z - a.z
		local f = block(content, name, color, z)
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = at((a.x + b.x) / 2, (a.z + b.z) / 2)
		-- Width and height are shares of different sides; both come out in the same pixels per stud.
		f.Size = UDim2.new((math.sqrt(dx * dx + dz * dz) + thick * 0.5) / width, 0, thick / height, 0)
		f.Rotation = math.deg(math.atan2(dz, dx))
	end

	-- Fills a many-cornered shape with flat bands (frames cannot be any other shape).
	local function fill(name: string, shape: { Point }, bands: number, color: Color3, z: number)
		local _, top, _, bottom = box(shape)
		local z0: number, z1: number = math.max(top, bounds.minZ), math.min(bottom, bounds.maxZ)
		local step = (z1 - z0) / bands
		for i = 0, bands - 1 do
			local middle = z0 + step * (i + 0.5)
			local hits: { number } = {}
			local j = #shape
			for k = 1, #shape do
				local a, b = shape[k], shape[j]
				if (a.z > middle) ~= (b.z > middle) then
					table.insert(hits, (b.x - a.x) * (middle - a.z) / (b.z - a.z) + a.x)
				end
				j = k
			end
			table.sort(hits)
			for k = 1, #hits - 1, 2 do
				local x0, x1 = math.max(hits[k], bounds.minX), math.min(hits[k + 1], bounds.maxX)
				if x1 > x0 then
					cover(name, x0, z0 + step * i, x1, z0 + step * (i + 1) + 8, color, z)
				end
			end
		end
	end

	for _, city in Cities.list do
		local x0, z0, x1, z1 = box((Region.cities :: any)[city.id].border)
		corner(cover("Land_" .. city.id, x0, z0, x1, z1, CITY_LAND[city.id], Z.city), 0.42)
	end
	fill("Beach", Region.beach, 16, SAND, Z.sand)
	fill("Sea", Region.water.sea, 20, SEA, Z.water)
	local lx0, lz0, lx1, lz1 = box(Region.water.lake)
	corner(cover("Lake", lx0, lz0, lx1, lz1, SEA, Z.water), 0.5)
	local river = straighten(Region.water.river, 16)
	for i = 2, #river do
		strip("River", river[i - 1], river[i], Region.water.riverHalf * 2, SEA, Z.water)
	end

	-- Roads, straightened more and more until they fit the budget of pieces.
	local lines: { { Point } } = {}
	local slack = 8
	repeat
		slack += 3
		local pieces = 0
		for index, road in Region.roads do
			lines[index] = if road.id == "roundabout" then {} else straighten(road.points, slack)
			pieces += math.max(0, #lines[index] - 1)
		end
	until pieces <= ROAD_PIECES or slack > 80
	local LOOK: { [string]: { any } } = {
		ring = { 62, Color3.fromRGB(70, 118, 200), Z.ring },
		main = { 48, Color3.fromRGB(200, 82, 68), Z.main },
		street = { 30, Color3.fromRGB(92, 92, 104), Z.street },
	}
	for index, road in Region.roads do
		local look = LOOK[road.kind]
		for i = 2, #lines[index] do
			strip(road.kind, lines[index][i - 1], lines[index][i], look[1], look[2], look[3])
		end
	end
	local hub = Region.hub
	corner(cover("Roundabout", hub.x - 70, hub.z - 70, hub.x + 70, hub.z + 70, LOOK.main[2], Z.ring), 0.5)

	local places: { Place } = {}
	local extras: { GuiObject } = {}
	local function addPlace(key: string, mark: GuiObject, x: number, y: number, z: number, name: string, words: string)
		table.insert(places, { key = key, mark = mark, x = x, y = y, z = z, name = name, words = words })
	end

	-- Landmarks: parks as green patches, malls with an M, the rest as small white squares.
	local NAMES: { [string]: string } = {
		neon_pier = "Neon Bay Pier", neon_marina = "Marina", neon_wheel = "Big Wheel", neon_mall = "Neon Mall",
		maple_mall = "Maple Mall", goldcrest_mall = "Goldcrest Galleria", goldcrest_square = "Old Square",
		goldcrest_hall = "City Hall", neon_park = "Neon Park", rustwood_park = "Rustwood Park",
		maple_park = "Maple Park", goldcrest_park = "Goldcrest Gardens", rustwood_factory = "Old Factory",
		rustwood_market = "Rustwood Market", maple_school = "Maple School", rail_yard = "Rail Yard",
	}
	for _, mark in CityPlan.landmarks do
		local name = NAMES[mark.id]
		if not name then
			continue -- road pieces, such as the raised highway
		end
		local p = mark.pose
		local key = "land_" .. mark.id
		if mark.kind == "park" then
			local half = math.max(mark.w, mark.d) * 0.65
			corner(cover("Green", p.x - half, p.z - half, p.x + half, p.z + half, GREEN, Z.green), 0.5)
		end
		local sign: GuiObject
		if mark.kind == "mall" then
			sign = MapArt.sign(content, key, at(p.x, p.z), "M", Color3.fromRGB(226, 88, 170), WHITE, Z.place)
		else
			sign = block(content, key, if mark.kind == "park" then Color3.fromRGB(180, 236, 150) else WHITE, Z.place)
			sign.Position = at(p.x, p.z)
			sized(sign, 8, 2)
		end
		addPlace(key, sign, p.x, p.y, p.z, name, if mark.kind == "mall" then "Shops. Come and have a look." else "A place to see.")
	end

	local ROADSIDE: { [string]: { any } } = {
		gas = { "G", Color3.fromRGB(240, 130, 36), "Fuel: coming soon." },
		plot = { "P", Color3.fromRGB(48, 150, 76), "For sale: coming soon." },
		wash = { "W", Color3.fromRGB(44, 130, 224), "For sale: coming soon." },
	}
	for _, spot in RegionLots.roadside do
		local look, p = ROADSIDE[spot.kind], spot.pose
		local sign = MapArt.sign(content, spot.id, at(p.x, p.z), look[1], look[2], WHITE, Z.place)
		addPlace(spot.id, sign, p.x, p.y, p.z, spot.name, look[3])
	end
	for _, city in Cities.list do
		local p = RegionLots.van(city.id)
		local sign = MapArt.sign(content, "van_" .. city.id, at(p.x, p.z), "V", WHITE, DARK, Z.place)
		addPlace("van_" .. city.id, sign, p.x, p.y, p.z, "Van stop, " .. city.name, "Drive to another city from here.")
	end

	-- City names along the top of each city, clear of the houses.
	for _, city in Cities.list do
		local x0, z0, x1, _ = box((Region.cities :: any)[city.id].border)
		local label = Instance.new("TextLabel")
		label.Name = "Name_" .. city.id
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		-- Neon Bay's goes further in, clear of the car wash on the road just inside its top.
		label.Position = at((x0 + x1) / 2, z0 + (if city.id == "neon" then 800 else 90))
		label.Size = UDim2.fromOffset(104, 18)
		label.BackgroundColor3 = DARK
		label.BackgroundTransparency = 0.2
		label.BorderSizePixel = 0
		label.Font = Enum.Font.GothamBold
		label.TextSize = 12
		label.TextColor3 = WHITE
		label.Text = city.name
		label.ZIndex = Z.name
		corner(label, 0.3)
		label.Parent = content
		table.insert(extras, label)
	end

	local goal = MapArt.sign(content, "goal", UDim2.new(), "★", GOLD, DARK, Z.goal)
	sized(goal, 20)
	table.insert(extras, goal)

	local mates: { TextLabel } = {}
	for index = 1, MATES do
		local mate = MapArt.sign(content, "mate_" .. index, UDim2.new(), "", Color3.fromRGB(40, 120, 255), WHITE, Z.mate)
		mate.Visible = false
		mates[index] = mate
		table.insert(extras, mate)
	end

	local you = MapArt.dot(content, "you", UDim2.new(), 20, WHITE, Z.you)
	table.insert(extras, you)
	local arrow = Instance.new("TextLabel")
	arrow.Name = "Arrow"
	arrow.BackgroundTransparency = 1
	arrow.Size = UDim2.fromScale(1, 1)
	arrow.Font = Enum.Font.GothamBlack
	arrow.TextSize = 14
	arrow.TextColor3 = Color3.fromRGB(220, 40, 40)
	arrow.Text = "▲"
	arrow.ZIndex = Z.you
	arrow.Parent = you

	-- A yellow ring around the marked spot.
	local pin = block(content, "Pin", WHITE, Z.pin)
	pin.BackgroundTransparency = 1
	sized(pin, 28)
	corner(pin, 0.5)
	local ring = Instance.new("UIStroke")
	ring.Color = Color3.fromRGB(255, 230, 40)
	ring.Thickness = 3
	ring.Parent = pin
	table.insert(extras, pin)

	local function spot(p: { x: number, y: number, z: number }): Vector3
		return Vector3.new(p.x, p.y, p.z)
	end
	local function lot(id: string): Vector3
		local p = RegionLots.lot(id)
		-- The front yard: 12 studs back from the lot's origin, away from the road.
		return Vector3.new(p.x + math.sin(p.yaw) * 12, p.y, p.z + math.cos(p.yaw) * 12)
	end

	return {
		width = width,
		height = height,
		minX = bounds.minX,
		minZ = bounds.minZ,
		at = at,
		lot = lot,
		quest = function(id: string): Vector3
			return spot(RegionLots.quests[id])
		end,
		spawn = function(city: string): Vector3
			return spot(RegionLots.spawn(city))
		end,
		giver = function(city: string, track: string): Vector3?
			-- Rustwood's two givers are Rosa and Lucky, at their houses.
			if city == "rustwood" then
				local id = if track == "craft" then "rosa" else "lucky"
				return if Clients.byId[id] then lot(id) else nil
			end
			local p = RegionLots.giver(city, if track == "craft" then "honest" else "shady")
			return if p then spot(p) else nil
		end,
		city = function(id: string): { x: number, z: number }
			return (Region.cities :: any)[id]
		end,
		cityAt = Region.cityAt,
		places = places,
		extras = extras,
		mates = mates,
		you = you,
		arrow = arrow,
		goal = goal,
		pin = pin,
	}
end

return MapArt
