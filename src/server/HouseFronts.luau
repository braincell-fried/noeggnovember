--!strict
-- The outside of the clients' houses in the four styles: roofs, porches, window frames, gardens
-- and the fence or hedge on the left. Looks only: nothing here can be used or bumped into.
-- Everything is in the house's own space (-Z faces the street, the same as WorldBuilder) and stays
-- inside the lot; the way to the door (x -7..-1) and the car (right of the house) are kept free.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Clients = require(ReplicatedStorage.Shared.Clients)
local Facade = require(ReplicatedStorage.Shared.Facade)
local HouseTrim = require(script.Parent.HouseTrim)

local FRONT_Z = 14 -- house z of the outside of the front wall (must match WorldBuilder)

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
local CONCRETE = Enum.Material.Concrete
local PLANKS = Enum.Material.WoodPlanks
local LEAVES = Enum.Material.LeafyGrass

type House = {
	folder: Folder,
	lot: Clients.Lot,
	base: CFrame, -- the house's own origin, on the ground
	half: number, -- half the width
	height: number, -- the walls; the flat roof slab goes from here to height + 1
	depth: number,
	index: number, -- 1, 2, 3... used to vary colours without randomness
}

-- Building blocks --------------------------------------------------------------

local function finish(house: House, part: BasePart, name: string, color: Color3, material: Enum.Material?)
	part.Name = name
	part.Color = color
	part.Material = material or SMOOTH
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = math.max(part.Size.X, part.Size.Y, part.Size.Z) >= 10
	part.Parent = house.folder
end

local function piece(house: House, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?): Part
	local part = Instance.new("Part")
	part.Size = size
	part.CFrame = cframe
	finish(house, part, name, color, material)
	return part
end

-- A box given by its edges, relative to `base`.
local function box(
	house: House,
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
	return piece(house, name, size, base * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), color, material)
end

-- An upright cylinder standing on height y0.
local function drum(house: House, base: CFrame, name: string, x: number, y0: number, z: number, across: number, tall: number, color: Color3, material: Enum.Material?): Part
	local cframe = base * CFrame.new(x, y0 + tall / 2, z) * CFrame.Angles(0, 0, math.pi / 2)
	local part = piece(house, name, Vector3.new(tall, across, across), cframe, color, material)
	part.Shape = Enum.PartType.Cylinder
	return part
end

local function ball(house: House, base: CFrame, name: string, x: number, y: number, z: number, across: number, color: Color3, material: Enum.Material?): Part
	local part = piece(house, name, Vector3.new(across, across, across), base * CFrame.new(x, y, z), color, material)
	part.Shape = Enum.PartType.Ball
	return part
end

-- A wedge whose slope climbs `run` studs towards `yaw` (0 = +z, pi/2 = +x).
local function wedge(house: House, base: CFrame, x: number, y0: number, z: number, width: number, rise: number, run: number, yaw: number, color: Color3, material: Enum.Material?)
	local part = Instance.new("WedgePart")
	part.Size = Vector3.new(width, rise, run)
	part.CFrame = base * CFrame.new(x, y0 + rise / 2, z) * CFrame.Angles(0, yaw, 0)
	finish(house, part, "Roof", color, material)
end

-- A pitched roof with its ridge running along x.
local function ridgeAlong(house: House, base: CFrame, x: number, y0: number, z: number, width: number, depth: number, rise: number, color: Color3, material: Enum.Material?)
	wedge(house, base, x, y0, z - depth / 4, width, rise, depth / 2, 0, color, material)
	wedge(house, base, x, y0, z + depth / 4, width, rise, depth / 2, math.pi, color, material)
end

-- A pitched roof with its pointed end facing the street.
local function ridgeFacing(house: House, base: CFrame, x: number, y0: number, z: number, width: number, depth: number, rise: number, color: Color3, material: Enum.Material?)
	wedge(house, base, x - width / 4, y0, z, depth, rise, width / 2, math.pi / 2, color, material)
	wedge(house, base, x + width / 4, y0, z, depth, rise, width / 2, -math.pi / 2, color, material)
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

-- Parts of several styles ------------------------------------------------------

