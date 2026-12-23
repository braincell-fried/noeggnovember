--!strict
-- Builds the trees, palms and clipped Goldcrest topiary out of parts. Looks only: just the
-- trunks can be bumped into, and nothing leafy blocks a sight check.
--
-- `base` is where the trunk meets the ground, `scale` 1 gives a tree about 12 studs tall, and
-- the same seed always builds the same tree.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TreeShape = require(ReplicatedStorage.Shared.TreeShape)

local TreeBuilder = {}

local SHAPES_PER_STYLE = 4
local MAX_PARTS = 34 -- for a round or blossom tree

local rgb = Color3.fromRGB
local WHITE = rgb(255, 255, 255)
local DEEP_PINK = rgb(235, 105, 160)
local SUNNY = rgb(190, 205, 90) -- leaves in the light, high up
local SHADY = rgb(30, 85, 60) -- leaves low down
local BARK = rgb(125, 90, 62)
local PALM_BARK = { rgb(166, 130, 90), rgb(148, 114, 78) }
local COCONUT = rgb(105, 72, 45)
local POT = rgb(236, 232, 224)

local WOOD = Enum.Material.Wood
local LEAVES = Enum.Material.LeafyGrass

local cache: { [string]: TreeShape.Tree } = {}

-- One of a few ready-made shapes, so a street of trees is only grown once.
local function shape(style: TreeShape.Style, index: number): TreeShape.Tree
	local key = style .. index
	local tree = cache[key]
	if not tree then
		tree = TreeShape.grow(index * 11 + 3, style)
		cache[key] = tree
	end
	return tree
end

