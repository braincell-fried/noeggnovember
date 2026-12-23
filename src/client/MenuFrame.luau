--!strict
-- The fixed parts of the phone menu: the round button with its red dot, the panel,
-- the tab row, the status line and the scrolling page. Menu.client.luau gives them life.

local UiKit = require(script.Parent.UiKit)

export type View = {
	gui: ScreenGui,
	phoneButton: TextButton,
	dot: Frame,
	backdrop: TextButton,
	panel: Frame,
	closeButton: TextButton,
	status: TextLabel,
	page: ScrollingFrame,
	tabButtons: { TextButton },
}

local MenuFrame = {}

function MenuFrame.build(playerGui: Instance, tabNames: { string }): View

	local gui = Instance.new("ScreenGui")
	gui.Name = "PhoneMenu"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 5 -- under the dialog box

	local function textButton(name: string, parent: Instance, text: string, color: Color3): TextButton
		local button = Instance.new("TextButton")
		button.Name = name
		button.BackgroundColor3 = color
		button.BorderSizePixel = 0
		button.Font = Enum.Font.GothamBold
		button.TextSize = 14
		button.TextColor3 = UiKit.WHITE
		button.Text = text
		UiKit.corner(button, 8)
		button.Parent = parent
		return button
	end

	local phoneButton = textButton("Phone", gui, "MENU", UiKit.BLUE)
	local phoneCorner = phoneButton:FindFirstChildOfClass("UICorner")
	if phoneCorner then
		phoneCorner.CornerRadius = UDim.new(0.5, 0)
	end
	local phoneStroke = Instance.new("UIStroke")
	phoneStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	phoneStroke.Color = UiKit.WHITE
	phoneStroke.Thickness = 2
	phoneStroke.Parent = phoneButton

	local dot = Instance.new("Frame")
	dot.Name = "Ready"
	dot.Size = UDim2.fromOffset(14, 14)
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.new(1, -6, 0, 6)
	dot.BackgroundColor3 = Color3.fromRGB(230, 50, 50)
	dot.BorderSizePixel = 0
	dot.Visible = false
	UiKit.corner(dot, 7)
	dot.Parent = phoneButton

	-- Dims the game, and a tap outside the panel closes it.
	local backdrop = Instance.new("TextButton")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
	backdrop.BackgroundTransparency = 0.5
	backdrop.BorderSizePixel = 0
	backdrop.AutoButtonColor = false
	backdrop.Selectable = false
	backdrop.Text = ""
	backdrop.Visible = false
	backdrop.Parent = gui

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.BackgroundColor3 = UiKit.PANEL
	panel.BorderSizePixel = 0
	panel.Active = true
	panel.Visible = false
	-- Gamepad focus stays inside the panel while it is open.
	panel.SelectionGroup = true
	panel.SelectionBehaviorUp = Enum.SelectionBehavior.Stop
	panel.SelectionBehaviorDown = Enum.SelectionBehavior.Stop
	panel.SelectionBehaviorLeft = Enum.SelectionBehavior.Stop
	panel.SelectionBehaviorRight = Enum.SelectionBehavior.Stop
	UiKit.corner(panel, 10)
	panel.Parent = gui

	local function scroller(name: string, direction: Enum.ScrollingDirection): ScrollingFrame
		local frame = Instance.new("ScrollingFrame")
		frame.Name = name
		frame.BackgroundTransparency = 1
		frame.BorderSizePixel = 0
		frame.ScrollingDirection = direction
		frame.CanvasSize = UDim2.new()
		frame.AutomaticCanvasSize = if direction == Enum.ScrollingDirection.X
			then Enum.AutomaticSize.X
			else Enum.AutomaticSize.Y
		frame.ScrollBarThickness = if direction == Enum.ScrollingDirection.X then 0 else 6
		frame.Selectable = false
		frame.Parent = panel
		return frame
	end

	local tabBar = scroller("Tabs", Enum.ScrollingDirection.X)
	tabBar.Position = UDim2.fromOffset(6, 6)
	tabBar.Size = UDim2.new(1, -62, 0, 44)
	UiKit.list(tabBar, Enum.FillDirection.Horizontal, 4)

	local closeButton = textButton("Close", panel, "✕", UiKit.GREY)
	closeButton.Size = UDim2.fromOffset(44, 44)
	closeButton.Position = UDim2.new(1, -50, 0, 6)
	closeButton.Modal = true -- frees the mouse, even in first person

	local status = Instance.new("TextLabel")
	status.Name = "Status"
	status.BackgroundTransparency = 1
	status.Position = UDim2.fromOffset(10, 54)
	status.Size = UDim2.new(1, -20, 0, 20)
	status.Font = Enum.Font.GothamBold
	status.TextSize = 15
	status.TextColor3 = UiKit.GOOD
	status.TextXAlignment = Enum.TextXAlignment.Left
	status.TextTruncate = Enum.TextTruncate.AtEnd
	status.Parent = panel

	local page = scroller("Page", Enum.ScrollingDirection.Y)
	page.Position = UDim2.fromOffset(6, 78)
	page.Size = UDim2.new(1, -12, 1, -84)
	UiKit.list(page, Enum.FillDirection.Vertical, 6)
	local pagePadding = Instance.new("UIPadding")
	pagePadding.PaddingRight = UDim.new(0, 8) -- room for the scroll bar
	pagePadding.Parent = page

	local tabButtons: { TextButton } = {}
	for index, name in tabNames do
		local button = textButton(name, tabBar, name, UiKit.CARD)
		button.LayoutOrder = index
		button.TextSize = 13
		tabButtons[index] = button
	end

	gui.Parent = playerGui

	return {
		gui = gui,
		phoneButton = phoneButton,
		dot = dot,
		backdrop = backdrop,
		panel = panel,
		closeButton = closeButton,
		status = status,
		page = page,
		tabButtons = tabButtons,
	}
end

return MenuFrame
