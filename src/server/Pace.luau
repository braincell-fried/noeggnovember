--!strict
-- Spreads the building of the world over many frames, so that the server never stands still.

local Pace = {}

-- Returns a function to call between pieces of work. It waits for the next frame once
-- `seconds` of this one have been used.
function Pace.new(seconds: number): () -> ()
	local start = os.clock()
	return function()
		if os.clock() - start > seconds then
			task.wait()
			start = os.clock()
		end
	end
end

return Pace
