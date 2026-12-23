--!strict
-- Builds the detailing tools once and keeps the
-- templates in ServerStorage. Players get clones of them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local ToolFactory = {}

-- Makes an empty Tool with the common settings. The "DetailTool" attribute tells
-- both server and client what kind of tool this is.
local function makeTool(name: string, toolTip: string): Tool
	local tool = Instance.new("Tool")
	tool.Name = name
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.ToolTip = toolTip
	tool:SetAttribute("DetailTool", name)
	return tool
end

-- Makes the Handle part the player holds.
local function makeHandle(tool: Tool, size: Vector3, color: Color3): Part
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = size
	handle.Color = color
	handle.Material = Enum.Material.SmoothPlastic
	handle.Anchored = false
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool
	return handle
end

-- Parts marked like this change colour with the player's tool skin.
local function skinnable(part: BasePart)
	part:SetAttribute("SkinPart", true)
end

local function buildSponge(): Tool
	local tool = makeTool("Sponge", "Hold to scrub")
	skinnable(makeHandle(tool, Vector3.new(0.9, 0.5, 1.2), Color3.fromRGB(255, 214, 64)))
	return tool
end

local function buildBucket(): Tool
	local tool = makeTool("Bucket", "Click/tap to splash")
	local handle = makeHandle(tool, Vector3.new(1.2, 1.1, 1.1), Color3.fromRGB(60, 120, 220))
	handle.Shape = Enum.PartType.Cylinder
	skinnable(handle)
	return tool
end

local function buildTireBrush(): Tool
	local tool = makeTool("TireBrush", "Hold to scrub the tires")
	local handle = makeHandle(tool, Vector3.new(0.35, 0.35, 1.8), Color3.fromRGB(30, 30, 30))
	skinnable(handle)

	-- Red bristles at one end, welded to the handle.
	local bristles = Instance.new("Part")
	bristles.Name = "Bristles"
	bristles.Size = Vector3.new(0.6, 0.3, 0.6)
	bristles.Color = Color3.fromRGB(200, 60, 40)
	bristles.Material = Enum.Material.SmoothPlastic
	bristles.Anchored = false
	bristles.CanCollide = false
	bristles.Massless = true
	bristles.CFrame = handle.CFrame * CFrame.new(0, 0, -1.1)
	bristles.Parent = tool

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = bristles
	weld.Parent = handle
	return tool
end

-- Welds an extra, weightless block to the handle.
local function addPiece(handle: Part, name: string, size: Vector3, color: Color3, offset: CFrame): Part
	local piece = Instance.new("Part")
	piece.Name = name
	piece.Size = size
	piece.Color = color
	piece.Material = Enum.Material.SmoothPlastic
	piece.Anchored = false
	piece.CanCollide = false
	piece.Massless = true
	piece.CFrame = handle.CFrame * offset
	piece.Parent = handle.Parent

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = piece
	weld.Parent = handle
	return piece
end

-- A long dark lance with a yellow body.
local function buildPressureWasher(): Tool
	local tool = makeTool("PressureWasher", "Hold to spray")
	local handle = makeHandle(tool, Vector3.new(0.25, 0.25, 2.8), Color3.fromRGB(35, 35, 40))
	skinnable(
		addPiece(handle, "Body", Vector3.new(0.7, 0.9, 1), Color3.fromRGB(255, 205, 30), CFrame.new(0, -0.2, 0.9))
	)
	return tool
end

-- A short white bottle with a dark nozzle.
local function buildFoamCannon(): Tool
	local tool = makeTool("FoamCannon", "Hold to foam")
	local handle = makeHandle(tool, Vector3.new(0.8, 1.1, 0.8), Color3.fromRGB(245, 245, 245))
	skinnable(handle)
	addPiece(handle, "Nozzle", Vector3.new(0.35, 0.35, 0.8), Color3.fromRGB(35, 35, 40), CFrame.new(0, 0.55, -0.6))
	return tool
end

-- A grip with a round, fluffy pad underneath.
local function buildPolisher(): Tool
	local tool = makeTool("Polisher", "Hold to wax and buff")
	local handle = makeHandle(tool, Vector3.new(0.5, 0.6, 1.5), Color3.fromRGB(220, 60, 60))
	skinnable(handle)
	-- A cylinder's round faces point along X, so turn it to face down.
	local pad = addPiece(
		handle,
		"Pad",
		Vector3.new(0.35, 1.6, 1.6),
		Color3.fromRGB(250, 240, 190),
		CFrame.new(0, -0.45, -0.6) * CFrame.Angles(0, 0, math.pi / 2)
	)
	pad.Shape = Enum.PartType.Cylinder
	return tool
end

local builders: { [string]: () -> Tool } = {
	Polisher = buildPolisher,
	PressureWasher = buildPressureWasher,
	FoamCannon = buildFoamCannon,
	Sponge = buildSponge,
	Bucket = buildBucket,
	TireBrush = buildTireBrush,
}

-- Builds one template per tool listed in Config.TOOLS and returns them by name.
function ToolFactory.build(): { [string]: Tool }
	local templates: { [string]: Tool } = {}
	for name in Config.TOOLS do
		local builder = builders[name]
		if builder then
			local tool = builder()
			tool.Parent = ServerStorage
			templates[name] = tool
		else
			warn("[ToolFactory] No builder for tool " .. name)
		end
	end
	return templates
end

return ToolFactory
