--!strict
-- Towers you can see from far away, only on this player's screen: a plain block for each of
-- the tallest towers and landmarks in the shared plan. A block hides when you get near, where
-- the real building takes over. Built once; nothing here can be touched or bumped into.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CityPlan = require(Shared:WaitForChild("CityPlan"))
local Region = require(Shared:WaitForChild("Region"))

local HIDDEN = 450 -- studs from the camera, measured flat
local SOLID = 530
local CHECK = 0.2 -- seconds
local SPACING = 45 -- towers closer together than this share one block
local GOLD_TOWERS, ALL_TOWERS = 22, 72
local rgb = Color3.fromRGB

local NEON = { rgb(96, 86, 150), rgb(80, 112, 168), rgb(132, 90, 162), rgb(76, 128, 164) }
local GOLD = { rgb(226, 216, 192), rgb(204, 188, 170), rgb(188, 202, 220) }

local folder = Instance.new("Folder")
folder.Name = "Skyline"

local blocks: { Part } = {}

local function block(city: string, size: Vector3, cframe: CFrame, color: Color3)
	local part = Instance.new("Part")
	part.Name = "Far"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color
	part.Size = size
	part.CFrame = cframe
	part.Transparency = 1
	part:SetAttribute("City", city)
	part.Parent = folder
	table.insert(blocks, part)
end

-- A box in the local space of something standing at (x, y, z), turned by yaw.
local function local_(x: number, y: number, z: number, yaw: number, lx: number, ly: number): CFrame
	return CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0) * CFrame.new(lx, ly, 0)
end

----------------------------------------------------------------------- towers

local tall = table.clone(CityPlan.towers)
table.sort(tall, function(a, b)
	return a.h > b.h
end)

local chosen: { CityPlan.Building } = {}

local function pick(city: string?, most: number)
	for _, tower in tall do
		if #chosen >= most then
			return
		end
		if city and tower.city ~= city then
			continue
		end
		local clear = true
		for _, other in chosen do
			if (tower.x - other.x) ^ 2 + (tower.z - other.z) ^ 2 < SPACING * SPACING then
				clear = false
				break
			end
		end
		if clear then
			table.insert(chosen, tower)
		end
	end
end

pick("goldcrest", GOLD_TOWERS) -- they are lower, so they would lose to Neon Bay's otherwise
pick(nil, ALL_TOWERS)

for _, tower in chosen do
	-- A little inside the real tower (see the shapes in CityBuilder), so that the two never
	-- flicker or stick out when both are on screen.
	local shape = tower.seed % 6 + 1
	local w, h, d, lx = tower.w - 2.4, tower.h - 1, tower.d - 2.4, 0
	if shape == 1 then -- stepped
		w, d, h = w * 0.72, d * 0.72, tower.h * 0.8
	elseif shape == 2 then -- crown
		h = tower.h * 0.9
	elseif shape == 4 then -- one round end
		local r = math.min(tower.d / 2 - 0.8, (tower.w / 2 - 0.8) * 0.8)
		d, w = r * 1.4, w - r
		lx = -r / 2
	elseif shape == 5 then -- twins: the taller one
		w = tower.w / 2 * 0.8 - 1
		d = d * 0.8
		lx = -tower.w / 4 - 0.4
	elseif shape == 6 then -- slab
		w, d = w * 0.9, d * 0.45
	end
	local list = if tower.city == "goldcrest" then GOLD else NEON
	block(
		tower.city,
		Vector3.new(w, h, d),
		local_(tower.x, tower.y, tower.z, tower.yaw, lx, h / 2),
		list[tower.seed % #list + 1]
	)
end

----------------------------------------------------------------------- landmarks

local HEIGHT: { [string]: number } = { mall = 18, hall = 22, factory = 18 }
local TINT: { [string]: Color3 } = { mall = rgb(206, 190, 200), hall = rgb(230, 222, 200), factory = rgb(150, 100, 86) }

for _, mark in CityPlan.landmarks do
	local p = mark.pose
	local city = Region.cityAt(p.x, p.z) or ""
	local h = HEIGHT[mark.kind]
	if h then
		block(city, Vector3.new(mark.w - 10, h, mark.d - 10), local_(p.x, p.y, p.z, p.yaw, 0, h / 2), TINT[mark.kind])
	elseif mark.kind == "wheel" then
		-- A ring of ten beams, facing the same way as the wheel.
		local radius, middle = 28, 33
		for i = 0, 9 do
			local a = i / 10 * math.pi * 2
			local spot = local_(p.x, p.y, p.z, p.yaw, math.cos(a) * radius, middle + math.sin(a) * radius)
			block(city, Vector3.new(1.5, radius * 0.64, 1.5), spot * CFrame.Angles(0, 0, a), rgb(236, 236, 244))
		end
	end
end

folder.Parent = Workspace

----------------------------------------------------------------------- showing and hiding

local function update()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	for _, part in blocks do
		local at = part.Position
		local dx, dz = at.X - eye.X, at.Z - eye.Z
		local share = math.clamp((math.sqrt(dx * dx + dz * dz) - HIDDEN) / (SOLID - HIDDEN), 0, 1)
		local transparency = 1 - share
		if part.Transparency ~= transparency then
			part.Transparency = transparency
		end
	end
end

while true do
	update()
	task.wait(CHECK)
end
