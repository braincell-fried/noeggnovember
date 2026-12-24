--!strict
-- Where every HUD element goes. Plain numbers only (no engine calls), so overlaps can be
-- checked outside Studio. All positions are pixels inside the safe area of the screen.
-- Sizes are a share of the screen, kept between a smallest and a largest value.

export type Rect = { x: number, y: number, w: number, h: number }

export type Layout = {
	compact: boolean, -- true on phones (short screens)
	bar: Rect,
	hint: Rect,
	objective: Rect,
	reward: Rect,
	checklist: Rect,
	rowHeight: number,
	chips: Rect,
	chipHeight: number,
	meter: Rect,
	toasts: Rect,
	toastHeight: number,
	toastMax: number,
	dialog: Rect,
	phone: Rect, -- the round button that opens the phone menu
	menu: Rect, -- the phone menu itself
}

local HudLayout = {}

HudLayout.ROW_GAP = 2
HudLayout.TOAST_GAP = 3

local function scaled(share: number, size: number, smallest: number, largest: number): number
	return math.floor(math.clamp(share * size, smallest, largest))
end

local function centred(width: number, w: number, y: number, h: number): Rect
	return { x = math.floor((width - w) / 2), y = y, w = w, h = h }
end

-- `rows` is the number of checklist rows (0 when there is no job).
function HudLayout.compute(width: number, height: number, rows: number, inDialog: boolean, inMenu: boolean?): Layout
	local compact = height < 600

	-- Top centre, stacked: job bar, hint, objective, money popup.
	local bar = centred(width, scaled(0.36, width, 220, 520), 4, scaled(0.09, height, 26, 44))
	local hint = centred(width, scaled(0.44, width, 260, 700), bar.y + bar.h + 4, scaled(0.065, height, 18, 28))
	local objectiveY = if rows > 0 then hint.y + hint.h + 4 else 4
	local objective = centred(width, scaled(0.44, width, 260, 640), objectiveY, scaled(0.11, height, 30, 48))
	local reward =
		centred(width, scaled(0.25, width, 140, 400), objective.y + objective.h + 2, scaled(0.078, height, 22, 80))

	-- Left column: checklist, then chips. On big screens it starts below the chat window.
	local columnY = if compact then 4 else 290
	local columnW = scaled(0.22, width, 140, 250)
	local rowHeight = if compact then 19 else 28
	local listHeight = if rows > 0 then rows * rowHeight + (rows - 1) * HudLayout.ROW_GAP else 0
	local checklist = { x = 6, y = columnY, w = columnW, h = listHeight }
	local chipHeight = if compact then 22 else 30
	local chipsY = columnY + (if rows > 0 then listHeight + 4 else 0)
	local chips = { x = 6, y = chipsY, w = columnW, h = chipHeight * 3 + HudLayout.ROW_GAP * 2 }

	-- Just under the crosshair.
	local meter = centred(width, scaled(0.24, width, 140, 300), math.floor(height * 0.5), scaled(0.07, height, 22, 30))

	-- Right side, under the player list and above the jump button.
	local toastW = scaled(0.33, width, 200, 420)
	local toastY = if compact then math.max(122, objective.y + objective.h + 3) else 230
	local toastHeight = 56
	local toastMax = 3
	if compact then
		-- Two messages with room for two lines each: three thin ones were too small to read.
		toastMax = 2
		toastHeight = math.clamp(math.floor((height - 92 - toastY - HudLayout.TOAST_GAP) / 2), 30, 46)
	end
	local toastX = width - toastW - 6
	if compact and inDialog then
		-- The dialog is wide on phones, so messages move to the top centre while it is open.
		toastX = math.floor((width - toastW) / 2)
		toastY = objective.y + objective.h + 3
		toastHeight = math.clamp(math.floor((height - 136 - toastY) / 2), 28, 46)
	end

	-- Bottom centre. On phones it stays between the thumbstick and the jump button.
	local dialogW = if width < 600 then math.floor(width * 0.92) else scaled(1, width - 328, 300, 560)
	local dialogH = 124
	local dialogY = height - dialogH - 6
	if not compact then
		-- Between the left column and its mirror image, so it never covers the column in a small window.
		dialogW = math.min(scaled(0.4, width, 480, 680), math.max(300, width - 2 * (columnW + 12)))
		dialogH = 170
		dialogY = height - dialogH - 100 -- above the hotbar
		if inDialog then
			-- In a small window there is only room for one or two messages above the dialog.
			local room = dialogY - 3 - toastY + HudLayout.TOAST_GAP
			toastMax = math.clamp(math.floor(room / (toastHeight + HudLayout.TOAST_GAP)), 1, 3)
		end
	end

	-- Under the left column, where neither the thumbstick's resting place nor the dialog is.
	local phoneSize = if compact then 48 else 56
	local phone = { x = 6, y = chips.y + chips.h + 4, w = phoneSize, h = phoneSize }

	-- Phones give the menu almost the whole screen.
	local menu: Rect
	if compact or width < 800 then
		menu = { x = 6, y = 6, w = width - 12, h = height - 12 }
	else
		local menuW = math.min(760, width - 80)
		local menuH = math.min(480, height - 120)
		menu = centred(width, menuW, math.floor((height - menuH) / 2), menuH)
	end

	if inMenu then
		-- One message at a time, over the menu's status line, so it never hides a button.
		toastMax = 1
		toastHeight = 30
		toastW = math.min(700, menu.w - 12)
		toastX = math.floor((width - toastW) / 2)
		toastY = menu.y + 52
	end

	local toasts =
		{ x = toastX, y = toastY, w = toastW, h = toastMax * toastHeight + (toastMax - 1) * HudLayout.TOAST_GAP }

	return {
		compact = compact,
		bar = bar,
		hint = hint,
		objective = objective,
		reward = reward,
		checklist = checklist,
		rowHeight = rowHeight,
		chips = chips,
		chipHeight = chipHeight,
		meter = meter,
		toasts = toasts,
		toastHeight = toastHeight,
		toastMax = toastMax,
		dialog = centred(width, dialogW, dialogY, dialogH),
		phone = phone,
		menu = menu,
	}
