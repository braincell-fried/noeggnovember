--!strict
-- Story screen: the objective and its in-world marker, reputation / heat / loot chips,
-- the suspicion meter and short pop-up messages. Display only: the server owns the numbers.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local HudLayout = require(script.Parent.HudLayout)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local gameState = ReplicatedStorage:WaitForChild("GameState")
local jobState = ReplicatedStorage:WaitForChild("JobState")
local notifyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent

local DARK = Color3.fromRGB(30, 30, 35)
local WHITE = Color3.fromRGB(255, 255, 255)
local TOAST_SECONDS = 4
local TOAST_QUEUE_LIMIT = 12
local TONES: { [string]: Color3 } = {
	good = Color3.fromRGB(30, 110, 55),
	bad = Color3.fromRGB(150, 40, 40),
	info = Color3.fromRGB(35, 65, 115),
}

-- Build the interface ----------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "StoryHud"
gui.ResetOnSpawn = false
gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local function round(target: GuiObject)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = target
end

-- A dark rounded text box.
local function makeText(name: string, parent: Instance, largest: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundColor3 = DARK
	label.BackgroundTransparency = 0.25
	label.BorderSizePixel = 0
	label.TextColor3 = WHITE
	label.TextStrokeTransparency = 0.6
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextWrapped = true
	label.Text = ""
	round(label)

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 5)
	padding.PaddingRight = UDim.new(0, 5)
	padding.PaddingTop = UDim.new(0, 3)
	padding.PaddingBottom = UDim.new(0, 3)
	padding.Parent = label

	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = largest
	limit.Parent = label

	label.Parent = parent
	return label
end

local function makeList(parent: Instance, direction: Enum.FillDirection, gap: number)
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = direction
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, gap)
	layout.Parent = parent
end

local objective = makeText("Objective", gui, 20)
objective.Visible = false

local chips = Instance.new("Frame")
chips.Name = "Chips"
chips.BackgroundTransparency = 1
chips.Parent = gui
makeList(chips, Enum.FillDirection.Vertical, HudLayout.ROW_GAP)

local topRow = Instance.new("Frame")
topRow.Name = "TopRow"
topRow.BackgroundTransparency = 1
topRow.LayoutOrder = 1
topRow.Parent = chips
makeList(topRow, Enum.FillDirection.Horizontal, HudLayout.ROW_GAP)

local function makeChip(name: string, parent: Instance, order: number, color: Color3): TextLabel
	local chip = makeText(name, parent, 18)
	chip.LayoutOrder = order
	chip.TextColor3 = color
	chip.Visible = false
	return chip
end

local reputationChip = makeChip("Reputation", topRow, 1, Color3.fromRGB(255, 220, 90))
local heatChip = makeChip("Heat", topRow, 2, Color3.fromRGB(255, 130, 110))
local lootChip = makeChip("Loot", topRow, 3, Color3.fromRGB(210, 170, 255))
local vanChip = makeChip("Van", chips, 2, Color3.fromRGB(140, 240, 150))
local carryingChip = makeChip("Carrying", chips, 3, Color3.fromRGB(255, 200, 120))

-- Suspicion meter: red fill with the client's name on top.
local meter = Instance.new("Frame")
meter.Name = "Suspicion"
meter.BackgroundColor3 = DARK
meter.BackgroundTransparency = 0.25
meter.BorderSizePixel = 0
meter.Visible = false
meter.Parent = gui
round(meter)

local meterFill = Instance.new("Frame")
meterFill.Name = "Fill"
meterFill.BackgroundColor3 = Color3.fromRGB(215, 50, 45)
meterFill.BorderSizePixel = 0
meterFill.Size = UDim2.fromScale(0, 1)
meterFill.Parent = meter
round(meterFill)

local meterLabel = makeText("Label", meter, 18)
meterLabel.BackgroundTransparency = 1
meterLabel.Size = UDim2.fromScale(1, 1)
meterLabel.ZIndex = 2

local toasts = Instance.new("Frame")
toasts.Name = "Toasts"
toasts.BackgroundTransparency = 1
toasts.Parent = gui
makeList(toasts, Enum.FillDirection.Vertical, HudLayout.TOAST_GAP)

