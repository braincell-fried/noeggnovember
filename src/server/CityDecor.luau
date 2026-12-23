--!strict
-- Makes each city look different: roofs and fronts on the houses, pavements, gardens and a
-- skyline. Looks only: nothing here can be used, and nothing here changes how the game plays.
--
-- Everything is placed in city coordinates (x along the street, z away from it, north is +z)
-- or in a house's own coordinates (-z faces the street, the same as WorldBuilder). Scenery in
-- the yards is only built if it stays out of the "keep clear" boxes: doors, cars, vans, quest
-- givers, farm yards and the street.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CollectionService = game:GetService("CollectionService")

local Cities = require(ReplicatedStorage.Shared.Cities)
local Clients = require(ReplicatedStorage.Shared.Clients)
local Facade = require(ReplicatedStorage.Shared.Facade)
local HouseTrim = require(script.Parent.HouseTrim)

-- These must match WorldBuilder.
local LOT_Z = 16 -- how far a house's own origin is from the middle of the street
local FRONT_Z = 14 -- house z of the outside of the front wall

local rgb = Color3.fromRGB

local WHITE = rgb(245, 243, 236)
local DARK = rgb(45, 45, 52)
local GOLD = rgb(232, 190, 70)
local MARBLE = rgb(236, 232, 224)
local HEDGE = rgb(50, 120, 66)
local PINK = rgb(255, 70, 180)
local CYAN = rgb(60, 230, 255)
local PURPLE = rgb(170, 100, 255)
local WARM = rgb(255, 214, 130) -- a lit window

local SMOOTH = Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon
local BRICK = Enum.Material.Brick
local SHINGLES = Enum.Material.RoofShingles
local TILES = Enum.Material.ClayRoofTiles
local GLASS = Enum.Material.Glass
local FOIL = Enum.Material.Foil
local PAVEMENT = Enum.Material.Pavement
local CONCRETE = Enum.Material.Concrete
local PLANKS = Enum.Material.WoodPlanks
local GRASS = Enum.Material.Grass
local LEAVES = Enum.Material.LeafyGrass

-- A flat rectangle of ground, in city coordinates.
type Rect = { x0: number, x1: number, z0: number, z1: number }

type House = {
	lot: Clients.Lot,
	base: CFrame, -- the house's own origin, on the ground
	half: number, -- half the width
	height: number, -- the walls; the flat roof slab goes from here to height + 1
	depth: number,
	index: number, -- 1, 2, 3... used to vary colours without randomness
}

type Kit = {
	folder: Folder,
	city: Cities.City,
	base: CFrame, -- the city's origin
	houses: { House },
	clear: { Rect }, -- nothing on the ground may be built inside these
}

-- Building blocks --------------------------------------------------------------

local function finish(kit: Kit, part: BasePart, name: string, color: Color3, material: Enum.Material?)
	part.Name = name
	part.Color = color
	part.Material = material or SMOOTH
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = math.max(part.Size.X, part.Size.Y, part.Size.Z) >= 10
	part.Parent = kit.folder
end

local function piece(kit: Kit, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?): Part
	local part = Instance.new("Part")
	part.Size = size
	part.CFrame = cframe
	finish(kit, part, name, color, material)
	return part
end

-- A box given by its edges, relative to `base`.
local function box(
	kit: Kit,
	base: CFrame,
	name: string,
	x0: number,
	x1: number,
	y0: number,
	y1: number,
	z0: number,
	z1: number,
	color: Color3,
	material: Enum.Material?
): Part
	local size = Vector3.new(x1 - x0, y1 - y0, z1 - z0)
	return piece(kit, name, size, base * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), color, material)
end

-- An upright cylinder standing on height y0.
local function drum(kit: Kit, base: CFrame, name: string, x: number, y0: number, z: number, across: number, tall: number, color: Color3, material: Enum.Material?): Part
	local cframe = base * CFrame.new(x, y0 + tall / 2, z) * CFrame.Angles(0, 0, math.pi / 2)
	local part = piece(kit, name, Vector3.new(tall, across, across), cframe, color, material)
	part.Shape = Enum.PartType.Cylinder
	return part
end

local function ball(kit: Kit, base: CFrame, name: string, x: number, y: number, z: number, across: number, color: Color3, material: Enum.Material?): Part
	local part = piece(kit, name, Vector3.new(across, across, across), base * CFrame.new(x, y, z), color, material)
	part.Shape = Enum.PartType.Ball
	return part
end

-- A wedge whose slope climbs `run` studs towards `yaw` (0 = +z, pi/2 = +x).
local function wedge(kit: Kit, base: CFrame, x: number, y0: number, z: number, width: number, rise: number, run: number, yaw: number, color: Color3, material: Enum.Material?)
	local part = Instance.new("WedgePart")
	part.Size = Vector3.new(width, rise, run)
	part.CFrame = base * CFrame.new(x, y0 + rise / 2, z) * CFrame.Angles(0, yaw, 0)
	finish(kit, part, "Roof", color, material)
end

-- A pitched roof with its ridge running along x.
local function ridgeAlong(kit: Kit, base: CFrame, x: number, y0: number, z: number, width: number, depth: number, rise: number, color: Color3, material: Enum.Material?)
	wedge(kit, base, x, y0, z - depth / 4, width, rise, depth / 2, 0, color, material)
	wedge(kit, base, x, y0, z + depth / 4, width, rise, depth / 2, math.pi, color, material)
end

-- A pitched roof with its pointed end facing the street.
local function ridgeFacing(kit: Kit, base: CFrame, x: number, y0: number, z: number, width: number, depth: number, rise: number, color: Color3, material: Enum.Material?)
	wedge(kit, base, x - width / 4, y0, z, depth, rise, width / 2, math.pi / 2, color, material)
	wedge(kit, base, x + width / 4, y0, z, depth, rise, width / 2, -math.pi / 2, color, material)
end

local function solid(part: BasePart)
	part.CanCollide = true
end

