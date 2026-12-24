--!strict
-- The four parks. The trees come from CityPlan (CityBuilder plants them), so everything here is
-- moved aside to stay clear of their trunks. Local space: -Z is the road side.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.LandmarkKit)
local CityPlan = require(ReplicatedStorage:WaitForChild("Shared").CityPlan)

type Pen = Kit.Pen
type Spot = { x: number, z: number, r: number }

local M = Enum.Material
local rgb = Color3.fromRGB
local PI = math.pi

local Parks = {}

local WHITE = rgb(246, 242, 232)
local DARK = rgb(52, 52, 60)
local GOLD = rgb(232, 190, 70)
local MARBLE = rgb(238, 232, 220)
local WOOD = rgb(150, 108, 72)
local HEDGE = rgb(52, 124, 68)
local WATER = rgb(96, 190, 236)
local WARM = rgb(255, 220, 150)
local PINK = rgb(255, 80, 180)
local CYAN = rgb(70, 225, 255)
local RED = rgb(214, 80, 70)
local YELLOW = rgb(250, 200, 60)
local BLUE = rgb(70, 130, 210)

-- The tree trunks inside this park, in its own numbers.
local function trunks(pen: Pen, w: number, d: number): { Spot }
	local out: { Spot } = {}
	for _, t in CityPlan.trees do
		local at = pen.base:PointToObjectSpace(Vector3.new(t.x, t.y, t.z))
		if math.abs(at.X) < w / 2 + 4 and math.abs(at.Z) < d / 2 + 4 then
			table.insert(out, { x = at.X, z = at.Z, r = 1.2 * t.scale })
		end
	end
	return out
end

-- The free place of radius r nearest to (x, z) inside the park, which it then keeps. nil: no room.
local function claim(taken: { Spot }, w: number, d: number, x: number, z: number, r: number): (number?, number)
	for ring = 0, 14 do
		for k = 0, math.max(1, ring * 6) - 1 do
			local a = k / math.max(1, ring * 6) * 2 * PI
			local px, pz = x + math.cos(a) * ring * 4, z + math.sin(a) * ring * 4
			if math.abs(px) <= w / 2 - r and math.abs(pz) <= d / 2 - r then
				local clear = true
				for _, s in taken do
					if (s.x - px) ^ 2 + (s.z - pz) ^ 2 < (s.r + r) ^ 2 then
						clear = false
						break
					end
				end
				if clear then
					table.insert(taken, { x = px, z = pz, r = r })
					return px, pz
				end
			end
		end
	end
	return nil, 0
end

-- A flat path from one point to another.
local function path(pen: Pen, x0: number, z0: number, x1: number, z1: number, wide: number, color: Color3, top: number)
	local dx, dz = x1 - x0, z1 - z0
	local at = CFrame.new((x0 + x1) / 2, top - 0.5, (z0 + z1) / 2) * CFrame.Angles(0, math.atan2(dx, dz), 0)
	Kit.part(pen, "Path", Vector3.new(wide, 1, math.sqrt(dx * dx + dz * dz)), at, color, M.Pavement, true)
end

local function arch(pen: Pen, z: number, name: string, post: Color3, board: Color3, ink: Color3)
	for _, x in { -8, 8 } do
		Kit.box(pen, "ArchPost", x - 0.8, x + 0.8, 0, 12, z - 0.8, z + 0.8, post, M.Brick, true)
		Kit.ball(pen, "ArchKnob", x, 16, z, 2, GOLD, M.Metal)
	end
	Kit.sign(pen, name, -9.4, 9.4, 11.4, 15, z - 0.5, z + 0.5, board, ink, true)
end

local function fence(pen: Pen, w: number, z: number, color: Color3)
	for _, s in { -1, 1 } do
		local x0, x1 = math.min(s * 10, s * (w / 2 - 1)), math.max(s * 10, s * (w / 2 - 1))
		Kit.box(pen, "Fence", x0, x1, 2, 2.4, z - 0.15, z + 0.15, color, M.Wood, true)
		local n = math.floor((x1 - x0) / 14)
		for i = 0, n do
			local x = x0 + (x1 - x0) * i / n
			Kit.box(pen, "FencePost", x - 0.25, x + 0.25, 0, 2.8, z - 0.25, z + 0.25, color, M.Wood, true)
		end
	end
