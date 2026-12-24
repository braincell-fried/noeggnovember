--!strict
-- The working side of the region: factory, market street, goods yard and the raised highway.
-- Local space: -Z is the road side.

local Kit = require(script.Parent.LandmarkKit)

type Pen = Kit.Pen

local M = Enum.Material
local rgb = Color3.fromRGB
local PI = math.pi

local Works = {}

local BRICK = rgb(168, 92, 74)
local BRICK2 = rgb(138, 82, 70)
local DARK = rgb(52, 52, 60)
local STEEL = rgb(150, 154, 164)
local WHITE = rgb(240, 236, 226)
local RED = rgb(204, 66, 56)
local YELLOW = rgb(244, 196, 60)
local GLASS = rgb(150, 196, 222)
local WOOD = rgb(160, 116, 76)
local CONCRETE = rgb(176, 172, 164)

local function crates(pen: Pen, x: number, z: number)
	Kit.box(pen, "Crate", x - 2, x + 2, 0.3, 4.3, z - 2, z + 2, WOOD, M.WoodPlanks, true)
	Kit.box(pen, "Crate", x + 2.2, x + 5.4, 0.3, 3.5, z - 1.6, z + 1.6, rgb(184, 140, 90), M.WoodPlanks, true)
	Kit.box(pen, "Crate", x - 0.8, x + 2, 4.3, 7.1, z - 1.4, z + 1.4, rgb(150, 104, 66), M.WoodPlanks, true)
end

local function chimney(pen: Pen, x: number, z: number, high: number, across: number)
	Kit.drum(pen, "Chimney", x, 0, high, z, across, BRICK2, M.Brick, true)
	for i = 0, 2 do
		local y = high - 4 - i * 7
		Kit.drum(pen, "ChimneyBand", x, y, y + 3.4, z, across + 0.4, if i % 2 == 0 then RED else WHITE, M.SmoothPlastic)
	end
	Kit.drum(pen, "ChimneyLip", x, high, high + 1.2, z, across + 1.4, DARK, M.Metal)
	-- three puffs of smoke drifting off
	for i = 1, 3 do
		local puff = Kit.ball(pen, "Smoke", x - i * i * 1.6, high + i * 5, z, across * (0.6 + i * 0.3), rgb(214, 212, 214), M.SmoothPlastic)
		puff.Transparency = 0.15 + i * 0.18
		puff.CastShadow = false
	end
end

