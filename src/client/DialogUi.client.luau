--!strict
-- The conversation box at the bottom of the screen: who is talking, what they say, and
-- either up to three answer buttons or a price stepper. The server decides what the
-- answers mean; this script only shows the box and sends back which button was pressed.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local HudLayout = require(script.Parent.HudLayout)
local Windows = require(script.Parent.Windows)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local dialogRemote = remotes:WaitForChild("Dialog") :: RemoteEvent
local choiceRemote = remotes:WaitForChild("DialogChoice") :: RemoteEvent

local CLOSE_ACTION = "DialogClose"

type Quote = { min: number, max: number, step: number, suggested: number }
type Payload = { id: number, speaker: string, text: string, options: { string }?, quote: Quote? }

-- Build the interface ----------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "DialogUi"
gui.ResetOnSpawn = false
gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 10

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
panel.BackgroundTransparency = 0.05
panel.BorderSizePixel = 0
panel.Visible = false
panel.Active = true -- taps on the box do not reach the game behind it
panel.Parent = gui

local function round(target: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = target
end
round(panel, 10)

local function limitText(target: GuiObject, largest: number)
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = largest
	limit.Parent = target
end

local function makeLabel(name: string, color: Color3, font: Enum.Font, largest: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.TextColor3 = color
	label.Font = font
	label.TextScaled = true
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	limitText(label, largest)
	label.Parent = panel
	return label
end

local speakerLabel = makeLabel("Speaker", Color3.fromRGB(255, 214, 90), Enum.Font.GothamBold, 22)
local textLabel = makeLabel("Text", Color3.fromRGB(255, 255, 255), Enum.Font.GothamMedium, 20)
textLabel.TextYAlignment = Enum.TextYAlignment.Top

local function makeButton(name: string, color: Color3, parent: Instance): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.BackgroundColor3 = color
	button.BorderSizePixel = 0
	button.TextColor3 = Color3.fromRGB(255, 255, 255)
	button.TextStrokeTransparency = 0.6
	button.Font = Enum.Font.GothamBold
	button.TextScaled = true
	button.TextWrapped = true
	limitText(button, 20)
	round(button, 8)

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 4)
	padding.PaddingRight = UDim.new(0, 4)
	padding.PaddingTop = UDim.new(0, 5)
	padding.PaddingBottom = UDim.new(0, 5)
	padding.Parent = button

	button.Parent = parent
	return button
end

local BLUE = Color3.fromRGB(45, 100, 190)
local GREEN = Color3.fromRGB(40, 140, 70)
local GREY = Color3.fromRGB(80, 80, 90)

local closeButton = makeButton("Close", GREY, panel)
closeButton.Text = "✕"
closeButton.Size = UDim2.fromOffset(44, 44)
closeButton.AnchorPoint = Vector2.new(1, 0)
closeButton.Position = UDim2.new(1, -6, 0, 6)

local function makeRow(name: string): Frame
	local row = Instance.new("Frame")
	row.Name = name
	row.BackgroundTransparency = 1
	row.AnchorPoint = Vector2.new(0, 1)
	row.Position = UDim2.new(0, 8, 1, -8)
	row.Size = UDim2.new(1, -16, 0, 44)
	row.Visible = false
	row.Parent = panel
	return row
end

local optionRow = makeRow("Options")
local quoteRow = makeRow("Quote")

local optionButtons: { TextButton } = {}
for index = 1, 3 do
	optionButtons[index] = makeButton("Option" .. index, BLUE, optionRow)
end

-- Price stepper: [−] value [+] [Offer $X] [Never mind]
local function place(target: GuiObject, x: number, width: number)
	target.Position = UDim2.fromScale(x, 0)
	target.Size = UDim2.fromScale(width, 1)
end

local minusButton = makeButton("Minus", GREY, quoteRow)
minusButton.Text = "−"
place(minusButton, 0, 0.14)

local valueLabel = Instance.new("TextLabel")
valueLabel.Name = "Value"
valueLabel.BackgroundTransparency = 1
valueLabel.TextColor3 = Color3.fromRGB(120, 255, 130)
valueLabel.Font = Enum.Font.GothamBlack
valueLabel.TextScaled = true
limitText(valueLabel, 28)
place(valueLabel, 0.145, 0.15)
valueLabel.Parent = quoteRow

local plusButton = makeButton("Plus", GREY, quoteRow)
plusButton.Text = "+"
place(plusButton, 0.3, 0.14)

local offerButton = makeButton("Offer", GREEN, quoteRow)
place(offerButton, 0.45, 0.31)

local neverButton = makeButton("Never", GREY, quoteRow)
neverButton.Text = "Never mind"
place(neverButton, 0.77, 0.23)

gui.Parent = playerGui

local function applyLayout()
	local size = gui.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then
		return
	end
	local rect = HudLayout.compute(size.X, size.Y, 0, true).dialog
	panel.Position = UDim2.fromOffset(rect.x, rect.y)
	panel.Size = UDim2.fromOffset(rect.w, rect.h)
	-- Leave room on the right for the close button.
	speakerLabel.Position = UDim2.fromOffset(12, 6)
	speakerLabel.Size = UDim2.new(1, -68, 0, 20)
	textLabel.Position = UDim2.fromOffset(12, 28)
	textLabel.Size = UDim2.new(1, -68, 1, -84)
end

gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyLayout)
applyLayout()

