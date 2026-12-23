--!strict
-- The seven kinds of car, as plain numbers: every piece, every dirt patch and the four
-- tyre discs. No engine calls, so it can be tested outside Studio and used by both sides.
--
-- Layout: the car stands at 0,0,0 on y = 0, X = width, Z = length, front faces -Z.
-- Wedges follow Roblox: the upright face is at +Z and the slope rises from front to back.

export type Kind = "hatchback" | "sedan" | "pickup" | "suv" | "sports" | "classic" | "limousine"
export type Shape = "Block" | "Wedge" | "Cylinder"
export type Role = "paint" | "trim" | "glass" | "tyre" | "rim" | "head" | "tail" | "plate"

export type Piece = {
	name: string,
	shape: Shape,
	x: number, y: number, z: number, -- centre
	sx: number, sy: number, sz: number, -- size
	rx: number, ry: number, rz: number, -- degrees, used as CFrame.Angles(rx, ry, rz)
	role: Role,
	solid: boolean, -- true only for the few hull pieces
	text: string?, -- number plates
}

-- A dirt patch: a thin box (local Y points out of the paint), or for tyres a thin
-- cylinder (local X points out sideways).
export type PatchSpot = {
	x: number, y: number, z: number,
	sx: number, sy: number, sz: number,
	rx: number, ry: number, rz: number,
}

-- The measurements that make one kind of car. All heights are above the ground.
type Spec = {
	half: number, -- half the body width
	zf: number, -- front end
	zb: number, -- back end
	bot: number, -- ground clearance
	nose: number, -- height of the front face (the bonnet rises from here)
	belt: number, -- bottom of the windows
	deck: number, -- height of the back end (boot lid, or pickup bed floor)
	roof: number,
	ws0: number, -- windscreen: bottom z
	ws1: number, -- windscreen: top z
	rr1: number, -- back window: top z
	rr0: number, -- back window: bottom z
	cab: number, -- half the cabin width
	wf: number, -- front axle z
	wr: number, -- back axle z
	r: number, -- wheel radius
	bpillars: { number }, -- z of the upright pillars between side windows
	doors: { number }, -- z of the door seams
}

local SPECS: { [Kind]: Spec } = {
	hatchback = { half = 3.2, zf = -5.8, zb = 5.7, bot = 0.9, nose = 2.6, belt = 3.3, deck = 3.3, roof = 5.6, ws0 = -2.3, ws1 = -0.7, rr1 = 4.4, rr0 = 5.55, cab = 3.0, wf = -3.9, wr = 3.6, r = 1.1, bpillars = { 1.3 }, doors = { -2.3, 1.3 } },
	sedan = { half = 3.4, zf = -6.9, zb = 6.9, bot = 0.9, nose = 2.65, belt = 3.3, deck = 3.3, roof = 5.2, ws0 = -2.4, ws1 = -0.6, rr1 = 2.5, rr0 = 4.3, cab = 3.1, wf = -4.6, wr = 4.5, r = 1.15, bpillars = { 0.8 }, doors = { -2.4, 0.8, 3.0 } },
	pickup = { half = 3.4, zf = -6.8, zb = 6.8, bot = 1.25, nose = 3.35, belt = 3.7, deck = 2.95, roof = 5.9, ws0 = -2.6, ws1 = -1.9, rr1 = 1.3, rr0 = 1.3, cab = 3.1, wf = -4.6, wr = 4.3, r = 1.3, bpillars = { 0.55 }, doors = { -2.6, 1.0 } },
	suv = { half = 3.4, zf = -6.3, zb = 6.3, bot = 1.25, nose = 3.15, belt = 3.75, deck = 3.75, roof = 6.0, ws0 = -2.4, ws1 = -1.2, rr1 = 5.7, rr0 = 6.2, cab = 3.15, wf = -4.1, wr = 3.9, r = 1.35, bpillars = { 0.8, 3.4 }, doors = { -2.3, 0.8 } },
	sports = { half = 3.45, zf = -6.7, zb = 6.5, bot = 0.7, nose = 2.25, belt = 2.95, deck = 2.95, roof = 4.3, ws0 = -2.2, ws1 = 0.2, rr1 = 1.6, rr0 = 4.8, cab = 2.85, wf = -4.5, wr = 4.2, r = 1.05, bpillars = { 1.5 }, doors = { -1.8, 1.9 } },
	classic = { half = 3.3, zf = -6.8, zb = 6.9, bot = 0.95, nose = 2.85, belt = 3.35, deck = 3.0, roof = 5.6, ws0 = -1.9, ws1 = -1.0, rr1 = 2.3, rr0 = 3.4, cab = 2.9, wf = -4.6, wr = 4.3, r = 1.2, bpillars = { 0.5 }, doors = { -1.7, 0.6 } },
	limousine = { half = 3.3, zf = -7.2, zb = 7.2, bot = 0.9, nose = 2.65, belt = 3.3, deck = 3.3, roof = 5.2, ws0 = -3.1, ws1 = -1.8, rr1 = 4.2, rr0 = 5.3, cab = 3.0, wf = -5.2, wr = 5.0, r = 1.15, bpillars = { 0.2, 2.2 }, doors = { -1.8, 0.2, 2.2 } },
}