end

local function swings(pen: Pen, frame: Color3, seat: Color3)
	for _, x in { -6, 6 } do
		Kit.barX(pen, "SwingLeg", x - 1.6, 0, x, 8, -0.3, 0.3, 0.5, frame, M.Metal, true)
		Kit.barX(pen, "SwingLeg", x + 1.6, 0, x, 8, -0.3, 0.3, 0.5, frame, M.Metal, true)
	end
	Kit.box(pen, "SwingBar", -6.4, 6.4, 7.8, 8.4, -0.3, 0.3, frame, M.Metal)
	for _, x in { -2.6, 2.6 } do
		for _, dx in { -0.9, 0.9 } do
			Kit.box(pen, "SwingRope", x + dx - 0.08, x + dx + 0.08, 2.2, 7.8, -0.08, 0.08, DARK)
		end
		Kit.box(pen, "SwingSeat", x - 1.1, x + 1.1, 1.9, 2.2, -0.6, 0.6, seat)
	end
end

local function slide(pen: Pen, tower: Color3, chute: Color3)
	Kit.box(pen, "SlideTower", -3, 2, 0, 5, -2.5, 2.5, tower, M.WoodPlanks, true)
	Kit.wedge(pen, "Slide", 7, 0, 0, 3, 5, 10, -PI / 2, chute, M.SmoothPlastic, true)
	for _, x in { -2.8, 1.8 } do
		Kit.box(pen, "SlidePost", x - 0.2, x + 0.2, 5, 8.4, -0.2, 0.2, DARK, M.Metal)
	end
	Kit.wedge(pen, "SlideRoof", -2.1, 8.4, 0, 6, 2, 3.2, PI / 2, RED, M.SmoothPlastic)
	Kit.wedge(pen, "SlideRoof", 1.1, 8.4, 0, 6, 2, 3.2, -PI / 2, RED, M.SmoothPlastic)
end

-- A round pond with a stone edge and two ducks.
local function pond(pen: Pen, across: number, edge: Color3, water: Color3)
	Kit.drum(pen, "PondEdge", 0, -0.5, 0.35, 0, across + 2.4, edge, M.Slate, true)
	Kit.drum(pen, "Pond", 0, -0.4, 0.45, 0, across, water, M.Glass)
	for i, spot in { { -across * 0.2, -across * 0.1 }, { across * 0.18, across * 0.2 } } do
		local x, z = spot[1], spot[2]
		Kit.box(pen, "Duck", x - 0.8, x + 0.8, 0.45, 1.3, z - 0.55, z + 0.55, if i == 1 then WHITE else YELLOW)
		Kit.ball(pen, "DuckHead", x - 0.8, 1.7, z, 0.9, if i == 1 then WHITE else YELLOW)
		Kit.box(pen, "Beak", x - 1.6, x - 1.1, 1.55, 1.8, z - 0.2, z + 0.2, rgb(240, 130, 40))
	end
end

local function picnic(pen: Pen, color: Color3)
	Kit.box(pen, "TableTop", -3, 3, 2.4, 2.8, -1.6, 1.6, color, M.WoodPlanks, true)
	for _, z in { -2.6, 2.6 } do
		Kit.box(pen, "PicnicSeat", -3, 3, 1.3, 1.6, z - 0.6, z + 0.6, color, M.WoodPlanks, true)
	end
	for _, x in { -2.2, 2.2 } do
		Kit.box(pen, "TableLeg", x - 0.2, x + 0.2, 0, 2.4, -3, 3, DARK, M.Metal)
	end
end

