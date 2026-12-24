--!strict
-- The phone menu: a round button (key M, gamepad D-pad up) that opens the company's
-- missions, map, upgrades, business, farm, gifts, style and travel pages. It only draws what
-- the server last sent and asks the server to do things; the server decides.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Goals = require(script.Parent.Goals)
local HudLayout = require(script.Parent.HudLayout)
local JobView = require(script.Parent.JobView)
local MenuFrame = require(script.Parent.MenuFrame)
local MenuMap = require(script.Parent.MenuMap)
local MenuReady = require(script.Parent.MenuReady)
local SaveStore = require(script.Parent.SaveStore)
local UiKit = require(script.Parent.UiKit)
local Windows = require(script.Parent.Windows)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Progress = require(Shared:WaitForChild("Progress"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gameState = ReplicatedStorage:WaitForChild("GameState")
local jobState = ReplicatedStorage:WaitForChild("JobState")

local TOGGLE_ACTION = "PhoneMenu"
local CLOSE_ACTION = "PhoneMenuClose"
local TAB_ACTION = "PhoneMenuTabs"

type Tab = { name: string, render: (context: UiKit.Context) -> () }

local TABS: { Tab } = {
	{ name = "Missions", render = require(script.Parent.MenuMissions) },
	{ name = "Map", render = MenuMap.render },
	{ name = "Upgrades", render = require(script.Parent.MenuUpgrades) },
	{ name = "Business", render = require(script.Parent.MenuBusiness) },
	{ name = "Farm", render = require(script.Parent.MenuFarm) },
	{ name = "Gifts", render = require(script.Parent.MenuGifts) },
	{ name = "Style", render = require(script.Parent.MenuStyle) },
	{ name = "Travel", render = require(script.Parent.MenuTravel) },
}

local names: { string } = {}
for index, tab in TABS do
	names[index] = tab.name
end
local view = MenuFrame.build(playerGui, names)
local gui, phoneButton, dot, backdrop = view.gui, view.phoneButton, view.dot, view.backdrop
local panel, closeButton, status, page = view.panel, view.closeButton, view.status, view.page
local tabButtons = view.tabButtons

-- State ------------------------------------------------------------------------

local open = false
local current = 1
local session = 0 -- goes up every time the menu opens, so an old timer loop stops
local order = 0
local tickers: { () -> () } = {}
local redrawQueued = false
local toolConnection: RBXScriptConnection? = nil

local function usingGamepad(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
end

-- Gives the gamepad something to hold on to, unless a gift is being opened on top.
local function focusTab()
	if usingGamepad() and not Windows.isOpen("gift") then
		GuiService.SelectedObject = tabButtons[current]
	end
end

local draw: () -> ()

local function queueDraw()
	if redrawQueued or not open then
		return
	end
	redrawQueued = true
	task.defer(function()
		redrawQueued = false
		if open then
			draw()
		end
	end)
end

local function updateStatus()
	local data = SaveStore.get()
	if not data then
		status.Text = ""
		return
	end
	local city = player:GetAttribute("City")
	status.Text = string.format(
		"%s   Craft %d   Street %d   %s",
		Goals.money(data.cash),
		Progress.levelOf(data.craftXp),
		Progress.levelOf(data.streetXp),
		Goals.cityName(if type(city) == "string" then city else "rustwood")
	)
end

function draw()
	-- Remember where the player was, so a fresh Sync does not jump the page.
	local scrolled = page.CanvasPosition
	local selected = GuiService.SelectedObject
	local selectedKey = if selected and selected:IsDescendantOf(page) then selected.Name else nil

	table.clear(tickers)
	order = 0
	MenuMap.detach() -- the map is built once and kept, not destroyed with the page
	page.ScrollingEnabled = true
	for _, child in page:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	for index, button in tabButtons do
		button.BackgroundColor3 = if index == current then UiKit.BLUE else UiKit.CARD
	end
	updateStatus()

	local function nextOrder(): number
		order += 1
		return order
	end
	local data = SaveStore.get()
	if data then
		TABS[current].render({
			page = page,
			data = data,
			nextOrder = nextOrder,
			send = function(action: string, arg: (string | number)?)
				SaveStore.send(action, arg)
			end,
			onTick = function(fn: () -> ())
				table.insert(tickers, fn)
			end,
			rerender = queueDraw,
		})
	else
		UiKit.text(page, "Loading your progress...", 16, UiKit.MUTED, nextOrder())
	end

	page.CanvasPosition = scrolled
	task.defer(function()
		page.CanvasPosition = scrolled
	end)
	if selectedKey then
		local again = page:FindFirstChild(selectedKey, true)
		GuiService.SelectedObject = if again and again:IsA("GuiButton") then again else tabButtons[current]
	end
end

-- Red dot ------------------------------------------------------------------------

local dotTimer: thread? = nil

-- Checks now, and sleeps until the next thing becomes ready.
local function updateDot()
	if dotTimer and coroutine.status(dotTimer) == "suspended" then
		task.cancel(dotTimer)
	end
	dotTimer = nil
	local data = SaveStore.get()
	if not data then
		return
	end
	local ready, nextIn = MenuReady.check(data, SaveStore.now(), SaveStore.playedSeconds())
	dot.Visible = next(ready) ~= nil
	-- The same dot on the tab, so it is clear where to look.
	for index, button in tabButtons do
		local name = TABS[index].name
		button.Text = if ready[name] then name .. " •" else name
		button.TextColor3 = if ready[name] then UiKit.GOLD else UiKit.WHITE
	end
	if nextIn then
		dotTimer = task.delay(nextIn + 1, updateDot)
	end
end

-- Layout -------------------------------------------------------------------------

local function applyLayout()
	local size = gui.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then
		return
	end
	local kit = jobState:GetAttribute("Kit")
	local config = if type(kit) == "string" then Config.KITS[kit] else nil
	local rows = if JobView.isHere() and config then #config.stages else 0
	local layout = HudLayout.compute(size.X, size.Y, rows, false)
	phoneButton.Position = UDim2.fromOffset(layout.phone.x, layout.phone.y)
	phoneButton.Size = UDim2.fromOffset(layout.phone.w, layout.phone.h)
	panel.Position = UDim2.fromOffset(layout.menu.x, layout.menu.y)
	panel.Size = UDim2.fromOffset(layout.menu.w, layout.menu.h)
	-- Tabs share the row, but never get too narrow to read; then the row scrolls.
	local tabWidth = HudLayout.tabWidth(layout.menu.w, #TABS)
	for _, button in tabButtons do
		button.Size = UDim2.fromOffset(tabWidth, 44)
		button.TextSize = if tabWidth < 76 then 12 else 13
	end
	local preferred = UserInputService.PreferredInput
	phoneButton.Text = if preferred == Enum.PreferredInput.KeyboardAndMouse
		then "PHONE\n(M)"
		elseif preferred == Enum.PreferredInput.Gamepad then "PHONE\n▲"
		else "PHONE"
	phoneButton.Visible = not open and player:GetAttribute("InDialog") ~= true
end

-- Open and close -----------------------------------------------------------------

local function unequip()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:UnequipTools()
	end
end

local function selectTab(index: number)
	current = (index - 1) % #TABS + 1
	page.CanvasPosition = Vector2.zero
	focusTab()
	draw()
end

local function close()
	if not open then
		return
	end
	open = false
	table.clear(tickers)
	MenuMap.close()
	ContextActionService:UnbindAction(CLOSE_ACTION)
	ContextActionService:UnbindAction(TAB_ACTION)
	if toolConnection then
		toolConnection:Disconnect()
		toolConnection = nil
	end
	panel.Visible = false
	backdrop.Visible = false
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
	closeButton.Modal = false
	Windows.closed("menu")
	player:SetAttribute("InMenu", false)
	applyLayout()
end

local function onCloseAction(_name: string, state: Enum.UserInputState): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		close()
	end
	return Enum.ContextActionResult.Sink
end

local function onTabAction(_name: string, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin and not Windows.isOpen("gift") then
		selectTab(current + (if input.KeyCode == Enum.KeyCode.ButtonL1 then -1 else 1))
	end
	return Enum.ContextActionResult.Sink
end

local function openMenu()
	if open or player:GetAttribute("InDialog") == true then
		return
	end
	open = true
	session += 1
	local mine = session

	player:SetAttribute("InMenu", true)
	unequip()
	local character = player.Character
	if character then
		toolConnection = character.ChildAdded:Connect(function(child)
			if child:IsA("Tool") then
				task.defer(unequip)
			end
		end)
	end
	Windows.opened("menu")
	closeButton.Modal = true -- frees the mouse, even in first person

	ContextActionService:BindAction(CLOSE_ACTION, onCloseAction, false, Enum.KeyCode.Backspace, Enum.KeyCode.ButtonB)
	ContextActionService:BindAction(TAB_ACTION, onTabAction, false, Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1)
	panel.Visible = true
	backdrop.Visible = true
	applyLayout()
	selectTab(current)

	-- Live timers, only while the menu is open.
	task.spawn(function()
		while open and mine == session do
			task.wait(1)
			if not open or mine ~= session then
				break
			end
			for _, tick in tickers do
				tick()
			end
		end
	end)
end

-- Input --------------------------------------------------------------------------

phoneButton.Activated:Connect(openMenu)
closeButton.Activated:Connect(close)
backdrop.Activated:Connect(close)
for index, button in tabButtons do
	button.Activated:Connect(function()
		selectTab(index)
	end)
end

ContextActionService:BindAction(TOGGLE_ACTION, function(_name: string, state: Enum.UserInputState, input: InputObject)
	if player:GetAttribute("InDialog") == true then
		return Enum.ContextActionResult.Pass
	end
	-- Once something is selected, D-pad up moves the selection (B closes the menu).
	if input.KeyCode == Enum.KeyCode.DPadUp and (open or GuiService.SelectedObject ~= nil) then
		return Enum.ContextActionResult.Pass
	end
	if state == Enum.UserInputState.Begin then
		if open then
			close()
		else
			openMenu()
		end
	end
	return Enum.ContextActionResult.Sink
end, false, Enum.KeyCode.M, Enum.KeyCode.DPadUp)

UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
	applyLayout() -- the round button names the key to press
	if open then
		focusTab()
	end
end)

SaveStore.onChanged(function()
	updateDot()
	queueDraw()
end)

player:SetAttribute("InMenu", false)
player:GetAttributeChangedSignal("InDialog"):Connect(function()
	if player:GetAttribute("InDialog") == true then
		close()
	end
	applyLayout()
end)
player.CharacterRemoving:Connect(close)
player:GetAttributeChangedSignal("Carrying"):Connect(queueDraw)
-- Arriving in a new city: put the phone away so the player sees it.
player:GetAttributeChangedSignal("City"):Connect(close)
-- A redraw or a gift box can remove the focused button: give the gamepad a new one.
GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(function()
	task.defer(function()
		if open and GuiService.SelectedObject == nil then
			focusTab()
		end
	end)
end)
gameState:GetAttributeChangedSignal("HasWasher"):Connect(queueDraw)
for _, name in { "Active", "Kit" } do
	jobState:GetAttributeChangedSignal(name):Connect(applyLayout)
end
JobView.onCityChanged(applyLayout)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	applyLayout()
	queueDraw() -- the map is drawn to the size of the screen
end)

applyLayout()
updateDot()