for _, spec in SPECS do
	table.freeze(spec.bpillars)
	table.freeze(spec.doors)
	table.freeze(spec)
end
table.freeze(SPECS)

local CarShapes = {}

CarShapes.KINDS = table.freeze({ "hatchback", "sedan", "pickup", "suv", "sports", "classic", "limousine" }) :: { Kind }

-- Which car each client drives (fits their town and character) and what their plate says.
local CLIENTS: { [string]: { kind: Kind, plate: string } } = {
	dave = { kind = "pickup", plate = "GYM-SOCK" },
	rosa = { kind = "hatchback", plate = "PIG3ONS" },
	tanya = { kind = "suv", plate = "KETCHUP" },
	victor = { kind = "sports", plate = "1-VICTOR" },
	maple_linda = { kind = "suv", plate = "LABEL212" },
	maple_bob = { kind = "pickup", plate = "I-MOW" },
	maple_gus = { kind = "classic", plate = "WAFFLE" },
	maple_hector = { kind = "sedan", plate = "2TH-FLOS" },
	maple_bea = { kind = "classic", plate = "GRAN-PRX" },
	neon_dj = { kind = "hatchback", plate = "WOBBLE" },
	neon_coral = { kind = "suv", plate = "SURF-UP" },
	neon_marco = { kind = "sedan", plate = "40-FLVRS" },
	neon_vera = { kind = "sports", plate = "SO-VOGUE" },
	neon_ray = { kind = "pickup", plate = "ARRR-1" },
	gold_baron = { kind = "limousine", plate = "CRUMB-98" },
	gold_ophelia = { kind = "classic", plate = "DAAARLNG" },
	gold_max = { kind = "sports", plate = "APP-ME" },
	gold_duchess = { kind = "limousine", plate = "HRH-DIRT" },
	gold_mortimer = { kind = "sedan", plate = "TA-DAAA" },
}

for _, client in CLIENTS do
	table.freeze(client)
end
table.freeze(CLIENTS)

function CarShapes.kindOf(clientId: string): Kind
	local client = CLIENTS[clientId]
	return if client then client.kind else "sedan"
end

-- The funny number plate of one client (nil for unknown ids).
function CarShapes.plateOf(clientId: string): string?
	local client = CLIENTS[clientId]
	return if client then client.plate else nil
end

-- Pieces -----------------------------------------------------------------------------

local function piece(list: { Piece }, name: string, shape: Shape, role: Role, x: number, y: number, z: number, sx: number, sy: number, sz: number, solid: boolean?): Piece
	local p: Piece = { name = name, shape = shape, x = x, y = y, z = z, sx = sx, sy = sy, sz = sz, rx = 0, ry = 0, rz = 0, role = role, solid = solid == true }
	table.insert(list, p)
	return p
end