function Works.factory(pen: Pen)
	Kit.box(pen, "Yard", -75, 75, -1, 0.3, -37, 37, CONCRETE, M.Concrete, true)
	-- the main hall with a saw-tooth roof, its glass faces all turned one way
	Kit.box(pen, "Hall", -68, 20, 0.3, 22, -6, 32, BRICK, M.Brick, true)
	for i = 0, 3 do
		local x = -68 + i * 22
		Kit.wedge(pen, "SawRoof", x + 11, 22, 13, 38.6, 8, 22, PI / 2, rgb(104, 108, 118), M.CorrodedMetal, true)
		Kit.glass(pen, "SawGlass", x + 21.7, x + 22.1, 22.6, 29.4, -5, 31, GLASS, 0.2)
	end
	Kit.box(pen, "Band", -68.3, 20.3, 20.6, 21.9, -6.3, 32.3, WHITE, M.Concrete)
	for i = 0, 2 do
		local x = -56 + i * 30
		Kit.box(pen, "DoorFrame", x - 7, x + 7, 0.3, 12.6, -6.4, -6, DARK, M.Metal)
		Kit.box(pen, "RollerDoor", x - 6, x + 6, 0.3, 11.6, -6.7, -6.4, rgb(120, 146, 160), M.CorrodedMetal)
		Kit.box(pen, "DockStripe", x - 7, x + 7, 0.3, 0.5, -10, -6.4, YELLOW)
		Kit.box(pen, "Window", x - 8, x + 8, 15, 19, -6.3, -5.9, GLASS, M.Glass)
	end
	Kit.sign(pen, "WOBBLECORP SPROCKETS", -48, 0, 30.5, 36.5, -6.6, -6, DARK, YELLOW)
	for _, x in { -44, -4 } do
		Kit.box(pen, "SignLeg", x - 0.4, x + 0.4, 22, 30.5, -6.4, -5.8, DARK, M.Metal)
	end
	-- the office block
	Kit.box(pen, "Office", 30, 66, 0.3, 17, -10, 14, rgb(198, 150, 112), M.Brick, true)
	Kit.box(pen, "OfficeCap", 29.4, 66.6, 17, 18.4, -10.6, 14.6, WHITE, M.Concrete, true)
	for _, y in { 3.5, 10.5 } do
		for _, x in { 36, 58 } do
			Kit.box(pen, "Window", x - 4, x + 4, y, y + 4, -10.3, -9.9, GLASS, M.Glass)
		end
	end
	Kit.box(pen, "Door", 45, 49, 0.3, 8, -10.3, -9.9, WOOD, M.Wood)
	Kit.box(pen, "Canopy", 43, 51, 9, 9.6, -13, -10, RED, M.Metal)
	chimney(pen, 62, 26, 58, 7)
	chimney(pen, 27, 30, 40, 4.4)
	-- pipes between the hall and the chimney, a tank on legs
	Kit.box(pen, "Pipe", 20, 60, 14, 15.4, 24, 25.4, STEEL, M.Metal)
	for _, dx in { -4, 4 } do
		for _, dz in { -4, 4 } do
			Kit.box(pen, "TankLeg", 44 + dx - 0.4, 44 + dx + 0.4, 0.3, 12, 27 + dz - 0.4, 27 + dz + 0.4, DARK, M.Metal, true)
		end
	end
	Kit.drum(pen, "Tank", 44, 12, 22, 27, 12, rgb(172, 108, 72), M.WoodPlanks, true)
	Kit.drum(pen, "TankLid", 44, 22, 23.2, 27, 10, rgb(110, 76, 62), M.WoodPlanks)
	-- the fence with a gap for the gate
	for _, span in { { -73, -14 }, { 14, 73 } } do
		for _, y in { 2, 4.2 } do
			Kit.box(pen, "Fence", span[1], span[2], y, y + 0.3, -36.2, -35.9, DARK, M.Metal, true)
		end
		for i = 0, 4 do
			local x = span[1] + (span[2] - span[1]) * i / 4
			Kit.box(pen, "FencePost", x - 0.3, x + 0.3, 0.3, 5, -36.4, -35.8, DARK, M.Metal, true)
		end
	end
	for _, x in { -14, 14 } do
		Kit.box(pen, "GatePost", x - 1.2, x + 1.2, 0.3, 7, -36.8, -34.4, BRICK, M.Brick, true)
		Kit.bulb(pen, x, 7.9, -35.6, 1.6, rgb(255, 214, 140))
	end
	crates(pen, -66, -18)
	crates(pen, -28, -16)
	crates(pen, 6, -26)
	for i, spot in { { 22, -16 }, { 24.6, -18 }, { 22.4, -20.4 } } do
		Kit.drum(pen, "Barrel", spot[1], 0.3, 3.8, spot[2], 2.4, if i == 2 then RED else rgb(72, 120, 140), M.CorrodedMetal, true)
	end
	-- a parked delivery truck
	Kit.box(pen, "TruckBed", -52, -36, 2, 9, -28, -21, WHITE, M.SmoothPlastic, true)
	Kit.box(pen, "TruckCab", -36, -30, 2, 7.6, -28, -21, RED, M.SmoothPlastic, true)
	Kit.box(pen, "TruckGlass", -30.2, -29.8, 4.6, 6.8, -27.4, -21.6, GLASS, M.Glass)
	for _, x in { -49, -40, -32.5 } do
		Kit.roller(pen, "Wheel", x, 1.6, -24.5, 8, 3, DARK, M.SmoothPlastic, true)
	end
end

