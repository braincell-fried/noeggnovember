--!strict
-- Tests for Facade, the house front grammar. Plain Luau, no test framework.
-- Run from inside tests/ with a Luau runner that supports require-by-string.

local Facade = require("../src/shared/Facade")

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

-- Every houseSize in src/shared/Clients.luau, in order: id, kind, width, height, depth.
-- (Clients needs Color3 and Vector3, so it cannot be required here.)
local HOUSES: { { any } } = {
	{ "door1", "refuser", 24, 10, 20 },
	{ "dave", "client", 24, 10, 20 },
	{ "rosa", "client", 24, 10, 20 },
	{ "tanya", "client", 24, 10, 20 },
	{ "door2", "refuser", 24, 10, 20 },
	{ "door3", "refuser", 24, 10, 20 },
	{ "lucky", "pawn", 24, 10, 20 },
	{ "victor", "client", 48, 16, 30 },
	{ "maple_linda", "client", 28, 12, 22 },
	{ "maple_bob", "client", 30, 12, 22 },
	{ "maple_gus", "client", 26, 11, 22 },
	{ "maple_hector", "client", 32, 13, 24 },
	{ "maple_bea", "client", 28, 12, 22 },
	{ "maple_karl", "refuser", 26, 11, 22 },
	{ "neon_dj", "client", 28, 13, 22 },
	{ "neon_coral", "client", 30, 12, 22 },
	{ "neon_marco", "client", 28, 12, 22 },
	{ "neon_vera", "client", 36, 15, 24 },
	{ "neon_ray", "client", 30, 13, 24 },
	{ "neon_mime", "refuser", 26, 12, 22 },
	{ "gold_baron", "client", 40, 16, 26 },
	{ "gold_ophelia", "client", 44, 17, 28 },
	{ "gold_max", "client", 46, 18, 28 },
	{ "gold_duchess", "client", 48, 18, 30 },
	{ "gold_mortimer", "client", 42, 16, 28 },
	{ "gold_butler", "refuser", 38, 15, 26 },
}

local function overlaps(box: Facade.Box, x0: number, x1: number, y0: number, y1: number): boolean
	return box.x0 < x1 and box.x1 > x0 and box.y0 < y1 and box.y1 > y0
end

local STYLES: { Facade.Style } = { "rust", "maple", "neon", "gold" }
local most: { [string]: number } = {}

for _, style in STYLES do
	for _, house in HOUSES do
		local half: number = house[3] / 2
		for index = 1, 8 do
			local spec: Facade.Spec =
				{ half = half, height = house[4], depth = house[5], kind = house[2], index = index }
			local boxes = Facade.build(style, spec)
			local label = `{style} {house[1]} #{index}`
			most[style] = math.max(most[style] or 0, #boxes)
			check(label .. " has something on it", #boxes >= 6)
			check(label .. " at most 22 boxes", #boxes <= 22)
			local windows, lit, sound, clear, near = 0, 0, true, true, true
			for _, b in boxes do
				if not (b.x1 > b.x0 and b.y1 > b.y0 and b.z1 > b.z0) then
					sound = false
				end
				-- Door, name plate and front glass, on the front of the house.
				if
					b.z0 < 14.9
					and (overlaps(b, -6.5, -1.5, 0, 8) or overlaps(b, -7, -1, 8.4, 9.6) or overlaps(b, 0.5, 6.5, 3, 7))
				then
					clear = false
				end
				-- Side glass on the right wall.
				if b.x1 > half - 1 and b.z0 < 22 and b.z1 > 16 and b.y0 < 7 and b.y1 > 3 then
					clear = false
				end
				if b.x0 < -half - 0.5 or b.x1 > half + 0.5 or b.y0 < 0 or b.y1 > house[4] or b.z1 > 14.5 or b.z0 < 11.5 then
					near = false
				end
				if b.name == "Window" then
					windows += 1
					if b.glow then
						lit += 1
					end
				end
			end
			check(label .. " boxes have size", sound)
			check(label .. " keeps door, plate and glass clear", clear)
			check(label .. " stays on the front wall", near)
			if house[2] ~= "pawn" then
				check(label .. " has a lit window", windows >= 2 and lit >= 1)
			else
				check(label .. " pawn front gets no windows", windows == 0)
			end
			local again = Facade.build(style, spec)
			local same = #again == #boxes
			for i, b in boxes do
				local a = again[i]
				same = same and a ~= nil and a.x0 == b.x0 and a.y0 == b.y0 and a.color.r == b.color.r and a.glow == b.glow
			end
			check(label .. " is the same every time", same)
		end
	end
end

-- The side walls.
for _, style in STYLES do
	for _, house in HOUSES do
		local half: number, back = house[3] / 2, 14 + house[5]
		for index = 1, 4 do
			local spec: Facade.Spec = { half = half, height = house[4], depth = house[5], kind = house[2], index = index }
			local boxes = Facade.sides(style, spec)
			local label = `{style} {house[1]} #{index} sides`
			check(label .. " have 4 to 7 pieces", #boxes >= 4 and #boxes <= 7)
			local onWall, glass, car, sizes = true, true, true, true
			for _, b in boxes do
				local right = b.x0 > 0
				local outside = if right then b.x1 - half else -half - b.x0
				-- Touches its wall, sticks out a little, and stays between the corners.
				onWall = onWall and outside > 0.05 and outside <= 1.05 and (if right then b.x0 <= half + 0.2 else b.x1 >= -half - 0.2)
				onWall = onWall and b.z0 >= 14.25 and b.z1 <= back and b.y0 >= 0 and b.y1 <= house[4]
				sizes = sizes and b.x1 > b.x0 and b.y1 > b.y0 and b.z1 > b.z0
				-- The window the owner watches from, and anything thick next to the car.
				glass = glass and not (right and b.z0 < 22 and b.z1 > 16 and b.y0 < 7 and b.y1 > 3)
				car = car and not (right and b.z0 < 24 and outside > 0.3)
			end
			check(label .. " sit on the wall", onWall)
			check(label .. " have size", sizes)
			check(label .. " keep the side window clear", glass)
			check(label .. " keep the car side flat", car)
		end
	end
end

for _, style in STYLES do
	print(`{style}: most boxes on one house {most[style]}`)
end
print(string.format("Facade tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d Facade test(s) failed", failed))
end