-- A box given by its bottom/top and front/back, centred on x.
local function span(list: { Piece }, name: string, role: Role, width: number, y0: number, y1: number, z0: number, z1: number, solid: boolean?, x: number?): Piece
	return piece(list, name, "Block", role, x or 0, (y0 + y1) / 2, (z0 + z1) / 2, width, y1 - y0, z1 - z0, solid)
end

-- A wedge. backwards = true turns it round so it slopes down towards the back.
local function wedge(list: { Piece }, name: string, role: Role, width: number, y0: number, y1: number, z0: number, z1: number, backwards: boolean, solid: boolean?, x: number?): Piece
	local p = span(list, name, role, width, y0, y1, z0, z1, solid, x)
	p.shape = "Wedge"
	p.ry = if backwards then 180 else 0
	return p
end

-- A thin bar lying along a sloped window edge (a roof pillar).
local function pillar(list: { Piece }, x: number, y0: number, z0: number, y1: number, z1: number)
	local rise, run = y1 - y0, z1 - z0
	local p = piece(list, "Pillar", "Block", "paint", x, (y0 + y1) / 2, (z0 + z1) / 2, 0.22, 0.2, math.sqrt(rise * rise + run * run))
	p.rx = -math.deg(math.atan2(rise, run))
end

-- A wheel-shaped piece facing forwards or backwards (round lamps, the spare wheel).
local function disc(list: { Piece }, name: string, role: Role, x: number, y: number, z: number, thick: number, across: number)
	local p = piece(list, name, "Cylinder", role, x, y, z, thick, across, across)
	p.ry = 90
end

-- Where the wheel arches begin and end, and how high they reach.
local function arches(s: Spec): (number, number)
	return s.r + 0.14, s.r * 2 + 0.1
end

local ROUND_LAMPS: { [Kind]: boolean } = { pickup = true, classic = true }

