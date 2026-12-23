--!strict
-- Opening a gift: a box wobbles, its lid pops off with confetti, and the prize is named.
-- Tap (or press the button) to skip. The server already gave the prize; this only shows it.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Goals = require(script.Parent.Goals)
local UiKit = require(script.Parent.UiKit)
local Windows = require(script.Parent.Windows)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("GiftOpened") :: RemoteEvent

local BACK_ACTION = "GiftRevealDone"
local CONFETTI = 28
local QUEUE_LIMIT = 6

type Gift = { rarity: string, kind: string, name: string, amount: number, duplicate: boolean }

local gui = Instance.new("ScreenGui")
gui.Name = "GiftReveal"
gui.ResetOnSpawn = false
gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 30
gui.Enabled = false

local backdrop = Instance.new("TextButton")
backdrop.Name = "Backdrop"
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
backdrop.BackgroundTransparency = 0.3
backdrop.BorderSizePixel = 0
backdrop.AutoButtonColor = false
backdrop.Selectable = false
backdrop.Text = ""
backdrop.Parent = gui

local stage = Instance.new("Frame")
stage.Name = "Stage"
stage.BackgroundTransparency = 1
stage.AnchorPoint = Vector2.new(0.5, 0.5)
stage.Position = UDim2.fromScale(0.5, 0.5)
stage.Size = UDim2.fromOffset(320, 280)
stage.SelectionGroup = true
stage.SelectionBehaviorUp = Enum.SelectionBehavior.Stop
stage.SelectionBehaviorDown = Enum.SelectionBehavior.Stop
stage.SelectionBehaviorLeft = Enum.SelectionBehavior.Stop
stage.SelectionBehaviorRight = Enum.SelectionBehavior.Stop
stage.Parent = gui

