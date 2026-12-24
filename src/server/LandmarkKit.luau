--!strict
-- Drawing helpers for the landmarks. Everything is drawn in the landmark's own space: the middle
-- of its footprint on the ground, -Z faces the road, X is -w/2..w/2 and Z is -d/2..d/2.
-- `solid` parts can be walked on, bumped into and block sight; the rest is decoration.

local CollectionService = game:GetService("CollectionService")

export type Pen = { model: Instance, base: CFrame }

local Kit = {}

local M = Enum.Material
local rgb = Color3.fromRGB

local WOOD = rgb(150, 108, 72)
local DARK = rgb(52, 52, 60)

local function finish(pen: Pen, p: BasePart, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?, solid: boolean?)
	p.Name = name
	p.Size = size
	p.CFrame = pen.base * cframe
	p.Color = color
	p.Material = material or M.SmoothPlastic
	p.Anchored = true
	p.CanCollide = solid == true
	p.CanQuery = solid == true
	p.CanTouch = false
	p.CastShadow = math.max(size.X, size.Y, size.Z) >= 10
	p.Parent = pen.model
end

-- A block of the given size at any place and angle.
function Kit.part(pen: Pen, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?, solid: boolean?): Part
	local p = Instance.new("Part")
	finish(pen, p, name, size, cframe, color, material, solid)
	return p
end

-- A box given by its edges.
function Kit.box(pen: Pen, name: string, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, color: Color3, material: Enum.Material?, solid: boolean?): Part
	return Kit.part(pen, name, Vector3.new(x1 - x0, y1 - y0, z1 - z0), CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), color, material, solid)
end

-- A wedge sitting on y0. turn 0: high towards +Z, pi: -Z, pi/2: +X, -pi/2: -X.
function Kit.wedge(pen: Pen, name: string, x: number, y0: number, z: number, along: number, rise: number, run: number, turn: number, color: Color3, material: Enum.Material?, solid: boolean?): BasePart
	local p = Instance.new("WedgePart")
	finish(pen, p, name, Vector3.new(along, rise, run), CFrame.new(x, y0 + rise / 2, z) * CFrame.Angles(0, turn, 0), color, material, solid)
	return p
end

-- An upright cylinder.
function Kit.drum(pen: Pen, name: string, x: number, y0: number, y1: number, z: number, across: number, color: Color3, material: Enum.Material?, solid: boolean?): Part
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	finish(pen, p, name, Vector3.new(y1 - y0, across, across), CFrame.new(x, (y0 + y1) / 2, z) * CFrame.Angles(0, 0, math.pi / 2), color, material, solid)
	return p
end

-- A cylinder lying along Z (wheels, pipes).
function Kit.roller(pen: Pen, name: string, x: number, y: number, z: number, length: number, across: number, color: Color3, material: Enum.Material?, solid: boolean?): Part
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	finish(pen, p, name, Vector3.new(length, across, across), CFrame.new(x, y, z) * CFrame.Angles(0, math.pi / 2, 0), color, material, solid)
	return p
end

function Kit.ball(pen: Pen, name: string, x: number, y: number, z: number, across: number, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	finish(pen, p, name, Vector3.new(across, across, across), CFrame.new(x, y, z), color, material, false)
	return p
end

-- A straight bar from (x0, y0) to (x1, y1) in the X-Y plane, filling z0..z1.
function Kit.barX(pen: Pen, name: string, x0: number, y0: number, x1: number, y1: number, z0: number, z1: number, thick: number, color: Color3, material: Enum.Material?, solid: boolean?): Part
	local dx, dy = x1 - x0, y1 - y0
	local at = CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2) * CFrame.Angles(0, 0, math.atan2(dy, dx))
	return Kit.part(pen, name, Vector3.new(math.sqrt(dx * dx + dy * dy), thick, z1 - z0), at, color, material, solid)
end

-- The same in the Z-Y plane, filling x0..x1. z0 must be smaller than z1.
function Kit.barZ(pen: Pen, name: string, z0: number, y0: number, z1: number, y1: number, x0: number, x1: number, thick: number, color: Color3, material: Enum.Material?, solid: boolean?): Part
	local dz, dy = z1 - z0, y1 - y0
	local at = CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2) * CFrame.Angles(-math.atan2(dy, dz), 0, 0)
	return Kit.part(pen, name, Vector3.new(x1 - x0, thick, math.sqrt(dz * dz + dy * dy)), at, color, material, solid)
