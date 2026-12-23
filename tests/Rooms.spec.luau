--!strict
-- Tests for Rooms, the furniture of the homes. Plain Luau, no test framework.
-- Run from inside tests/ with a Luau runner that supports require-by-string.

local Rooms = require("../src/shared/Rooms")

local passed = 0
local failed = 0

local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. name)
	end
end

local EPS = 1e-6

-- Every lot in src/shared/Clients.luau, in order: id, kind, city, width, height, depth.
-- (Clients needs Color3 and Vector3, so it cannot be required here.)
local HOUSES: { { any } } = {
	{ "door1", "refuser", "rustwood", 24, 10, 20 },
	{ "dave", "client", "rustwood", 24, 10, 20 },
	{ "rosa", "client", "rustwood", 24, 10, 20 },
	{ "tanya", "client", "rustwood", 24, 10, 20 },
	{ "door2", "refuser", "rustwood", 24, 10, 20 },
	{ "door3", "refuser", "rustwood", 24, 10, 20 },
	{ "lucky", "pawn", "rustwood", 24, 10, 20 },
	{ "victor", "client", "rustwood", 48, 16, 30 },
	{ "maple_linda", "client", "maple", 28, 12, 22 },
	{ "maple_bob", "client", "maple", 30, 12, 22 },
	{ "maple_gus", "client", "maple", 26, 11, 22 },
	{ "maple_hector", "client", "maple", 32, 13, 24 },
	{ "maple_bea", "client", "maple", 28, 12, 22 },
	{ "maple_karl", "refuser", "maple", 26, 11, 22 },
	{ "neon_dj", "client", "neon", 28, 13, 22 },
	{ "neon_coral", "client", "neon", 30, 12, 22 },
	{ "neon_marco", "client", "neon", 28, 12, 22 },
	{ "neon_vera", "client", "neon", 36, 15, 24 },
	{ "neon_ray", "client", "neon", 30, 13, 24 },
	{ "neon_mime", "refuser", "neon", 26, 12, 22 },
	{ "gold_baron", "client", "goldcrest", 40, 16, 26 },
	{ "gold_ophelia", "client", "goldcrest", 44, 17, 28 },
	{ "gold_max", "client", "goldcrest", 46, 18, 28 },
	{ "gold_duchess", "client", "goldcrest", 48, 18, 30 },
	{ "gold_mortimer", "client", "goldcrest", 42, 16, 28 },
	{ "gold_butler", "refuser", "goldcrest", 38, 15, 26 },
}

-- True when a box touches the floor, a wall or the ceiling, or another box (round and turned
-- pieces count by the space they fill).
local function attached(box: Rooms.Box, clear: Rooms.Clearance, boxes: { Rooms.Box }): boolean
	local x0, x1, y0, y1, z0, z1 = Rooms.bounds(box)
	if y0 < Rooms.FLOOR + EPS or x0 < clear.L + 0.2 or x1 > clear.R - 0.2 or z1 > clear.B - 0.2 or z0 < clear.F + 0.2 then
		return true
	end
	if y1 > clear.top - Rooms.PANEL - EPS then
		return true
	end
	for _, other in boxes do
		if other ~= box then
			local a0, a1, b0, b1, c0, c1 = Rooms.bounds(other)
			local t = 0.02
			if x0 <= a1 + t and a0 <= x1 + t and y0 <= b1 + t and b0 <= y1 + t and z0 <= c1 + t and c0 <= z1 + t then
				return true
			end
		end
	end
	return false
end

-- True when some box lies on this wall point. `axis` "front": (u, y) on z = F; "right": on x = R.
local function covered(boxes: { Rooms.Box }, clear: Rooms.Clearance, axis: string, u: number, y: number): boolean
	for _, box in boxes do
		local x0, x1, y0, y1, z0, z1 = Rooms.bounds(box)
		if axis == "front" and z0 <= clear.F + EPS and x0 - EPS <= u and u <= x1 + EPS and y0 - EPS <= y and y <= y1 + EPS then
			return true
		end
		if axis == "right" and x1 >= clear.R - EPS and x1 - x0 < 0.5 and z0 - EPS <= u and u <= z1 + EPS and y0 - EPS <= y and y <= y1 + EPS then
			return true
		end
	end
	return false
end

local total = 0