local function block(name: string, parent: Instance, x: number, y: number, w: number, h: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.new(0.5, x, 0, y)
	frame.Size = UDim2.fromOffset(w, h)
	frame.BorderSizePixel = 0
	UiKit.corner(frame, 4)
	frame.Parent = parent
	return frame
end

-- The box: body, lid and a ribbon on each.
local box = block("Box", stage, 0, 80, 120, 130)
box.BackgroundTransparency = 1
local body = block("Body", box, 0, 85, 104, 80)
local bodyRibbon = block("Ribbon", body, 0, 40, 18, 80)
local lid = block("Lid", box, 0, 35, 120, 26)
local lidRibbon = block("Ribbon", lid, 0, 13, 18, 26)
local bow = block("Bow", lid, 0, -4, 40, 14)
for _, ribbon in { bodyRibbon, lidRibbon, bow } do
	ribbon.BackgroundColor3 = UiKit.WHITE
end

local function line(name: string, y: number, height: number, size: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(0, y)
	label.Size = UDim2.new(1, 0, 0, height)
	label.Font = Enum.Font.GothamBlack
	label.TextSize = size
	label.TextWrapped = true
	label.TextColor3 = UiKit.WHITE
	label.TextStrokeTransparency = 0.4
	label.Text = ""
	label.ZIndex = 3
	label.Parent = stage
	return label
end

local rarityLine = line("Rarity", 0, 30, 26)
local nameLine = line("Prize", 160, 34, 22)
local detailLine = line("Detail", 194, 34, 16)

local button = Instance.new("TextButton")
button.Name = "Done"
button.AnchorPoint = Vector2.new(0.5, 0)
button.Position = UDim2.new(0.5, 0, 0, 232)
button.Size = UDim2.fromOffset(180, 46)
button.BackgroundColor3 = UiKit.GREEN
button.BorderSizePixel = 0
button.Font = Enum.Font.GothamBold
button.TextSize = 18
button.TextColor3 = UiKit.WHITE
UiKit.corner(button, 8)
button.Parent = stage

gui.Parent = playerGui

local queue: { Gift } = {}
local current: Gift? = nil
local shown = false -- the prize is on screen
local run = 0 -- goes up to cancel the animation in progress
local confetti: { Frame } = {}
local tweens: { Tween } = {}
local previousSelection: GuiObject? = nil

local function tween(target: Instance, seconds: number, goal: { [string]: any }, style: Enum.EasingStyle?)
	local made = TweenService:Create(target, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad), goal)
	table.insert(tweens, made)
	made:Play()
end

local function clear()
	run += 1
	for _, made in tweens do
		made:Cancel()
	end
	table.clear(tweens)
	for _, piece in confetti do
		piece:Destroy()
	end
	table.clear(confetti)
end

local function burst(color: Color3)
	local random = Random.new()
	for index = 1, CONFETTI do
		local piece = block("Confetti", stage, 0, 90, random:NextInteger(6, 11), random:NextInteger(6, 11))
		piece.ZIndex = 2
		piece.BackgroundColor3 = if index % 3 == 0
			then color
			else Color3.fromHSV(random:NextNumber(), 0.7, 1)
		table.insert(confetti, piece)
		local x = random:NextInteger(-190, 190)
		local y = random:NextInteger(-60, 190)
		tween(piece, 1, {
			Position = UDim2.new(0.5, x, 0, y),
			Rotation = random:NextInteger(-360, 360),
			BackgroundTransparency = 1,
		})
	end
end

local function reveal()
	local gift = current
	if not gift or shown then
		return
	end
	clear()
	shown = true
	local color = UiKit.RARITY[gift.rarity]
	box.Rotation = 0
	-- The lid lands beside the box: above it, it would hide the rarity, which has the same colour.
	tween(lid, 0.3, { Position = UDim2.new(0.5, 100, 0, 70), Rotation = 35 }, Enum.EasingStyle.Back)
	burst(color)
	rarityLine.Text = string.upper(gift.rarity)
	rarityLine.TextColor3 = color
	if gift.kind == "cash" then
		nameLine.Text = Goals.money(gift.amount)
		detailLine.Text = "Cash added to your wallet"
	elseif gift.duplicate then
		nameLine.Text = gift.name
		detailLine.Text = string.format("You already have it, so you get %s instead", Goals.money(gift.amount))
	else
		nameLine.Text = gift.name
		detailLine.Text = "New look! Wear it in the Style tab."
	end
	button.Text = "Nice!"
end

local function focusButton()
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = button
	end
end

local function start(gift: Gift)
	clear()
	current = gift
	shown = false
	local color = UiKit.RARITY[gift.rarity]
	body.BackgroundColor3 = color
	lid.BackgroundColor3 = color:Lerp(UiKit.WHITE, 0.2)
	lid.Position = UDim2.new(0.5, 0, 0, 35)
	lid.Rotation = 0
	rarityLine.Text = ""
	nameLine.Text = ""
	detailLine.Text = ""
	button.Text = "Skip"
	gui.Enabled = true
	button.Modal = true -- frees the mouse
	Windows.opened("gift")
	focusButton()
	local mine = run
	task.spawn(function()
		for _, angle in { -10, 10, -12, 12, -14, 14, 0 } do
			if mine ~= run then
				return
			end
			tween(box, 0.12, { Rotation = angle })
			task.wait(0.12)
		end
		if mine == run then
			reveal()
		end
	end)
end

local function hide()
	clear()
	current = nil
	gui.Enabled = false
	button.Modal = false
	Windows.closed("gift")
	ContextActionService:UnbindAction(BACK_ACTION)
	if GuiService.SelectedObject == button then
		local previous = previousSelection
		GuiService.SelectedObject = if previous and previous:IsDescendantOf(playerGui) then previous else nil
	end
	previousSelection = nil
end

-- First press shows the prize, the next one moves on.
local function advance()
	if not current then
		return
	end
	if not shown then
		reveal()
		return
	end
	local following = table.remove(queue, 1)
	if following then
		start(following)
	else
		hide()
	end
end

local function onBack(_name: string, state: Enum.UserInputState): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		advance()
	end
	return Enum.ContextActionResult.Sink
end

UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
	if current then
		focusButton()
	end
end)

button.Activated:Connect(advance)
backdrop.Activated:Connect(advance)

remote.OnClientEvent:Connect(function(raw: any)
	if type(raw) ~= "table" or type(raw.rarity) ~= "string" or not UiKit.RARITY[raw.rarity] then
		return
	end
	local amount = raw.amount
	if type(raw.kind) ~= "string" or type(raw.name) ~= "string" or type(amount) ~= "number" or amount ~= amount then
		return
	end
	local gift: Gift = {
		rarity = raw.rarity,
		kind = raw.kind,
		name = raw.name,
		amount = math.clamp(amount, 0, 1e12),
		duplicate = raw.duplicate == true,
	}
	if current then
		if #queue < QUEUE_LIMIT then
			table.insert(queue, gift)
		end
		return
	end
	previousSelection = GuiService.SelectedObject
	ContextActionService:BindAction(BACK_ACTION, onBack, false, Enum.KeyCode.Backspace, Enum.KeyCode.ButtonB)
	start(gift)
end)

-- A conversation takes over the screen; the prize is already yours.
player:GetAttributeChangedSignal("InDialog"):Connect(function()
	if current and player:GetAttribute("InDialog") == true then
		table.clear(queue)
		hide()
	end
end)