end

----------------------------------------------------------------------- phone menu

local TAB_GAP = 4
local TAB_SMALLEST = 66 -- still easy to hit with a finger; narrower than this and the row scrolls

-- The width of one tab, so that the whole row fits beside the close button.
function HudLayout.tabWidth(menuW: number, count: number): number
	return math.max(TAB_SMALLEST, math.floor((menuW - 62 - TAB_GAP * (count - 1)) / count))
end

-- The room a tab has inside the menu (the menu's scrolling page).
function HudLayout.menuPage(menu: Rect): (number, number)
	return menu.w - 20, menu.h - 84
end

local SIDE_W = 200 -- four 47 pixel buttons side by side
local MAP_GAP = 8

-- The map tab: the map on the left, words and buttons on the right.
function HudLayout.map(pageW: number, pageH: number): { view: Rect, side: Rect }
	local viewW = math.max(100, pageW - SIDE_W - MAP_GAP)
	return {
		view = { x = 0, y = 0, w = viewW, h = pageH },
		side = { x = viewW + MAP_GAP, y = 0, w = SIDE_W, h = pageH },
	}
end

-- Pixels per stud for the three zoom steps: everything, filling the width, close up.
function HudLayout.mapZooms(viewW: number, viewH: number, worldW: number, worldH: number): { number }
	local whole = math.min(viewW / worldW, viewH / worldH)
	local middle = math.max(viewW / worldW, whole * 3.5)
	return { whole, middle, middle * 2.4 }
end

-- Where the drawing goes along one side so that pixel `centre` of it is in the middle of the
-- window, without pulling its edge inside. A drawing smaller than the window sits in the middle.
function HudLayout.mapPan(centre: number, window: number, drawing: number): number
	if drawing <= window then
		return math.floor((window - drawing) / 2)
	end
	return math.floor(math.clamp(window / 2 - centre, window - drawing, 0))
end

return HudLayout