function CarShapes.full(kind: Kind, plate: string?): { Piece }
	local s = SPECS[kind]
	local g, arch = arches(s)
	local list: { Piece } = {}
	local half, wide, zf, zb = s.half, s.half * 2, s.zf, s.zb
	local nose, belt, deck, bot = s.nose, s.belt, s.deck, s.bot
	local cabTop = s.roof - 0.3
	local pickup = kind == "pickup"
	local bend = if pickup then s.rr0 else s.wr - g

	-- Hull: front end, the two wheel arches, the middle and the back end.
	span(list, "Body", "paint", wide, bot, belt, s.wf + g, bend, true)
	span(list, "FrontEnd", "paint", wide, bot, nose, zf, s.wf - g, true)
	span(list, "FrontArch", "paint", wide, arch, nose, s.wf - g, s.wf + g, true)
	if bend < s.wr - g then
		span(list, "BedFront", "paint", wide, bot, deck, bend, s.wr - g, true)
	end
	span(list, "BackArch", "paint", wide, arch, deck, s.wr - g, s.wr + g, true)
	span(list, "BackEnd", "paint", wide, bot, deck, s.wr + g, zb, true)
	wedge(list, "Bonnet", "paint", wide, nose, belt, zf, s.wf + g, false, true)

	-- Dark wheel wells, so you never see through under the arches.
	span(list, "Well", "trim", wide - 2.2, bot, arch, s.wf - g, s.wf + g)
	span(list, "Well", "trim", wide - 2.2, bot, arch, s.wr - g, s.wr + g)

	-- Cabin: tinted glass, a painted roof and sloped front and back windows.
	span(list, "Cabin", "glass", s.cab * 2, belt, cabTop, s.ws1, s.rr1, true)
	-- The roof panel is not solid, so a high roof can still be washed from the pavement.
	span(list, "Roof", "paint", s.cab * 2 + 0.1, cabTop, s.roof, s.ws1 - 0.15, s.rr1 + 0.15)
	wedge(list, "Windscreen", "glass", s.cab * 2, belt, cabTop, s.ws0, s.ws1, false, true)
	if s.rr0 > s.rr1 then
		wedge(list, "RearWindow", "glass", s.cab * 2, belt, cabTop, s.rr1, s.rr0, true, true)
	end
	for _, x in { -s.cab, s.cab } do
		pillar(list, x, belt, s.ws0, cabTop + 0.1, s.ws1)
		if s.rr0 > s.rr1 then
			pillar(list, x, cabTop + 0.1, s.rr1, belt, s.rr0)
		end
	end
	for _, z in s.bpillars do
		span(list, "Pillar", "paint", s.cab * 2 + 0.08, belt, cabTop, z - 0.14, z + 0.14)
	end

	-- Wheels and rims.
	local rimSize = if kind == "classic" then s.r * 1.5 else s.r * 1.25
	for _, z in { s.wf, s.wr } do
		for _, side in { -1, 1 } do
			piece(list, "Wheel", "Cylinder", "tyre", side * (half - 0.45), s.r, z, 1, s.r * 2, s.r * 2)
		end
		-- One hub right through: its two ends are the rims.
		piece(list, "Rim", "Cylinder", "rim", 0, s.r, z, wide + 0.24, rimSize, rimSize)
	end
	-- The lip over each wheel: one bar right across shows on both sides.
	local flare = if pickup or kind == "suv" or kind == "classic" then 0.3 else 0.04
	local lip: Role = if pickup or kind == "classic" then "paint" else "trim"
	for _, z in { s.wf, s.wr } do
		span(list, "Arch", lip, wide + flare, arch - 0.02, arch + 0.2, z - g - 0.05, z + g + 0.05)
	end

	-- Front: bumper, grille, lamps and plate.
	local chrome: Role = if kind == "classic" or kind == "limousine" then "rim" else "trim"
	local lampY = nose - 0.4
	span(list, "Bumper", chrome, wide + 0.1, bot - 0.05, bot + 0.55, zf - 0.22, zf + 0.1)
	span(list, "Bumper", chrome, wide + 0.1, bot - 0.05, bot + 0.55, zb - 0.1, zb + 0.22)
	local grilleWide = if kind == "sports" then 2.2 elseif kind == "classic" then 3.4 else 2.8
	span(list, "Grille", if kind == "classic" or kind == "limousine" then "rim" else "trim", grilleWide, lampY - 0.38, lampY + 0.32, zf - 0.02, zf + 0.1)
	for _, side in { -1, 1 } do
		local x = side * (half - 0.75)
		if ROUND_LAMPS[kind] then
			disc(list, "HeadLight", "head", x, lampY, zf - 0.04, 0.2, 0.85)
		else
			span(list, "HeadLight", "head", 1.15, lampY - 0.22, lampY + 0.25, zf - 0.04, zf + 0.1, false, x)
		end
	end
	local plateZ = span(list, "Plate", "plate", 1.9, bot + 0.02, bot + 0.5, zf - 0.26, zf - 0.2)
	plateZ.text = plate or "DIRTY-1"

	-- Back: lamps, plate and exhaust. (A pickup's are on the tailgate.)
	local tailTop = if pickup then deck + 0.85 else deck - 0.12
	for _, side in { -1, 1 } do
		local x = side * (half - 0.55)
		if kind == "hatchback" or kind == "suv" then
			span(list, "TailLight", "tail", 0.8, deck - 0.45, deck + 0.55, zb - 0.1, zb + 0.05, false, x)
		elseif kind == "classic" then
			span(list, "TailLight", "tail", 0.42, deck - 0.3, deck + 0.75, zb - 0.1, zb + 0.08, false, side * (half - 0.25))
		else
			span(list, "TailLight", "tail", 1.0, tailTop - 0.55, tailTop, zb - 0.1, zb + 0.05, false, x)
		end
	end
	local back = span(list, "Plate", "plate", 1.9, tailTop - 0.55, tailTop - 0.03, zb, zb + 0.07)
	back.text = plateZ.text
	if pickup or kind == "hatchback" or kind == "sedan" or kind == "sports" then
		disc(list, "Exhaust", "rim", half - 1.0, bot - 0.1, zb - 0.1, 0.7, 0.4)
	end

	-- Mirrors, door seams and handles.
	for _, side in { -1, 1 } do
		span(list, "Mirror", "paint", 0.55, belt + 0.02, belt + 0.55, s.ws0 + 0.1, s.ws0 + 0.5, false, side * math.min(half + 0.02, 3.42))
	end
	for i, z in s.doors do
		span(list, "Seam", "trim", wide + 0.05, math.max(bot, arch - 1.2) + 0.1, belt - 0.02, z - 0.04, z + 0.04)
		-- Handles go on the doors, not on the back panel.
		local handles = if pickup or kind == "suv" then 1 elseif kind == "sports" then 0 else 2
		if i <= handles then
			span(list, "Handle", "rim", wide + 0.1, belt - 0.55, belt - 0.4, z + 0.3, z + 0.9)
		end
	end

	-- What makes each kind itself.
	if kind == "hatchback" then
		span(list, "Spoiler", "paint", s.cab * 2 - 0.4, cabTop + 0.02, cabTop + 0.22, s.rr1, s.rr1 + 0.75)
	elseif kind == "pickup" then
		for _, side in { -1, 1 } do
			span(list, "BedSide", "paint", 0.3, deck, deck + 0.95, s.rr0, zb, true, side * (half - 0.15))
		end
		span(list, "Step", "trim", wide + 0.6, bot - 0.05, bot + 0.2, s.wf + g + 0.04, s.wr - g - 0.04)
		span(list, "Tailgate", "paint", wide - 0.6, deck, deck + 0.95, zb - 0.3, zb, true)
		span(list, "CabBack", "paint", s.cab * 2 - 0.1, belt, belt + 0.7, s.rr1 - 0.2, s.rr1 + 0.02)
	elseif kind == "suv" then
		for _, side in { -1, 1 } do
			span(list, "RoofRail", "rim", 0.22, s.roof - 0.02, s.roof + 0.28, s.ws1 + 0.3, s.rr1 - 0.3, false, side * (s.cab - 0.35))
		end
		span(list, "Cladding", "trim", wide + 0.16, bot - 0.03, bot + 0.4, s.wf + g + 0.04, s.wr - g - 0.04)
		disc(list, "Spare", "tyre", 0, deck - 0.65, zb + 0.3, 0.5, 2.2)
		disc(list, "SpareRim", "rim", 0, deck - 0.65, zb + 0.56, 0.08, 1.1)
	elseif kind == "sports" then
		span(list, "Wing", "paint", wide - 0.5, deck + 0.75, deck + 0.95, zb - 0.85, zb)
		span(list, "WingFoot", "trim", 1.4, deck, deck + 0.75, zb - 0.6, zb - 0.35)
		span(list, "Vent", "trim", wide + 0.04, 1.5, 2.2, s.wr - g - 0.9, s.wr - g - 0.3)
		span(list, "Splitter", "trim", wide, bot - 0.2, bot, zf - 0.25, zf + 0.8)
		disc(list, "Exhaust", "rim", -(half - 1.0), bot - 0.1, zb - 0.1, 0.7, 0.45)
		span(list, "TailPanel", "trim", wide - 0.3, deck - 0.75, deck - 0.05, zb - 0.1, zb + 0.02)
	elseif kind == "classic" then
		for _, side in { -1, 1 } do
			wedge(list, "Fin", "paint", 0.4, deck, deck + 0.95, zb - 2.6, zb, false, false, side * (half - 0.25))
		end
		span(list, "Step", "rim", wide + 0.6, bot - 0.05, bot + 0.2, s.wf + g + 0.04, s.wr - g - 0.04)
		wedge(list, "Ornament", "rim", 0.16, nose + 0.05, nose + 0.45, zf + 0.35, zf + 0.95, false)
		span(list, "Chrome", "rim", wide + 0.1, arch - 0.5, arch - 0.38, s.wf + g + 0.04, s.wr - g - 0.04)
	elseif kind == "limousine" then
		span(list, "Chrome", "rim", wide + 0.1, bot + 0.55, bot + 0.68, s.wf + g + 0.04, s.wr - g - 0.04)
		span(list, "Pole", "rim", 0.08, nose, nose + 1.3, zf + 0.5, zf + 0.58, false, half - 0.5)
		span(list, "Flag", "tail", 0.06, nose + 0.85, nose + 1.3, zf + 0.58, zf + 1.3, false, half - 0.5)
	end
	return list
end

-- Dirt patches -----------------------------------------------------------------------

local OFFSET = 0.06 -- how far a patch floats off the surface
local THICK = 0.1
local SMALL = 0.3 -- rectangles thinner than this get no patches

-- One flat (or sloped) rectangle of paint or glass.
type Face = {
	to: "left" | "right" | "up" | "front" | "back" | "frontSlope" | "backSlope",
	x: number, y: number, z: number, -- centre, on the surface
	u: number, -- size across (for the sides: the height)
	w: number, -- size along (for the sides: the length)
	inset: number,
	tilt: number, -- degrees, for slopes
}

local function faces(kind: Kind): { Face }
	local s = SPECS[kind]
	local g, arch = arches(s)
	local half, zf, zb = s.half, s.zf, s.zb
	local nose, belt, deck, bot = s.nose, s.belt, s.deck, s.bot
	local cabTop = s.roof - 0.3
	local pickup = kind == "pickup"
	local bend = if pickup then s.rr0 else s.wr - g
	local list: { Face } = {}
	local function add(to: any, x: number, y: number, z: number, u: number, w: number, inset: number?, tilt: number?)
		table.insert(list, { to = to, x = x, y = y, z = z, u = u, w = w, inset = inset or 0.08, tilt = tilt or 0 })
	end

	-- Sides, one panel at a time so the door seams show between them.
	local function side(y0: number, y1: number, z0: number, z1: number, x: number, inset: number?)
		if y1 - y0 >= SMALL and z1 - z0 >= SMALL then
			add("right", x, (y0 + y1) / 2, (z0 + z1) / 2, y1 - y0, z1 - z0, inset)
			add("left", -x, (y0 + y1) / 2, (z0 + z1) / 2, y1 - y0, z1 - z0, inset)
		end
	end
	local low = bot
	if pickup or kind == "classic" then
		low = bot + 0.2 -- the side step
	elseif kind == "suv" then
		low = bot + 0.4 -- the dark cladding
	end
	side(bot + 0.55, nose, zf, s.wf - g, half)
	side(arch + 0.2, nose, s.wf - g, s.wf + g, half)
	local from = s.wf + g
	for _, seam in s.doors do
		if seam > from + 0.5 and seam < bend - 0.5 then
			side(low, belt, from, seam, half, 0.09)
			from = seam
		end
	end
	side(low, belt, from, bend, half, 0.09)
	local backTop = if pickup then deck + 0.95 else deck
	side(low, backTop, bend, s.wr - g, half)
	side(arch + 0.2, backTop, s.wr - g, s.wr + g, half)
	side(bot + 0.55, backTop, s.wr + g, zb, half)

	-- Side windows.
	local from2 = s.ws1
	for _, z in s.bpillars do
		side(belt, cabTop, from2, z, s.cab, 0.2)
		from2 = z
	end
	side(belt, cabTop, from2, s.rr1, s.cab, 0.2)

	-- Bonnet, the shelf in front of the windscreen, roof and boot.
	local rise, run = belt - nose, s.wf + g - zf
	add("frontSlope", 0, (nose + belt) / 2, zf + run / 2, half * 2, math.sqrt(rise * rise + run * run), 0.1, math.deg(math.atan2(rise, run)))
	if s.ws0 - (s.wf + g) >= SMALL then
		add("up", 0, belt, (s.wf + g + s.ws0) / 2, half * 2, s.ws0 - s.wf - g)
	end
	add("up", 0, s.roof, (s.ws1 + s.rr1) / 2, s.cab * 2, s.rr1 - s.ws1, 0.15)
	if pickup then
		add("up", 0, deck, (s.rr0 + zb - 0.3) / 2, half * 2 - 0.6, zb - 0.3 - s.rr0, 0.1)
	elseif zb - s.rr0 >= 0.5 then
		local top = if kind == "classic" then half * 2 - 1 else half * 2
		-- Cars with a lower boot than windows: the middle shelf is higher than the boot lid.
		local front = if deck < belt then bend else s.rr0
		add("up", 0, deck, (front + zb) / 2, top, zb - front, 0.1)
	end

	-- Windscreen and back window.
	local wrise, wrun = cabTop - belt, s.ws1 - s.ws0
	add("frontSlope", 0, (belt + cabTop) / 2, (s.ws0 + s.ws1) / 2, s.cab * 2, math.sqrt(wrise * wrise + wrun * wrun), 0.22, math.deg(math.atan2(wrise, wrun)))
	if s.rr0 > s.rr1 then
		local rrun = s.rr0 - s.rr1
		add("backSlope", 0, (belt + cabTop) / 2, (s.rr1 + s.rr0) / 2, s.cab * 2, math.sqrt(wrise * wrise + rrun * rrun), 0.22, math.deg(math.atan2(wrise, rrun)))
	else
		add("back", 0, (belt + cabTop) / 2, s.rr1, s.cab * 2, cabTop - belt, 0.25)
	end

	-- Front face, under the lamps; back face, under the lamps (or round the spare wheel).
	local lampY = nose - 0.4
	add("front", 0, (bot + 0.55 + lampY - 0.38) / 2, zf, half * 2, lampY - 0.38 - bot - 0.55, 0.02)
	local tailTop = if pickup then deck + 0.85 else deck - 0.12
	local under = if kind == "hatchback" or kind == "suv" then deck - 0.5 else tailTop - 0.58
	if kind == "suv" then
		for _, x in { -(half + 1.15) / 2, (half + 1.15) / 2 } do
			add("back", x, (bot + 0.55 + under) / 2, zb, half - 1.15, under - bot - 0.55, 0.04)
		end
	else
		add("back", 0, (bot + 0.55 + under) / 2, zb, half * 2, under - bot - 0.55, 0.02)
	end
	return list
end

-- Cuts every face into tiles of about `tile` studs.
local function tiles(list: { Face }, tile: number): { PatchSpot }
	local spots: { PatchSpot } = {}
	for _, f in list do
		local u, w = f.u - 2 * f.inset, f.w - 2 * f.inset
		if u <= 0.1 or w <= 0.1 then
			continue
		end
		local nu, nw = math.max(1, math.ceil(u / tile - 0.15)), math.max(1, math.ceil(w / tile - 0.15))
		local du, dw = u / nu, w / nw
		for i = 1, nu do
			local a = -u / 2 + (i - 0.5) * du
			for j = 1, nw do
				local b = -w / 2 + (j - 0.5) * dw
				local spot: PatchSpot = { x = f.x, y = f.y, z = f.z, sx = du, sy = THICK, sz = dw, rx = 0, ry = 0, rz = 0 }
				if f.to == "right" or f.to == "left" then
					local out = if f.to == "right" then 1 else -1
					spot.rz = -90 * out
					spot.x += out * OFFSET
					spot.y += a
					spot.z += b
				elseif f.to == "up" then
					spot.x += a
					spot.y += OFFSET
					spot.z += b
				elseif f.to == "front" or f.to == "back" then
					local out = if f.to == "back" then 1 else -1
					spot.rx = 90 * out
					spot.x += a
					spot.y += b
					spot.z += out * OFFSET
				else
					-- A slope: b runs up or down it, and the patch floats off along its normal.
					local lean = math.rad(f.tilt) * (if f.to == "backSlope" then 1 else -1)
					local c, sn = math.cos(lean), math.sin(lean)
					spot.rx = math.deg(lean)
					spot.x += a
					spot.y += -sn * b + c * OFFSET
					spot.z += c * b + sn * OFFSET
				end
				table.insert(spots, spot)
			end
		end
	end
	return spots
end

local patchCache: { [Kind]: { PatchSpot } } = {}

-- The body patches, always in the same order. The tile size is picked per kind so that
-- every car takes about as long to clean as every other one.
function CarShapes.patches(kind: Kind): { PatchSpot }
	local cached = patchCache[kind]
	if cached then
		return cached
	end
	local list = faces(kind)
	local tile = 2.2
	local spots = tiles(list, tile)
	while #spots < 138 and tile > 0.8 do
		tile -= 0.01
		spots = tiles(list, tile)
	end
	for _, spot in spots do
		table.freeze(spot)
	end
	table.freeze(spots)
	patchCache[kind] = spots
	return spots
end

-- The four grimy discs, one on each wheel.
function CarShapes.tyres(kind: Kind): { PatchSpot }
	local s = SPECS[kind]
	local x = s.half + 0.22
	local across = s.r * 1.6
	local list: { PatchSpot } = {}
	for _, side in { -1, 1 } do
		for _, z in { s.wf, s.wr } do
			local spot: PatchSpot = { x = side * x, y = s.r, z = z, sx = 0.1, sy = across, sz = across, rx = 0, ry = 0, rz = 0 }
			table.insert(list, spot)
		end
	end
	return list
end

-- A cheap version for traffic: a handful of pieces, still recognisable.
function CarShapes.lowDetail(kind: Kind, tiny: boolean): { Piece }
	local s = SPECS[kind]
	local g = arches(s)
	local list: { Piece } = {}
	local wide = s.half * 2
	local cabTop = s.roof - 0.3
	local low = s.bot + 0.25
	span(list, "Body", "paint", wide, low, s.nose, s.zf, s.zb, true)
	local shoulder = if kind == "pickup" then s.rr0 else s.zb
	span(list, "Shoulder", "paint", wide, s.nose, s.belt, s.wf + g, shoulder)
	wedge(list, "Bonnet", "paint", wide, s.nose, s.belt, s.zf, s.wf + g, false)
	span(list, "Cabin", "glass", s.cab * 2, s.belt, cabTop, s.ws1, s.rr1)
	span(list, "Roof", "paint", s.cab * 2 + 0.1, cabTop, s.roof, s.ws1 - 0.15, s.rr1 + 0.15)
	wedge(list, "Windscreen", "glass", s.cab * 2, s.belt, cabTop, s.ws0, s.ws1, false)
	if s.rr0 > s.rr1 then
		wedge(list, "RearWindow", "glass", s.cab * 2, s.belt, cabTop, s.rr1, s.rr0, true)
	end
	for _, z in { s.wf, s.wr } do
		if tiny then
			piece(list, "Axle", "Cylinder", "tyre", 0, s.r, z, wide + 0.2, s.r * 2, s.r * 2)
		else
			for _, side in { -1, 1 } do
				piece(list, "Wheel", "Cylinder", "tyre", side * (s.half - 0.35), s.r, z, 0.9, s.r * 2, s.r * 2)
			end
		end
	end
	span(list, "head", "head", wide - 0.8, s.nose - 0.6, s.nose - 0.15, s.zf - 0.05, s.zf + 0.05)
	span(list, "tail", "tail", wide - 0.8, s.nose - 0.6, s.nose - 0.15, s.zb - 0.05, s.zb + 0.05)
	if not tiny and #list < 14 then
		if kind == "pickup" then
			span(list, "Tailgate", "paint", wide, s.nose, s.deck + 0.95, s.zb - 0.4, s.zb - 0.06)
		elseif kind == "suv" then
			disc(list, "Spare", "tyre", 0, s.deck - 0.65, s.zb + 0.3, 0.5, 2.2)
		elseif kind == "sports" then
			span(list, "Wing", "paint", wide - 0.5, s.deck + 0.55, s.deck + 0.75, s.zb - 0.85, s.zb)
		elseif kind == "classic" then
			span(list, "Fins", "paint", wide - 0.2, s.deck, s.deck + 0.5, s.zb - 1.2, s.zb)
		end
	end
	return list
end

-- Bumper to bumper.
function CarShapes.length(kind: Kind): number
	local s = SPECS[kind]
	return s.zb - s.zf + 0.48
end

return table.freeze(CarShapes)