local function gazebo(pen: Pen, roof: Color3)
	Kit.drum(pen, "GazeboFloor", 0, 0, 0.8, 0, 16, WHITE, M.WoodPlanks, true)
	for i = 0, 5 do
		local a = i * PI / 3
		Kit.drum(pen, "GazeboPost", math.cos(a) * 6.6, 0.8, 9, math.sin(a) * 6.6, 0.8, WHITE, M.Wood, true)
	end
	Kit.drum(pen, "GazeboRoof", 0, 9, 10.2, 0, 17, roof, M.ClayRoofTiles, true)
	Kit.drum(pen, "GazeboRoof", 0, 10.2, 11.6, 0, 11, roof, M.ClayRoofTiles)
	Kit.drum(pen, "GazeboRoof", 0, 11.6, 13, 0, 5, roof, M.ClayRoofTiles)
	Kit.ball(pen, "GazeboKnob", 0, 13.8, 0, 2, GOLD, M.Foil)
end

type Feature = { x: number, z: number, r: number, turn: number?, build: (pen: Pen) -> () }

type Theme = {
	name: string,
	path: Color3, post: Color3, rail: Color3, board: Color3, ink: Color3,
	beds: { Color3 },
	features: { Feature },
}

local function theme(id: string, w: number, d: number): Theme
	if id == "rustwood_park" then
		return {
			name = "SCRUFFY GREEN",
			path = rgb(176, 156, 128), post = rgb(160, 92, 72), rail = WOOD, board = rgb(80, 60, 50), ink = rgb(255, 214, 120),
			beds = { rgb(250, 210, 70), rgb(240, 130, 70) },
			features = {
				{ x = -55, z = 25, r = 9, build = function(pen) swings(pen, rgb(176, 96, 66), YELLOW) end },
				{ x = -58, z = -28, r = 9, build = function(pen) slide(pen, rgb(96, 140, 130), rgb(214, 170, 80)) end },
				{ x = 45, z = 30, r = 11, build = function(pen)
					-- a football goal with a saggy net
					for _, x in { -9, 9 } do
						Kit.box(pen, "GoalPost", x - 0.3, x + 0.3, 0, 7, -0.3, 0.3, WHITE, M.Metal, true)
					end
					Kit.box(pen, "Crossbar", -9.3, 9.3, 7, 7.6, -0.3, 0.3, WHITE, M.Metal)
					Kit.glass(pen, "Net", -9, 9, 0, 7, 2.8, 2.9, rgb(210, 210, 210), 0.7)
					Kit.ball(pen, "Football", 3, 1, -5, 2, WHITE, M.SmoothPlastic)
				end },
				{ x = 58, z = -30, r = 5, build = function(pen) picnic(pen, WOOD) end },
				{ x = 32, z = -42, r = 5, turn = 0.6, build = function(pen) picnic(pen, rgb(170, 124, 80)) end },
				{ x = 0, z = 14, r = 13, build = function(pen) pond(pen, 22, rgb(128, 122, 110), rgb(98, 140, 120)) end },
				{ x = -20, z = 50, r = 9, build = function(pen) gazebo(pen, rgb(140, 96, 72)) end },
			},
		}
	elseif id == "maple_park" then
		return {
			name = "MAPLE GARDENS",
			path = rgb(214, 204, 184), post = rgb(186, 92, 74), rail = WHITE, board = rgb(44, 90, 70), ink = WHITE,
			beds = { rgb(240, 90, 110), rgb(190, 120, 230) },
			features = {
				{ x = 0, z = 12, r = 9, build = function(pen) gazebo(pen, rgb(196, 78, 64)) end },
				{ x = -28, z = 20, r = 10, build = function(pen) pond(pen, 16, rgb(178, 172, 160), WATER) end },
				{ x = 30, z = 20, r = 9, build = function(pen) swings(pen, RED, BLUE) end },
				{ x = 30, z = -18, r = 8, build = function(pen) slide(pen, BLUE, YELLOW) end },
				{ x = -30, z = -18, r = 5, turn = 0.4, build = function(pen) picnic(pen, WOOD) end },
			},
		}
	elseif id == "neon_park" then
		local function flamingo(pen: Pen)
			for i, spot in { { -2, 0 }, { 2.4, 1.6 } } do
				local x, z = spot[1], spot[2]
				local high = if i == 1 then 0 else -0.8
				Kit.box(pen, "Leg", x - 0.12, x + 0.12, 0, 4 + high, z - 0.12, z + 0.12, PINK)
				Kit.box(pen, "Body", x - 1.4, x + 1, 4 + high, 5.6 + high, z - 0.7, z + 0.7, PINK, M.Neon)
				Kit.barX(pen, "Neck", x - 1, 5 + high, x - 2, 8 + high, z - 0.25, z + 0.25, 0.5, PINK, M.Neon)
				Kit.ball(pen, "Head", x - 2.2, 8.4 + high, z, 1.1, PINK, M.Neon)
			end
		end
		return {
			name = "FLAMINGO PARK",
			path = rgb(176, 168, 200), post = rgb(96, 70, 150), rail = CYAN, board = rgb(36, 28, 64), ink = CYAN,
			beds = { PINK, CYAN },
			features = {
				{ x = 0, z = 14, r = 12, build = function(pen) pond(pen, 20, rgb(110, 90, 160), WATER) end },
				{ x = 0, z = 14, r = 5, build = flamingo },
				{ x = -28, z = -8, r = 10, build = function(pen)
					-- a little skate ramp each way with a flat top
					local c = rgb(120, 110, 150)
					Kit.box(pen, "Deck", -2, 2, 0, 3, -5, 5, c, M.Concrete, true)
					Kit.wedge(pen, "SkateRamp", -5.5, 0, 0, 10, 3, 7, PI / 2, c, M.Concrete, true)
					Kit.wedge(pen, "SkateRamp", 5.5, 0, 0, 10, 3, 7, -PI / 2, c, M.Concrete, true)
					for _, z in { -5, 5 } do
						Kit.box(pen, "Coping", -2, 2, 3, 3.3, z - 0.2, z + 0.2, PINK, M.Neon)
					end
				end },
				{ x = 28, z = -8, r = 6, build = function(pen)
					-- a neon loop to have your picture taken in
					for i = 0, 7 do
						local a, b = i * PI / 4, (i + 1) * PI / 4
						Kit.barX(pen, "Loop", math.cos(a) * 5, 5.6 + math.sin(a) * 5, math.cos(b) * 5, 5.6 + math.sin(b) * 5, -0.3, 0.3, 0.7, if i % 2 == 0 then PINK else CYAN, M.Neon)
					end
				end },
			},
		}
	end
	-- Goldcrest: a formal garden
	local function statue(pen: Pen)
		Kit.box(pen, "StatueBase", -2, 2, 0, 3, -2, 2, MARBLE, M.Marble, true)
		Kit.box(pen, "StatueBody", -0.9, 0.9, 3, 7.4, -0.6, 0.6, GOLD, M.Metal, true)
		Kit.ball(pen, "StatueHead", 0, 8.4, 0, 1.9, GOLD, M.Metal)
		Kit.box(pen, "StatueArm", -2.6, 2.6, 5.8, 6.5, -0.3, 0.3, GOLD, M.Metal)
	end
	local function hedges(pen: Pen)
		-- a square of clipped hedge with a gap on each side and a golden ball inside
		for _, s in { -1, 1 } do
			for _, t in { -1, 1 } do
				Kit.box(pen, "Hedge", math.min(s * 3, s * 11), math.max(s * 3, s * 11), 0, 2.4, t * 10 - 1, t * 10 + 1, HEDGE, M.LeafyGrass, true)
				Kit.box(pen, "Hedge", s * 10 - 1, s * 10 + 1, 0, 2.4, math.min(t * 3, t * 9), math.max(t * 3, t * 9), HEDGE, M.LeafyGrass, true)
			end
		end
		Kit.drum(pen, "Urn", 0, 0, 2, 0, 3, MARBLE, M.Marble, true)
		Kit.ball(pen, "Orb", 0, 3.4, 0, 3, GOLD, M.Foil)
	end
	return {
		name = "THE POSH GARDENS",
		path = rgb(228, 218, 196), post = MARBLE, rail = DARK, board = rgb(46, 40, 72), ink = GOLD,
		beds = { rgb(240, 90, 110), rgb(255, 205, 70) },
		features = {
			{ x = 0, z = 0, r = 16, build = function(pen)
				pond(pen, 28, MARBLE, WATER)
				Kit.drum(pen, "Stem", 0, 0, 5, 0, 2, MARBLE, M.Marble, true)
				Kit.drum(pen, "Bowl", 0, 5, 5.8, 0, 8, MARBLE, M.Marble)
				Kit.drum(pen, "Jet", 0, 5.8, 10, 0, 0.7, rgb(210, 238, 255), M.Glass).Transparency = 0.35
				Kit.ball(pen, "Spray", 0, 10.4, 0, 2.2, rgb(224, 244, 255), M.Glass).Transparency = 0.3
			end },
			{ x = -52, z = -36, r = 15, build = hedges },
			{ x = 52, z = -36, r = 15, build = hedges },
			{ x = -52, z = 36, r = 15, build = hedges },
			{ x = 52, z = 36, r = 15, build = hedges },
			{ x = -w * 0.38, z = 0, r = 4, build = statue },
			{ x = w * 0.38, z = 0, r = 4, build = statue },
			{ x = 0, z = d * 0.34, r = 9, build = function(pen) gazebo(pen, rgb(86, 100, 160)) end },
		},
	}
