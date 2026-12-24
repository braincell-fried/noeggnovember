--!strict
-- Packs numbers into the text the game reads (see src/shared/Unpack.luau). Full precision here;
-- write.luau rounds them when it writes the files.

local Pack = {}

function Pack.num(n: number): string
	return string.format("%.17g", n)
end

-- "a b c", with a new line now and then so that no line gets very long.
function Pack.numbers(list: { number }): string
	local out: { string } = {}
	for i, n in list do
		table.insert(out, Pack.num(n))
		table.insert(out, if i == #list then "" elseif i % 12 == 0 then "\n" else " ")
	end
	return table.concat(out)
end

-- Words and numbers as one line.
function Pack.row(...: string | number): string
	local out: { string } = {}
	for _, value in { ... } do
		table.insert(out, if type(value) == "number" then Pack.num(value) else value :: string)
	end
	return table.concat(out, " ")
end

function Pack.points(list: { { x: number, z: number } }): string
	local flat: { number } = {}
	for _, p in list do
		table.insert(flat, p.x)
		table.insert(flat, p.z)
	end
	return Pack.numbers(flat)
end

function Pack.pose(p: { x: number, y: number, z: number, yaw: number }): string
	return Pack.row(p.x, p.y, p.z, p.yaw)
end

return Pack
