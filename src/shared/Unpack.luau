--!strict
-- Reads the packed text of the generated data modules: numbers and words with spaces between.

local Unpack = {}

function Unpack.numbers(text: string): { number }
	local out: { number } = {}
	for word in string.gmatch(text, "%S+") do
		table.insert(out, tonumber(word) :: number)
	end
	return out
end

-- One list of words for every line.
function Unpack.rows(text: string): { { string } }
	local out: { { string } } = {}
	for line in string.gmatch(text, "[^\n]+") do
		table.insert(out, string.split(line, " "))
	end
	return out
end

return Unpack