for _, house in HOUSES do
	local id, kind, city = house[1], house[2], house[3]
	local half, height, depth = house[4] / 2, house[5], house[6]
	local label = id
	local boxes = Rooms.furnish(city, { half = half, height = height, depth = depth, id = id, index = 1, kind = kind })
	local clear = Rooms.clearance(half, height, depth, id)
	local count = #boxes
	total += count
	local mansion = kind == "client" and half * 2 >= 40

	local names: { [string]: number } = {}
	for _, box in boxes do
		names[box.name] = (names[box.name] or 0) + 1
	end
	local function has(name: string): number
		return names[name] or 0
	end
	local personal, shapes = 0, 0
	for _, box in boxes do
		if string.sub(box.name, 1, 8) == "Personal" then
			personal += 1
		end
		if box.shape and box.shape ~= "Block" then
			shapes += 1
		end
	end
	if kind ~= "pawn" then
		print(string.format("  %-14s %-8s %2d parts", id, kind, count))
	end

	-- Counts: pawn none, refusers at most 12, small homes 20 to 28, mansions 30 to 40.
	if kind == "pawn" then
		check(label .. " pawn shop has no furniture", count == 0)
		continue
	elseif kind == "refuser" then
		check(label .. " refuser has 6 to 12 parts (" .. count .. ")", count >= 6 and count <= 12)
	elseif mansion then
		check(label .. " mansion has 30 to 40 parts (" .. count .. ")", count >= 30 and count <= 40)
	else
		check(label .. " home has 20 to 28 parts (" .. count .. ")", count >= 20 and count <= 28)
	end
	check(label .. " has a ceiling", has("Ceiling") == 1)
	check(label .. " has one ceiling lamp", has("CeilingLamp") == 1)
	check(label .. " has a personal piece", personal >= 1)
	check(label .. " has a picture", has("Picture") + has("GiltFrame") >= 1)
	check(label .. " has round or sloped pieces", shapes >= 1)
	if kind == "client" then
		check(label .. " has two curtains", has("Curtain") == 2)
		check(label .. " pictures have a motif", has("PictureCanvas") >= 1 and has("PictureMotif") >= 1)
	end
	if mansion then
		check(label .. " has a sofa and a dining table", has("SofaSeat") == 1 and has("TableTop") >= 1 and has("TableLeg") >= 4)
		check(label .. " has a piano or columns", has("Piano") == 1 or has("Column") >= 2)
	end

	-- No outside paint: every point of the front and right walls is covered, door and glass are not.
	if kind == "client" then
		local bare, hidden = 0, 0
		for u = clear.L + 0.25, clear.R - 0.25, 0.5 do
			for y = 0.45, height - 0.2, 0.5 do
				local door = u > -6.5 and u < -1.5 and y < 8
				local glass = u > 0.5 and u < 6.5 and y > 3 and y < 7
				local on = covered(boxes, clear, "front", u, y)
				if (door or glass) and on then
					hidden += 1
				elseif not (door or glass) and not on then
					bare += 1
				end
			end
		end
		for z = clear.F + 0.25, clear.B - 0.25, 0.5 do
			for y = 0.45, height - 0.2, 0.5 do
				local glass = z > 16 and z < 22 and y > 3 and y < 7
				local on = covered(boxes, clear, "right", z, y)
				if glass and on then
					hidden += 1
				elseif not glass and not on then
					bare += 1
				end
			end
		end
		check(label .. " front and right walls are covered (" .. bare .. " bare)", bare == 0)
		check(label .. " nothing flat over door or glass (" .. hidden .. ")", hidden == 0)
	end

	for i, box in boxes do
		local tag = label .. " " .. box.name .. " #" .. i
		check(tag .. " has a real size", box.x1 - box.x0 >= 0.05 - EPS and box.y1 - box.y0 >= 0.05 - EPS and box.z1 - box.z0 >= 0.05 - EPS)
		check(tag .. " has finite numbers", box.x0 == box.x0 and box.x1 < math.huge and box.y1 < math.huge and box.z1 < math.huge and box.x0 > -math.huge)
		check(tag .. " has a colour in range", box.color.r >= 0 and box.color.r <= 255 and box.color.g >= 0 and box.color.g <= 255 and box.color.b >= 0 and box.color.b <= 255)
		check(tag .. " has a material name", box.material ~= nil and #box.material > 0)
		if box.shape == "Ball" then
			check(tag .. " ball has equal sides", math.abs((box.x1 - box.x0) - (box.y1 - box.y0)) < EPS and math.abs((box.x1 - box.x0) - (box.z1 - box.z0)) < EPS)
		elseif box.shape == "Cylinder" then
			check(tag .. " cylinder is round", math.abs((box.y1 - box.y0) - (box.z1 - box.z0)) < EPS)
		end
		if Rooms.STRUCTURE[box.name] then
			local x0, x1, _, y1, z0, z1 = Rooms.bounds(box)
			local inside = x0 >= clear.L - EPS and x1 <= clear.R + EPS and z0 >= clear.F - EPS and z1 <= clear.B + EPS and y1 <= height + EPS
			check(tag .. " panel is inside the walls", inside)
		else
			local problem = Rooms.problem(box, clear)
			check(tag .. " is fine to stand (" .. tostring(problem) .. ")", problem == nil)
		end
		check(tag .. " is attached to something", attached(box, clear, boxes))
	end

	-- No two pieces share volume (rugs are flat and may lie under furniture).
	for i = 1, count do
		for j = i + 1, count do
			local a, b = boxes[i], boxes[j]
			if a.name ~= "Rug" and b.name ~= "Rug" then
				check(label .. " " .. a.name .. " does not overlap " .. b.name, not Rooms.overlaps(a, b))
			end
		end
	end
end

check("all 26 homes add up to at most 800 parts (" .. total .. ")", total <= Rooms.MAX_ALL)
print("  total parts " .. total)

-- Turned boxes report the space they fill.
do
	local leg: Rooms.Box = { name = "T", x0 = -1, x1 = 1, y0 = -0.1, y1 = 0.1, z0 = -0.1, z1 = 0.1, color = { r = 0, g = 0, b = 0 }, material = "Wood", rz = 90 }
	local x0, x1, y0, y1 = Rooms.bounds(leg)
	check("a stood-up cylinder is tall", math.abs(x1 - x0 - 0.2) < EPS and math.abs(y1 - y0 - 2) < EPS)
end

-- The same house gives the same furniture every time.
local a = Rooms.furnish("maple", { half = 14, height = 12, depth = 22, id = "maple_bob", index = 2 })
local b = Rooms.furnish("maple", { half = 14, height = 12, depth = 22, id = "maple_bob", index = 2 })
local same = #a == #b
if same then
	for i, box in a do
		same = same and box.name == b[i].name and box.x0 == b[i].x0 and box.z0 == b[i].z0 and box.material == b[i].material
	end
end
check("same house, same furniture", same)

-- Every city has its own set, and an unknown city gets none (fail soft, nothing to crash).
local styles = { "rustwood", "maple", "neon", "goldcrest" }
for _, style in styles do
	local set = Rooms.furnish(style, { half = 12, height = 10, depth = 20, id = "test_" .. style, index = 1 })
	check(style .. " has furniture", #set >= 20)
end
check("an unknown city is still furnished", #Rooms.furnish("nowhere", { half = 12, height = 10, depth = 20, id = "x", index = 1 }) >= 20)
check("pawn kind has no furniture", #Rooms.furnish("rustwood", { half = 12, height = 10, depth = 20, id = "x", index = 1, kind = "pawn" }) == 0)

-- Walking lines: a box on a line is refused, the same box well away is fine.
local clear = Rooms.clearance(12, 10, 20, "dave")
local onLine: Rooms.Box = { name = "T", x0 = -4.5, x1 = -3.5, y0 = 0.2, y1 = 1, z0 = 19, z1 = 20, color = { r = 0, g = 0, b = 0 }, material = "Wood" }
check("a box on the door line is refused", Rooms.problem(onLine, clear) == "on a walking line")
local away: Rooms.Box = { name = "T", x0 = -10, x1 = -9, y0 = 0.2, y1 = 1, z0 = 22, z1 = 23, color = { r = 0, g = 0, b = 0 }, material = "Wood" }
check("a box well away is fine", Rooms.problem(away, clear) == nil)
local tall: Rooms.Box = { name = "T", x0 = -4.5, x1 = -3.5, y0 = 6.5, y1 = 7, z0 = 19, z1 = 20, color = { r = 0, g = 0, b = 0 }, material = "Wood" }
check("above the walking height a line does not matter (height rule)", Rooms.problem(tall, clear) ~= "on a walking line")
local inDoor: Rooms.Box = { name = "T", x0 = -6, x1 = -5, y0 = 0.2, y1 = 1, z0 = 15.5, z1 = 16.5, color = { r = 0, g = 0, b = 0 }, material = "Wood" }
check("the door's swing is kept clear", Rooms.problem(inDoor, clear) == "in a spot that must stay clear")

print(string.format("Rooms tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d Rooms test(s) failed", failed))
end