gui.Parent = playerGui

-- Reading values ---------------------------------------------------------------

local function readNumber(source: Instance, name: string, default: number): number
	local value = source:GetAttribute(name)
	if type(value) == "number" and value == value then
		return value
	end
	return default
end

local function readString(source: Instance, name: string): string
	local value = source:GetAttribute(name)
	return if type(value) == "string" then value else ""
end

local function jobRows(): number
	if jobState:GetAttribute("Active") ~= true then
		return 0
	end
	local kit = Config.KITS[readString(jobState, "Kit")]
	return if kit then #kit.stages else 0
end

-- 1500 -> "1,500"
local function withCommas(amount: number): string
	local text = tostring(math.floor(amount))
	while true do
		local replaced, count = string.gsub(text, "^(%d+)(%d%d%d)", "%1,%2")
		text = replaced
		if count == 0 then
			return text
		end
	end
end

local cashValue: IntValue? = nil

-- Waypoint ---------------------------------------------------------------------

-- A spot in the world (only on this client) with a floating arrow and distance.
local waypoint = Instance.new("Attachment")
waypoint.Name = "ObjectiveWaypoint"
waypoint.Parent = Workspace.Terrain

local marker = Instance.new("BillboardGui")
marker.Name = "ObjectiveMarker"
marker.ResetOnSpawn = false
marker.AlwaysOnTop = true
marker.Size = UDim2.fromOffset(90, 52)
marker.StudsOffsetWorldSpace = Vector3.new(0, 4, 0)
marker.Adornee = waypoint
marker.Enabled = false

local function makeMarkerText(name: string, y: number, height: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromScale(0, y)
	label.Size = UDim2.fromScale(1, height)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 225, 80)
	label.TextStrokeTransparency = 0.2
	label.Text = ""
	label.Parent = marker
	return label
end

local distanceText = makeMarkerText("Distance", 0, 0.42)
local arrowText = makeMarkerText("Arrow", 0.42, 0.58)
arrowText.Text = "▼"
marker.Parent = playerGui

local lastDistance = -1

local function updateDistance()
	if not marker.Enabled then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local distance = math.floor((root.Position - waypoint.WorldPosition).Magnitude + 0.5)
	if distance ~= lastDistance then
		lastDistance = distance
		distanceText.Text = string.format("%d studs", distance)
	end
end

local function refreshWaypoint()
	local position = gameState:GetAttribute("ObjectivePos")
	if typeof(position) == "Vector3" and player:GetAttribute("InDialog") ~= true then
		waypoint.WorldPosition = position
		marker.Enabled = true
		updateDistance()
	else
		marker.Enabled = false
	end
end

-- Display ----------------------------------------------------------------------

local function setChip(chip: TextLabel, visible: boolean, text: string)
	chip.Visible = visible
	chip.Text = text
end

