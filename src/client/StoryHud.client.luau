--!strict
-- Story screen: the objective and its in-world marker, reputation / heat / loot chips,
-- the suspicion meter and short pop-up messages. Display only: the server owns the numbers.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Goals = require(script.Parent.Goals)
local HudLayout = require(script.Parent.HudLayout)
local JobView = require(script.Parent.JobView)
local SaveStore = require(script.Parent.SaveStore)
local Toasts = require(script.Parent.Toasts)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Progress = require(Shared:WaitForChild("Progress"))
local gameState = ReplicatedStorage:WaitForChild("GameState")
local jobState = ReplicatedStorage:WaitForChild("JobState")

local DARK = Color3.fromRGB(30, 30, 35)
local WHITE = Color3.fromRGB(255, 255, 255)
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

-- Craft and Street level, each with a bar towards the next level.
local levelRow = Instance.new("Frame")
levelRow.Name = "Levels"
levelRow.BackgroundTransparency = 1
levelRow.LayoutOrder = 2
levelRow.Parent = chips
makeList(levelRow, Enum.FillDirection.Horizontal, HudLayout.ROW_GAP)

local function makeLevelChip(name: string, order: number, color: Color3): (Frame, TextLabel, Frame)
	local chip = Instance.new("Frame")
	chip.Name = name
	chip.LayoutOrder = order
	chip.BackgroundColor3 = DARK
	chip.BackgroundTransparency = 0.25
	chip.BorderSizePixel = 0
	chip.Size = UDim2.new(0.5, -1, 1, 0)
	round(chip)
	local label = makeText("Label", chip, 18)
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 1, -4)
	label.TextColor3 = color
	local bar = Instance.new("Frame")
	bar.Name = "Xp"
	bar.BorderSizePixel = 0
	bar.BackgroundColor3 = color
	bar.Position = UDim2.new(0, 4, 1, -5)
	bar.Parent = chip
	chip.Parent = levelRow
	return chip, label, bar
end

local _, craftLabel, craftBar = makeLevelChip("Craft", 1, Color3.fromRGB(140, 240, 150))
local _, streetLabel, streetBar = makeLevelChip("Street", 2, Color3.fromRGB(150, 200, 255))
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
	if not JobView.isHere() then
		return 0
	end
	local kit = Config.KITS[readString(jobState, "Kit")]
	return if kit then #kit.stages else 0
end

local toasts = Toasts.start(playerGui, jobRows)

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
local ARRIVED = 20 -- studs; a spot marked on the phone map is done with this close

local function updateDistance()
	if not marker.Enabled then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local away = root.Position - waypoint.WorldPosition
	if typeof(player:GetAttribute("MapPin")) == "Vector3" and math.sqrt(away.X * away.X + away.Z * away.Z) < ARRIVED then
		player:SetAttribute("MapPin", nil)
		return
	end
	local distance = math.floor(away.Magnitude + 0.5)
	if distance ~= lastDistance then
		lastDistance = distance
		distanceText.Text = string.format("%d studs", distance)
	end
end

local function refreshWaypoint()
	-- A spot the player marked on the phone map comes before the story's own marker.
	local position = player:GetAttribute("MapPin") or gameState:GetAttribute("ObjectivePos")
	local busy = player:GetAttribute("InDialog") == true or player:GetAttribute("InMenu") == true
	if typeof(position) == "Vector3" and not busy then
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

-- An open phone call counts down in the goal line (the server sets these attributes).
local function callText(city: string): string?
	local untilTime = player:GetAttribute("CallUntil")
	if type(untilTime) ~= "number" then
		return nil
	end
	return Goals.call(
		player:GetAttribute("CallKind"),
		player:GetAttribute("CallClient"),
		player:GetAttribute("CallGiver"),
		untilTime - Workspace:GetServerTimeNow(),
		if city ~= "" then city else "rustwood"
	)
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

	-- In free play the server sets no objective: show this player's own next goal.
	-- Someone who finished the intro keeps their own goal while helping a beginner.
	local text = readString(gameState, "Objective")
	local data = SaveStore.get()
	if data and (data.introDone or (text == "" and readString(gameState, "Phase") == "free")) then
		local city = readString(player, "City")
		text = callText(city) or Goals.objective(data, if city ~= "" then city else "rustwood")
	end
	objective.Text = text
	objective.Visible = text ~= ""

	topRow.Size = UDim2.new(1, 0, 0, layout.chipHeight)
	local third = UDim2.new(1 / 3, -2, 1, 0)
	reputationChip.Size = third
	heatChip.Size = third
	lootChip.Size = third
	levelRow.Size = UDim2.new(1, 0, 0, layout.chipHeight)
	levelRow.Visible = data ~= nil
	if data then
		craftLabel.Text = string.format("Craft %d", Progress.levelOf(data.craftXp))
		streetLabel.Text = string.format("Street %d", Progress.levelOf(data.streetXp))
		craftBar.Size = UDim2.new(Progress.share(data.craftXp), -8 * Progress.share(data.craftXp), 0, 3)
		streetBar.Size = UDim2.new(Progress.share(data.streetXp), -8 * Progress.share(data.streetXp), 0, 3)
	end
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
	setChip(lootChip, loot > 0, string.format("Loot %d", loot))
	local carrying = readString(player, "Carrying")
	setChip(carryingChip, carrying ~= "", "Carrying: " .. carrying)
	chips.Visible = not covered

	local suspicion = math.clamp(readNumber(gameState, "Suspicion", -1), -1, 100)
	meter.Visible = suspicion > 0 and not covered
	meterFill.Size = UDim2.fromScale(math.max(suspicion, 0) / 100, 1)
	local name = readString(gameState, "SuspicionName")
	meterLabel.Text = if name ~= "" then name .. " is suspicious" else "Suspicion"

	refreshWaypoint()
end

-- Updates ----------------------------------------------------------------------

local function refreshAll()
	refresh()
	toasts.refresh()
end

for _, name in
	{ "Phase", "Reputation", "Objective", "ObjectivePos", "Suspicion", "SuspicionName" }
do
	gameState:GetAttributeChangedSignal(name):Connect(refresh)
end
for _, name in { "Heat", "Carrying", "Loot", "City", "CallUntil", "CallClient", "MapPin" } do
	player:GetAttributeChangedSignal(name):Connect(refresh)
end
player:GetAttributeChangedSignal("InDialog"):Connect(refreshAll)
player:GetAttributeChangedSignal("InMenu"):Connect(function()
	gui.Enabled = player:GetAttribute("InMenu") ~= true
	refreshAll()
end)
for _, name in { "Active", "Kit" } do
	jobState:GetAttributeChangedSignal(name):Connect(refreshAll)
end
JobView.onCityChanged(refreshAll)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refreshAll)

-- Levels and the next goal come from the saved data.
SaveStore.onChanged(refresh)

-- Distance on the marker and the seconds of a phone call, 4 times a second.
task.spawn(function()
	while true do
		task.wait(0.25)
		updateDistance()
		local data = SaveStore.get()
		if data and data.introDone then
			local text = callText(readString(player, "City"))
			if text and objective.Text ~= text then
				objective.Text = text
			end
		end
	end
end)

refreshAll()
