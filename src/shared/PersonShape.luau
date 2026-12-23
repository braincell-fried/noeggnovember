--!strict
-- What every person looks like and how they move, as plain numbers. No engine calls, so it can be
-- tested outside Studio. PersonRig turns it into parts.
--
-- Space: the root is at 0,0,0, three studs above the feet. The person faces -Z. Sizes are studs,
-- piece angles are degrees (CFrame.Angles order), pose angles are radians.

export type RGB = { r: number, g: number, b: number } -- 0..255
export type Shape = "Block" | "Ball" | "Cylinder" -- a Ball may be stretched (an egg shape)

-- One flat shape painted on the face. x, y, w, h are fractions of the face plate (or of the parent
-- mark), x to the right and y down as you look at the person. round 1 = fully rounded ends.
export type Mark = {
	name: string,
	parent: string?,
	x: number,
	y: number,
	w: number,
	h: number,
	round: number,
	rot: number,
	alpha: number, -- 0 solid, 1 invisible
	color: RGB,
}

export type Piece = {
	name: string,
	shape: Shape,
	x: number,
	y: number,
	z: number,
	sx: number,
	sy: number,
	sz: number,
	rx: number,
	ry: number,
	rz: number,
	color: RGB,
	joint: string?, -- the joint it moves with; none = fixed to the root
	face: { Mark }?, -- only the invisible face plate has this
}

-- x, y, z is the point the joint turns around. Parents come before their children.
export type Joint = { name: string, parent: string?, x: number, y: number, z: number }

export type Figure = { pieces: { Piece }, joints: { Joint } }
export type Style = { shirt: RGB?, hair: RGB?, purse: RGB?, low: boolean? } -- low = at most 8 pieces
export type State = "idle" | "walk" | "talk" | "angry" | "wave"
export type Angles = { rx: number, ry: number, rz: number }

local PersonShape = {}

-- Locks a table so shared data cannot be changed by accident.
local function frozen<T>(value: T): T
	table.freeze(value :: any)
	return value
end

local function rgb(r: number, g: number, b: number): RGB
	return frozen({ r = r, g = g, b = b })
end

local function shade(c: RGB, factor: number): RGB
	return rgb(math.min(255, c.r * factor), math.min(255, c.g * factor), math.min(255, c.b * factor))
end

local SKINS = frozen({
	rgb(255, 214, 180), rgb(240, 194, 155), rgb(224, 172, 128), rgb(198, 140, 98), rgb(160, 106, 72), rgb(114, 76, 54),
})
local HAIRS = frozen({
	rgb(45, 32, 28), rgb(86, 55, 35), rgb(140, 88, 46), rgb(198, 155, 90), rgb(160, 70, 40), rgb(28, 26, 30),
})
local GREYS = frozen({ rgb(205, 205, 210), rgb(165, 165, 172), rgb(235, 232, 225) })
local SHIRTS = frozen({
	rgb(72, 126, 190), rgb(196, 80, 72), rgb(94, 152, 100), rgb(224, 170, 66), rgb(140, 100, 170),
	rgb(70, 160, 165), rgb(232, 226, 214), rgb(220, 120, 140), rgb(100, 112, 130), rgb(228, 134, 70),
})
local TROUSERS = frozen({
	rgb(58, 74, 112), rgb(70, 66, 74), rgb(120, 100, 76), rgb(44, 46, 56), rgb(100, 116, 140), rgb(150, 134, 104),
})
local SHOES = frozen({ rgb(70, 46, 34), rgb(34, 32, 36), rgb(225, 225, 228), rgb(150, 60, 50), rgb(92, 74, 56) })

local DARK = rgb(42, 30, 30)
local WHITE = rgb(255, 255, 255)

type Traits = {
	height: number, -- scale, 1 = head top 5.3 studs
	width: number,
	skin: RGB,
	hairStyle: string,
	hair: RGB,
	shirt: RGB,
	trousers: RGB,
	shoes: RGB,
	skirt: boolean,
	longSleeves: boolean,
	hat: string?,
	hatColor: RGB,
	glasses: string?, -- "round" or "shades"
	moustache: boolean,
	beard: boolean,
	lips: RGB?,
	accent: RGB?, -- tie, scarf or belt
	accentKind: string?,
}