local function pick<T>(list: { T }, i: number): T
	return list[(i - 1) % #list + 1]
end

-- A strip in the front garden (house z = 1), in two halves so the path stays open.
local function frontStrips(house: House, build: (x0: number, x1: number, z: number) -> ())
	build(-house.half, -8, 1)
	build(0.5, if house.lot.kind == "client" then house.half - 2 else house.half, 1)
end

-- A sill, a lintel and two shutters around the front window. None of them cross the glass.
local function windowFrame(house: House, trim: Color3, shutter: Color3?)
	if house.lot.kind == "pawn" then
		return
	end
	local base = house.base
	box(house, base, "Sill", 0.2, 6.8, 2.5, 2.95, 13.45, 14.06, trim)
	box(house, base, "Lintel", 0.2, 6.8, 7.05, 7.5, 13.6, 14.06, trim)
	if shutter then
		box(house, base, "Shutter", -0.95, 0.4, 3, 7, 13.75, 14.06, shutter)
		box(house, base, "Shutter", 6.6, 7.95, 3, 7, 13.75, 14.06, shutter)
	end
end

-- A window on the outside of the left-hand wall, so no house shows a blank side.
local function sideWindow(house: House, pane: Color3, frame: Color3?, material: Enum.Material?)
	local x, mid = -house.half, FRONT_Z + house.depth / 2
	box(house, house.base, "SidePane", x - 0.2, x + 0.1, 3.2, 6.8, mid - 3, mid + 3, pane, material)
	if frame then
		box(house, house.base, "SideFrame", x - 0.12, x + 0.05, 2.85, 7.15, mid - 3.4, mid + 3.4, frame)
	end
end

-- Rustwood: patched up, leaning, and loved -------------------------------------

local RUST_ROOFS = { rgb(150, 82, 60), rgb(92, 96, 104), rgb(122, 100, 72), rgb(105, 70, 68) }
local RUST_PATCHES = { rgb(190, 130, 75), rgb(125, 140, 130), rgb(170, 160, 140) }
local BRICKS = { rgb(140, 84, 70), rgb(122, 92, 80), rgb(150, 110, 84), rgb(108, 80, 76) }
local RUST_WOOD = rgb(128, 98, 70)

local function crookedFence(house: House, base: CFrame, x0: number, x1: number, z: number, seed: number)
	local mid, length = (x0 + x1) / 2, x1 - x0
	local lean = if seed % 2 == 0 then 0.07 else -0.06
	piece(house, "Rail", Vector3.new(length, 0.35, 0.25), base * CFrame.new(mid, 1.7, z) * CFrame.Angles(0, 0, lean * 6 / length), RUST_WOOD, PLANKS)
	for i = 0, 1 do
		local x = x0 + 0.4 + (length - 0.8) * i
		local tilt = lean * (i - 0.3) * 3
		piece(house, "Picket", Vector3.new(0.55, 2.5, 0.35), base * CFrame.new(x, 1.2, z) * CFrame.Angles(0, 0, tilt), RUST_WOOD, PLANKS)
	end
end

local function rustHouse(house: House)
	local base, half, h, depth, i = house.base, house.half, house.height, house.depth, house.index
	local roof = pick(RUST_ROOFS, i)
	local rise = if half > 15 then 7 else 4.5
	local y0, zMid = h + 0.9, FRONT_Z + depth / 2
	ridgeAlong(house, base, 0, y0, zMid, half * 2 + 1.6, depth + 2, rise, roof, SHINGLES)

	-- A mismatched patch, laid flat on the front slope.
	local run = depth / 2 + 1
	local slope = math.atan(rise / run)
	local along = 0.35 + (i % 3) * 0.12 -- how far up the slope
	local patchX = if i % 2 == 0 then half * 0.4 else -half * 0.45
	local y = y0 + rise * along + 0.12 * math.cos(slope)
	local z = zMid - run + run * along - 0.12 * math.sin(slope)
	piece(house, "Patch", Vector3.new(5, 0.18, 3.4), base * CFrame.new(patchX, y, z) * CFrame.Angles(-slope, 0, 0), pick(RUST_PATCHES, i), PLANKS)

	local cx = if i % 2 == 0 then -half * 0.55 else half * 0.55
	box(house, base, "Chimney", cx - 1, cx + 1, y0 + 1, y0 + rise + 1.8, zMid + 1.5, zMid + 3.5, pick(BRICKS, i), BRICK)

	windowFrame(house, rgb(205, 195, 170), pick({ rgb(95, 125, 120), rgb(150, 90, 70), rgb(120, 125, 90) }, i))

	sideWindow(house, rgb(140, 165, 185), nil, GLASS)
	if house.lot.kind ~= "pawn" then
		-- A sheet of tin over the door and name plate, hanging a bit crooked.
		local cframe = base * CFrame.new(-4, 10.35, 12.9) * CFrame.Angles(-0.16, 0, if i % 2 == 0 then 0.04 else -0.04)
		piece(house, "TinHood", Vector3.new(7.4, 0.2, 2.6), cframe, pick(RUST_PATCHES, i + 1), Enum.Material.CorrodedMetal)
	end

	frontStrips(house, function(x0, x1, z)
		crookedFence(house, base, x0, x1, z, i)
	end)

	-- A dented bin, or a pile of old tyres, in the gap on the house's left.
	local x = -half - 3
	if i % 2 == 1 then
		drum(house, base, "Bin", x, 0, 13, 2.4, 3, rgb(95, 115, 105), CONCRETE)
		drum(house, base, "BinLid", x + 0.2, 3.02, 13, 2.8, 0.35, rgb(70, 80, 82))
	else
		for n = 0, 1 do
			drum(house, base, "Tyre", x + n * 0.3 - 0.15, n * 0.8, 13, 3 - n * 0.15, 0.75, rgb(35, 35, 38))
		end
	end
	-- a leaning fence between the neighbours
	crookedFence(house, base * CFrame.new(-half - 4.5, 0, 15.5) * CFrame.Angles(0, math.pi / 2, 0), -13, 13, 0, i)
end

-- Maple Heights: neat, bright and very proud of its lawns ----------------------

local MAPLE_ROOFS = { rgb(178, 72, 62), rgb(70, 100, 150), rgb(92, 92, 100), rgb(72, 130, 110) }
local FLOWERS = { rgb(240, 90, 110), rgb(255, 205, 70), rgb(190, 120, 230), rgb(255, 150, 190) }

local function hedge(house: House, base: CFrame, x0: number, x1: number, z0: number, z1: number, tall: number)
	box(house, base, "Hedge", x0, x1, 0, tall, z0, z1, HEDGE, LEAVES)
end

local function mapleHouse(house: House)
	local base, half, h, depth, i = house.base, house.half, house.height, house.depth, house.index
	local roof = pick(MAPLE_ROOFS, i)
	local y0, zMid = h + 0.9, FRONT_Z + depth / 2
	if i % 2 == 0 then
		ridgeFacing(house, base, 0, y0, zMid, half * 2 + 2, depth + 1.6, 7, roof, TILES)
		box(house, base, "AtticWindow", -1.8, 1.8, y0 + 1.2, y0 + 4, zMid - depth / 2 - 1, zMid - depth / 2 - 0.75, WHITE)
	else
		ridgeAlong(house, base, 0, y0, zMid, half * 2 + 2, depth + 2.4, 6, roof, SHINGLES)
		box(house, base, "Chimney", half * 0.45, half * 0.45 + 2, y0 + 1, y0 + 8, zMid + 1.5, zMid + 3.5, rgb(170, 90, 75), BRICK)
	end
	box(house, base, "Eaves", -half - 0.4, half + 0.4, h - 0.1, h + 0.75, 13.6, 14.1, WHITE)

	-- Porch: a little pointed hood over the name plate, on two slim posts.
	ridgeFacing(house, base, -4, 10.15, 12.4, 8.4, 3.4, 1.8, roof, SHINGLES)
	for _, x in { -7.7, -0.3 } do
		box(house, base, "PorchPost", x - 0.2, x + 0.2, 0, 10.15, 10.9, 11.3, WHITE)
	end

	windowFrame(house, WHITE, roof)
	sideWindow(house, rgb(175, 220, 245), WHITE, GLASS)

	box(house, base, "FlowerBed", 0.3, 7, 0, 0.8, 12.4, 13.9, rgb(120, 80, 55), PLANKS)
	box(house, base, "Flowers", 0.6, 3.6, 0.8, 1.5, 12.7, 13.6, pick(FLOWERS, i), LEAVES)
	box(house, base, "Flowers", 3.7, 6.7, 0.8, 1.35, 12.7, 13.6, pick(FLOWERS, i + 1), LEAVES)

	frontStrips(house, function(x0, x1, z)
		hedge(house, base, x0, x1, z - 0.6, z + 0.6, 1.8)
	end)
	box(house, base, "LetterPost", -8.65, -8.35, 0, 2.6, -0.4, -0.1, WHITE)
	box(house, base, "Letterbox", -9.1, -7.9, 2.6, 3.6, -0.9, 0.4, roof)
	local x = -half - 4
	hedge(house, base, x - 0.7, x + 0.7, 1, 30, 2.4)
	ball(house, base, "Bush", x, 2.2, 1.5, 2.8, HEDGE, LEAVES)
end

-- Neon Bay: bright trims, stripy awnings and the seaside -----------------------

local NEONS = { PINK, CYAN, PURPLE, rgb(255, 210, 60) }

local function neonHouse(house: House)
	local base, half, h, depth, i = house.base, house.half, house.height, house.depth, house.index
	local glow, other = pick(NEONS, i), pick(NEONS, i + 1)
	local back = FRONT_Z + depth
	-- A glowing line all round the flat roof.
	box(house, base, "Trim", -half - 0.4, half + 0.4, h + 0.55, h + 1.3, 13.5, 14.2, glow, NEON)
	box(house, base, "Trim", -half - 0.4, half + 0.4, h + 0.55, h + 1.3, back - 0.2, back + 0.5, glow, NEON)
	for _, x in { -half, half } do
		box(house, base, "Trim", x - 0.45, x + 0.45, h + 0.6, h + 1.25, 14.25, back - 0.25, glow, NEON)
	end
	-- A striped awning above the window.
	for n = 0, 5 do
		local cframe = base * CFrame.new(0.45 + n * 1.22, 8.15, 12.85) * CFrame.Angles(-0.32, 0, 0)
		piece(house, "Awning", Vector3.new(1.22, 0.2, 2.5), cframe, if n % 2 == 0 then glow else WHITE)
	end
	windowFrame(house, other, nil)
	sideWindow(house, WARM, nil, NEON)
	for _, x in { -6.9, -1.1 } do
		box(house, base, "DoorGlow", x - 0.18, x + 0.18, 0, 8.3, 13.7, 14.1, other, NEON)
	end

	-- Something on the roof: a shop sign on most houses, a stack of blocks on the rest.
	local names = { "Disco Pickle", "Glow Fish Diner", "Wobbly Waffle", "Moonlit Mango" }
	local name = names[i]
	if name then
		for _, x in { -6, 6 } do
			box(house, base, "SignLeg", x - 0.25, x + 0.25, h + 1, h + 2.6, 17, 17.5, DARK)
		end
		local board = box(house, base, "RoofSign", -8, 8, h + 2.6, h + 6.2, 16.9, 17.5, rgb(35, 25, 60))
		lettering(board, name, other)
		box(house, base, "SignGlow", -8.3, 8.3, h + 6.2, h + 6.7, 16.8, 17.6, glow, NEON)
	else
		box(house, base, "RoofBox", -half + 3, half - 3, h + 1, h + 4, 18, back - 3, house.lot.color)
		box(house, base, "RoofBoxGlow", -half + 2.6, half - 2.6, h + 4, h + 4.6, 17.6, back - 2.6, other, NEON)
	end
	local x = -half - 4
	box(house, base, "Planter", x - 0.9, x + 0.9, 0, 1.4, 1, 30, rgb(60, 50, 90), CONCRETE)
	box(house, base, "PlanterGlow", x - 0.5, x + 0.5, 1.4, 1.7, 2, 29, glow, NEON)
end


-- Goldcrest: marble, gold and far too much topiary -----------------------------

local GOLD_ROOFS = { rgb(70, 82, 130), rgb(70, 130, 115), rgb(132, 62, 76) }

local function topiary(house: House, base: CFrame, x: number, z: number)
	drum(house, base, "Urn", x, 0, z, 2, 1.4, MARBLE, Enum.Material.Marble)
	ball(house, base, "Topiary", x, 2.5, z, 2.4, HEDGE, LEAVES)
end

local function goldHouse(house: House)
	local base, half, h, depth, i = house.base, house.half, house.height, house.depth, house.index
	local roof = pick(GOLD_ROOFS, i)
	local y0, zMid = h + 0.9, FRONT_Z + depth / 2

	-- Four columns holding up a marble beam, with a pointed pediment on top.
	for _, x in { -half + 1.2, -8.4, 8.6, half - 2.6 } do
		drum(house, base, "Column", x, 0.5, 12.5, 1.3, h - 1.2, MARBLE, Enum.Material.Marble)
		if math.abs(x) > 9 then
			box(house, base, "Plinth", x - 0.9, x + 0.9, 0, 0.5, 11.6, 13.4, GOLD)
		end
	end
	box(house, base, "Beam", -half - 0.6, half + 0.6, h - 0.7, h + 1.25, 11.6, 13.95, MARBLE, Enum.Material.Marble)
	box(house, base, "GoldBand", -half - 0.7, half + 0.7, h + 1.25, h + 1.7, 11.5, 14.05, GOLD, FOIL)
	ridgeFacing(house, base, -1, h + 1.7, 12.8, math.min(half * 1.3, 26), 2.2, 5, MARBLE, Enum.Material.Marble)
	ball(house, base, "Finial", -1, h + 7.5, 12.8, 1.8, GOLD, FOIL)

	if i % 2 == 1 then
		-- A dome on a round drum.
		drum(house, base, "DomeDrum", 0, y0, zMid + 2, 13, 4.5, MARBLE, Enum.Material.Marble)
		ball(house, base, "Dome", 0, y0 + 4.7, zMid + 2, 11.5, roof)
		box(house, base, "Spire", -0.35, 0.35, y0 + 10, y0 + 13.5, zMid + 1.65, zMid + 2.35, GOLD, FOIL)
	else
		ridgeAlong(house, base, 0, h + 1.05, zMid + 2, half * 2 - 3, depth - 5, 7, roof, TILES)
		box(house, base, "RidgeGold", -half + 1.4, half - 1.4, h + 7.7, h + 8.4, zMid + 1.6, zMid + 2.4, GOLD, FOIL)
	end

	windowFrame(house, GOLD, nil)

	-- A marble walk to the door, lying flat.
	box(house, base, "Walk", -6.4, -1.6, 0.04, 0.12, -0.4, 13.8, MARBLE, Enum.Material.Marble)
	frontStrips(house, function(x0, x1, z)
		hedge(house, base, x0, x1, z - 0.7, z + 0.7, 1.6)
	end)
	topiary(house, base, -9.5, 5)
	sideWindow(house, rgb(170, 215, 245), GOLD, GLASS)
	local x = -half - 4
	hedge(house, base, x - 0.8, x + 0.8, 3, 30, 2.6)
	box(house, base, "GatePost", x - 0.9, x + 0.9, 0, 4, 1.8, 3.4, MARBLE, Enum.Material.Marble)
	ball(house, base, "GateOrb", x, 4.8, 2.6, 1.8, GOLD)
end

-- Putting it together ----------------------------------------------------------

local STYLES: { [string]: Facade.Style } = { rustwood = "rust", maple = "maple", neon = "neon", goldcrest = "gold" }
local BUILD: { [string]: (house: House) -> () } = {
	rustwood = rustHouse,
	maple = mapleHouse,
	neon = neonHouse,
	goldcrest = goldHouse,
}

local HouseFronts = {}

-- Dresses one house. `origin` is the house's own frame (see WorldBuilder.buildLot), `index` is
-- its place among the city's homes.
function HouseFronts.build(parent: Instance, lot: Clients.Lot, origin: CFrame, index: number)
	local build = BUILD[lot.city]
	if not build then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "Decor"
	local house: House = {
		folder = folder,
		lot = lot,
		base = origin,
		half = lot.houseSize.X / 2,
		height = lot.houseSize.Y,
		depth = lot.houseSize.Z,
		index = index,
	}
	build(house)
	HouseTrim.build(folder, origin, STYLES[lot.city], {
		half = house.half,
		height = house.height,
		depth = house.depth,
		kind = lot.kind,
		index = index,
	})
	folder.Parent = parent
end

return HouseFronts
