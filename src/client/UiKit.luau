--!strict
-- Building blocks for the phone menu, so every tab looks and behaves the same:
-- headings, cards with one main button, progress bars and rarity colours.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SaveTypes = require(Shared:WaitForChild("SaveTypes"))

local UiKit = {}

UiKit.PANEL = Color3.fromRGB(22, 22, 28)
UiKit.CARD = Color3.fromRGB(38, 38, 46)
UiKit.WHITE = Color3.fromRGB(255, 255, 255)
UiKit.MUTED = Color3.fromRGB(180, 180, 190)
UiKit.GOLD = Color3.fromRGB(255, 214, 90)
UiKit.GOOD = Color3.fromRGB(120, 255, 130)
UiKit.BAD = Color3.fromRGB(255, 140, 120)
UiKit.BLUE = Color3.fromRGB(45, 100, 190)
UiKit.GREEN = Color3.fromRGB(40, 140, 70)
UiKit.GREY = Color3.fromRGB(80, 80, 90)

UiKit.RARITY = {
	Common = Color3.fromRGB(190, 190, 200),
	Uncommon = Color3.fromRGB(100, 215, 120),
	Rare = Color3.fromRGB(90, 165, 255),
	Epic = Color3.fromRGB(195, 130, 255),
	Legendary = Color3.fromRGB(255, 190, 50),
} :: { [string]: Color3 }

local BUTTON_WIDTH = 150
local BUTTON_HEIGHT = 46

-- What a tab is given while it draws itself.
export type Context = {
	page: ScrollingFrame,
	data: SaveTypes.SaveData,
	nextOrder: () -> number,
	send: (action: string, arg: (string | number)?) -> (),
	onTick: (fn: () -> ()) -> (), -- runs once a second while this tab is on screen
	rerender: () -> (),
}

export type ButtonSpec = {
	key: string, -- unique on the page, so gamepad focus survives a redraw
	text: string,
	color: Color3?,
	enabled: boolean?,
	onClick: () -> (),
}

export type Line = { text: string, color: Color3? }

export type CardSpec = {
	title: string,
	titleColor: Color3?,
	lines: { Line },
	bar: number?, -- 0..1
	swatch: { color: Color3, text: string?, textColor: Color3? }?,
	button: ButtonSpec?,
	second: ButtonSpec?,
}

export type Card = {
	frame: Frame,
	title: TextLabel,
	lines: { TextLabel },
	fill: Frame?,
	button: TextButton?,
}

function UiKit.corner(target: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = target
end

function UiKit.pad(target: GuiObject, amount: number)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, amount)
	padding.PaddingRight = UDim.new(0, amount)
	padding.PaddingTop = UDim.new(0, amount)
	padding.PaddingBottom = UDim.new(0, amount)
	padding.Parent = target
end

function UiKit.list(parent: Instance, direction: Enum.FillDirection, gap: number): UIListLayout
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = direction
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, gap)
	layout.Parent = parent
	return layout
end

-- Wrapping text that grows downwards as far as it needs.
function UiKit.text(parent: Instance, text: string, size: number, color: Color3, order: number): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.Font = if size >= 16 then Enum.Font.GothamBold else Enum.Font.GothamMedium
	label.TextSize = size
	label.TextColor3 = color
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = text
	label.LayoutOrder = order
	label.Parent = parent
	return label
end

function UiKit.button(parent: Instance, spec: ButtonSpec): TextButton
	local button = Instance.new("TextButton")
	button.Name = spec.key
	button.Size = UDim2.new(1, 0, 0, BUTTON_HEIGHT)
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.TextSize = 15
	button.TextWrapped = true
	button.Text = spec.text
	UiKit.corner(button, 8)
	local enabled = spec.enabled ~= false
	button.BackgroundColor3 = if enabled then spec.color or UiKit.BLUE else UiKit.GREY
	button.BackgroundTransparency = if enabled then 0 else 0.4
	button.TextColor3 = if enabled then UiKit.WHITE else UiKit.MUTED
	button.AutoButtonColor = enabled
	if enabled then
		button.Activated:Connect(function()
			-- Dim for a moment so the press is seen while the server answers.
			local before = button.BackgroundTransparency
			button.BackgroundTransparency = 0.5
			task.delay(0.4, function()
				button.BackgroundTransparency = before
			end)
			spec.onClick()
		end)
	end
	button.Parent = parent
	return button