-- The game's best-known people get hand-picked looks; everything else comes from the name.
local SPECIAL: { [string]: { [string]: any } } = {
	["Rosa"] = { height = 0.94, width = 1.04, skin = SKINS[2], hairStyle = "bun", hair = GREYS[1], glasses = "round",
		moustache = false, beard = false, skirt = true, longSleeves = true, lips = rgb(188, 78, 96), accent = rgb(245, 238, 222), accentKind = "scarf" },
	["Victor"] = { height = 1.05, width = 0.98, skin = SKINS[3], hairStyle = "slick", hair = HAIRS[2], skirt = false,
		longSleeves = true, hat = false, glasses = false, moustache = true, beard = false,
		trousers = rgb(48, 52, 70), shoes = SHOES[1], accent = rgb(176, 40, 52), accentKind = "tie" },
	["Lucky"] = { height = 1.0, width = 0.95, skin = SKINS[3], hairStyle = "slick", hair = HAIRS[6], skirt = false,
		longSleeves = true, hat = "flatcap", hatColor = rgb(70, 62, 60), glasses = "shades", moustache = false,
		beard = false, accent = rgb(232, 190, 60), accentKind = "tie" },
	["Big Dave"] = { height = 1.06, width = 1.3, skin = SKINS[2], hairStyle = "ring", hair = HAIRS[3], skirt = false,
		longSleeves = false, hat = "cap", hatColor = rgb(190, 60, 48), glasses = false, beard = true,
		moustache = false, trousers = TROUSERS[1], shoes = SHOES[5] },
	["Penny Plum"] = { height = 0.97, width = 1.0, skin = SKINS[1], hairStyle = "bob", hair = HAIRS[5],
		skirt = true, longSleeves = false, hat = false, glasses = "round", moustache = false, beard = false, lips = rgb(160, 60, 120),
		accent = rgb(120, 60, 130), accentKind = "scarf" },
	["Madame Fizz"] = { height = 1.02, width = 1.05, skin = SKINS[5], hairStyle = "afro", hair = rgb(120, 60, 200),
		skirt = true, longSleeves = false, hat = false, glasses = false, moustache = false, beard = false,
		lips = rgb(220, 50, 130), shoes = rgb(60, 200, 230) },
	["Grandpa Gus"] = { height = 0.96, width = 1.06, skin = SKINS[2], hairStyle = "ring", hair = GREYS[3],
		skirt = false, longSleeves = true, hat = false, glasses = "round", moustache = true, beard = false,
		accent = rgb(244, 240, 228), accentKind = "collar" },
	["Tanya"] = { height = 0.98, width = 0.94, skin = SKINS[4], hairStyle = "ponytail", hair = HAIRS[1],
		skirt = false, longSleeves = false, hat = false, glasses = false, moustache = false, beard = false,
		lips = rgb(176, 82, 88) },
	["The Duchess"] = { hairStyle = "bun", skirt = true, glasses = false, moustache = false, beard = false,
		lips = rgb(180, 50, 70) },
	["DJ Wobble"] = { hairStyle = "afro", skirt = false, glasses = "shades" },
}

-- A small random generator seeded from the name, so the same name is always the same person.
local function generator(name: string): () -> number
	local seed = 2166
	for index = 1, #name do
		seed = (seed * 131 + string.byte(name, index)) % 2147483647
	end
	return function(): number
		seed = (seed * 48271) % 2147483647
		return seed / 2147483647
	end
end

