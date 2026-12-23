--!strict
-- Tests for CarShapes. Plain Luau, no test framework.
-- Run this file with a Luau runner that supports require-by-string.

local CarShapes = require("../src/shared/CarShapes")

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

-- How far a turned box reaches from its centre along the world axes.
local function reach(p: any): (number, number, number)
	local function rot(x: number, y: number, z: number): (number, number, number)
		-- CFrame.Angles = Rx * Ry * Rz, so a vector is turned by Z first, then Y, then X
		local c, s = math.cos(math.rad(p.rz)), math.sin(math.rad(p.rz))
		x, y = c * x - s * y, s * x + c * y
		c, s = math.cos(math.rad(p.ry)), math.sin(math.rad(p.ry))
		x, z = c * x + s * z, -s * x + c * z
		c, s = math.cos(math.rad(p.rx)), math.sin(math.rad(p.rx))
		y, z = c * y - s * z, s * y + c * z
		return math.abs(x), math.abs(y), math.abs(z)
	end
	local ex, ey, ez = rot(p.sx / 2, 0, 0)
	local fx, fy, fz = rot(0, p.sy / 2, 0)
	local gx, gy, gz = rot(0, 0, p.sz / 2)
	return ex + fx + gx, ey + fy + gy, ez + fz + gz
end

local function finite(p: any): boolean
	for _, key in { "x", "y", "z", "sx", "sy", "sz", "rx", "ry", "rz" } do
		local v = p[key]
		if v ~= v or math.abs(v) == math.huge then
			return false
		end
	end
	return p.sx > 0 and p.sy > 0 and p.sz > 0
end

local function inside(list: { any }, halfX: number): boolean
	for _, p in list do
		local x, y, z = reach(p)
		if math.abs(p.x) + x > halfX + 1e-6 or math.abs(p.z) + z > 7.5 + 1e-6 or p.y - y < -1e-6 then
			return false
		end
	end
	return true
end

local function allFinite(list: { any }): boolean
	for _, p in list do
		if not finite(p) then
			return false
		end
	end
	return true
end

check("seven kinds", #CarShapes.KINDS == 7)

for _, kind in CarShapes.KINDS do
	local full = CarShapes.full(kind, "ABC")
	local patches = CarShapes.patches(kind)
	local tyres = CarShapes.tyres(kind)
	local parts = #full
	check(kind .. ": at most 45 pieces (" .. parts .. ")", parts <= 45)
	check(kind .. ": 125 to 167 patches (" .. #patches .. ")", #patches >= 125 and #patches <= 167)
	check(kind .. ": four tyres", #tyres == 4)
	check(kind .. ": numbers are sane", allFinite(full) and allFinite(patches) and allFinite(tyres))
	check(kind .. ": pieces fit the driveway", inside(full, 3.8))
	check(kind .. ": patches fit 7.4 x 15", inside(patches, 3.7))
	check(kind .. ": tyre discs within 3.8", inside(tyres, 3.8))
	check(kind .. ": same patches every time", CarShapes.patches(kind) == patches)

	local body, solid, plates, names = 0, 0, 0, {} :: { [string]: number }
	local decorative = true
	for _, p in full do
		names[p.name] = (names[p.name] or 0) + 1
		if p.name == "Body" then
			body += 1
			check(kind .. ": body centre height", p.y >= 1.8 and p.y <= 2.8 and p.solid)
		end
		if p.solid then
			solid += 1
		end
		if p.role == "plate" and p.text == "ABC" then
			plates += 1
		end
		if p.solid and (p.role == "rim" or p.role == "tyre" or p.role == "trim") then
			decorative = false
		end
	end
	check(kind .. ": exactly one Body", body == 1)
	check(kind .. ": only hull pieces are solid", decorative and solid <= 18)
	check(kind .. ": two plates with the text", plates == 2)
	check(kind .. ": windscreen, lamps, mirrors, wheels", names.Windscreen == 1 and names.HeadLight == 2 and names.TailLight == 2 and names.Mirror == 2 and names.Wheel == 4 and names.Rim == 2)

	-- No two patches sit in the same place.
	local apart = true
	for i = 1, #patches do
		for j = i + 1, #patches do
			local a, b = patches[i], patches[j]
			if (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2 < 0.04 then
				apart = false
			end
		end
	end
	check(kind .. ": patches are apart", apart)

	for _, tiny in { false, true } do
		local low = CarShapes.lowDetail(kind, tiny)
		local head, tail = false, false
		for _, p in low do
			head = head or p.name == "head" and p.role == "head"
			tail = tail or p.name == "tail" and p.role == "tail"
		end
		local max = if tiny then 12 else 14
		check(kind .. ": low detail " .. #low .. " pieces", #low <= max and low[1].name == "Body" and head and tail and allFinite(low) and inside(low, 3.7))
	end
	check(kind .. ": length", CarShapes.length(kind) > 11 and CarShapes.length(kind) <= 15)
	print(string.format("%-10s pieces %d patches %d low %d/%d length %.1f", kind, parts, #patches, #CarShapes.lowDetail(kind, false), #CarShapes.lowDetail(kind, true), CarShapes.length(kind)))
end

local CLIENTS = { "dave", "rosa", "tanya", "victor", "maple_linda", "maple_bob", "maple_gus", "maple_hector", "maple_bea", "neon_dj", "neon_coral", "neon_marco", "neon_vera", "neon_ray", "gold_baron", "gold_ophelia", "gold_max", "gold_duchess", "gold_mortimer" }
local used: { [string]: boolean } = {}
local plates: { [string]: boolean } = {}
for _, id in CLIENTS do
	used[CarShapes.kindOf(id)] = true
	local plate = CarShapes.plateOf(id)
	check(id .. " has their own plate", plate ~= nil and #plate <= 8 and not plates[plate or ""])
	plates[plate or ""] = true
end
check("19 clients", #CLIENTS == 19)
for _, kind in CarShapes.KINDS do
	check(kind .. " is driven by someone", used[kind] == true)
end
check("unknown id is a sedan", CarShapes.kindOf("nobody") == "sedan" and CarShapes.kindOf("") == "sedan")
check("Big Dave drives a pickup", CarShapes.kindOf("dave") == "pickup")

print(string.format("%d passed, %d failed", passed, failed))