end

function UiKit.heading(context: Context, text: string)
	local label = UiKit.text(context.page, text, 18, UiKit.GOLD, context.nextOrder())
	label.Name = "Heading"
end

function UiKit.note(context: Context, text: string): TextLabel
	return UiKit.text(context.page, text, 14, UiKit.MUTED, context.nextOrder())
end

function UiKit.bar(parent: Instance, share: number, order: number): Frame
	local back = Instance.new("Frame")
	back.Name = "Bar"
	back.Size = UDim2.new(1, 0, 0, 8)
	back.BackgroundColor3 = UiKit.PANEL
	back.BorderSizePixel = 0
	back.LayoutOrder = order
	UiKit.corner(back, 4)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(math.clamp(share, 0, 1), 1)
	fill.BackgroundColor3 = Color3.fromRGB(70, 200, 90)
	fill.BorderSizePixel = 0
	UiKit.corner(fill, 4)
	fill.Parent = back
	back.Parent = parent
	return fill
end

local function column(name: string): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundTransparency = 1
	frame.AutomaticSize = Enum.AutomaticSize.Y
	UiKit.list(frame, Enum.FillDirection.Vertical, 4)
	return frame
end

-- A rounded box: text on the left, the main button (and maybe a smaller one) on the right.
function UiKit.card(context: Context, spec: CardSpec): Card
	local frame = Instance.new("Frame")
	frame.Name = "Card"
	frame.BackgroundColor3 = UiKit.CARD
	frame.BorderSizePixel = 0
	frame.Size = UDim2.new(1, 0, 0, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.LayoutOrder = context.nextOrder()
	UiKit.corner(frame, 8)
	UiKit.pad(frame, 8)

	local left = 0
	local swatch = spec.swatch
	if swatch then
		left = 52
		local box = Instance.new("TextLabel")
		box.Name = "Swatch"
		box.Size = UDim2.fromOffset(44, 44)
		box.BackgroundColor3 = swatch.color
		box.BorderSizePixel = 0
		box.Font = Enum.Font.GothamBlack
		box.TextSize = 24
		box.TextColor3 = swatch.textColor or UiKit.WHITE
		box.Text = swatch.text or ""
		UiKit.corner(box, 8)
		box.Parent = frame
	end

	local right = if spec.button or spec.second then BUTTON_WIDTH + 8 else 0
	local words = column("Words")
	words.Position = UDim2.fromOffset(left, 0)
	words.Size = UDim2.new(1, -(left + right), 0, 0)
	words.Parent = frame

	local title = UiKit.text(words, spec.title, 16, spec.titleColor or UiKit.WHITE, 1)
	local lines: { TextLabel } = {}
	for index, line in spec.lines do
		lines[index] = UiKit.text(words, line.text, 14, line.color or UiKit.MUTED, 1 + index)
	end
	local fill: Frame? = nil
	if spec.bar then
		fill = UiKit.bar(words, spec.bar, 100)
	end

	local main: TextButton? = nil
	if right > 0 then
		local buttons = column("Buttons")
		buttons.AnchorPoint = Vector2.new(1, 0)
		buttons.Position = UDim2.fromScale(1, 0)
		buttons.Size = UDim2.fromOffset(BUTTON_WIDTH, 0)
		buttons.Parent = frame
		if spec.button then
			local button = UiKit.button(buttons, spec.button)
			button.LayoutOrder = 1
			main = button
		end
		if spec.second then
			local button = UiKit.button(buttons, spec.second)
			button.LayoutOrder = 2
		end
	end

	frame.Parent = context.page
	return { frame = frame, title = title, lines = lines, fill = fill, button = main }
end

-- A row of equal-width things across the page.
function UiKit.row(context: Context, height: number): Frame
	local row = Instance.new("Frame")
	row.Name = "Row"
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, 0, 0, height)
	row.LayoutOrder = context.nextOrder()
	UiKit.list(row, Enum.FillDirection.Horizontal, 4)
	row.Parent = context.page
	return row
end

return UiKit