-- A made-up shop name on the street side of a board.
local function lettering(part: BasePart, text: string, color: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.GothamBlack
	label.TextColor3 = color
	label.Parent = gui
	gui.Parent = part
end

-- Keeping clear ----------------------------------------------------------------

local function rect(x0: number, x1: number, z0: number, z1: number): Rect
	return { x0 = math.min(x0, x1), x1 = math.max(x0, x1), z0 = math.min(z0, z1), z1 = math.max(z0, z1) }
end

-- A box in house coordinates, turned into city coordinates.
local function houseRect(lot: Clients.Lot, x0: number, x1: number, z0: number, z1: number): Rect
	if lot.side == "north" then
		return rect(lot.x + x0, lot.x + x1, LOT_Z + z0, LOT_Z + z1)
	end
	return rect(lot.x - x0, lot.x - x1, -LOT_Z - z0, -LOT_Z - z1)
end

local function fits(kit: Kit, area: Rect): boolean
	for _, other in kit.clear do
		if area.x0 < other.x1 and area.x1 > other.x0 and area.z0 < other.z1 and area.z1 > other.z0 then
			return false
		end
	end
	return true
end

local function fitsAround(kit: Kit, x: number, z: number, rx: number, rz: number): boolean
	return fits(kit, rect(x - rx, x + rx, z - rz, z + rz))
end

local function keepClearList(city: Cities.City, houses: { House }): { Rect }
	local list: { Rect } = { rect(-2000, 2000, -12, 12) }
	for _, house in houses do
		local lot, half = house.lot, house.half
		table.insert(list, houseRect(lot, -half - 0.3, half + 0.3, FRONT_Z, FRONT_Z + house.depth))
		table.insert(list, houseRect(lot, -7, -1, -4, FRONT_Z)) -- the way to the door
		if lot.kind == "client" then
			table.insert(list, houseRect(lot, half - 1.5, half + 17.5, 3, 29)) -- the car
		end
		if lot.id == "victor" then
			local back = FRONT_Z + house.depth
			table.insert(list, houseRect(lot, -34, 34, back + 2, back + 54)) -- show cars
		end
	end
	local van = city.vanSpot
	table.insert(list, rect(van.X - 11, van.X + 11, van.Z - 13, van.Z + 6))
	for _, giver in { city.honest, city.shady } do
		if giver then
			table.insert(list, rect(giver.x - 5, giver.x + 5, giver.z - 5, giver.z + 5))
		end
	end
	if city.id == "rustwood" then
		table.insert(list, rect(-328, -172, 12, 52)) -- the players' garage yards
	end
	for _, prop in city.props do
		local r = (if prop.kind == "tower" then 9 elseif prop.kind == "fountain" then 5 else 3.5) * prop.scale
		table.insert(list, rect(prop.x - r, prop.x + r, prop.z - r, prop.z + r))
	end
	return list
end

-- Things every city shares -----------------------------------------------------

local function pavements(kit: Kit, color: Color3, material: Enum.Material)
	local city = kit.city
	for _, side in { -1, 1 } do
		local z0, z1 = math.min(side * 12.1, side * 15.6), math.max(side * 12.1, side * 15.6)
		solid(box(kit, kit.base, "Pavement", city.streetFrom, city.streetTo, 0, 0.22, z0, z1, color, material))
	end
end

-- Dashes down the middle of the road. They lie flat, so they are not in anybody's way.
local function roadLines(kit: Kit, color: Color3)
	for x = kit.city.streetFrom + 15, kit.city.streetTo - 15, 36 do
		box(kit, kit.base, "RoadLine", x, x + 10, 0.1, 0.16, -0.3, 0.3, color)
	end
end

-- Calls `build` for a spot between each pair of next-door houses, if there is room.
local function borders(kit: Kit, build: (x: number, z0: number, z1: number) -> ())
	for _, side in { "north", "south" } do
		local row: { House } = {}
		for _, house in kit.houses do
			if house.lot.side == side then
				table.insert(row, house)
			end
		end
		table.sort(row, function(a: House, b: House): boolean
			return a.lot.x < b.lot.x
		end)
		for i = 1, #row do
			-- Left of each house, and also right of the last one.
			local spots = { row[i].lot.x - row[i].half - 4.5 }
			if i == #row then
				table.insert(spots, row[i].lot.x + row[i].half + 20)
			end
			for _, x in spots do
				local z0, z1 = 17, 46
				if side == "south" then
					z0, z1 = -46, -17
				end
				if fits(kit, rect(x - 1, x + 1, z0, z1)) then
					build(x, z0, z1)
				end
			end
		end
	end
end

-- A strip in the front garden (house z = 1), in two halves so the path stays open.
local function frontStrips(kit: Kit, house: House, build: (x0: number, x1: number, z: number) -> ())
	local right = if house.lot.kind == "client" then house.half - 2 else house.half
	for _, span in { { -house.half, -8 }, { 0.5, right } } do
		if fits(kit, houseRect(house.lot, span[1], span[2], 0.3, 1.7)) then
			build(span[1], span[2], 1)
		end
	end
end

-- A sill, a lintel and two shutters around the front window. None of them cross the glass.
local function windowFrame(kit: Kit, house: House, trim: Color3, shutter: Color3?)
	if house.lot.kind == "pawn" then
		return
	end
	local base = house.base
	box(kit, base, "Sill", 0.2, 6.8, 2.5, 2.95, 13.45, 14.06, trim)
	box(kit, base, "Lintel", 0.2, 6.8, 7.05, 7.5, 13.6, 14.06, trim)
	if shutter then
		box(kit, base, "Shutter", -0.95, 0.4, 3, 7, 13.75, 14.06, shutter)
		box(kit, base, "Shutter", 6.6, 7.95, 3, 7, 13.75, 14.06, shutter)
	end
end

-- A window on the outside of the left-hand wall, so no house shows a blank side.
local function sideWindow(kit: Kit, house: House, pane: Color3, frame: Color3?, material: Enum.Material?)
	local x, mid = -house.half, FRONT_Z + house.depth / 2
	box(kit, house.base, "SidePane", x - 0.2, x + 0.1, 3.2, 6.8, mid - 3, mid + 3, pane, material)
	if frame then
		box(kit, house.base, "SideFrame", x - 0.12, x + 0.05, 2.85, 7.15, mid - 3.4, mid + 3.4, frame)
	end
end

-- Rustwood: patched up, leaning, and loved -------------------------------------

local RUST_ROOFS = { rgb(150, 82, 60), rgb(92, 96, 104), rgb(122, 100, 72), rgb(105, 70, 68) }
local RUST_PATCHES = { rgb(190, 130, 75), rgb(125, 140, 130), rgb(170, 160, 140) }
local BRICKS = { rgb(140, 84, 70), rgb(122, 92, 80), rgb(150, 110, 84), rgb(108, 80, 76) }
local RUST_WOOD = rgb(128, 98, 70)

local function pick<T>(list: { T }, i: number): T
	return list[(i - 1) % #list + 1]
end

local function crookedFence(kit: Kit, base: CFrame, x0: number, x1: number, z: number, seed: number)
	local mid, length = (x0 + x1) / 2, x1 - x0
	local lean = if seed % 2 == 0 then 0.07 else -0.06
	piece(kit, "Rail", Vector3.new(length, 0.35, 0.25), base * CFrame.new(mid, 1.7, z) * CFrame.Angles(0, 0, lean * 6 / length), RUST_WOOD, PLANKS)
	for i = 0, 1 do
		local x = x0 + 0.4 + (length - 0.8) * i
		local tilt = lean * (i - 0.3) * 3
		piece(kit, "Picket", Vector3.new(0.55, 2.5, 0.35), base * CFrame.new(x, 1.2, z) * CFrame.Angles(0, 0, tilt), RUST_WOOD, PLANKS)
	end
end

local function rustHouse(kit: Kit, house: House)
	local base, half, h, depth, i = house.base, house.half, house.height, house.depth, house.index
	local roof = pick(RUST_ROOFS, i)
	local rise = if half > 15 then 7 else 4.5
	local y0, zMid = h + 0.9, FRONT_Z + depth / 2
	ridgeAlong(kit, base, 0, y0, zMid, half * 2 + 1.6, depth + 2, rise, roof, SHINGLES)

	-- A mismatched patch, laid flat on the front slope.
	local run = depth / 2 + 1
	local slope = math.atan(rise / run)
	local along = 0.35 + (i % 3) * 0.12 -- how far up the slope
	local patchX = if i % 2 == 0 then half * 0.4 else -half * 0.45
	local y = y0 + rise * along + 0.12 * math.cos(slope)
	local z = zMid - run + run * along - 0.12 * math.sin(slope)
	piece(kit, "Patch", Vector3.new(5, 0.18, 3.4), base * CFrame.new(patchX, y, z) * CFrame.Angles(-slope, 0, 0), pick(RUST_PATCHES, i), PLANKS)

	local cx = if i % 2 == 0 then -half * 0.55 else half * 0.55
	box(kit, base, "Chimney", cx - 1, cx + 1, y0 + 1, y0 + rise + 1.8, zMid + 1.5, zMid + 3.5, pick(BRICKS, i), BRICK)

	windowFrame(kit, house, rgb(205, 195, 170), pick({ rgb(95, 125, 120), rgb(150, 90, 70), rgb(120, 125, 90) }, i))

	sideWindow(kit, house, rgb(140, 165, 185), nil, GLASS)
	if house.lot.kind ~= "pawn" then
		-- A sheet of tin over the door and name plate, hanging a bit crooked.
		local cframe = base * CFrame.new(-4, 10.35, 12.9) * CFrame.Angles(-0.16, 0, if i % 2 == 0 then 0.04 else -0.04)
		piece(kit, "TinHood", Vector3.new(7.4, 0.2, 2.6), cframe, pick(RUST_PATCHES, i + 1), Enum.Material.CorrodedMetal)
	end

	frontStrips(kit, house, function(x0, x1, z)
		crookedFence(kit, base, x0, x1, z, i)
	end)

	-- A dented bin, or a pile of old tyres, in the gap on the house's left.
	local x = -half - 3
	if fits(kit, houseRect(house.lot, x - 2, x + 2, 11, 15)) then
		if i % 2 == 1 then
			drum(kit, base, "Bin", x, 0, 13, 2.4, 3, rgb(95, 115, 105), CONCRETE)
			drum(kit, base, "BinLid", x + 0.2, 3.02, 13, 2.8, 0.35, rgb(70, 80, 82))
		else
			for n = 0, 1 do
				drum(kit, base, "Tyre", x + n * 0.3 - 0.15, n * 0.8, 13, 3 - n * 0.15, 0.75, rgb(35, 35, 38))
			end
		end
	end
end

local function washingLine(kit: Kit, x: number, z: number)
	if not fits(kit, rect(x - 7, x + 7, z - 1.5, z + 1.5)) then
		return
	end
	local base = kit.base
	for _, dx in { -6, 6 } do
		box(kit, base, "LinePole", x + dx - 0.2, x + dx + 0.2, 0, 7, z - 0.2, z + 0.2, RUST_WOOD, PLANKS)
	end
	box(kit, base, "Line", x - 6, x + 6, 6.6, 6.75, z - 0.08, z + 0.08, DARK)
	for n, cloth in { rgb(230, 225, 215), rgb(200, 90, 80), rgb(100, 140, 190) } do
		local cx = x - 3.6 + (n - 1) * 3.4
		box(kit, base, "Washing", cx - 1.1, cx + 1.1, 6.6 - (2.4 + n % 2), 6.55, z - 0.15, z + 0.15, cloth)
	end
end

-- A tired brick block of flats in the distance. `face` is -1 north of the street, 1 south.
local function brickBlock(kit: Kit, x: number, z: number, width: number, tall: number, seed: number)
	local base = kit.base
	local face = if z > 0 then -1 else 1
	solid(box(kit, base, "Block", x - width / 2, x + width / 2, 0, tall, z - 8, z + 8, pick(BRICKS, seed), BRICK))
	box(kit, base, "Parapet", x - width / 2 - 0.6, x + width / 2 + 0.6, tall, tall + 1.2, z - 8.6, z + 8.6, rgb(88, 80, 76), CONCRETE)
	local front = z + face * 8
	for n = 1, math.floor(tall / 10) do
		local y = n * 9 - 3
		local glow = if (n + seed) % 3 == 0 then rgb(230, 195, 120) else rgb(70, 82, 100)
		local inset = if (n + seed) % 2 == 0 then 3 else 6 -- floors do not quite line up
		box(kit, base, "Windows", x - width / 2 + inset, x + width / 2 - inset, y, y + 3.5, front - 0.2, front + 0.2, glow)
	end
end

local function waterTower(kit: Kit, x: number, z: number)
	local base = kit.base
	for _, dx in { -5, 5 } do
		for _, dz in { -5, 5 } do
			solid(box(kit, base, "TowerLeg", x + dx - 0.6, x + dx + 0.6, 0, 40, z + dz - 0.6, z + dz + 0.6, rgb(90, 70, 58)))
		end
	end
	drum(kit, base, "Tank", x, 40, z, 17, 13, rgb(165, 105, 70), PLANKS)
	drum(kit, base, "TankBand", x, 45.5, z, 17.6, 1.2, DARK)
	drum(kit, base, "TankLid", x, 53, z, 15, 1.6, rgb(105, 75, 62))
	ball(kit, base, "TankKnob", x, 55.2, z, 3, rgb(105, 75, 62))
end

local function rustwood(kit: Kit)
	local base = kit.base
	pavements(kit, rgb(150, 147, 138), PAVEMENT)
	-- Cracks and odd replacement slabs, lying just on top of the pavement.
	for n = 0, 8 do
		local x = -150 + n * 42
		local side = if n % 2 == 0 then 1 else -1
		if n % 3 == 0 then
			box(kit, base, "OddSlab", x, x + 4, 0.22, 0.28, side * 13.8 - 1.5, side * 13.8 + 1.5, rgb(160, 150, 130), CONCRETE)
		else
			local cframe = base * CFrame.new(x, 0.25, side * 13.8) * CFrame.Angles(0, 0.5 + (n % 4) * 0.45, 0)
			piece(kit, "Crack", Vector3.new(3.4, 0.06, 0.25), cframe, rgb(70, 68, 66))
		end
	end
	for n, spot in { { -150, 8 }, { -22, 9 }, { 34, -9 }, { 96, 6 } } do
		local puddle = drum(kit, base, "Puddle", spot[1], 0.1, spot[2], 4 + n % 3 * 1.5, 0.06, rgb(115, 150, 180))
		puddle.Transparency = 0.25
		puddle.Reflectance = 0.2
	end

	for _, house in kit.houses do
		rustHouse(kit, house)
	end
	borders(kit, function(x, z0, z1)
		crookedFence(kit, base * CFrame.new(x, 0, (z0 + z1) / 2) * CFrame.Angles(0, math.pi / 2, 0), -13, 13, 0, math.floor(math.abs(x)))
	end)
	washingLine(kit, -35, 44)
	washingLine(kit, 30, -44)

	local north = { { -290, 34 }, { -205, 26 }, { -122, 38 }, { -40, 30 }, { 42, 42 }, { 234, 38 } }
	for n, spot in north do
		brickBlock(kit, spot[1], 92 + (n % 2) * 8, 44, spot[2], n)
	end
	for n, x in { -190, -105, -20, 65, 150 } do
		brickBlock(kit, x, -92 - (n % 2) * 10, 46, 24 + (n * 7) % 17, n + 2)
	end
	waterTower(kit, -86, -70)

	-- The corner shops at the far end.
	for n, shop in { { "Soggy Noodle Cafe", 30 }, { "Fix-It-ish Repairs", -30 }, { "Second Sock Laundry", -62 } } do
		local x, z = 238, shop[2] :: number
		local south = z < 0
		solid(box(kit, base, "Shop", x - 11, x + 11, 0, 13, z - 7, z + 7, pick(BRICKS, n + 1), BRICK))
		box(kit, base, "ShopCap", x - 11.5, x + 11.5, 13, 14, z - 7.5, z + 7.5, rgb(88, 80, 76), CONCRETE)
		local front = if south then z + 7 else z - 7
		local out = if south then 1 else -1
		local turn = if south then CFrame.Angles(0, math.pi, 0) else CFrame.new()
		local board = piece(kit, "ShopSign", Vector3.new(19, 3, 0.4), base * CFrame.new(x, 10.5, front + out * 0.25) * turn, rgb(60, 55, 60))
		lettering(board, shop[1] :: string, rgb(255, 214, 120))
		box(kit, base, "ShopWindow", x - 8, x + 8, 2, 7.5, front - 0.2, front + 0.2, rgb(215, 180, 110))
	end
end

-- Maple Heights: neat, bright and very proud of its lawns ----------------------

local MAPLE_ROOFS = { rgb(178, 72, 62), rgb(70, 100, 150), rgb(92, 92, 100), rgb(72, 130, 110) }
local FLOWERS = { rgb(240, 90, 110), rgb(255, 205, 70), rgb(190, 120, 230), rgb(255, 150, 190) }

local function hedge(kit: Kit, base: CFrame, x0: number, x1: number, z0: number, z1: number, tall: number)
	box(kit, base, "Hedge", x0, x1, 0, tall, z0, z1, HEDGE, LEAVES)
end

local function mapleHouse(kit: Kit, house: House)
	local base, half, h, depth, i = house.base, house.half, house.height, house.depth, house.index
	local roof = pick(MAPLE_ROOFS, i)
	local y0, zMid = h + 0.9, FRONT_Z + depth / 2
	if i % 2 == 0 then
		ridgeFacing(kit, base, 0, y0, zMid, half * 2 + 2, depth + 1.6, 7, roof, TILES)
		box(kit, base, "AtticWindow", -1.8, 1.8, y0 + 1.2, y0 + 4, zMid - depth / 2 - 1, zMid - depth / 2 - 0.75, WHITE)
	else
		ridgeAlong(kit, base, 0, y0, zMid, half * 2 + 2, depth + 2.4, 6, roof, SHINGLES)
		box(kit, base, "Chimney", half * 0.45, half * 0.45 + 2, y0 + 1, y0 + 8, zMid + 1.5, zMid + 3.5, rgb(170, 90, 75), BRICK)
	end
	box(kit, base, "Eaves", -half - 0.4, half + 0.4, h - 0.1, h + 0.75, 13.6, 14.1, WHITE)

	-- Porch: a little pointed hood over the name plate, on two slim posts.
	ridgeFacing(kit, base, -4, 10.15, 12.4, 8.4, 3.4, 1.8, roof, SHINGLES)
	for _, x in { -7.7, -0.3 } do
		box(kit, base, "PorchPost", x - 0.2, x + 0.2, 0, 10.15, 10.9, 11.3, WHITE)
	end

	windowFrame(kit, house, WHITE, roof)
	sideWindow(kit, house, rgb(175, 220, 245), WHITE, GLASS)

	box(kit, base, "FlowerBed", 0.3, 7, 0, 0.8, 12.4, 13.9, rgb(120, 80, 55), PLANKS)
	box(kit, base, "Flowers", 0.6, 3.6, 0.8, 1.5, 12.7, 13.6, pick(FLOWERS, i), LEAVES)
	box(kit, base, "Flowers", 3.7, 6.7, 0.8, 1.35, 12.7, 13.6, pick(FLOWERS, i + 1), LEAVES)

	frontStrips(kit, house, function(x0, x1, z)
		hedge(kit, base, x0, x1, z - 0.6, z + 0.6, 1.8)
	end)
	if fits(kit, houseRect(house.lot, -9.2, -7.8, -0.6, 0.2)) then
		box(kit, base, "LetterPost", -8.65, -8.35, 0, 2.6, -0.4, -0.1, WHITE)
		box(kit, base, "Letterbox", -9.1, -7.9, 2.6, 3.6, -0.9, 0.4, roof)
	end
end

local function gableHouse(kit: Kit, x: number, z: number, wallColor: Color3, roof: Color3, tall: number)
	solid(box(kit, kit.base, "FarHouse", x - 9, x + 9, 0, tall, z - 7, z + 7, wallColor))
	ridgeFacing(kit, kit.base, x, tall, z, 20, 15, 7, roof, TILES)
	local front = if z > 0 then z - 7 else z + 7
	box(kit, kit.base, "FarWindows", x - 6, x + 6, tall - 5, tall - 2, front - 0.2, front + 0.2, rgb(150, 200, 235))
end

local function gazebo(kit: Kit, x: number, z: number)
	if not fitsAround(kit, x, z, 7, 7) then
		return
	end
	local base = kit.base
	drum(kit, base, "GazeboFloor", x, 0, z, 14, 0.6, WHITE, PLANKS)
	for _, dx in { -4.5, 4.5 } do
		for _, dz in { -4.5, 4.5 } do
			box(kit, base, "GazeboPost", x + dx - 0.3, x + dx + 0.3, 0.6, 7.5, z + dz - 0.3, z + dz + 0.3, WHITE)
		end
	end
	drum(kit, base, "GazeboRoof", x, 7.5, z, 14, 1.2, rgb(178, 72, 62), TILES)
	drum(kit, base, "GazeboRoof", x, 8.7, z, 9, 1.4, rgb(178, 72, 62), TILES)
	ball(kit, base, "GazeboKnob", x, 10.8, z, 2, GOLD, FOIL)
end

local function playground(kit: Kit, x: number, z: number)
	if not fitsAround(kit, x, z, 10, 6) then
		return
	end
	local base = kit.base
	box(kit, base, "Sandpit", x - 10, x + 10, 0, 0.2, z - 6, z + 6, rgb(230, 205, 150))
	for _, dx in { -9, -2 } do
		box(kit, base, "SwingFrame", x + dx - 0.25, x + dx + 0.25, 0.2, 7, z - 0.25, z + 0.25, rgb(220, 80, 70))
	end
	box(kit, base, "SwingBar", x - 9.4, x - 1.6, 7, 7.5, z - 0.3, z + 0.3, rgb(220, 80, 70))
	for _, dx in { -7, -4 } do
		box(kit, base, "SwingRope", x + dx - 0.1, x + dx + 0.1, 2.3, 7, z - 0.1, z + 0.1, DARK)
		box(kit, base, "SwingSeat", x + dx - 0.9, x + dx + 0.9, 2, 2.3, z - 0.5, z + 0.5, rgb(255, 200, 60))
	end
	box(kit, base, "SlideTower", x + 2, x + 4.5, 0.2, 4.6, z - 1.5, z + 1.5, rgb(80, 140, 210))
	wedge(kit, base, x + 7.1, 0.2, z, 2.4, 4.4, 5.2, -math.pi / 2, rgb(255, 200, 60))
end

local function maple(kit: Kit)
	local base = kit.base
	pavements(kit, rgb(212, 208, 198), PAVEMENT)
	roadLines(kit, WHITE)
	for _, house in kit.houses do
		mapleHouse(kit, house)
	end
	borders(kit, function(x, z0, z1)
		hedge(kit, base, x - 0.7, x + 0.7, z0, z1, 2.4)
		ball(kit, base, "Bush", x, 2.2, if z0 > 0 then z0 + 0.5 else z1 - 0.5, 2.8, HEDGE, LEAVES)
	end)
	gazebo(kit, 42, 57)
	playground(kit, -40, -62)

	local walls = { rgb(240, 222, 170), rgb(190, 214, 232), rgb(232, 180, 170), rgb(200, 226, 190), rgb(222, 205, 236) }
	for n = 1, 7 do
		local x = -168 + (n - 1) * 56
		gableHouse(kit, x, 86 + (n % 2) * 9, pick(walls, n), pick(MAPLE_ROOFS, n), 10 + n % 3)
		gableHouse(kit, x + 14, -90 - (n % 2) * 9, pick(walls, n + 2), pick(MAPLE_ROOFS, n + 1), 10 + (n + 1) % 3)
	end
	-- Rolling hills: huge balls, mostly under the ground.
	local greens = { rgb(100, 158, 84), rgb(84, 142, 80), rgb(122, 172, 92) }
	for n, spot in {
		{ -150, 165, 150 }, { -20, 180, 190 }, { 135, 168, 140 },
		{ -135, -170, 160 }, { 30, -178, 180 }, { 170, -162, 130 },
		{ -235, 40, 140 }, { 235, -40, 150 },
	} do
		solid(ball(kit, base, "Hill", spot[1], -spot[3] * 0.28, spot[2], spot[3], pick(greens, n), GRASS))
	end

	-- Two of the far houses are little shops.
	for _, shop in { { "Crumb & Get It", -56 }, { "The Tidy Teapot", 56 } } do
		local x = shop[2] :: number
		local z = 86 + ((x + 168) // 56 + 1) % 2 * 9 - 7.25
		local board = box(kit, base, "ShopSign", x - 8, x + 8, 7.8, 10.4, z - 0.15, z + 0.15, rgb(60, 90, 70))
		lettering(board, shop[1] :: string, WHITE)
	end
end

-- Neon Bay: bright trims, stripy awnings and the seaside -----------------------

local NEONS = { PINK, CYAN, PURPLE, rgb(255, 210, 60) }

local function neonHouse(kit: Kit, house: House)
	local base, half, h, depth, i = house.base, house.half, house.height, house.depth, house.index
	local glow, other = pick(NEONS, i), pick(NEONS, i + 1)
	local back = FRONT_Z + depth
	-- A glowing line all round the flat roof.
	box(kit, base, "Trim", -half - 0.4, half + 0.4, h + 0.55, h + 1.3, 13.5, 14.2, glow, NEON)
	box(kit, base, "Trim", -half - 0.4, half + 0.4, h + 0.55, h + 1.3, back - 0.2, back + 0.5, glow, NEON)
	for _, x in { -half, half } do
		box(kit, base, "Trim", x - 0.45, x + 0.45, h + 0.6, h + 1.25, 14.25, back - 0.25, glow, NEON)
	end
	-- A striped awning above the window.
	for n = 0, 5 do
		local cframe = base * CFrame.new(0.45 + n * 1.22, 8.15, 12.85) * CFrame.Angles(-0.32, 0, 0)
		piece(kit, "Awning", Vector3.new(1.22, 0.2, 2.5), cframe, if n % 2 == 0 then glow else WHITE)
	end
	windowFrame(kit, house, other, nil)
	sideWindow(kit, house, WARM, nil, NEON)
	for _, x in { -6.9, -1.1 } do
		box(kit, base, "DoorGlow", x - 0.18, x + 0.18, 0, 8.3, 13.7, 14.1, other, NEON)
	end

	-- Something on the roof: a shop sign on most houses, a stack of blocks on the rest.
	local names = { "Disco Pickle", "Glow Fish Diner", "Wobbly Waffle", "Moonlit Mango" }
	local name = names[i]
	if name then
		for _, x in { -6, 6 } do
			box(kit, base, "SignLeg", x - 0.25, x + 0.25, h + 1, h + 2.6, 17, 17.5, DARK)
		end
		local board = box(kit, base, "RoofSign", -8, 8, h + 2.6, h + 6.2, 16.9, 17.5, rgb(35, 25, 60))
		lettering(board, name, other)
		box(kit, base, "SignGlow", -8.3, 8.3, h + 6.2, h + 6.7, 16.8, 17.6, glow, NEON)
	else
		box(kit, base, "RoofBox", -half + 3, half - 3, h + 1, h + 4, 18, back - 3, house.lot.color)
		box(kit, base, "RoofBoxGlow", -half + 2.6, half - 2.6, h + 4, h + 4.6, 17.6, back - 2.6, other, NEON)
	end
end

-- Lit floors on the street-facing side of a tower.
local function litFloors(kit: Kit, x: number, z: number, half: number, from: number, to: number, seed: number)
	local front = if z > 0 then z - half else z + half
	local n = 0
	for y = from, to, 7 do
		n += 1
		local color = if (n + seed) % 3 == 0 then pick(NEONS, seed) else WARM
		box(kit, kit.base, "Floor", x - half + 1.5, x + half - 1.5, y, y + 2, front - 0.25, front + 0.25, color, NEON)
	end
end

local function umbrella(kit: Kit, x: number, z: number, color: Color3)
	if fitsAround(kit, x, z, 3.5, 3.5) then
		box(kit, kit.base, "UmbrellaPole", x - 0.15, x + 0.15, 0, 5, z - 0.15, z + 0.15, WHITE)
		drum(kit, kit.base, "Umbrella", x, 4.8, z, 6.5, 0.5, color)
		drum(kit, kit.base, "UmbrellaTop", x, 5.3, z, 3.4, 0.5, WHITE)
	end
end

-- A big wheel past the end of the street, turned to face it.
local function bigWheel(kit: Kit, x: number)
	local base = kit.base
	local radius, middle = 24, 30
	for n = 0, 9 do
		local angle = n / 10 * 2 * math.pi
		local at = base * CFrame.new(x, middle, 0) * CFrame.Angles(angle, 0, 0)
		piece(kit, "WheelRim", Vector3.new(0.8, 0.8, radius * 0.64), at * CFrame.new(0, radius * 0.951, 0), pick(NEONS, n), NEON)
		if n % 2 == 0 then
			piece(kit, "WheelSpoke", Vector3.new(0.5, radius * 2, 0.5), at, WHITE)
			local rim = angle + math.pi / 10
			for _, turn in { rim, rim + math.pi } do
				local y, z = middle + math.cos(turn) * radius, math.sin(turn) * radius
				box(kit, base, "WheelCabin", x - 1.8, x + 1.8, y - 2.8, y + 0.2, z - 1.7, z + 1.7, pick(NEONS, n + 1))
			end
		end
	end
	for _, z in { -14, 14 } do
		local cframe = base * CFrame.new(x + 1.7, middle / 2, z / 2) * CFrame.Angles(-math.atan(z / middle), 0, 0)
		piece(kit, "WheelLeg", Vector3.new(1.4, math.sqrt(z * z + middle * middle), 1.8), cframe, DARK)
	end
	box(kit, base, "WheelAxle", x - 0.5, x + 2.6, middle - 1.2, middle + 1.2, -1.2, 1.2, DARK)
end

local function neonBay(kit: Kit)
	local base = kit.base
	pavements(kit, rgb(125, 108, 158), CONCRETE)
	for _, z in { -12.45, 12.45 } do
		box(kit, base, "Kerb", kit.city.streetFrom, kit.city.streetTo, 0.22, 0.34, z - 0.2, z + 0.2, if z < 0 then PINK else CYAN, NEON)
	end
	roadLines(kit, rgb(255, 210, 60))
	for _, house in kit.houses do
		neonHouse(kit, house)
	end
	borders(kit, function(x, z0, z1)
		box(kit, base, "Planter", x - 0.9, x + 0.9, 0, 1.4, z0, z1, rgb(60, 50, 90), CONCRETE)
		box(kit, base, "PlanterGlow", x - 0.5, x + 0.5, 1.4, 1.7, z0 + 1, z1 - 1, pick(NEONS, math.floor(math.abs(x))), NEON)
	end)

	bigWheel(kit, 176)
	box(kit, base, "Plaza", -184, 184, 0.04, 0.14, 62, 150, rgb(70, 60, 100), CONCRETE)

	-- South: boardwalk, beach, sea and the pier.
	solid(box(kit, base, "Promenade", -184, 184, 0, 0.4, -78, -67, rgb(165, 120, 80), PLANKS))
	for x = -170, 170, 68 do
		box(kit, base, "RailPost", x - 0.3, x + 0.3, 0.4, 3.2, -77.6, -77, WHITE)
	end
	box(kit, base, "Rail", -170, -18, 3.2, 3.6, -77.7, -76.9, WHITE)
	box(kit, base, "Rail", -4, 170, 3.2, 3.6, -77.7, -76.9, WHITE)
	solid(box(kit, base, "Pier", -16, -6, 1.6, 2.4, -158, -77.8, rgb(150, 108, 72), PLANKS))
	for n = 0, 3 do
		local z = -94 - n * 20
		for _, x in { -15, -7 } do
			box(kit, base, "PierPost", x - 0.6, x + 0.6, -12, 1.6, z - 0.6, z + 0.6, rgb(100, 72, 52), PLANKS)
		end
		box(kit, base, "PierPole", -15.8, -15.4, 2.4, 7, z - 0.2, z + 0.2, DARK)
		ball(kit, base, "PierLamp", -15.6, 7.6, z, 1.4, WARM, NEON)
	end
	box(kit, base, "PierHut", -18, -4, 2.4, 9, -156, -144, rgb(255, 140, 170))
	ridgeFacing(kit, base, -11, 9, -150, 16, 13, 6, rgb(60, 200, 210), SHINGLES)
	for n, x in { -150, -108, -62, 40, 86, 138 } do
		umbrella(kit, x, -85, pick(NEONS, n))
	end
	-- A sailing boat out in the bay, sitting a little way down in the water.
	box(kit, base, "Boat", 46, 64, -0.6, 2.2, -138, -132, WHITE)
	box(kit, base, "Mast", 54.7, 55.3, 2.2, 21.2, -135.3, -134.7, DARK)
	wedge(kit, base, 55, 4.2, -130.7, 0.4, 16, 8, math.pi, PINK)

	-- North: lit windows on the city's towers, and more towers between and beyond them.
	for n, prop in kit.city.props do
		if prop.kind == "tower" then
			litFloors(kit, prop.x, prop.z, 8 * prop.scale, 8, 46 * prop.scale, n)
		end
	end
	local shades = { rgb(52, 40, 92), rgb(40, 52, 98), rgb(70, 38, 90) }
	local towers = { { -172, 84, 36 }, { -138, 132, 66 }, { -46, 88, 40 }, { 46, 86, 46 }, { 136, 130, 62 }, { 172, 82, 34 } }
	for n, t in towers do
		local x, z, tall = t[1], t[2], t[3]
		solid(box(kit, base, "Skyscraper", x - 11, x + 11, 0, tall, z - 9, z + 9, pick(shades, n)))
		box(kit, base, "Crown", x - 11.5, x + 11.5, tall, tall + 1.4, z - 9.5, z + 9.5, pick(NEONS, n), NEON)
		for _, dx in { -5.5, 5.5 } do
			box(kit, base, "Column", x + dx - 1.4, x + dx + 1.4, 5, tall - 4, z - 9.25, z - 8.75, if (n + (if dx > 0 then 1 else 0)) % 2 == 0 then WARM else pick(NEONS, n + 1), NEON)
		end
	end
end

-- Goldcrest: marble, gold and far too much topiary -----------------------------

local GOLD_ROOFS = { rgb(70, 82, 130), rgb(70, 130, 115), rgb(132, 62, 76) }

local function topiary(kit: Kit, base: CFrame, x: number, z: number)
	drum(kit, base, "Urn", x, 0, z, 2, 1.4, MARBLE, Enum.Material.Marble)
	ball(kit, base, "Topiary", x, 2.5, z, 2.4, HEDGE, LEAVES)
end

local function goldHouse(kit: Kit, house: House)
	local base, half, h, depth, i = house.base, house.half, house.height, house.depth, house.index
	local roof = pick(GOLD_ROOFS, i)
	local y0, zMid = h + 0.9, FRONT_Z + depth / 2

	-- Four columns holding up a marble beam, with a pointed pediment on top.
	for _, x in { -half + 1.2, -8.4, 8.6, half - 2.6 } do
		drum(kit, base, "Column", x, 0.5, 12.5, 1.3, h - 1.2, MARBLE, Enum.Material.Marble)
		if math.abs(x) > 9 then
			box(kit, base, "Plinth", x - 0.9, x + 0.9, 0, 0.5, 11.6, 13.4, GOLD)
		end
	end
	box(kit, base, "Beam", -half - 0.6, half + 0.6, h - 0.7, h + 1.25, 11.6, 13.95, MARBLE, Enum.Material.Marble)
	box(kit, base, "GoldBand", -half - 0.7, half + 0.7, h + 1.25, h + 1.7, 11.5, 14.05, GOLD, FOIL)
	ridgeFacing(kit, base, -1, h + 1.7, 12.8, math.min(half * 1.3, 26), 2.2, 5, MARBLE, Enum.Material.Marble)
	ball(kit, base, "Finial", -1, h + 7.5, 12.8, 1.8, GOLD, FOIL)

	if i % 2 == 1 then
		-- A dome on a round drum.
		drum(kit, base, "DomeDrum", 0, y0, zMid + 2, 13, 4.5, MARBLE, Enum.Material.Marble)
		ball(kit, base, "Dome", 0, y0 + 4.7, zMid + 2, 11.5, roof)
		box(kit, base, "Spire", -0.35, 0.35, y0 + 10, y0 + 13.5, zMid + 1.65, zMid + 2.35, GOLD, FOIL)
	else
		ridgeAlong(kit, base, 0, h + 1.05, zMid + 2, half * 2 - 3, depth - 5, 7, roof, TILES)
		box(kit, base, "RidgeGold", -half + 1.4, half - 1.4, h + 7.7, h + 8.4, zMid + 1.6, zMid + 2.4, GOLD, FOIL)
	end

	windowFrame(kit, house, GOLD, nil)

	-- A marble walk to the door, lying flat.
	box(kit, base, "Walk", -6.4, -1.6, 0.04, 0.12, -0.4, 13.8, MARBLE, Enum.Material.Marble)
	frontStrips(kit, house, function(x0, x1, z)
		hedge(kit, base, x0, x1, z - 0.7, z + 0.7, 1.6)
	end)
	if fits(kit, houseRect(house.lot, -10.8, -8.2, 3.7, 6.3)) then
		topiary(kit, base, -9.5, 5)
	end
	sideWindow(kit, house, rgb(170, 215, 245), GOLD, GLASS)
end

local function statue(kit: Kit, x: number, z: number)
	if fitsAround(kit, x, z, 3, 3) then
		local base = kit.base
		box(kit, base, "StatueBase", x - 2.2, x + 2.2, 0, 3, z - 2.2, z + 2.2, MARBLE, Enum.Material.Marble)
		box(kit, base, "StatueBody", x - 1, x + 1, 3, 7.5, z - 0.7, z + 0.7, GOLD)
		ball(kit, base, "StatueHead", x, 8.4, z, 1.9, GOLD)
		box(kit, base, "StatueArm", x - 2.6, x + 2.6, 6, 6.6, z - 0.3, z + 0.3, GOLD)
	end
end

local function elegantTower(kit: Kit, x: number, z: number, tall: number, seed: number)
	local base = kit.base
	local stone = if seed % 2 == 0 then MARBLE else rgb(222, 204, 172)
	local roof = pick(GOLD_ROOFS, seed)
	solid(drum(kit, base, "Keep", x, 0, z, 16, tall, stone, Enum.Material.Marble))
	drum(kit, base, "KeepBand", x, tall - 6, z, 17.4, 1.2, GOLD)
	drum(kit, base, "KeepRoof", x, tall, z, 19, 2, roof, TILES)
	ball(kit, base, "KeepDome", x, tall + 2, z, 14, roof)
	box(kit, base, "KeepSpire", x - 0.5, x + 0.5, tall + 8, tall + 17, z - 0.5, z + 0.5, GOLD)
end

local function goldcrest(kit: Kit)
	local base = kit.base
	pavements(kit, rgb(214, 208, 196), Enum.Material.Marble)
	for _, z in { -12.4, 12.4 } do
		box(kit, base, "Kerb", kit.city.streetFrom, kit.city.streetTo, 0.22, 0.32, z - 0.15, z + 0.15, GOLD)
	end
	roadLines(kit, GOLD)
	for _, house in kit.houses do
		goldHouse(kit, house)
	end
	borders(kit, function(x, z0, z1)
		hedge(kit, base, x - 0.8, x + 0.8, z0 + 2, z1, 2.6)
		local z = if z0 > 0 then z0 + 0.8 else z1 - 2.8
		box(kit, base, "GatePost", x - 0.9, x + 0.9, 0, 4, z, z + 1.6, MARBLE, Enum.Material.Marble)
		ball(kit, base, "GateOrb", x, 4.8, z + 0.8, 1.8, GOLD)
	end)
	statue(kit, -33, 30)
	statue(kit, 74, 40)
	statue(kit, -55, -30)
	statue(kit, 62, -40)

	-- Long striped lawns behind the mansions, with a row of clipped hedges at the end.
	for _, side in { -1, 1 } do
		for n = 0, 2 do
			local x = -160 + n * 144
			local z0, z1 = math.min(side * 62, side * 100), math.max(side * 62, side * 100)
			box(kit, base, "LawnStripe", x, x + 30, 0.04, 0.1, z0, z1, rgb(116, 172, 112), GRASS)
		end
		box(kit, base, "LongHedge", -200, -12, 0, 3, side * 101 - 1, side * 101 + 1, HEDGE, LEAVES)
		box(kit, base, "LongHedge", 12, 200, 0, 3, side * 101 - 1, side * 101 + 1, HEDGE, LEAVES)
		for n, x in { -188, -88, 88, 188 } do
			elegantTower(kit, x, side * (138 - n % 2 * 14), 30 + (n * 11 + (if side > 0 then 5 else 0)) % 22, n + (if side > 0 then 1 else 0))
		end
	end
	-- Windows and golden tips for the city's own towers.
	for _, prop in kit.city.props do
		if prop.kind == "tower" then
			local x, z, s = prop.x, prop.z, prop.scale
			local front = z - 8 * s
			for _, dx in { -3.5 * s, 3.5 * s } do
				box(kit, base, "TowerSlot", x + dx - 1.2, x + dx + 1.2, 8, 44 * s, front - 0.25, front + 0.25, rgb(70, 90, 130))
			end
			ball(kit, base, "TowerDome", x, 56 * s, z, 8 * s, pick(GOLD_ROOFS, math.floor(s * 10)))
		end
	end

	-- A marble arch past the far end of the street.
	for _, z in { -16, 16 } do
		solid(box(kit, base, "ArchLeg", 196, 202, 0, 24, z - 3, z + 3, MARBLE, Enum.Material.Marble))
	end
	box(kit, base, "ArchTop", 195.5, 202.5, 24, 30, -20, 20, MARBLE, Enum.Material.Marble)
	box(kit, base, "ArchGold", 195, 203, 30, 31.5, -21, 21, GOLD)
	ball(kit, base, "ArchOrb", 199, 34, 0, 5, GOLD)

	for n, x in { -10, 10 } do
		box(kit, base, "Obelisk", x - 1, x + 1, 0, 18 + n, 110, 112, MARBLE, Enum.Material.Marble)
		ball(kit, base, "ObeliskTop", x, 19.2 + n, 111, 2.6, GOLD)
	end

	for n, shop in { { "The Gilded Spoon", -40 }, { "Le Posh Pudding", 40 } } do
		local z = shop[2] :: number
		local x = 216
		solid(box(kit, base, "Boutique", x - 10, x + 10, 0, 14, z - 9, z + 9, MARBLE, Enum.Material.Marble))
		box(kit, base, "BoutiqueTop", x - 10.8, x + 10.8, 14, 15.5, z - 9.8, z + 9.8, GOLD)
		ball(kit, base, "BoutiqueDome", x, 17, z, 9, pick(GOLD_ROOFS, n))
		local south = z < 0
		local front = if south then z + 9.25 else z - 9.25
		local turn = if south then CFrame.Angles(0, math.pi, 0) else CFrame.new()
		local board = piece(kit, "ShopSign", Vector3.new(17, 3, 0.4), base * CFrame.new(x, 11, front) * turn, rgb(45, 40, 70))
		lettering(board, shop[1] :: string, GOLD)
	end
end

-- Small things in the grass ----------------------------------------------------

-- Where a part stands, in city coordinates.
local function footprint(kit: Kit, part: BasePart): Rect
	local at, size, turn = part.Position - kit.base.Position, part.Size, part.CFrame
	local rx = (math.abs(turn.RightVector.X) * size.X + math.abs(turn.UpVector.X) * size.Y + math.abs(turn.LookVector.X) * size.Z) / 2
	local rz = (math.abs(turn.RightVector.Z) * size.X + math.abs(turn.UpVector.Z) * size.Y + math.abs(turn.LookVector.Z) * size.Z) / 2
	return rect(at.X - rx, at.X + rx, at.Z - rz, at.Z + rz)
end

-- A clump of `count` leaning blades.
local function blades(kit: Kit, random: Random, x: number, z: number, count: number, tall: number, wide: number, color: Color3)
	local first = random:NextNumber(0, 6.28)
	for n = 1, count do
		local part = Instance.new("WedgePart")
		local height = tall * random:NextNumber(0.75, 1.15)
		part.Size = Vector3.new(0.12, height, wide)
		part.CFrame = kit.base * CFrame.new(x, 0, z) * CFrame.Angles(0, first + n / count * 6.28, 0) * CFrame.Angles(0.3, 0, 0) * CFrame.new(0, height / 2, 0.1)
		finish(kit, part, "Blade", color:Lerp(WHITE, random:NextNumber(0, 0.15)), GRASS)
	end
end

local function wildflowers(kit: Kit, random: Random, x: number, z: number, count: number, colors: { Color3 })
	for _ = 1, count do
		local fx, fz = x + random:NextNumber(-0.9, 0.9), z + random:NextNumber(-0.9, 0.9)
		local tall = random:NextNumber(0.8, 1.5)
		box(kit, kit.base, "Stem", fx - 0.06, fx + 0.06, 0, tall, fz - 0.06, fz + 0.06, HEDGE)
		ball(kit, kit.base, "Bloom", fx, tall, fz, random:NextNumber(0.5, 0.75), colors[random:NextInteger(1, #colors)])
	end
end

-- A round thing half sunk in the ground: a stone or a shell.
local function pebble(kit: Kit, random: Random, name: string, x: number, z: number, across: number, color: Color3, material: Enum.Material?)
	ball(kit, kit.base, name, x, across * 0.12, z, across * random:NextNumber(0.8, 1.2), color, material)
end

local function flowerBed(kit: Kit, random: Random, x: number, z: number)
	box(kit, kit.base, "BedEdge", x - 2.2, x + 2.2, 0, 0.45, z - 1.1, z + 1.1, MARBLE, Enum.Material.Marble)
	for n = -1, 1 do
		local color = FLOWERS[random:NextInteger(1, #FLOWERS)]
		ball(kit, kit.base, "BedFlowers", x + n * 1.3, 0.55, z, random:NextNumber(1.2, 1.6), color, LEAVES)
	end
end

type Detail = { count: number, beach: boolean?, build: (kit: Kit, random: Random, x: number, z: number) -> () }

local GREY = rgb(140, 136, 128)

local DETAILS: { [string]: { Detail } } = {
	rustwood = {
		{ count = 16, build = function(kit, random, x, z)
			blades(kit, random, x, z, 3, 1.5, 0.35, rgb(150, 145, 80)) -- weeds
		end },
		{ count = 8, build = function(kit, random, x, z)
			wildflowers(kit, random, x, z, 1, { rgb(250, 210, 70) }) -- dandelions
		end },
		{ count = 10, build = function(kit, random, x, z)
			pebble(kit, random, "Stone", x, z, 1.3, GREY, Enum.Material.Slate)
		end },
	},
	maple = {
		{ count = 14, build = function(kit, random, x, z)
			blades(kit, random, x, z, 3, 1.3, 0.4, rgb(110, 175, 80))
		end },
		{ count = 12, build = function(kit, random, x, z)
			wildflowers(kit, random, x, z, 3, FLOWERS)
		end },
		{ count = 4, build = function(kit, random, x, z)
			pebble(kit, random, "Stone", x, z, 1.1, rgb(185, 182, 175), Enum.Material.Slate)
		end },
	},
	neon = {
		{ count = 14, build = function(kit, random, x, z)
			blades(kit, random, x, z, 4, 1.2, 0.7, rgb(90, 165, 120)) -- low beach plants
		end },
		{ count = 16, beach = true, build = function(kit, random, x, z)
			pebble(kit, random, "Shell", x, z, 0.7, pick({ rgb(255, 225, 215), rgb(250, 185, 190), rgb(240, 235, 225) }, random:NextInteger(1, 3)))
		end },
		{ count = 4, build = function(kit, random, x, z)
			pebble(kit, random, "Stone", x, z, 1.4, rgb(120, 112, 130), Enum.Material.Slate)
		end },
	},
	goldcrest = {
		{ count = 12, build = flowerBed },
		{ count = 14, build = function(kit, random, x, z)
			blades(kit, random, x, z, 3, 1.2, 0.4, rgb(95, 165, 95))
		end },
		{ count = 4, build = function(kit, random, x, z)
			pebble(kit, random, "Stone", x, z, 1, MARBLE, Enum.Material.Marble)
		end },
	},
}

-- Scatters the city's small details over the lawns, where nothing else stands.
local function groundDetails(kit: Kit)
	local details = DETAILS[kit.city.id]
	if not details then
		return
	end
	local taken: { Rect } = table.clone(kit.clear)
	for _, part in kit.folder:GetChildren() do
		if part:IsA("BasePart") then
			local bottom, top = part.Position.Y - part.Size.Y / 2, part.Position.Y + part.Size.Y / 2
			if bottom < 0.5 and top > 0.35 then
				table.insert(taken, footprint(kit, part))
			end
		end
	end
	local lawn: Kit = { folder = kit.folder, city = kit.city, base = kit.base, houses = kit.houses, clear = taken }
	local random = Random.new(#kit.houses * 100 + 7)
	for _, detail in details do
		for _ = 1, detail.count do
			for _ = 1, 20 do -- a few tries to find an empty place
				local side = if random:NextNumber() < 0.5 then -1 else 1
				local x = random:NextNumber(kit.city.streetFrom, kit.city.streetTo)
				-- More of them near the street, or all of them along the water.
				local z = if detail.beach then random:NextNumber(-94, -80) else side * (17.5 + 42 * random:NextNumber() ^ 2)
				if fitsAround(lawn, x, z, 2.4, 1.3) then
					detail.build(lawn, random, x, z)
					table.insert(taken, rect(x - 2.4, x + 2.4, z - 1.3, z + 1.3))
					break
				end
			end
		end
	end
end

-- Paper lanterns strung across the street --------------------------------------

local function lanterns(kit: Kit, soft: { Color3 })
	local strings, last = 0, -math.huge
	-- Try spots along the street; a string needs room for a pole on both pavements.
	for x = kit.city.streetFrom + 20, kit.city.streetTo - 20, 6 do
		if strings >= 3 then
			break
		end
		if x - last < 66 or not fitsAround(kit, x, 16, 0.3, 0.3) or not fitsAround(kit, x, -16, 0.3, 0.3) then
			continue
		end
		strings += 1
		last = x
		local base = kit.base
		for _, z in { -16, 16 } do
			box(kit, base, "LanternPole", x - 0.2, x + 0.2, 0, 16.3, z - 0.2, z + 0.2, DARK)
		end
		box(kit, base, "LanternString", x - 0.06, x + 0.06, 15.9, 16.02, -16, 16, DARK)
		for n = 1, 5 do
			local color = pick(soft, n + strings)
			local lantern = ball(kit, base, "Lantern", x, 15.1, -15 + n * 5, 1.5, color, NEON)
			CollectionService:AddTag(lantern, "CityGlow")
			if ((strings - 1) * 5 + n) % 3 == 0 then
				local light = Instance.new("PointLight")
				light.Color = color
				light.Range = 16
				light.Brightness = 0.8
				light.Shadows = false
				light.Parent = lantern
			end
		end
	end
end

-- Putting it together ----------------------------------------------------------

local STYLES: { [string]: Facade.Style } = { rustwood = "rust", maple = "maple", neon = "neon", goldcrest = "gold" }

local LANTERNS: { [string]: { Color3 } } = {
	maple = { rgb(240, 150, 135), rgb(245, 205, 130), rgb(240, 170, 195) },
	goldcrest = { rgb(245, 200, 120), rgb(240, 225, 175) },
}

local THEMES: { [string]: (kit: Kit) -> () } = {
	rustwood = rustwood,
	maple = maple,
	neon = neonBay,
	goldcrest = goldcrest,
}

local CityDecor = {}

function CityDecor.build(parent: Instance, city: Cities.City, lots: { Clients.Lot })
	local theme = THEMES[city.id]
	if not theme then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "Decor"

	local base = CFrame.new(city.origin)
	local houses: { House } = {}
	for index, lot in lots do
		local origin = if lot.side == "north"
			then CFrame.new(city.origin + Vector3.new(lot.x, 0, LOT_Z))
			else CFrame.new(city.origin + Vector3.new(lot.x, 0, -LOT_Z)) * CFrame.Angles(0, math.pi, 0)
		table.insert(houses, {
			lot = lot,
			base = origin,
			half = lot.houseSize.X / 2,
			height = lot.houseSize.Y,
			depth = lot.houseSize.Z,
			index = index,
		})
	end

	local kit: Kit = { folder = folder, city = city, base = base, houses = houses, clear = keepClearList(city, houses) }
	theme(kit)
	local soft = LANTERNS[city.id]
	if soft then
		lanterns(kit, soft)
	end
	for _, house in houses do
		HouseTrim.build(folder, house.base, STYLES[city.id], {
			half = house.half,
			height = house.height,
			depth = house.depth,
			kind = house.lot.kind,
			index = house.index,
		})
	end
	groundDetails(kit)
	folder.Parent = parent
end

return CityDecor
