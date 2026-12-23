--!strict
-- The server's one clock and weather. It publishes two GameState attributes that every
-- client and server script reads: "Hour" (0 to 24, once a second) and "Weather"
-- ("clear", "cloudy" or "rain"). The rules themselves are in Shared/DayCycle.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DayCycle = require(ReplicatedStorage.Shared.DayCycle)

local TICK = 1
local FIRST_CLEAR_MIN = 300 -- a new server has at least this many dry, clear seconds
local FIRST_CLEAR_MAX = 420

-- Every live server gets its own weather; in Studio (no JobId) it is the same each time.
local random = Random.new(if #(game.JobId or "") > 0 then os.time() else 7)

local elapsed = 0
local current: DayCycle.Weather = "clear"
local left = 0
local heldHour: number? = nil
local heldWeather: DayCycle.Weather? = nil
local started = false

local Weather = {}

local function publish()
	local gameState = ReplicatedStorage:FindFirstChild("GameState")
	if gameState then
		gameState:SetAttribute("Hour", heldHour or DayCycle.hourAt(elapsed))
		gameState:SetAttribute("Weather", heldWeather or current)
	end
end

function Weather.start()
	if started then
		return
	end
	started = true
	ReplicatedStorage:WaitForChild("GameState")
	left = random:NextInteger(FIRST_CLEAR_MIN, FIRST_CLEAR_MAX)
	publish()
	task.spawn(function()
		while true do
			local passed = task.wait(TICK)
			elapsed += passed
			-- while held, the weather waits too
			if not heldWeather then
				left -= passed
				if left <= 0 then
					current, left = DayCycle.nextWeather(current, random:NextNumber())
				end
			end
			publish()
		end
	end)
end

-- For tests (server only): freeze the hour and the weather.
function Weather.hold(hour: number, weather: DayCycle.Weather)
	heldHour = hour % 24
	heldWeather = weather
	publish()
end

function Weather.release()
	heldHour = nil
	heldWeather = nil
	publish()
end

return Weather
