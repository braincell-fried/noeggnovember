--!strict
-- The sea at Neon Bay: real Terrain water you can swim in and see into, in a hole cut out of
-- the Studio template's Baseplate, with a sand bed, a beach to walk out on, rocks, starfish
-- and seaweed. Without a suitable Baseplate it paints the old flat sea instead.

local Workspace = game:GetService("Workspace")

-- The hole, in city coordinates, on Terrain's 4-stud grid.
local X0, X1 = -184, 184
local Z0, Z1 = -200, -96
local SURFACE = 0 -- top of the water
local BED = -12 -- top of the seabed
local BOTTOM = -16
local BEACH_END = -132 -- where the beach reaches the seabed

local rgb = Color3.fromRGB
local SAND = rgb(225, 200, 145)
local ROCK = rgb(120, 112, 105)

local Water = {}

local built = false

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, solid: boolean): Part
	local piece = Instance.new("Part")
	piece.Name = name
	piece.Size = size
	piece.CFrame = cframe
	piece.Color = color
	piece.Material = material
	piece.Anchored = true
	piece.CanCollide = solid
	piece.CanQuery = solid
	piece.CanTouch = false
	piece.CastShadow = false
	piece.Parent = parent
	return piece
end

-- The Baseplate, only if it is the plain flat template part and the hole is inside it.
local function usableBaseplate(origin: Vector3): Part?
	local base = Workspace:FindFirstChild("Baseplate")
	if not base or not base:IsA("Part") then
		return nil
	end
	local at, size = base.Position, base.Size
	local turned = base.CFrame.RightVector.X < 0.999 or base.CFrame.UpVector.Y < 0.999
	local flatTop = math.abs(at.Y + size.Y / 2) <= 0.5
	local covers = at.X - size.X / 2 <= origin.X + X0
		and at.X + size.X / 2 >= origin.X + X1
		and at.Z - size.Z / 2 <= origin.Z + Z0
		and at.Z + size.Z / 2 >= origin.Z + Z1
	if turned or not flatTop or not covers then
		return nil
	end
	return base
end

-- Replaces the Baseplate by up to four strips that leave exactly the hole open.
local function cutHole(base: Part, origin: Vector3)
	local at, size = base.Position, base.Size
	local minX, maxX = at.X - size.X / 2, at.X + size.X / 2
	local minZ, maxZ = at.Z - size.Z / 2, at.Z + size.Z / 2
	local holeX0, holeX1 = origin.X + X0, origin.X + X1
	local holeZ0, holeZ1 = origin.Z + Z0, origin.Z + Z1
	local strips = {
		{ minX, holeX0, minZ, maxZ }, -- west
		{ holeX1, maxX, minZ, maxZ }, -- east
		{ holeX0, holeX1, minZ, holeZ0 }, -- beyond the far side
		{ holeX0, holeX1, holeZ1, maxZ }, -- the land side
	}
	-- Copy before resizing, so every strip keeps the look of the original.
	local template = base:Clone()
	local reused = false
	for _, s in strips do
		local width, depth = s[2] - s[1], s[4] - s[3]
		if width > 0.01 and depth > 0.01 then
			local strip = base
			if reused then
				strip = template:Clone()
				strip.Name = "BaseplateStrip"
			end
			reused = true
			strip.Size = Vector3.new(width, size.Y, depth)
			strip.CFrame = CFrame.new((s[1] + s[2]) / 2, at.Y, (s[3] + s[4]) / 2)
			strip.Parent = Workspace
		end
	end
	template:Destroy()
	if not reused then
		base:Destroy()
	end
end

-- The old look: a flat painted sea, solid so nobody can fall through.
local function paintedSea(folder: Instance, origin: Vector3)
	local width = X1 - X0 + 2
	local sea = part(folder, "PaintedSea", Vector3.new(width, 2, Z1 - Z0), CFrame.new(origin + Vector3.new(0, -0.84, (Z0 + Z1) / 2)), rgb(40, 150, 200), Enum.Material.SmoothPlastic, true)
	sea.Reflectance = 0.15
	part(folder, "Foam", Vector3.new(width, 0.18, 4), CFrame.new(origin + Vector3.new(0, 0.13, Z1 - 2)), rgb(245, 243, 236), Enum.Material.SmoothPlastic, false)