local function refresh()
	local size = gui.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then
		return
	end
	local inDialog = player:GetAttribute("InDialog") == true
	local layout = HudLayout.compute(size.X, size.Y, jobRows(), inDialog)
	local covered = inDialog and layout.compact -- the dialog needs this space on phones

	local function move(target: GuiObject, rect: HudLayout.Rect)
		target.Position = UDim2.fromOffset(rect.x, rect.y)
		target.Size = UDim2.fromOffset(rect.w, rect.h)
	end
	move(objective, layout.objective)
	move(chips, layout.chips)
	move(meter, layout.meter)
	move(toasts, layout.toasts)

	local text = readString(gameState, "Objective")
	objective.Text = text
	objective.Visible = text ~= ""

	topRow.Size = UDim2.new(1, 0, 0, layout.chipHeight)
	local third = UDim2.new(1 / 3, -2, 1, 0)
	reputationChip.Size = third
	heatChip.Size = third
	lootChip.Size = third
	vanChip.Size = UDim2.new(1, 0, 0, layout.chipHeight)
	carryingChip.Size = UDim2.new(1, 0, 0, layout.chipHeight)

	local reputation = gameState:GetAttribute("Reputation")
	setChip(
		reputationChip,
		type(reputation) == "number",
		string.format("★ %d", math.floor(readNumber(gameState, "Reputation", 0)))
	)
	local heat = math.ceil(readNumber(player, "Heat", 0))
	setChip(heatChip, heat > 0, string.format("Heat %d", heat))
	local loot = math.floor(readNumber(player, "Loot", 0))
	setChip(lootChip, loot > 0, string.format("Loot: %d", loot))
	local carrying = readString(player, "Carrying")
	setChip(carryingChip, carrying ~= "", "Carrying: " .. carrying)
	local cash = cashValue
	setChip(
		vanChip,
		readString(gameState, "Phase") == "free" and cash ~= nil,
		string.format("Van: $%s / $%s", withCommas(if cash then cash.Value else 0), withCommas(Config.VAN_PRICE))
	)
	chips.Visible = not covered

	local suspicion = math.clamp(readNumber(gameState, "Suspicion", -1), -1, 100)
	meter.Visible = suspicion > 0 and not covered
	meterFill.Size = UDim2.fromScale(math.max(suspicion, 0) / 100, 1)
	local name = readString(gameState, "SuspicionName")
	meterLabel.Text = if name ~= "" then name .. " is suspicious" else "Suspicion"

	refreshWaypoint()
end

-- Toasts -----------------------------------------------------------------------

type Message = { text: string, tone: string }

local waiting: { Message } = {}
local showing: { TextLabel } = {}
local toastOrder = 0

-- Fills free toast slots from the queue, and sizes the ones on screen.
local function pumpToasts()
	local size = gui.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then
		return
	end
	local layout = HudLayout.compute(size.X, size.Y, jobRows(), player:GetAttribute("InDialog") == true)

	while #showing < layout.toastMax and #waiting > 0 do
		local message = table.remove(waiting, 1) :: Message
		toastOrder += 1
		local toast = makeText("Toast", toasts, 18)
		toast.LayoutOrder = toastOrder
		toast.BackgroundColor3 = TONES[message.tone]
		toast.BackgroundTransparency = 0.05
		toast.Text = message.text
		table.insert(showing, toast)
		task.delay(TOAST_SECONDS, function()
			local index = table.find(showing, toast)
			if index then
				table.remove(showing, index)
			end
			toast:Destroy()
			pumpToasts()
		end)
	end

	for index, toast in showing do
		toast.Size = UDim2.new(1, 0, 0, layout.toastHeight)
		toast.Visible = index <= layout.toastMax
	end
end

notifyRemote.OnClientEvent:Connect(function(text: any, tone: any)
	if type(text) ~= "string" or text == "" or type(tone) ~= "string" or not TONES[tone] then
		return
	end
	if #waiting >= TOAST_QUEUE_LIMIT then
		table.remove(waiting, 1)
	end
	table.insert(waiting, { text = text, tone = tone })
	pumpToasts()
end)

-- Updates ----------------------------------------------------------------------

local function refreshAll()
	refresh()
	pumpToasts()
end

for _, name in
	{ "Phase", "Reputation", "Objective", "ObjectivePos", "Suspicion", "SuspicionName" }
do
	gameState:GetAttributeChangedSignal(name):Connect(refresh)
end
for _, name in { "Heat", "Carrying", "Loot" } do
	player:GetAttributeChangedSignal(name):Connect(refresh)
end
player:GetAttributeChangedSignal("InDialog"):Connect(refreshAll)
for _, name in { "Active", "Kit" } do
	jobState:GetAttributeChangedSignal(name):Connect(refreshAll)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refreshAll)

-- The cash value is created by the server a moment after joining.
task.spawn(function()
	local cash = player:WaitForChild("leaderstats"):WaitForChild("Cash")
	if cash:IsA("IntValue") then
		cashValue = cash
		cash.Changed:Connect(refresh)
		refresh()
	end
end)

-- Distance on the marker, 4 times a second.
task.spawn(function()
	while true do
		task.wait(0.25)
		updateDistance()
	end
end)

refreshAll()