local function group(parent: Instance, name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	return model
end

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, solid: boolean?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = solid == true
	p.CanQuery = solid == true
	p.CanTouch = false
	p.CastShadow = math.max(size.X, size.Y, size.Z) >= 10
	p.Parent = parent
	return p
end

local function ball(parent: Instance, name: string, at: Vector3, across: number, color: Color3, material: Enum.Material): Part
	local p = part(parent, name, Vector3.new(across, across, across), CFrame.new(at), color, material)
	p.Shape = Enum.PartType.Ball
	return p
end

-- A round stick from a to b (world positions). A cylinder's length runs along its X axis.
-- `over` makes it poke a little past b, which hides the gap at a joint.
local function stick(parent: Instance, name: string, a: Vector3, b: Vector3, across: number, color: Color3, material: Enum.Material, solid: boolean?, over: number?): Part
	local along = (b - a).Unit
	local other = if math.abs(along.Y) > 0.99 then Vector3.new(0, 0, 1) else Vector3.new(0, 1, 0)
	local up = along:Cross(other).Unit:Cross(along)
	local extra = over or 0
	local length = (b - a).Magnitude + extra
	local middle = a + along * (length / 2)
	local p = part(parent, name, Vector3.new(length, across, across), CFrame.fromMatrix(middle, along, up), color, material, solid)
	p.Shape = Enum.PartType.Cylinder
	return p
end

function TreeBuilder.build(parent: Instance, base: CFrame, scale: number, color: Color3, style: TreeShape.Style, seed: number): Model
	local roll = TreeShape.random(seed)
	local tree = shape(style, math.floor(roll() * SHAPES_PER_STYLE) % SHAPES_PER_STYLE)
	local turned = base * CFrame.Angles(0, roll() * math.pi * 2, 0)
	local model = group(parent, "Tree")

	local function place(x: number, y: number, z: number): Vector3
		return (turned:PointToWorldSpace(Vector3.new(x * scale, y * scale, z * scale)))
	end

	for i, s in tree.segments do
		local across = (s.r0 + s.r1) * scale
		local a, b = place(s.x0, s.y0, s.z0), place(s.x1, s.y1, s.z1)
		stick(model, if i <= 2 then "Trunk" else "Branch", a, b, across, BARK, WOOD, i <= 2, across * 0.3)
	end

	-- Leafy grass looks darker than a plain colour, so lighten it a bit.
	local leaf = color:Lerp(WHITE, 0.12)
	for _, t in tree.tufts do
		local tone = roll()
		local shade: Color3
		if style == "blossom" then
			shade = if tone < 0.5 then leaf:Lerp(WHITE, tone) else leaf:Lerp(DEEP_PINK, (tone - 0.5) * 0.9)
		elseif style == "bare" then
			shade = leaf:Lerp(BARK, 0.2 + tone * 0.4)
		else
			-- Lighter at the top of the crown and darker underneath, a bit different for each.
			local light = (t.y - 9.2) / 3 + (tone - 0.5) * 0.6
			shade = if light > 0 then leaf:Lerp(SUNNY, math.min(light, 1) * 0.3) else leaf:Lerp(SHADY, math.min(-light, 1) * 0.4)
		end
		local across = t.size * scale
		local tuft = ball(model, "Leaves", place(t.x, t.y, t.z), across, shade, LEAVES)
		tuft.CastShadow = across >= 2.5
	end

	if style == "blossom" and #tree.tufts > 0 then
		local count = math.min(8 + math.floor(roll() * 3), MAX_PARTS - #tree.segments - #tree.tufts)
		for n = 1, count do
			local t = tree.tufts[(n - 1) % #tree.tufts + 1]
			-- On the side of the tuft that faces away from the trunk, so it can be seen.
			local out = math.atan2(t.z, t.x) + (roll() - 0.5) * 2.4
			local lift = roll() - 0.3
			local away = Vector3.new(math.cos(out) * math.cos(lift), math.sin(lift), math.sin(out) * math.cos(lift))
			local at = place(t.x + away.X * t.size * 0.5, t.y + away.Y * t.size * 0.5, t.z + away.Z * t.size * 0.5)
			local across = (0.85 + roll() * 0.35) * scale
			local petal = if n % 3 == 0 then rgb(250, 120, 175) else rgb(255, 248, 250)
			-- A flat round flower, facing outwards.
			local face = turned:VectorToWorldSpace(away) * (0.06 * scale)
			stick(model, "Flower", at - face, at + face, across, petal, Enum.Material.SmoothPlastic)
		end
	end
	return model
end

function TreeBuilder.palm(parent: Instance, base: CFrame, scale: number, color: Color3, seed: number): Model
	local roll = TreeShape.random(seed)
	local turned = base * CFrame.Angles(0, roll() * math.pi * 2, 0)
	local model = group(parent, "Palm")

	local function place(x: number, y: number, z: number): Vector3
		return (turned:PointToWorldSpace(Vector3.new(x * scale, y * scale, z * scale)))
	end

	-- The trunk starts upright and curves over towards +x.
	local height, lean = 9.6 + roll() * 0.8, 1.3 + roll() * 0.8
	local from = place(0, 0, 0)
	for i = 1, 4 do
		local t = i / 4
		local to = place(lean * t * t, height * t, 0)
		-- Only the bottom half is high enough to be walked into.
		stick(model, "Trunk", from, to, (1.15 - i * 0.12) * scale, PALM_BARK[i % 2 + 1], WOOD, i <= 2, 0.15 * scale)
		from = to
	end

	local crown = from
	local leaf = color:Lerp(WHITE, 0.12)
	local first = roll() * math.pi * 2
	-- A flat blade running from a to b.
	local function frond(a: Vector3, b: Vector3, width: number, shade: Color3)
		local size = Vector3.new(width, 0.18 * scale, (b - a).Magnitude + 0.2 * scale)
		part(model, "Frond", size, CFrame.lookAt((a + b) / 2, b), shade, LEAVES)
	end
	for n = 0, 6 do
		local angle = first + n / 7 * math.pi * 2 + (roll() - 0.5) * 0.3
		local out = (turned:VectorToWorldSpace(Vector3.new(math.cos(angle), 0, math.sin(angle))))
		local up = Vector3.new(0, 1, 0)
		-- Each frond rises from the crown and then droops.
		local mid = crown + (out * 2.4 + up * (0.5 + roll() * 0.6)) * scale
		local tip = mid + (out * 2.1 - up * (1.2 + roll() * 0.7)) * scale
		local shade = leaf:Lerp(if n % 2 == 0 then WHITE else color, 0.1)
		frond(crown, mid, 1.5 * scale, shade)
		frond(mid, tip, 0.9 * scale, shade)
	end

	for n = 0, 1 do
		local angle = first + 0.45 + n * 2.2
		local at = crown + (turned:VectorToWorldSpace(Vector3.new(math.cos(angle) * 0.55, -0.5, math.sin(angle) * 0.55))) * scale
		ball(model, "Coconut", at, 0.95 * scale, COCONUT, WOOD)
	end
	return model
end

function TreeBuilder.topiary(parent: Instance, base: CFrame, scale: number, color: Color3, seed: number): Model
	local roll = TreeShape.random(seed)
	local turned = base * CFrame.Angles(0, roll() * math.pi * 2, 0)
	local model = group(parent, "Topiary")
	local leaf = color:Lerp(WHITE, 0.14)

	local function place(x: number, y: number, z: number): Vector3
		return (turned:PointToWorldSpace(Vector3.new(x * scale, y * scale, z * scale)))
	end

	stick(model, "Pot", place(0, 0, 0), place(0, 1.1, 0), 2.6 * scale, POT, Enum.Material.Marble)
	stick(model, "Trunk", place(0, 0, 0), place(0, 8.4, 0), 0.7 * scale, BARK, WOOD, true)

	if roll() < 0.5 then
		-- Three clipped balls, getting smaller.
		for _, spot in { { 3.2, 3.6 }, { 6.2, 2.7 }, { 8.6, 1.9 } } do
			ball(model, "Leaves", place(0, spot[1], 0), spot[2] * scale, leaf, LEAVES)
		end
		ball(model, "Finial", place(0, 9.85, 0), 0.8 * scale, leaf, LEAVES)
	else
		-- A spiral: balls stepping round the trunk as they climb.
		for n = 0, 4 do
			local angle = n * 2.2
			local across = 3.3 - n * 0.45
			local off = 0.55 - n * 0.11
			ball(model, "Leaves", place(math.cos(angle) * off, 2.6 + n * 1.65, math.sin(angle) * off), across * scale, leaf, LEAVES)
		end
	end
	return model
end

return TreeBuilder