local function traits(name: string, style: Style): Traits
	local random = generator(name)
	for _ = 1, 4 do
		random()
	end
	local function pick<T>(list: { T }): T
		return list[math.floor(random() * #list) % #list + 1]
	end

	local senior = random() < 0.25
	local feminine = random() < 0.5
	local hairStyles = if feminine
		then { "long", "bob", "bun", "ponytail", "afro" }
		else { "short", "short", "slick", "ring", "afro" }
	local hatRoll, glassesRoll = random(), random()
	local t: Traits = {
		height = 0.94 + random() * 0.12,
		width = 0.92 + random() * 0.18,
		skin = pick(SKINS),
		hairStyle = pick(hairStyles),
		hair = if senior then pick(GREYS) else pick(HAIRS),
		shirt = pick(SHIRTS),
		trousers = pick(TROUSERS),
		shoes = pick(SHOES),
		skirt = feminine and random() < 0.5,
		longSleeves = random() < 0.5,
		hat = if hatRoll < 0.1 then "cap" elseif hatRoll < 0.15 then "sunhat" elseif hatRoll < 0.2 then "beanie" else nil,
		hatColor = pick(SHIRTS),
		glasses = if glassesRoll < (if senior then 0.6 else 0.15) then "round" else nil,
		moustache = not feminine and random() < 0.2,
		beard = not feminine and random() < 0.15,
		lips = if feminine then rgb(182, 88, 96) else nil,
		accent = pick(SHIRTS),
		accentKind = if random() < 0.35 then "collar" else nil,
	}
	local special = SPECIAL[name]
	if special then
		local fields = t :: any
		for key, value in special do
			fields[key] = if value == false and (key == "hat" or key == "glasses") then nil else value
		end
	end
	t.shirt = style.shirt or t.shirt
	t.hair = style.hair or t.hair
	return t
end

-- Head centre and size, measured from the feet before scaling.
local HEAD_Y, HEAD_X, HEAD_H, HEAD_Z = 4.65, 1.2, 1.3, 1.14
local FACE_W, FACE_H = 0.96, 0.9

local function faceMarks(t: Traits): { Mark }
	local marks: { Mark } = {}
	local function mark(name: string, x: number, y: number, w: number, h: number, color: RGB, extra: { [string]: any }?)
		local m = { name = name, x = x, y = y, w = w, h = h, round = 1, rot = 0, alpha = 0, color = color } :: any
		if extra then
			for key, value in extra do
				m[key] = value
			end
		end
		table.insert(marks, frozen(m))
	end

	mark("CheekL", 0.19, 0.64, 0.17, 0.1, rgb(240, 110, 110), { alpha = 0.6 })
	mark("CheekR", 0.81, 0.64, 0.17, 0.1, rgb(240, 110, 110), { alpha = 0.6 })
	if t.beard then
		mark("Beard", 0.5, 0.82, 0.74, 0.34, t.hair)
	end
	local shades = t.glasses == "shades"
	if t.glasses == "round" then
		-- a dark ring with a skin-coloured middle reads as a frame
		for _, side in { -1, 1 } do
			local x = 0.5 + side * 0.19
			mark("Frame" .. (if side < 0 then "L" else "R"), x, 0.47, 0.3, 0.32, rgb(90, 70, 60))
			mark("Lens" .. (if side < 0 then "L" else "R"), x, 0.47, 0.25, 0.27, t.skin)
		end
		mark("Bridge", 0.5, 0.45, 0.1, 0.035, rgb(90, 70, 60))
	end
	for _, side in { -1, 1 } do
		local x = 0.5 + side * 0.19
		local s = if side < 0 then "L" else "R"
		mark("Eye" .. s, x, 0.47, 0.13, 0.19, DARK)
		mark("Glint" .. s, 0.66, 0.28, 0.38, 0.26, WHITE, { parent = "Eye" .. s })
		mark("Brow" .. s, x, 0.29, 0.19, 0.05, shade(t.hair, 0.75), { rot = side * 7 })
	end
	if shades then
		for _, side in { -1, 1 } do
			mark("Shade" .. (if side < 0 then "L" else "R"), 0.5 + side * 0.19, 0.47, 0.29, 0.22, rgb(25, 25, 32))
		end
		mark("Bridge", 0.5, 0.42, 0.14, 0.04, rgb(25, 25, 32))
	end
	mark("Nose", 0.5, 0.61, 0.11, 0.09, shade(t.skin, 0.86))
	if t.moustache then
		mark("StacheL", 0.43, 0.69, 0.19, 0.08, t.hair, { rot = -12 })
		mark("StacheR", 0.57, 0.69, 0.19, 0.08, t.hair, { rot = 12 })
	end
	local lip = t.lips or (if t.beard then rgb(236, 170, 150) else rgb(146, 62, 62))
	mark("Mouth", 0.5, 0.78, 0.17, 0.055, lip)
	mark("SmileL", 0.39, 0.76, 0.1, 0.05, lip, { rot = 36 })
	mark("SmileR", 0.61, 0.76, 0.1, 0.05, lip, { rot = -36 })
	return frozen(marks)
end

function PersonShape.figure(name: string, style: Style): Figure
	local t = traits(name, style)
	local k, w = t.height, t.width
	local low = style.low == true
	local pieces: { Piece } = {}
	local joints: { Joint } = {}

	-- Positions are given from the feet at scale 1, then scaled and moved to the root.
	local function joint(jointName: string, parent: string?, x: number, y: number, z: number)
		table.insert(joints, frozen({ name = jointName, parent = parent, x = x * k, y = y * k - 3, z = z * k }))
	end
	local function add(pieceName: string, shape: Shape, jointName: string?, x: number, y: number, z: number, sx: number, sy: number, sz: number, color: RGB, rx: number?, rz: number?, face: { Mark }?)
		table.insert(pieces, frozen({
			name = pieceName,
			shape = shape,
			joint = jointName,
			x = x * k,
			y = y * k - 3,
			z = z * k,
			sx = sx * k,
			sy = sy * k,
			sz = sz * k,
			rx = rx or 0,
			ry = 0,
			rz = rz or 0,
			color = color,
			face = face,
		}))
	end
	-- An upright cylinder (Roblox cylinders lie along X, so it is tipped on end).
	local function pole(pieceName: string, jointName: string?, x: number, y: number, z: number, length: number, width: number, color: RGB)
		add(pieceName, "Cylinder", jointName, x, y, z, length, width, width, color, 0, 90)
	end

	joint("Waist", nil, 0, 2.45, 0)
	joint("Neck", "Waist", 0, 4.05, 0)
	for _, side in { -1, 1 } do
		local s = if side < 0 then "Left" else "Right"
		local shoulder = side * (0.6 * w + 0.16)
		joint(s .. "Shoulder", "Waist", shoulder, 3.6, 0)
		joint(s .. "Elbow", s .. "Shoulder", shoulder + side * 0.04, 2.82, 0)
		joint(s .. "Hip", nil, side * (if t.skirt then 0.26 else 0.32) * w, 2.3, 0)
		joint(s .. "Knee", s .. "Hip", side * (if t.skirt then 0.26 else 0.32) * w, 1.3, 0)
	end

	local sleeve = if t.longSleeves then t.shirt else t.skin
	local legX = (if t.skirt then 0.26 else 0.32) * w
	local legWide = if t.skirt then 0.46 else 0.56
	local hips = if t.skirt then shade(t.shirt, 0.7) else t.trousers
	local legs = if t.skirt then shade(t.skin, 0.93) else t.trousers

	-- passers-by have no hips piece, so their torso reaches down further
	add("Torso", "Ball", "Waist", 0, if low then 2.95 else 3.08, 0, 1.4 * w, if low then 2.4 else 2.1, 0.94 * w, t.shirt)
	add("Head", "Ball", "Neck", 0, HEAD_Y, 0, HEAD_X, HEAD_H, HEAD_Z, t.skin)
	add("Face", "Block", "Neck", 0, HEAD_Y - 0.03, -HEAD_Z / 2 - 0.012, FACE_W, FACE_H, 0.02, t.skin, 0, 0, faceMarks(t))

	-- Hair and hat, placed around the head centre.
	local function top(pieceName: string, shape: Shape, x: number, y: number, z: number, sx: number, sy: number, sz: number, color: RGB, rx: number?)
		add(pieceName, shape, "Neck", x, HEAD_Y + y, z, sx, sy, sz, color, rx)
	end
	local hairs: { () -> () } = {}
	local function hair(x: number, y: number, z: number, sx: number, sy: number, sz: number, rx: number?)
		table.insert(hairs, function()
			top(if #pieces > 0 and pieces[#pieces].name == "Hair" then "Hair2" else "Hair", "Ball", x, y, z, sx, sy, sz, t.hair, rx)
		end)
	end

	local style_ = t.hairStyle
	if t.hat then
		-- under a hat only the hair at the back and sides shows
		if style_ == "long" or style_ == "ponytail" then
			hair(0, -0.22, 0.3, 1.3, 1.45, 0.72)
		else
			hair(0, 0, 0.16, 1.32, 0.8, 1.04)
		end
	elseif style_ == "afro" then
		hair(0, 0.34, 0.24, 1.82, 1.46, 1.5)
	elseif style_ == "ring" then
		hair(0, -0.06, 0.14, 1.42, 0.62, 1.04)
	else
		-- the cap of hair, tipped back so the forehead shows
		hair(0, 0.3, 0.12, 1.34, 0.9, 1.3, 14)
		if style_ == "long" then
			hair(0, -0.24, 0.32, 1.42, 1.6, 0.74)
		elseif style_ == "bob" then
			hair(0, -0.1, 0.22, 1.54, 1.04, 0.95)
		elseif style_ == "bun" then
			hair(0, 0.72, 0.3, 0.68, 0.62, 0.66)
		elseif style_ == "ponytail" then
			hair(0, -0.12, 0.74, 0.48, 1.15, 0.46, -22)
		elseif style_ == "slick" then
			hair(0.08, 0.6, -0.2, 0.86, 0.4, 0.62)
		end
	end

	local hats: { () -> () } = {}
	if t.hat == "cap" or t.hat == "flatcap" then
		table.insert(hats, function()
			local tall = if t.hat == "cap" then 0.72 else 0.54
			top("Hat", "Ball", 0, 0.46, 0.04, 1.34, tall, 1.34, t.hatColor, 8)
		end)
		table.insert(hats, function()
			top("Brim", "Ball", 0, 0.42, -0.6, 0.82, 0.12, 0.66, shade(t.hatColor, 0.8), 6)
		end)
	elseif t.hat == "sunhat" then
		table.insert(hats, function()
			top("Hat", "Ball", 0, 0.52, 0.04, 1.2, 0.72, 1.2, t.hatColor, 8)
		end)
		table.insert(hats, function()
			top("Brim", "Ball", 0, 0.44, 0.08, 1.95, 0.14, 1.85, t.hatColor, 8)
		end)
	elseif t.hat == "beanie" then
		table.insert(hats, function()
			top("Hat", "Ball", 0, 0.42, 0.06, 1.34, 0.9, 1.3, t.hatColor, 14)
		end)
	end

	if low then
		-- passers-by: one piece per limb, 8 pieces in all
		if hats[1] then
			hats[1]()
		else
			hairs[1]()
		end
		for _, side in { -1, 1 } do
			local s = if side < 0 then "Left" else "Right"
			add(s .. "Arm", "Ball", s .. "Shoulder", side * (0.6 * w + 0.18), 2.85, 0, 0.4, 1.75, 0.44, t.shirt)
			pole(s .. "Leg", s .. "Hip", side * legX, 1.2, 0, 2.38, 0.56, if t.skirt then hips else t.trousers)
		end
		return frozen({ pieces = frozen(pieces), joints = frozen(joints) })
	end

	pole("NeckSkin", "Waist", 0, 4.02, 0, 0.42, 0.42, shade(t.skin, 0.93))
	if t.skirt then
		pole("Hips", nil, 0, 2.04, 0, 0.98, 1.04 * w, hips)
	else
		add("Hips", "Ball", nil, 0, 2.3, 0, 1.08 * w, 0.82, 0.78 * w, hips)
	end

	for _, side in { -1, 1 } do
		local s = if side < 0 then "Left" else "Right"
		local arm = side * (0.6 * w + 0.16)
		add(s .. "UpperArm", "Ball", s .. "Shoulder", arm + side * 0.02, 3.23, 0, 0.44, 1.08, 0.46, t.shirt, 0, side * 3)
		pole(s .. "Forearm", s .. "Elbow", arm + side * 0.04, 2.45, 0, 0.84, 0.31, sleeve)
		add(s .. "Hand", "Ball", s .. "Elbow", arm + side * 0.04, 1.92, -0.02, 0.34, 0.42, 0.36, t.skin)
		add(s .. "Thigh", "Ball", s .. "Hip", side * legX, 1.76, 0, legWide, 1.3, legWide + 0.04, legs)
		pole(s .. "Shin", s .. "Knee", side * legX, 0.8, 0, 1.12, 0.4, legs)
		add(s .. "Shoe", "Ball", s .. "Knee", side * (legX + 0.01), 0.18, -0.14, 0.52, 0.38, 0.86, t.shoes)
	end

	-- Up to 20 pieces: the purse first, then the hat, the hair and last a small accent.
	local purse = style.purse
	if purse then
		add("Purse", "Block", "RightElbow", 0.6 * w + 0.24, 1.5, -0.02, 0.28, 0.6, 0.78, purse)
	end
	for _, make in hats do
		if #pieces < 20 then
			make()
		end
	end
	for _, make in hairs do
		if #pieces < 20 then
			make()
		end
	end
	local accent = t.accent
	if accent and t.accentKind and #pieces < 20 then
		if t.accentKind == "tie" then
			add("Tie", "Ball", "Waist", 0, 3.45, -0.452 * w, 0.17, 0.82, 0.1, accent, -7)
		elseif t.accentKind == "scarf" then
			add("Scarf", "Ball", "Waist", 0, 3.95, -0.03, 0.82, 0.3, 0.74, accent)
		else
			add("Collar", "Ball", "Waist", 0, 4.0, -0.03, 0.7, 0.2, 0.66, accent)
		end
	end

	return frozen({ pieces = frozen(pieces), joints = frozen(joints) })
end

-- Joint angles for a moment in time. For walking, t * speed is the distance covered, so the steps
-- match the ground. speed is in studs per second.
function PersonShape.pose(state: State, t: number, speed: number): { [string]: Angles }
	local out: { [string]: Angles } = {}
	local function set(name: string, rx: number, ry: number?, rz: number?)
		out[name] = { rx = rx, ry = ry or 0, rz = rz or 0 }
	end

	local breath = math.sin(t * 2.1)
	local sway = math.sin(t * 0.55)
	set("Waist", breath * 0.012, 0, sway * 0.025)
	set("Neck", math.sin(t * 0.8) * 0.03, 0, -sway * 0.02)
	set("LeftShoulder", 0.02, 0, -0.07 - breath * 0.015)
	set("RightShoulder", 0.02, 0, 0.07 + breath * 0.015)
	set("LeftElbow", 0.12)
	set("RightElbow", 0.12)
	set("LeftHip", 0, 0, -0.015)
	set("RightHip", 0, 0, 0.015)
	set("LeftKnee", 0)
	set("RightKnee", 0)

	local moving = speed > 0.5
	if moving and (state == "walk" or state == "angry") then
		local phase = t * speed * 1.05
		local reach = math.clamp(0.28 + speed * 0.028, 0.3, 0.75)
		local swing = math.sin(phase)
		set("Waist", -0.02 - speed * 0.006, swing * 0.06)
		set("Neck", 0, -swing * 0.05)
		set("LeftHip", swing * reach)
		set("RightHip", -swing * reach)
		-- a knee folds while its leg comes forward
		set("LeftKnee", -math.max(0, math.cos(phase)) * reach * 1.5 - 0.05)
		set("RightKnee", -math.max(0, -math.cos(phase)) * reach * 1.5 - 0.05)
		set("LeftShoulder", -swing * reach * 0.85, 0, -0.09)
		set("RightShoulder", swing * reach * 0.85, 0, 0.09)
		set("LeftElbow", 0.3 + math.max(0, -swing) * reach * 0.7)
		set("RightElbow", 0.3 + math.max(0, swing) * reach * 0.7)
	end

	if state == "talk" then
		local a, b = math.sin(t * 3.1), math.sin(t * 2.3 + 1.7)
		set("Neck", math.sin(t * 4.2) * 0.07, math.sin(t * 1.3) * 0.12)
		set("RightShoulder", 0.35 + a * 0.18, 0, 0.16 + b * 0.08)
		set("RightElbow", 1.15 + b * 0.35)
		set("LeftShoulder", 0.1 + math.max(0, b) * 0.25, 0, -0.14)
		set("LeftElbow", 0.45 + math.max(0, b) * 0.6)
	elseif state == "angry" then
		local shake = math.sin(t * 14)
		set("Waist", -0.1, shake * 0.04)
		set("Neck", 0.06, math.sin(t * 9) * 0.08)
		set("RightShoulder", 2.5 + shake * 0.45, 0, 0.3)
		set("RightElbow", 0.55 + shake * 0.35)
		if not moving then
			set("LeftShoulder", 0.3, 0, -0.55)
			set("LeftElbow", 1.5)
		end
	elseif state == "wave" then
		-- the left hand: the right one may be holding a purse
		set("Neck", 0.04, 0, 0.08)
		set("LeftShoulder", 0.15, 0, -2.35)
		set("LeftElbow", 0.1, 0, -0.45 - math.sin(t * 9) * 0.45)
	end
	return out
end

return table.freeze(PersonShape)
