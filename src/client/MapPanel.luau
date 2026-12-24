--!strict
-- The empty parts of the Map tab: the window the map is seen through (with the gamepad's
-- cross hair) and, beside it, the words and buttons. MenuMap fills them and gives them life.

local UiKit = require(script.Parent.UiKit)

export type Actions = { out: () -> (), into: () -> (), me: () -> (), next: () -> (), clear: () -> () }

export type Panel = {
	root: Frame,
	view: CanvasGroup,
	content: Frame,
	touch: TextButton,
	cross: Frame,
	side: Frame,
	title: TextLabel,
	info: TextLabel,
	clear: TextButton,
	wire: (actions: Actions) -> (),
}

local MapPanel = {}

local function frame(name: string, parent: Instance, color: Color3?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BorderSizePixel = 0
	f.BackgroundTransparency = if color then 0 else 1
	f.BackgroundColor3 = color or UiKit.PANEL
	f.Parent = parent
	return f
end

-- A button `up` pixels from the bottom of the side panel.
local function button(parent: Instance, key: string, text: string, x: number, width: number, up: number): TextButton
	local b = Instance.new("TextButton")
	b.Name = key
	b.BackgroundColor3 = UiKit.BLUE
	b.BorderSizePixel = 0
	b.Position = UDim2.new(0, x, 1, -up)
	b.Size = UDim2.fromOffset(width, 44)
	b.Font = Enum.Font.GothamBold
	b.TextSize = if #text < 3 then 22 else 14
	b.TextColor3 = UiKit.WHITE
	b.Text = text
	UiKit.corner(b, 8)
	b.Parent = parent
	return b
end

function MapPanel.build(): Panel
	local root = Instance.new("Frame")
	root.Name = "Map"
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0

	-- A CanvasGroup also clips the turned road pieces, which a plain Frame would not.
	local view = Instance.new("CanvasGroup")
	view.Name = "View"
	view.BackgroundColor3 = Color3.fromRGB(36, 56, 44)
	view.BorderSizePixel = 0
	view.ClipsDescendants = true
	UiKit.corner(view, 8)
	view.Parent = root
	local content = frame("Content", view, Color3.fromRGB(128, 168, 98))

	local touch = Instance.new("TextButton")
	touch.Name = "Touch"
	touch.BackgroundTransparency = 1
	touch.AutoButtonColor = false
	touch.Selectable = false
	touch.Size = UDim2.fromScale(1, 1)
	touch.Text = ""
	touch.ZIndex = 2
	touch.Parent = view

	local cross = frame("Cross", view, nil)
	cross.AnchorPoint = Vector2.new(0.5, 0.5)
	cross.Position = UDim2.fromScale(0.5, 0.5)
	cross.Size = UDim2.fromOffset(18, 18)
	cross.ZIndex = 3
	local across = frame("Across", cross, UiKit.WHITE)
	across.Position = UDim2.new(0, 0, 0.5, -1)
	across.Size = UDim2.new(1, 0, 0, 2)
	local down = frame("Down", cross, UiKit.WHITE)
	down.Position = UDim2.new(0.5, -1, 0, 0)
	down.Size = UDim2.new(0, 2, 1, 0)

	local side = frame("Side", root, nil)
	local title = UiKit.text(side, "", 16, UiKit.GOLD, 1)
	title.Name = "Title"
	title.AutomaticSize = Enum.AutomaticSize.None
	title.Size = UDim2.new(1, 0, 0, 20)
	title.TextTruncate = Enum.TextTruncate.AtEnd
	local info = UiKit.text(side, "", 13, UiKit.WHITE, 2)
	info.Name = "Info"
	info.AutomaticSize = Enum.AutomaticSize.None
	info.Position = UDim2.fromOffset(0, 22)
	info.Size = UDim2.new(1, 0, 1, -116)
	info.TextYAlignment = Enum.TextYAlignment.Top

	local out = button(side, "map_out", "−", 0, 64, 92)
	local into = button(side, "map_in", "+", 68, 64, 92)
	local me = button(side, "map_me", "Me", 136, 64, 92)
	local nextOne = button(side, "map_next", "Next client", 0, 98, 44)
	local clear = button(side, "map_clear", "Clear pin", 102, 98, 44)

	return {
		root = root,
		view = view,
		content = content,
		touch = touch,
		cross = cross,
		side = side,
		title = title,
		info = info,
		clear = clear,
		wire = function(actions: Actions)
			local pairs_: { { any } } = {
				{ out, actions.out }, { into, actions.into }, { me, actions.me }, { nextOne, actions.next }, { clear, actions.clear },
			}
			for _, pair in pairs_ do
				(pair[1] :: TextButton).Activated:Connect(function()
					pair[2]()
				end)
			end
		end,
	}
end

return MapPanel