end

-- Rocks, starfish and seaweed on the bed beyond the beach. Always the same places.
local function seaLife(folder: Instance, origin: Vector3)
	local random = Random.new(4127)
	local function spot(): Vector3
		return origin + Vector3.new(random:NextNumber(-80, 70), BED, random:NextNumber(-176, -136))
	end
	for _ = 1, 8 do
		local across = random:NextNumber(2, 5)
		local rock = part(folder, "Rock", Vector3.new(across, across, across), CFrame.new(spot() + Vector3.new(0, across * 0.15, 0)), ROCK, Enum.Material.Slate, false)
		rock.Shape = Enum.PartType.Ball
	end
	for _ = 1, 3 do
		local centre = CFrame.new(spot() + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
		for arm = 0, 2 do
			part(folder, "Starfish", Vector3.new(2.2, 0.3, 0.5), centre * CFrame.Angles(0, arm * math.pi / 3, 0), rgb(240, 115, 70), Enum.Material.SmoothPlastic, false)
		end
	end
	for _ = 1, 8 do
		local tall = random:NextNumber(3, 6)
		local lean = random:NextNumber(-0.2, 0.2)
		local cframe = CFrame.new(spot()) * CFrame.Angles(0, random:NextNumber(0, 6.28), lean) * CFrame.new(0, tall / 2, 0)
		part(folder, "Seaweed", Vector3.new(0.8, tall, 0.2), cframe, rgb(55, 140, 80), Enum.Material.Grass, false)
	end
end

function Water.buildSea(parent: Instance, origin: Vector3)
	if built then
		return
	end
	built = true

	local folder = Instance.new("Folder")
	folder.Name = "Sea"
	folder.Parent = parent

	local base = usableBaseplate(origin)
	if not base then
		print("[Sea] No flat Baseplate under Neon Bay, so the sea is painted on top instead of real water")
		paintedSea(folder, origin)
		return
	end
	cutHole(base, origin)

	local width, length = X1 - X0, Z1 - Z0
	local middle = (Z0 + Z1) / 2
	part(folder, "Seabed", Vector3.new(width, BED - BOTTOM, length), CFrame.new(origin + Vector3.new(0, (BED + BOTTOM) / 2, middle)), SAND, Enum.Material.Sand, true)

	-- Slopes from the land down to the bed, so a swimmer can walk out.
	local beach = Instance.new("WedgePart")
	beach.Name = "Beach"
	beach.Size = Vector3.new(width, SURFACE - BED, Z1 - BEACH_END)
	beach.CFrame = CFrame.new(origin + Vector3.new(0, (SURFACE + BED) / 2, (Z1 + BEACH_END) / 2))
	beach.Color = SAND
	beach.Material = Enum.Material.Sand
	beach.Anchored = true
	beach.CanTouch = false
	beach.CastShadow = false
	beach.Parent = folder

	-- Rocky sides, so nobody can get under the world.
	local wallTall = SURFACE - 0.2 - BOTTOM
	local wallY = BOTTOM + wallTall / 2
	for _, x in { X0 + 0.5, X1 - 0.5 } do
		part(folder, "SeaWall", Vector3.new(1, wallTall, length), CFrame.new(origin + Vector3.new(x, wallY, middle)), ROCK, Enum.Material.Slate, true)
	end
	part(folder, "SeaWall", Vector3.new(width - 2, wallTall, 1), CFrame.new(origin + Vector3.new(0, wallY, Z0 + 0.5)), ROCK, Enum.Material.Slate, true)

	seaLife(folder, origin)

	Workspace.Terrain:FillBlock(
		CFrame.new(origin + Vector3.new((X0 + X1) / 2, (SURFACE + BED) / 2, middle)),
		Vector3.new(width, SURFACE - BED, length),
		Enum.Material.Water
	)
end

return Water