-- State ------------------------------------------------------------------------

local current: Payload? = nil
local price = 0

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

-- Checks the shape of what arrived. Returns nil if anything is wrong.
local function readPayload(raw: any): Payload?
	if type(raw) ~= "table" then
		return nil
	end
	if not isFinite(raw.id) or type(raw.speaker) ~= "string" or type(raw.text) ~= "string" then
		return nil
	end
	local options: { string }? = nil
	if raw.options ~= nil then
		if type(raw.options) ~= "table" or #raw.options < 1 or #raw.options > 3 then
			return nil
		end
		local list: { string } = {}
		for index = 1, #raw.options do
			local option = raw.options[index]
			if type(option) ~= "string" then
				return nil
			end
			list[index] = option
		end
		options = list
	end
	local quote: Quote? = nil
	if raw.quote ~= nil then
		local q = raw.quote
		if type(q) ~= "table" or not isFinite(q.min) or not isFinite(q.max) then
			return nil
		end
		if not isFinite(q.step) or not isFinite(q.suggested) or q.step <= 0 or q.min > q.max then
			return nil
		end
		quote = { min = q.min, max = q.max, step = q.step, suggested = q.suggested }
	end
	return { id = raw.id, speaker = raw.speaker, text = raw.text, options = options, quote = quote }
end

local function showPrice()
	valueLabel.Text = string.format("$%d", price)
	offerButton.Text = string.format("Offer $%d", price)
end

-- Highlights the first button for gamepad players.
local function selectFirst()
	local payload = current
	if not payload or UserInputService.PreferredInput ~= Enum.PreferredInput.Gamepad then
		return
	end
	if payload.quote then
		GuiService.SelectedObject = offerButton
	elseif payload.options then
		GuiService.SelectedObject = optionButtons[1]
	else
		GuiService.SelectedObject = closeButton
	end
end

local function close()
	if not current then
		return
	end
	current = nil
	panel.Visible = false
	closeButton.Modal = false
	Windows.closed("dialog")
	ContextActionService:UnbindAction(CLOSE_ACTION)
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
	player:SetAttribute("InDialog", false)
end

-- Sends the answer and closes. The server may answer with a new box.
local function choose(value: number)
	local payload = current
	if not payload then
		return
	end
	close()
	choiceRemote:FireServer(payload.id, value)
end

local function onCloseAction(_name: string, state: Enum.UserInputState): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		choose(0)
	end
	return Enum.ContextActionResult.Sink
end

local function open(payload: Payload)
	local wasOpen = current ~= nil
	current = payload
	speakerLabel.Text = payload.speaker
	textLabel.Text = payload.text

	local quote = payload.quote
	local options = payload.options
	quoteRow.Visible = quote ~= nil
	optionRow.Visible = quote == nil and options ~= nil
	if quote then
		price = math.floor(math.clamp(quote.suggested, quote.min, quote.max))
		showPrice()
	elseif options then
		local count = #options
		local width = (1 - 0.02 * (count - 1)) / count
		for index, button in optionButtons do
			local option = options[index]
			button.Visible = option ~= nil
			if option then
				button.Text = option
				place(button, (index - 1) * (width + 0.02), width)
			end
		end
	end
	panel.Visible = true
	closeButton.Modal = true -- frees the mouse, even in first person
	Windows.opened("dialog")

	if not wasOpen then
		-- Backspace on keyboard, B on gamepad: same as the ✕ button.
		ContextActionService:BindAction(
			CLOSE_ACTION,
			onCloseAction,
			false,
			Enum.KeyCode.Backspace,
			Enum.KeyCode.ButtonB
		)
	end
	player:SetAttribute("InDialog", true)

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:UnequipTools()
	end
	selectFirst()
end

-- One press moves the price by about 4% of what the job is worth, always a multiple of
-- the server's step: $5 on a $60 job, $100 on a $2,500 one.
local JUMPS = { 100, 50, 20, 10, 5, 2 }
local function jumpFor(quote: Quote): number
	for _, times in JUMPS do
		if times * quote.step <= quote.suggested * 0.04 then
			return times * quote.step
		end
	end
	return quote.step
end

local function stepPrice(direction: number)
	local payload = current
	local quote = payload and payload.quote
	if quote then
		price = math.floor(math.clamp(price + direction * jumpFor(quote), quote.min, quote.max))
		showPrice()
	end
end

-- Input ------------------------------------------------------------------------

for index, button in optionButtons do
	button.Activated:Connect(function()
		choose(index)
	end)
end
minusButton.Activated:Connect(function()
	stepPrice(-1)
end)
plusButton.Activated:Connect(function()
	stepPrice(1)
end)
offerButton.Activated:Connect(function()
	choose(price)
end)
neverButton.Activated:Connect(function()
	choose(0)
end)
closeButton.Activated:Connect(function()
	choose(0)
end)

UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(selectFirst)
player.CharacterRemoving:Connect(close)
player:SetAttribute("InDialog", false)

dialogRemote.OnClientEvent:Connect(function(raw: any)
	if raw == nil then
		close()
		return
	end
	local payload = readPayload(raw)
	if payload then
		open(payload)
	end
end)