end

function Parks.build(pen: Pen, id: string, w: number, d: number)
	local t = theme(id, w, d)
	local hw, hd = w / 2, d / 2
	local taken = trunks(pen, w, d)
	-- paths: in from the arch, and a loop round the middle
	local lx, z0, z1 = hw * 0.55, -hd * 0.5, hd * 0.55
	path(pen, 0, -hd, 0, z0, 9, t.path, 0.3)
	path(pen, -lx - 3, z0, lx + 3, z0, 6, t.path, 0.27)
	path(pen, -lx - 3, z1, lx + 3, z1, 6, t.path, 0.27)
	path(pen, -lx, z0, -lx, z1, 6, t.path, 0.24)
	path(pen, lx, z0, lx, z1, 6, t.path, 0.24)
	arch(pen, -hd + 1.5, t.name, t.post, t.board, t.ink)
	fence(pen, w, -hd + 1.5, t.rail)
	table.insert(taken, { x = 0, z = -hd + 5, r = 9 })

	for _, f in t.features do
		-- the flamingos stand in their pond
		local x, z = f.x, f.z
		if not (id == "neon_park" and f.r == 5) then
			local px, pz = claim(taken, w, d, f.x, f.z, f.r)
			if not px then
				continue
			end
			x, z = px, pz
		else
			for _, s in taken do
				if s.r == 12 then
					x, z = s.x, s.z
				end
			end
		end
		f.build(Kit.at(pen, x, 0, z, f.turn or 0))
	end

	-- benches and lamps beside the paths, flower beds by the way in
	for i, spot in { { -lx * 0.45, z0 + 5 }, { lx * 0.45, z1 - 5 }, { -lx - 6, hd * 0.05 }, { lx + 6, -hd * 0.05 } } do
		local x, z = claim(taken, w, d, spot[1], spot[2], 3.5)
		if x then
			local turn = if i == 1 then PI elseif i == 2 then 0 elseif i == 3 then -PI / 2 else PI / 2
			Kit.bench(pen, x, z, turn)
		end
	end
	for i, spot in { { -7, -hd + 12 }, { lx * 0.6, z0 - 5 }, { -lx * 0.6, z1 + 5 }, { lx - 6, z1 - 6 } } do
		local x, z = claim(taken, w, d, spot[1], spot[2], 1.8)
		if x then
			Kit.lamp(pen, x, z, if id == "neon_park" then PINK else WARM, i <= 2)
		end
	end
	for i, spot in { { -18, -hd + 9 }, { 18, -hd + 9 }, { 0, -hd * 0.25 } } do
		local x, z = claim(taken, w, d, spot[1], spot[2], 6)
		if x then
			Kit.flowers(pen, x, z, 10, rgb(150, 104, 84), t.beds[(i - 1) % 2 + 1], t.beds[i % 2 + 1])
		end
	end
end

return Parks
