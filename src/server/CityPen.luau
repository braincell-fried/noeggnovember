--!strict
-- The few kinds of part that CityBuilder draws with: box, wedge, upright cylinder and ball, each
-- placed in the space of one building or tree. All anchored; only `solid` ones can be bumped into.

local PI = math.pi

local CityPen = {}

-- Draws in the space of one building or tree.
export type Pen = { model: Model, base: CFrame }

function CityPen.finish(p: BasePart, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, solid: boolean, parent: Instance)
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = solid
	p.CanQuery = solid
	p.CanTouch = false
	p.CastShadow = math.max(size.X, size.Y, size.Z) >= 10
	p.Parent = parent
end

-- A box given by its edges.
function CityPen.box(pen: Pen, name: string, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, color: Color3, material: Enum.Material, solid: boolean?)
	local at = pen.base * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
	CityPen.finish(Instance.new("Part"), name, Vector3.new(x1 - x0, y1 - y0, z1 - z0), at, color, material, solid == true, pen.model)
end

-- A wedge sitting on y0, `run` long towards its high side. turn 0: high towards +Z, PI: towards -Z,
-- PI/2: towards +X, -PI/2: towards -X. `along` is its other length.
function CityPen.wedge(pen: Pen, name: string, x: number, y0: number, z: number, along: number, rise: number, run: number, turn: number, color: Color3, material: Enum.Material, solid: boolean?)
	local at = pen.base * CFrame.new(x, y0 + rise / 2, z) * CFrame.Angles(0, turn, 0)
	CityPen.finish(Instance.new("WedgePart"), name, Vector3.new(along, rise, run), at, color, material, solid == true, pen.model)
end

-- An upright cylinder.
function CityPen.pillar(pen: Pen, name: string, x: number, y0: number, y1: number, z: number, across: number, color: Color3, material: Enum.Material, solid: boolean?)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	local at = pen.base * CFrame.new(x, (y0 + y1) / 2, z) * CFrame.Angles(0, 0, PI / 2)
	CityPen.finish(p, name, Vector3.new(y1 - y0, across, across), at, color, material, solid == true, pen.model)
end

function CityPen.ball(pen: Pen, name: string, x: number, y: number, z: number, across: number, color: Color3, material: Enum.Material)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	CityPen.finish(p, name, Vector3.new(across, across, across), pen.base * CFrame.new(x, y, z), color, material, false, pen.model)
end

return CityPen
