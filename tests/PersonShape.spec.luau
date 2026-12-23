--!strict
-- Tests for PersonShape. Plain Luau, no test framework.
-- Run this file with a Luau runner that supports require-by-string.

local PersonShape = require("../src/shared/PersonShape")

local passed = 0
local failed = 0

-- Records one result and prints the name of any failed check.
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. name)
	end
end

local function finite(n: number): boolean
	return n == n and math.abs(n) < 1e6
end

-- Everything about a figure written out, to compare two of them.
local function write(figure: PersonShape.Figure): string
	local out = {}
	for _, p in figure.pieces do
		table.insert(out, string.format("%s %s %.4f %.4f %.4f %.4f %.4f %.4f %d %d %d", p.name, p.shape, p.x, p.y, p.z, p.sx, p.sy, p.sz, p.color.r, p.color.g, p.color.b))
		for _, m in p.face or {} do
			table.insert(out, string.format("%s %.3f %.3f %d", m.name, m.x, m.y, m.color.r))
		end
	end
	return table.concat(out, ";")
end

local NAMES = {
	"Grumpy Neighbour", "Big Dave", "Rosa", "Tanya", "Sleepy Neighbour", "Suspicious Neighbour", "Lucky", "Victor",
	"Label Linda", "Lawnmower Bob", "Grandpa Gus", "Dr. Hector Floss", "Biker Granny Bea", "Committee Karl",
	"DJ Wobble", "Surfer Coral", "Scoops Marco", "Vera Vogue", "Captain Ray", "Quiet Quentin", "Baron Biscuit",
	"Diva Ophelia", "Max Unicorn", "The Duchess", "Magnificent Mortimer", "Butler Nigel", "Penny Plum",
	"Cousin Nico", "Madame Fizz",
}
for i = 1, 60 do
	table.insert(NAMES, "person" .. i)
end

local purse = { r = 200, g = 50, b = 50 }
local seen: { [string]: string } = {}
local heights = { low = 100, high = 0 }

for _, name in NAMES do
	for _, style in { {}, { purse = purse }, { low = true } } :: { PersonShape.Style } do
		local figure = PersonShape.figure(name, style)
		local text = write(figure)
		check(name .. " is stable", text == write(PersonShape.figure(name, style)))

		if style.low then
			check(name .. " low has at most 8 pieces", #figure.pieces <= 8)
		else
			check(name .. " has 14 to 20 pieces: " .. #figure.pieces, #figure.pieces >= 14 and #figure.pieces <= 20)
		end

		local joints: { [string]: boolean } = {}
		for _, joint in figure.joints do
			check(name .. " joint parent comes first", joint.parent == nil or joints[joint.parent :: string] == true)
			check(name .. " joint numbers", finite(joint.x) and finite(joint.y) and finite(joint.z))
			joints[joint.name] = true
		end

		local bottom, headTop = 100, -100
		local names: { [string]: boolean } = {}
		for _, p in figure.pieces do
			local numbers = { p.x, p.y, p.z, p.sx, p.sy, p.sz, p.rx, p.ry, p.rz }
			local fine = true
			for _, n in numbers do
				fine = fine and finite(n)
			end
			check(name .. " " .. p.name .. " numbers", fine and p.sx > 0 and p.sy > 0 and p.sz > 0)
			check(name .. " " .. p.name .. " joint exists", p.joint == nil or joints[p.joint :: string] == true)
			check(name .. " " .. p.name .. " name is unique", not names[p.name])
			names[p.name] = true
			-- the only rotated pieces that matter for height are upright cylinders (length in sx)
			local tall = if p.shape == "Cylinder" and p.rz == 90 then p.sx else p.sy
			bottom = math.min(bottom, p.y - tall / 2)
			if p.name == "Head" then
				headTop = p.y + p.sy / 2 + 3
			end
		end
		check(name .. " stands on the ground: " .. bottom, math.abs(bottom + 3) < 0.12)
		check(name .. " head top 4.9 to 5.7: " .. headTop, headTop >= 4.9 and headTop <= 5.7)
		heights.low = math.min(heights.low, headTop)
		heights.high = math.max(heights.high, headTop)

		if not style.low and not style.purse then
			check(name .. " looks different from " .. tostring(seen[text]), seen[text] == nil)
			seen[text] = name
			for _, part in { "Head", "NeckSkin", "LeftHand", "RightHand", "LeftShoe", "RightShoe", "Face" } do
				check(name .. " has " .. part, names[part] == true)
			end
		end
	end
end
check("people differ in height", heights.high - heights.low > 0.4)

-- Style colours are used.
local styled = PersonShape.figure("Rosa", { shirt = { r = 1, g = 2, b = 3 }, hair = { r = 4, g = 5, b = 6 } })
for _, p in styled.pieces do
	if p.name == "Torso" then
		check("shirt colour", p.color.r == 1 and p.color.b == 3)
	elseif p.name == "Hair" then
		check("hair colour", p.color.r == 4 and p.color.b == 6)
	end
end

-- Joint limits, for every state over a long time and several speeds.
local LIMITS: { [string]: number } = {
	Waist = 0.3, Neck = 0.3, LeftHip = 0.9, RightHip = 0.9, LeftKnee = 1.3, RightKnee = 1.3,
	LeftShoulder = 3.1, RightShoulder = 3.1, LeftElbow = 2, RightElbow = 2,
}
for _, state in { "idle", "walk", "talk", "angry", "wave" } :: { PersonShape.State } do
	for _, speed in { 0, 4, 10, 20, 40 } do
		local good = true
		for i = 0, 400 do
			for name, a in PersonShape.pose(state, i * 0.037, speed) do
				local limit = LIMITS[name]
				good = good and limit ~= nil and finite(a.rx) and finite(a.ry) and finite(a.rz)
				good = good and math.abs(a.rx) <= limit and math.abs(a.ry) <= limit and math.abs(a.rz) <= limit
				if string.find(name, "Knee") then
					good = good and a.rx <= 0 -- knees only fold backwards
				elseif string.find(name, "Elbow") then
					good = good and a.rx >= 0 -- elbows only fold forwards
				end
			end
		end
		check(state .. " at " .. speed .. " stays inside joint limits", good)
	end
end
check("walking moves the legs", math.abs(PersonShape.pose("walk", 0.2, 8).LeftHip.rx) > 0.2)
check("standing keeps the legs", PersonShape.pose("walk", 0.2, 0).LeftHip.rx == 0)

print(string.format("%d passed, %d failed", passed, failed))