function Works.market(pen: Pen)
	Kit.box(pen, "Street", -50, 50, -1, 0.3, -20, 20, rgb(172, 150, 130), M.Cobblestone, true)
	-- one stall: counter, two posts, a striped roof and things for sale
	local function stall(at: Pen, name: string, color: Color3, goods: Color3)
		Kit.box(at, "Counter", -6, 6, 0.3, 3.4, -1.5, 1.5, WOOD, M.WoodPlanks, true)
		for _, x in { -5.8, 5.8 } do
			Kit.box(at, "StallPost", x - 0.25, x + 0.25, 0.3, 9, 2.6, 3.1, WOOD, M.Wood, true)
		end
		for i = -1, 1 do
			Kit.part(at, "Awning", Vector3.new(4.2, 0.25, 6.4), CFrame.new(i * 4.2, 9.1, 0.3) * CFrame.Angles(-0.22, 0, 0), if i == 0 then WHITE else color, M.Fabric)
		end
		Kit.sign(at, name, -5, 5, 6.9, 8.4, -2.8, -2.5, DARK, WHITE)
		for i = -1, 1 do
			Kit.box(at, "Goods", i * 3.6 - 1.4, i * 3.6 + 1.4, 3.4, 4.2 + (i % 2) * 0.4, -1.1, 0.9, goods:Lerp(WHITE, (i + 1) * 0.18))
		end
	end
	local back = { { "Spud World", RED }, { "Sock Heap", rgb(60, 130, 190) }, { "Honest-ish Al", rgb(80, 150, 90) }, { "Cheese!", YELLOW }, { "Jam & Jars", rgb(170, 80, 150) }, { "Lamp Land", rgb(230, 130, 60) } }
	for i, s in back do
		stall(Kit.at(pen, -41.5 + (i - 1) * 16.6, 0, 11, 0), s[1] :: string, s[2] :: Color3, (back[(i % #back) + 1][2]) :: Color3)
	end
	local front = { { "Fresh-ish Fish", rgb(70, 160, 190), -36 }, { "Pie Hard", rgb(200, 90, 60), -19 }, { "Old Stuff", rgb(120, 130, 90), 19 }, { "Bloomers", rgb(232, 110, 150), 36 } }
	for i, s in front do
		-- turned round to face the aisle
		stall(Kit.at(pen, s[3] :: number, 0, -11, PI), s[1] :: string, s[2] :: Color3, (back[i][2]) :: Color3)
	end
	-- the way in: an arch over the gap in the front row
	for _, x in { -8, 8 } do
		Kit.box(pen, "ArchPost", x - 0.6, x + 0.6, 0.3, 13, -19.6, -18.4, BRICK, M.Brick, true)
	end
	Kit.sign(pen, "RUSTWOOD MARKET", -10, 10, 11.6, 15, -19.4, -18.6, rgb(90, 60, 50), YELLOW, true)
	-- strings of little lights over the aisle
	for _, z in { -4, 4 } do
		Kit.box(pen, "Wire", -46, 46, 11.4, 11.5, z - 0.05, z + 0.05, DARK)
		for i = 0, 6 do
			Kit.bulb(pen, -42 + i * 14, 10.9, z, 0.8, if i % 2 == 0 then rgb(255, 214, 130) else rgb(255, 150, 120))
		end
	end
	for _, x in { -46, 46 } do
		Kit.drum(pen, "LightPole", x, 0.3, 11.6, -4, 0.5, DARK, M.Metal, true)
		Kit.drum(pen, "LightPole", x, 0.3, 11.6, 4, 0.5, DARK, M.Metal, true)
	end
	crates(pen, -10, 16)
end

function Works.railway(pen: Pen)
	Kit.box(pen, "Gravel", -130, 130, -1, 0.5, -4, 10, rgb(130, 118, 108), M.Slate, true)
	for i = 0, 36 do
		local x = -126 + i * 7
		Kit.box(pen, "Sleeper", x - 1, x + 1, 0.5, 0.8, -1.5, 7.5, rgb(100, 74, 58), M.Wood, true)
	end
	for _, z in { 0.8, 5.2 } do
		Kit.box(pen, "Rail", -130, 130, 0.8, 1.3, z - 0.25, z + 0.25, STEEL, M.Metal, true)
	end
	local function wheels(x: number)
		Kit.roller(pen, "Wheel", x, 2.5, 3, 6.4, 2.4, DARK, M.Metal)
	end
	-- the engine, heading left
	Kit.box(pen, "LocoFrame", -100, -74, 2.6, 4, 0, 6, DARK, M.Metal, true)
	local boiler = Kit.drum(pen, "Boiler", -90, 0, 14, 3, 5.4, rgb(52, 110, 84), M.SmoothPlastic, true)
	boiler.CFrame = pen.base * CFrame.new(-90, 6.7, 3)
	Kit.drum(pen, "Funnel", -94, 9, 13, 3, 2, DARK, M.Metal)
	Kit.drum(pen, "FunnelTop", -94, 13, 13.8, 3, 3, RED, M.Metal)
	Kit.ball(pen, "Dome", -87, 9.4, 3, 2.6, YELLOW, M.Metal)
	Kit.box(pen, "Cab", -83, -74, 4, 11, 0, 6, RED, M.SmoothPlastic, true)
	Kit.box(pen, "CabRoof", -84, -73, 11, 12, -0.6, 6.6, DARK, M.Metal, true)
	Kit.box(pen, "CabWindow", -81, -76, 7, 9.6, -0.2, 6.2, GLASS, M.Glass)
	Kit.wedge(pen, "Catcher", -102, 1.4, 3, 6, 2.4, 4, PI / 2, RED, M.Metal, true)
	for _, x in { -97, -91, -85, -78 } do
		wheels(x)
	end
	-- six wagons: box vans, tanks and open trucks of coal and containers
	local loads = { "van", "tank", "coal", "box", "tank", "coal" }
	local colors = { rgb(170, 84, 60), rgb(220, 196, 90), rgb(96, 100, 112), rgb(64, 130, 170), rgb(206, 100, 80), rgb(96, 100, 112) }
	for i, kind in loads do
		local x = -59 + (i - 1) * 27
		Kit.box(pen, "Coupler", x - 15, x - 11.5, 3, 3.6, 2.6, 3.4, DARK, M.Metal)
		Kit.box(pen, "WagonFrame", x - 11.5, x + 11.5, 2.6, 4, 0.2, 5.8, DARK, M.Metal, true)
		wheels(x - 8)
		wheels(x + 8)
		if kind == "tank" then
			local tank = Kit.drum(pen, "TankCar", x, 0, 21, 3, 6, colors[i], M.SmoothPlastic, true)
			tank.CFrame = pen.base * CFrame.new(x, 7, 3)
			Kit.drum(pen, "Hatch", x, 9.8, 11, 3, 2.4, DARK, M.Metal)
		elseif kind == "coal" then
			Kit.box(pen, "Truck", x - 11, x + 11, 4, 8, 0.2, 5.8, colors[i], M.CorrodedMetal, true)
			for k = -1, 1 do
				Kit.ball(pen, "Coal", x + k * 6.4, 7.2, 3, 5, rgb(38, 36, 40), M.Slate)
			end
		else
			Kit.box(pen, "Van", x - 11, x + 11, 4, 11, 0.2, 5.8, colors[i], M.CorrodedMetal, true)
			Kit.box(pen, "VanRoof", x - 11.3, x + 11.3, 11, 11.7, -0.1, 6.1, STEEL, M.Metal)
			Kit.box(pen, "VanDoor", x - 3, x + 3, 4.2, 10, -0.05, 6.05, colors[i]:Lerp(WHITE, 0.35), M.CorrodedMetal)
		end
	end
	for _, x in { -122, 110 } do
		Kit.box(pen, "Buffer", x - 0.8, x + 0.8, 0.5, 4.5, 0, 6, RED, M.Metal, true)
	end
	-- a little platform, a hut and a signal on the road side
	Kit.box(pen, "Platform", -40, 40, -1, 1.2, -12.6, -5, CONCRETE, M.Concrete, true)
	Kit.box(pen, "PlatformEdge", -40, 40, 1.2, 1.35, -5.8, -5, YELLOW)
	Kit.box(pen, "Hut", -34, -20, 1.2, 9, -12.4, -8, BRICK, M.Brick, true)
	Kit.box(pen, "HutRoof", -35, -19, 9, 10.4, -13, -7, DARK, M.RoofShingles, true)
	Kit.box(pen, "HutWindow", -31, -23, 4, 7, -8.1, -7.9, GLASS, M.Glass)
	Kit.sign(pen, "GOODS YARD", -8, 8, 6, 9, -11.6, -11.2, rgb(40, 70, 110), WHITE)
	for _, x in { -7, 7 } do
		Kit.box(pen, "SignPost", x - 0.25, x + 0.25, 1.2, 6, -11.6, -11.2, DARK, M.Metal, true)
	end
	Kit.bench(Kit.at(pen, 0, 1.2, 0, 0), 20, -10, PI)
	Kit.drum(pen, "SignalPost", 120, 0, 14, -8, 0.8, DARK, M.Metal, true)
	Kit.box(pen, "SignalHead", 119, 121, 12, 17, -9, -7, DARK, M.Metal)
	Kit.ball(pen, "SignalLamp", 120, 15.6, -9, 1.3, rgb(255, 70, 60), M.Neon)
	Kit.ball(pen, "SignalLamp", 120, 13.4, -9, 1.3, rgb(60, 120, 70), M.SmoothPlastic)
end

function Works.highway(pen: Pen)
	local top, z = 18, 9
	local road = rgb(78, 80, 90)
	-- the deck and a ramp at each end that can be walked up
	Kit.box(pen, "Deck", -60, 60, top - 2, top, -z, z, road, M.Asphalt, true)
	for _, s in { -1, 1 } do
		Kit.wedge(pen, "RampUp", s * 85, 0, 0, z * 2, top, 50, -s * PI / 2, road, M.Asphalt, true)
		for _, side in { -z - 0.5, z + 0.5 } do
			Kit.barX(pen, "Barrier", s * 110, 1, s * 60, top + 1, side - 0.5, side + 0.5, 2, CONCRETE, M.Concrete, true)
		end
	end
	for _, side in { -z - 0.5, z + 0.5 } do
		Kit.box(pen, "Barrier", -60, 60, top - 2.4, top + 2, side - 0.5, side + 0.5, CONCRETE, M.Concrete, true)
		Kit.box(pen, "EdgeGlow", -60, 60, top - 1.4, top - 0.9, side + (if side > 0 then 0.5 else -0.7), side + (if side > 0 then 0.7 else -0.5), rgb(255, 80, 180), M.Neon)
	end
	for _, x in { -46, -16, 16, 46 } do
		Kit.box(pen, "Pillar", x - 2, x + 2, -1, top - 4, -5, 5, CONCRETE, M.Concrete, true)
		Kit.box(pen, "PillarCap", x - 3, x + 3, top - 4, top - 2, -z, z, CONCRETE, M.Concrete, true)
	end
	for i = -3, 3 do
		Kit.box(pen, "LaneLine", i * 17 - 4, i * 17 + 4, top, top + 0.06, -0.3, 0.3, WHITE)
	end
	for i, car in { { -44, -4.5 }, { -6, 4.5 }, { 30, -4.5 } } do
		local x, cz = car[1], car[2]
		local color = ({ rgb(240, 90, 80), rgb(70, 200, 220), rgb(246, 200, 70) })[i]
		Kit.box(pen, "Car", x - 6, x + 6, top + 1, top + 3.6, cz - 3, cz + 3, color, M.SmoothPlastic, true)
		Kit.box(pen, "CarTop", x - 3, x + 3, top + 3.6, top + 5.8, cz - 2.8, cz + 2.8, GLASS, M.Glass)
		for _, dx in { -3.8, 3.8 } do
			Kit.roller(pen, "Wheel", x + dx, top + 1.1, cz, 6.6, 2.2, DARK)
		end
	end
	for _, side in { -z - 0.6, z + 0.6 } do
		Kit.box(pen, "GantryPost", 4, 5, top, top + 12, side - 0.3, side + 0.3, STEEL, M.Metal)
	end
	Kit.box(pen, "Gantry", 4, 5, top + 11, top + 12, -z - 0.6, z + 0.6, STEEL, M.Metal)
	-- readable from the road below as well as from the deck
	Kit.sign(pen, "DOWNTOWN  -  BEACH", -16, 16, top + 2.4, top + 7, -z - 1.4, -z - 1, rgb(40, 120, 90), WHITE)
	Kit.sign(Kit.at(pen, 4.4, 0, 0, PI / 2), "SLOW-ISH", -7, 7, top + 7.4, top + 11, -0.9, -0.7, rgb(40, 120, 90), WHITE, true)
	for _, x in { -31, 31 } do
		Kit.bulb(pen, x, top - 3, -z + 1, 1.4, rgb(190, 130, 255), 30)
	end
end

return Works