end

-- A see-through pane.
function Kit.glass(pen: Pen, name: string, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, color: Color3, see: number, solid: boolean?): Part
	local p = Kit.box(pen, name, x0, x1, y0, y1, z0, z1, color, M.Glass, solid)
	p.Transparency = see
	p.CastShadow = false
	return p
end

-- A board with preset words on its front (-Z), and on its back too if asked.
function Kit.sign(pen: Pen, text: string, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, board: Color3, ink: Color3, both: boolean?): Part
	local p = Kit.box(pen, "Sign", x0, x1, y0, y1, z0, z1, board)
	for _, face in if both then { Enum.NormalId.Front, Enum.NormalId.Back } else { Enum.NormalId.Front } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 24
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBlack
		label.TextScaled = true
		label.TextColor3 = ink
		label.Text = text
		label.Parent = gui
		gui.Parent = p
	end
	return p
end

-- A pen standing at (x, y, z) inside this one, turned by yaw (its -Z is its front).
function Kit.at(pen: Pen, x: number, y: number, z: number, yaw: number): Pen
	return { model = pen.model, base = pen.base * CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0) }
end

-- A glowing bulb with a light in it. The client switches the far ones off by the "CityGlow" tag.
function Kit.bulb(pen: Pen, x: number, y: number, z: number, across: number, color: Color3, range: number?)
	local p = Kit.ball(pen, "Bulb", x, y, z, across, color, M.Neon)
	if range then
		local light = Instance.new("PointLight")
		light.Range = range
		light.Brightness = 1.1
		light.Color = color
		light.Shadows = false
		light.Parent = p
		CollectionService:AddTag(p, "CityGlow")
	end
end

-- A lamp post: 3 parts.
function Kit.lamp(pen: Pen, x: number, z: number, color: Color3, lit: boolean?)
	Kit.drum(pen, "LampPost", x, 0, 9, z, 0.6, DARK, M.Metal, true)
	Kit.box(pen, "LampCap", x - 1, x + 1, 9.9, 10.3, z - 1, z + 1, DARK, M.Metal)
	Kit.bulb(pen, x, 9.2, z, 1.5, color, if lit then 24 else nil)
end

-- A bench facing -Z: 3 parts.
function Kit.bench(pen: Pen, x: number, z: number, yaw: number, color: Color3?)
	local at = Kit.at(pen, x, 0, z, yaw)
	Kit.box(at, "Seat", -3, 3, 1.3, 1.8, -0.9, 0.9, color or WOOD, M.WoodPlanks, true)
	Kit.box(at, "BenchBack", -3, 3, 2.3, 3.8, 0.6, 1, color or WOOD, M.WoodPlanks)
	Kit.box(at, "BenchFoot", -2.4, 2.4, 0, 1.3, -0.5, 0.7, DARK, M.Metal, true)
end

-- A pot with a clipped bush: 2 parts.
function Kit.planter(pen: Pen, x: number, z: number, y: number, pot: Color3, leaf: Color3)
	Kit.drum(pen, "Pot", x, y, y + 1.6, z, 2.4, pot, M.Concrete, true)
	Kit.ball(pen, "Bush", x, y + 2.8, z, 3.2, leaf, M.LeafyGrass)
end

-- A raised flower bed: 3 parts.
function Kit.flowers(pen: Pen, x: number, z: number, long: number, edge: Color3, a: Color3, b: Color3)
	Kit.box(pen, "BedEdge", x - long / 2, x + long / 2, 0, 0.9, z - 1.4, z + 1.4, edge, M.Brick, true)
	Kit.box(pen, "Flowers", x - long / 2 + 0.4, x, 0.9, 1.6, z - 1, z + 1, a, M.LeafyGrass)
	Kit.box(pen, "Flowers", x, x + long / 2 - 0.4, 0.9, 1.4, z - 1, z + 1, b, M.LeafyGrass)
end

return Kit
