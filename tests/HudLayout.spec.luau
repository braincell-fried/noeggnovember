--!strict
-- The phone menu's row of tabs and the map tab's layout and zoom arithmetic.
local HudLayout = require("../src/client/HudLayout")

local passed, failed = 0, 0
local function check(name: string, ok: boolean, detail: any?)
	if ok then
		passed += 1
	else
		failed += 1
		print("FAIL " .. name .. (if detail ~= nil then ": " .. tostring(detail) else ""))
	end
end

-- Eight tabs fit a 667x375 phone without scrolling, and stay finger sized.
for _, screen in { { 667, 317 }, { 724, 296 }, { 1920, 1022 }, { 1024, 710 } } do
	local menu = HudLayout.compute(screen[1], screen[2], 0, false).menu
	local w = HudLayout.tabWidth(menu.w, 8)
	check("tabs fit " .. screen[1], w * 8 + 4 * 7 <= menu.w - 62, w)
	check("tabs fingers " .. screen[1], w >= 66, w)

	local pageW, pageH = HudLayout.menuPage(menu)
	local map = HudLayout.map(pageW, pageH)
	check("map inside width " .. screen[1], map.side.x + map.side.w <= pageW and map.view.x + map.view.w <= map.side.x)
	check("map inside height " .. screen[1], map.view.h <= pageH and map.side.h <= pageH)
	check("map is big " .. screen[1], map.view.w >= 300 and map.view.h >= 190, map.view.w .. "x" .. map.view.h)
	check("side fits four buttons " .. screen[1], map.side.w >= 4 * 44 + 3 * 4)
	check("side height " .. screen[1], map.side.h >= 188, map.side.h)

	local zooms = HudLayout.mapZooms(map.view.w, map.view.h, 3600, 4300)
	check("three zoom levels", #zooms == 3 and zooms[1] < zooms[2] and zooms[2] < zooms[3])
	check("overview shows all", 3600 * zooms[1] <= map.view.w + 0.01 and 4300 * zooms[1] <= map.view.h + 0.01)
end
check("many tabs never get tiny", HudLayout.tabWidth(400, 8) >= 66)

-- The map never leaves a gap at the sides when it is bigger than the window.
check("pan clamps left", HudLayout.mapPan(-500, 400, 1000) == 0)
check("pan clamps right", HudLayout.mapPan(5000, 400, 1000) == 400 - 1000)
check("pan centres a place", HudLayout.mapPan(500, 400, 1000) == -300)
check("small map sits in the middle", HudLayout.mapPan(10, 400, 100) == 150)

print(string.format("%d passed, %d failed", passed, failed))
