--!strict
-- Makes each valuable look like what it is, with at most 7 small pieces on the item part.
-- The pieces are welded to the part and are its children, so they go where it goes (pedestal or
-- the thief's hands) and are destroyed with it. When the part is hidden they hide too.
-- The item part itself is one piece of the drawing (the baseball, the clock case, the harp's middle
-- string...), so only its size, shape and material change, never its position or transparency.

local LootShapes = {}

-- A piece: where its middle is from the item's middle (-z is the side people see first), its size,
-- and optionally a turn in degrees.
type Piece = {
	at: Vector3,
	size: Vector3,
	color: Color3,
	shape: string?, -- "Block" (the default), "Cylinder" (lies along x), "Ball" or "Wedge"
	turn: Vector3?,
	material: Enum.Material?,
}
type Main = { size: Vector3, color: Color3?, material: Enum.Material?, ball: boolean? }
type Drawing = { main: Main, pieces: { Piece } }

local V = Vector3.new
local RGB = Color3.fromRGB

local GOLD = RGB(245, 196, 60)
local DEEP_GOLD = RGB(190, 135, 30)
local SILVER = RGB(205, 212, 224)
local DARK = RGB(30, 30, 36)
local WHITE = RGB(248, 246, 240)
local RED = RGB(205, 40, 45)
local WOOD = RGB(120, 75, 40)

local UP = V(0, 0, 90) -- a cylinder standing up
local FRONT = V(0, 90, 0) -- a cylinder pointing at the viewer (a flat disc)

local function box(at: Vector3, size: Vector3, color: Color3, material: Enum.Material?, turn: Vector3?): Piece
	return { at = at, size = size, color = color, material = material, turn = turn }
end

local function ball(at: Vector3, d: number, color: Color3, material: Enum.Material?): Piece
	return { at = at, size = V(d, d, d), color = color, shape = "Ball", material = material }
end

-- A standing cylinder of height h and width d.
local function post(at: Vector3, h: number, d: number, color: Color3, material: Enum.Material?): Piece
	return { at = at, size = V(h, d, d), color = color, shape = "Cylinder", turn = UP, material = material }
end

-- A disc facing the viewer.
local function disc(at: Vector3, thick: number, d: number, color: Color3, material: Enum.Material?): Piece
	return { at = at, size = V(thick, d, d), color = color, shape = "Cylinder", turn = FRONT, material = material }
end

-- A cylinder lying left to right.
local function bar(at: Vector3, length: number, d: number, color: Color3, material: Enum.Material?): Piece
	return { at = at, size = V(length, d, d), color = color, shape = "Cylinder", material = material }
end

-- Half of a pointed shape seen from the front: a wedge whose tall side is on the right (+1) or
-- the left (-1) of this half.
local function point(at: Vector3, width: number, height: number, thick: number, tall: number, color: Color3, material: Enum.Material?): Piece
	return { at = at, size = V(thick, height, width), color = color, shape = "Wedge", turn = V(0, 90 * tall, 0), material = material }
end

local FOIL = Enum.Material.Foil
local NEON = Enum.Material.Neon
local METAL = Enum.Material.Metal
local GLASS = Enum.Material.Glass
local FABRIC = Enum.Material.Fabric
local WOODEN = Enum.Material.Wood

local drawings: { [string]: Drawing } = {
	["signed baseball"] = {
		main = { size = V(0.9, 0.9, 0.9), color = WHITE, ball = true },
		pieces = {
			-- the two red seams and a blue scribble
			bar(V(-0.24, 0, 0), 0.07, 0.8, RED),
			bar(V(0.24, 0, 0), 0.07, 0.8, RED),
			box(V(-0.02, 0.06, -0.45), V(0.3, 0.07, 0.04), RGB(30, 50, 150), nil, V(0, 0, 20)),
			box(V(0.03, -0.09, -0.45), V(0.22, 0.06, 0.04), RGB(30, 50, 150), nil, V(0, 0, -15)),
		},
	},
	["gold clock"] = {
		main = { size = V(1.2, 1, 0.55), color = GOLD, material = FOIL },
		pieces = {
			box(V(0, -0.62, 0), V(1.5, 0.26, 0.7), DEEP_GOLD, METAL),
			disc(V(0, 0.45, 0), 0.55, 1.1, GOLD, FOIL),
			disc(V(0, 0.1, -0.31), 0.08, 0.95, WHITE),
			box(V(0, 0.28, -0.37), V(0.08, 0.36, 0.04), DARK),
			box(V(0.14, 0.1, -0.37), V(0.28, 0.08, 0.04), DARK),
			ball(V(0, 1.13, 0), 0.28, DEEP_GOLD, METAL),
		},
	},
	["game console"] = {
		main = { size = V(1.6, 0.36, 1), color = DARK },
		pieces = {
			box(V(0, 0.2, 0.1), V(1.62, 0.06, 0.12), RGB(60, 180, 255), NEON),
			post(V(0.35, 0.21, -0.25), 0.06, 0.5, RGB(130, 135, 145), METAL),
			-- the controller in front, with two grips and two buttons
			box(V(0, -0.1, -0.82), V(0.9, 0.2, 0.42), RGB(225, 225, 230)),
			ball(V(-0.48, -0.09, -0.86), 0.32, RGB(225, 225, 230)),
			ball(V(0.48, -0.09, -0.86), 0.32, RGB(225, 225, 230)),
			ball(V(-0.2, 0.02, -0.82), 0.16, DARK),
			ball(V(0.22, 0.02, -0.82), 0.16, RED),
		},
	},
	["crystal trophy"] = {
		main = { size = V(1, 1, 1), color = RGB(170, 232, 255), material = GLASS, ball = true },
		pieces = {
			box(V(0, -0.86, 0), V(1, 0.28, 1), DARK),
			post(V(0, -0.6, 0), 0.3, 0.3, RGB(170, 232, 255), GLASS),
			post(V(0, 0.42, 0), 0.2, 1.1, SILVER, METAL),
			ball(V(-0.66, 0.15, 0), 0.34, RGB(170, 232, 255), GLASS),
			ball(V(0.66, 0.15, 0), 0.34, RGB(170, 232, 255), GLASS),
			post(V(0, 0.68, 0), 0.36, 0.16, SILVER, METAL),
			ball(V(0, 1.02, 0), 0.4, RGB(225, 250, 255), NEON),
		},
	},
	["golden blender"] = {
		main = { size = V(0.8, 0.9, 0.8), color = RGB(255, 214, 90), material = GLASS },
		pieces = {
			box(V(0, -0.62, 0), V(1, 0.36, 1), DEEP_GOLD, METAL),
			disc(V(0, -0.62, -0.52), 0.08, 0.24, DARK),
			box(V(0, 0.53, 0), V(0.9, 0.16, 0.9), DARK),
			ball(V(0, 0.68, 0), 0.26, GOLD, FOIL),
			box(V(0.6, 0.05, 0), V(0.14, 0.66, 0.18), DEEP_GOLD, METAL),
			box(V(0.47, 0.32, 0), V(0.14, 0.12, 0.18), DEEP_GOLD, METAL),
			box(V(0.47, -0.22, 0), V(0.14, 0.12, 0.18), DEEP_GOLD, METAL),
		},
	},
	["trophy gnome"] = {
		main = { size = V(0.8, 0.8, 0.6), color = RGB(45, 120, 70) },
		pieces = {
			box(V(0, -0.65, 0), V(1.1, 0.5, 0.9), GOLD, FOIL),
			ball(V(0, 0.64, 0), 0.6, RGB(240, 190, 160)),
			ball(V(0, 0.42, -0.2), 0.46, WHITE),
			ball(V(0, 0.66, -0.31), 0.18, RGB(230, 120, 110)),
			point(V(-0.28, 1.25, 0), 0.56, 0.75, 0.5, 1, RGB(215, 45, 40)),
			point(V(0.28, 1.25, 0), 0.56, 0.75, 0.5, -1, RGB(215, 45, 40)),
		},
	},
	["cuckoo clock"] = {
		main = { size = V(1.1, 1.05, 0.55), color = WOOD, material = WOODEN },
		pieces = {
			point(V(-0.38, 0.77, -0.02), 0.78, 0.5, 0.7, 1, RGB(75, 40, 22), WOODEN),
			point(V(0.38, 0.77, -0.02), 0.78, 0.5, 0.7, -1, RGB(75, 40, 22), WOODEN),
			disc(V(0, -0.14, -0.31), 0.08, 0.64, WHITE),
			box(V(0, -0.06, -0.37), V(0.08, 0.26, 0.04), DARK),
			ball(V(0, 0.36, -0.36), 0.28, RGB(250, 205, 50)),
			post(V(-0.24, -0.67, 0), 0.26, 0.2, DEEP_GOLD, METAL),
			post(V(0.24, -0.64, 0), 0.32, 0.2, DEEP_GOLD, METAL),
		},
	},
	["giant gold tooth"] = {
		main = { size = V(1.16, 0.6, 0.9), color = RGB(255, 208, 70), material = FOIL },
		pieces = {
			ball(V(-0.31, 0.38, 0), 0.6, RGB(255, 214, 90), FOIL),
			ball(V(0.31, 0.38, 0), 0.6, RGB(255, 214, 90), FOIL),
			-- two pointed roots (wedges upside down) with a gap between them
			{ at = V(-0.3, -0.55, 0), size = V(0.7, 0.5, 0.56), color = GOLD, material = FOIL, shape = "Wedge", turn = V(180, -90, 0) },
			{ at = V(0.3, -0.55, 0), size = V(0.7, 0.5, 0.56), color = GOLD, material = FOIL, shape = "Wedge", turn = V(180, 90, 0) },
			ball(V(-0.25, 0.28, -0.45), 0.16, WHITE, NEON),
		},
	},
	["flaming helmet"] = {
		main = { size = V(1.2, 1.2, 1.2), color = RGB(190, 35, 30), ball = true },
		pieces = {
			post(V(0, -0.45, 0), 0.26, 1.34, DARK),
			box(V(0, 0, -0.54), V(0.86, 0.36, 0.2), RGB(40, 60, 80), GLASS),
			-- three tongues of flame
			point(V(-0.4, 0.72, 0), 0.36, 0.6, 0.2, -1, RGB(225, 55, 0), NEON),
			point(V(0, 0.94, 0), 0.42, 0.8, 0.2, 1, RGB(240, 125, 0), NEON),
			point(V(0.4, 0.72, 0), 0.36, 0.6, 0.2, 1, RGB(225, 55, 0), NEON),
			box(V(0, 0.33, -0.52), V(0.18, 0.3, 0.08), GOLD, FOIL),
		},
	},
	["diamond headphones"] = {
		-- the main part is the little stand
		main = { size = V(0.16, 1.1, 0.16), color = SILVER, material = METAL },
		pieces = {
			box(V(0, 0.62, 0), V(1.3, 0.16, 0.3), DARK),
			box(V(-0.62, 0.34, 0), V(0.14, 0.46, 0.24), DARK),
			box(V(0.62, 0.34, 0), V(0.14, 0.46, 0.24), DARK),
			bar(V(-0.58, -0.02, 0), 0.34, 0.74, RGB(230, 235, 245), METAL),
			bar(V(0.58, -0.02, 0), 0.34, 0.74, RGB(230, 235, 245), METAL),
			ball(V(-0.8, -0.02, 0), 0.36, RGB(150, 240, 255), NEON),
			ball(V(0.8, -0.02, 0), 0.36, RGB(150, 240, 255), NEON),
		},
	},
	["golden surfboard"] = {
		main = { size = V(1, 2, 0.16), color = GOLD, material = FOIL },
		pieces = {
			disc(V(0, 1, 0), 0.16, 1, GOLD, FOIL),
			disc(V(0, -0.8, 0), 0.16, 1, GOLD, FOIL),
			box(V(0, 0.1, -0.1), V(0.16, 2.6, 0.05), RGB(220, 60, 50)),
			box(V(0, 0.4, -0.13), V(0.8, 0.14, 0.05), WHITE),
			box(V(0, -1.4, 0.05), V(1.1, 0.2, 0.5), WOOD, WOODEN),
		},
	},
	["silver ice cream scoop"] = {
		main = { size = V(0.18, 0.9, 0.18), color = SILVER, material = METAL },
		pieces = {
			post(V(0, -0.62, 0), 0.56, 0.34, DARK),
			ball(V(0, 0.55, 0), 0.62, SILVER, METAL),
			ball(V(0, 0.83, 0), 0.6, RGB(250, 150, 185)),
			ball(V(0, 1.16, 0), 0.22, RED),
		},
	},
	["crystal sunglasses"] = {
		main = { size = V(0.4, 0.1, 0.1), color = GOLD, material = METAL },
		pieces = {
			disc(V(-0.46, -0.02, 0.02), 0.06, 0.66, GOLD, METAL),
			disc(V(0.46, -0.02, 0.02), 0.06, 0.66, GOLD, METAL),
			disc(V(-0.46, -0.02, -0.02), 0.06, 0.52, RGB(70, 150, 200), GLASS),
			disc(V(0.46, -0.02, -0.02), 0.06, 0.52, RGB(70, 150, 200), GLASS),
			box(V(-0.77, 0.02, 0.4), V(0.07, 0.08, 0.75), GOLD, METAL),
			box(V(0.77, 0.02, 0.4), V(0.07, 0.08, 0.75), GOLD, METAL),
			ball(V(-0.62, 0.12, -0.07), 0.12, WHITE, NEON),
		},
	},
	["pirate treasure map"] = {
		main = { size = V(1.5, 0.16, 1.15), color = RGB(226, 200, 138) },
		pieces = {
			-- rolled ends, an island, a dotted path and X marks the spot
			{ at = V(-0.82, 0.02, 0), size = V(1.25, 0.32, 0.32), color = RGB(196, 164, 104), shape = "Cylinder", turn = FRONT },
			{ at = V(0.82, 0.02, 0), size = V(1.25, 0.32, 0.32), color = RGB(196, 164, 104), shape = "Cylinder", turn = FRONT },
			post(V(0.25, 0.09, 0.12), 0.03, 0.66, RGB(100, 140, 70)),
			box(V(0.25, 0.12, 0.12), V(0.46, 0.03, 0.1), RED, nil, V(0, 45, 0)),
			box(V(0.25, 0.12, 0.12), V(0.46, 0.03, 0.1), RED, nil, V(0, -45, 0)),
			box(V(-0.16, 0.1, -0.1), V(0.22, 0.03, 0.08), DARK, nil, V(0, -30, 0)),
			box(V(-0.45, 0.1, -0.3), V(0.22, 0.03, 0.08), DARK, nil, V(0, -30, 0)),
		},
	},
	["jewelled biscuit tin"] = {
		main = { size = V(0.6, 0.6, 0.6), color = RGB(150, 40, 70) }, -- hidden inside the round tin
		pieces = {
			post(V(0, -0.14, 0), 1.12, 1.76, RGB(150, 40, 70), FOIL),
			post(V(0, 0.52, 0), 0.22, 1.86, GOLD, FOIL),
			post(V(0, -0.14, 0), 0.18, 1.82, GOLD, FOIL),
			ball(V(0, 0.76, 0), 0.34, RGB(40, 170, 110), NEON),
			ball(V(0, 0.2, -0.86), 0.28, RGB(60, 130, 255), NEON),
			ball(V(-0.55, -0.45, -0.68), 0.24, RGB(40, 200, 120), NEON),
			ball(V(0.55, -0.45, -0.68), 0.24, RGB(240, 60, 90), NEON),
		},
	},
	["singing golden harp"] = {
		main = { size = V(0.07, 1.9, 0.07), color = RGB(255, 240, 190), material = METAL }, -- the middle string
		pieces = {
			box(V(0, -1.14, 0), V(1.4, 0.32, 0.6), DEEP_GOLD, METAL),
			post(V(-0.55, 0.06, 0), 2.2, 0.24, GOLD, FOIL),
			box(V(0.04, 1.03, 0), V(1.35, 0.2, 0.2), GOLD, FOIL, V(0, 0, -10)),
			box(V(0.42, -0.04, 0), V(0.24, 2.1, 0.3), GOLD, FOIL, V(0, 0, 13)),
			box(V(-0.25, 0.02, 0), V(0.07, 2, 0.07), RGB(255, 240, 190), METAL),
			box(V(0.2, -0.04, 0), V(0.07, 1.8, 0.07), RGB(255, 240, 190), METAL),
			ball(V(-0.55, 1.3, 0), 0.36, GOLD, FOIL),
		},
	},
	["solid gold robot"] = {
		main = { size = V(0.8, 0.8, 0.6), color = GOLD, material = FOIL },
		pieces = {
			box(V(-0.22, -0.7, 0), V(0.3, 0.6, 0.36), DEEP_GOLD, METAL),
			box(V(0.22, -0.7, 0), V(0.3, 0.6, 0.36), DEEP_GOLD, METAL),
			box(V(0, 0.72, 0), V(0.68, 0.56, 0.56), GOLD, FOIL),
			box(V(0, 0.76, -0.29), V(0.52, 0.16, 0.04), RGB(70, 230, 255), NEON),
			ball(V(0, 1.16, 0), 0.24, RED, NEON),
			box(V(-0.54, -0.02, 0), V(0.2, 0.75, 0.24), DEEP_GOLD, METAL, V(0, 0, -14)),
			box(V(0.54, -0.02, 0), V(0.2, 0.75, 0.24), DEEP_GOLD, METAL, V(0, 0, 14)),
		},
	},
	["royal tiara"] = {
		main = { size = V(0.5, 0.2, 0.5), color = GOLD, material = FOIL }, -- hidden in the cushion
		pieces = {
			post(V(0, -0.3, 0), 0.3, 1.7, RGB(120, 20, 50), FABRIC),
			post(V(0, -0.05, 0), 0.22, 1.36, GOLD, FOIL),
			point(V(-0.14, 0.4, -0.55), 0.28, 0.7, 0.14, 1, GOLD, FOIL),
			point(V(0.14, 0.4, -0.55), 0.28, 0.7, 0.14, -1, GOLD, FOIL),
			ball(V(0, 0.84, -0.55), 0.24, RGB(240, 250, 255), NEON),
			ball(V(-0.48, 0.24, -0.45), 0.34, RGB(70, 130, 255), NEON),
			ball(V(0.48, 0.24, -0.45), 0.34, RGB(70, 130, 255), NEON),
		},
	},
	["enchanted top hat"] = {
		main = { size = V(0.5, 0.5, 0.5), color = DARK }, -- hidden in the crown
		pieces = {
			post(V(0, -0.72, 0), 0.16, 1.66, DARK, FABRIC),
			post(V(0, -0.02, 0), 1.3, 1.08, RGB(45, 35, 70), FABRIC),
			post(V(0, -0.45, 0), 0.26, 1.14, RGB(150, 60, 200)),
			-- the rabbit's ears
			post(V(-0.2, 0.95, 0), 0.66, 0.22, WHITE),
			post(V(0.2, 0.95, 0), 0.66, 0.22, WHITE),
			ball(V(-0.8, 0.45, -0.2), 0.2, RGB(255, 235, 90), NEON),
			ball(V(0.75, 0.95, -0.1), 0.24, RGB(255, 235, 90), NEON),
		},
	},
}

local function radians(turn: Vector3?): CFrame
	if not turn then
		return CFrame.new()
	end
	return CFrame.Angles(math.rad(turn.X), math.rad(turn.Y), math.rad(turn.Z))
end

local function makePiece(piece: Piece, index: number, main: BasePart): BasePart
	local part: BasePart
	if piece.shape == "Wedge" then
		part = Instance.new("WedgePart")
	else
		local plain = Instance.new("Part")
		if piece.shape == "Cylinder" then
			plain.Shape = Enum.PartType.Cylinder
		elseif piece.shape == "Ball" then
			plain.Shape = Enum.PartType.Ball
		end
		part = plain
	end
	local offset = CFrame.new(piece.at) * radians(piece.turn)
	part.Name = "Loot_" .. index
	part.Size = piece.size
	part.CFrame = main.CFrame * offset
	part.Color = piece.color
	part.Material = piece.material or Enum.Material.SmoothPlastic
	part.Transparency = if main.Transparency >= 0.99 then 1 else 0
	part.Anchored = false -- the weld holds it
	part.Massless = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	-- A Weld keeps this exact offset, however the item part is moved.
	local weld = Instance.new("Weld")
	weld.Part0 = main
	weld.Part1 = part
	weld.C0 = offset
	weld.Parent = part
	return part
end

-- Draws the valuable called `itemName` on its part. Unknown names are left as the plain box.
function LootShapes.dress(part: BasePart, itemName: string)
	local drawing = drawings[itemName]
	if not drawing or part:FindFirstChild("Loot_1") then
		return
	end
	local main = drawing.main
	if main.ball and part:IsA("Part") then
		part.Shape = Enum.PartType.Ball
	end
	part.Size = main.size
	part.Color = main.color or part.Color
	part.Material = main.material or part.Material

	local pieces: { BasePart } = {}
	for index, piece in drawing.pieces do
		local made = makePiece(piece, index, part)
		made.Parent = part
		table.insert(pieces, made)
	end
	-- Hidden (stolen, carried away) and shown again together with the item.
	part:GetPropertyChangedSignal("Transparency"):Connect(function()
		local hidden = if part.Transparency >= 0.99 then 1 else 0
		for _, piece in pieces do
			piece.Transparency = hidden
		end
	end)
end

return LootShapes
