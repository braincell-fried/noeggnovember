--!strict
-- The job screen: a progress bar for the current step, a checklist of all steps,
-- a hint about which tool to equip, step/job sounds, and the "+$50" popup.
-- Display only: the server owns the real numbers.
-- The steps come from the kit in use (basic, washer or pro); positions come from HudLayout.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Goals = require(script.Parent.Goals)
local HudLayout = require(script.Parent.HudLayout)
local JobView = require(script.Parent.JobView)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local jobState = ReplicatedStorage:WaitForChild("JobState")
local jobEvent = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("JobEvent") :: RemoteEvent

local TOOLS = Config.TOOLS

local COLOR_DONE = Color3.fromRGB(110, 230, 120)
local COLOR_FLASH = Color3.fromRGB(30, 110, 55) -- dark enough to read the green text on
local COLOR_ACTIVE = Color3.fromRGB(255, 255, 255)
local COLOR_TODO = Color3.fromRGB(150, 150, 155)
local ROW_BACKGROUND = Color3.fromRGB(30, 30, 35)

-- Build the interface ----------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "JobHud"
gui.ResetOnSpawn = false
gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

-- Dark background of the bar. Sized by screen fraction, limited to sensible pixel sizes.
local bar = Instance.new("Frame")
bar.Name = "Bar"
bar.BackgroundColor3 = ROW_BACKGROUND
bar.BorderSizePixel = 0
bar.Parent = gui

local barCorner = Instance.new("UICorner")
barCorner.CornerRadius = UDim.new(0.3, 0)
barCorner.Parent = bar

-- Green part that grows with the step percentage.
local fill = Instance.new("Frame")
fill.Name = "Fill"
fill.Size = UDim2.fromScale(0, 1)
fill.BackgroundColor3 = Color3.fromRGB(70, 200, 90)
fill.BorderSizePixel = 0
fill.Parent = bar

local fillCorner = Instance.new("UICorner")
fillCorner.CornerRadius = UDim.new(0.3, 0)
fillCorner.Parent = fill

-- The "Soap & scrub — 42%" text on top of the bar.
local label = Instance.new("TextLabel")
label.Name = "Label"
label.Size = UDim2.fromScale(1, 1)
label.BackgroundTransparency = 1
label.Text = ""
label.TextScaled = true
label.Font = Enum.Font.GothamBold
label.TextColor3 = Color3.fromRGB(255, 255, 255)
label.TextStrokeTransparency = 0.5
label.ZIndex = 2
label.Parent = bar

local labelPadding = Instance.new("UIPadding")
labelPadding.PaddingTop = UDim.new(0.12, 0)
labelPadding.PaddingBottom = UDim.new(0.12, 0)
labelPadding.Parent = label

local labelTextLimit = Instance.new("UITextSizeConstraint")
labelTextLimit.MaxTextSize = 28
labelTextLimit.Parent = label

-- Hint line under the bar ("Equip the Bucket (press 2)").
local hint = Instance.new("TextLabel")
hint.Name = "Hint"
hint.BackgroundTransparency = 1
hint.Text = ""
hint.TextScaled = true
hint.Font = Enum.Font.GothamMedium
hint.TextColor3 = Color3.fromRGB(255, 240, 150)
hint.TextStrokeTransparency = 0.4
hint.Visible = false
hint.Parent = gui

local hintTextLimit = Instance.new("UITextSizeConstraint")
hintTextLimit.MaxTextSize = 22
hintTextLimit.Parent = hint

-- Checklist on the left side of the screen: one row per step.
local checklist = Instance.new("Frame")
checklist.Name = "Checklist"
checklist.BackgroundTransparency = 1
checklist.Parent = gui

local checklistLayout = Instance.new("UIListLayout")
checklistLayout.FillDirection = Enum.FillDirection.Vertical
checklistLayout.SortOrder = Enum.SortOrder.LayoutOrder
checklistLayout.Padding = UDim.new(0, HudLayout.ROW_GAP)
checklistLayout.Parent = checklist

local rows: { TextLabel } = {}
local stages: { Config.StageConfig } = {}
local toolOrder: { string } = {}
local kitName = "" -- the kit the rows were built for

-- Makes one checklist row per step of the kit.
local function buildRows(name: string)
	local kit = Config.KITS[name]
	if not kit or name == kitName then
		return
	end
	kitName = name
	stages = kit.stages
	toolOrder = kit.toolOrder
	for _, row in rows do
		row:Destroy()
	end
	table.clear(rows)

	for index, stage in stages do
		local row = Instance.new("TextLabel")
		row.Name = "Row_" .. stage.id
		row.LayoutOrder = index
		row.BackgroundColor3 = ROW_BACKGROUND
		row.BackgroundTransparency = 0.4
		row.BorderSizePixel = 0
		row.Text = "☐ " .. stage.label
		row.TextScaled = true
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.Font = Enum.Font.GothamMedium
		row.TextColor3 = COLOR_TODO
		row.Parent = checklist

		local rowCorner = Instance.new("UICorner")
		rowCorner.CornerRadius = UDim.new(0.2, 0)
		rowCorner.Parent = row

		local rowPadding = Instance.new("UIPadding")
		rowPadding.PaddingLeft = UDim.new(0.06, 0)
		rowPadding.PaddingTop = UDim.new(0.1, 0)
		rowPadding.PaddingBottom = UDim.new(0.1, 0)
		rowPadding.Parent = row

		local rowTextLimit = Instance.new("UITextSizeConstraint")
		rowTextLimit.MaxTextSize = 20
		rowTextLimit.Parent = row

		rows[index] = row
	end
end

-- Big "+$50" popup under the hint. Invisible until a job finishes.
local reward = Instance.new("TextLabel")
reward.Name = "Reward"
reward.BackgroundTransparency = 1
reward.Text = ""
reward.TextScaled = true
reward.Font = Enum.Font.GothamBlack
reward.TextColor3 = Color3.fromRGB(120, 255, 130)
reward.TextStrokeTransparency = 1
reward.TextTransparency = 1
reward.Parent = gui

local rewardTextLimit = Instance.new("UITextSizeConstraint")
rewardTextLimit.MaxTextSize = 64
rewardTextLimit.Parent = reward

gui.Parent = playerGui

-- Puts everything where HudLayout says, for the current screen size.
local function applyLayout()
	local size = gui.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then
		return
	end
	local inDialog = player:GetAttribute("InDialog") == true
	local layout = HudLayout.compute(size.X, size.Y, #rows, inDialog)
	local function move(target: GuiObject, rect: HudLayout.Rect)
		target.Position = UDim2.fromOffset(rect.x, rect.y)
		target.Size = UDim2.fromOffset(rect.w, rect.h)
	end
	move(bar, layout.bar)
	move(hint, layout.hint)
	move(reward, layout.reward)
	move(checklist, layout.checklist)
	for _, row in rows do
		row.Size = UDim2.new(1, 0, 0, layout.rowHeight)
	end

	local active = JobView.isHere()
	bar.Visible = active
	checklist.Visible = active and not (inDialog and layout.compact)
	reward.Visible = not inDialog
end

-- Sounds (2D, only this player hears them) ---------------------------------------

local audioFolder = Instance.new("Folder")
audioFolder.Name = "JobHudAudio"
audioFolder.Parent = SoundService

local audioOutput = Instance.new("AudioDeviceOutput")
audioOutput.Name = "Output"
audioOutput.Parent = audioFolder

-- Makes one AudioPlayer wired to the shared output.
local function makeAudio(name: string, asset: string): AudioPlayer
	local audio = Instance.new("AudioPlayer")
	audio.Name = name
	audio.Asset = asset
	audio.Looping = false
	audio.Volume = 0.7
	audio.Parent = audioFolder

	local wire = Instance.new("Wire")
	wire.Name = "Wire_" .. name
	wire.SourceInstance = audio
	wire.TargetInstance = audioOutput
	wire.Parent = audioFolder
	return audio
end

local stepDoneAudio = makeAudio("StepDone", Config.SOUNDS.STEP_DONE)
local jobDoneAudio = makeAudio("JobDone", Config.SOUNDS.JOB_DONE)

local function playFromStart(audio: AudioPlayer)
	audio.TimePosition = 0
	audio:Play()
end

-- Step display (bar + checklist) ----------------------------------------------------

-- Reads a number attribute from JobState, with a safe default.
local function readNumber(name: string, default: number): number
	local value = jobState:GetAttribute(name)
	if type(value) == "number" and value == value then
		return value
	end
	return default
end

local function refreshSteps()
	local kit = jobState:GetAttribute("Kit")
	buildRows(if type(kit) == "string" then kit else "basic")
	local stage = math.floor(readNumber("Stage", 1))
	local stageCount = math.floor(readNumber("StageCount", #stages))
	local percent = math.clamp(readNumber("StagePercent", 0), 0, 100)
	local allDone = stage > stageCount

	if allDone then
		label.Text = "All done!"
		percent = 100
	else
		local info = stages[stage]
		local name = if info then info.label else "Working"
		label.Text = string.format("%s — %d%%", name, math.floor(percent))
	end
	TweenService:Create(fill, TweenInfo.new(0.15), { Size = UDim2.fromScale(percent / 100, 1) }):Play()

	-- Checklist rows: done, active, to do.
	for index, row in rows do
		local info = stages[index]
		if index < stage then
			row.Text = "✔ " .. info.label
			row.TextColor3 = COLOR_DONE
		elseif index == stage then
			row.Text = "▶ " .. info.label
			row.TextColor3 = COLOR_ACTIVE
		else
			row.Text = "☐ " .. info.label
			row.TextColor3 = COLOR_TODO
		end
	end
end

-- Hint line ----------------------------------------------------------------------------

-- Is the character holding the given kind of tool right now?
local function isHolding(toolName: string): boolean
	local character = player.Character
	if not character then
		return false
	end
	for _, child in character:GetChildren() do
		if child:IsA("Tool") and child:GetAttribute("DetailTool") == toolName then
			return true
		end
	end
	return false
end

local function refreshHint()
	if not JobView.isHere() then
		hint.Visible = false
		return
	end

	local stage = math.floor(readNumber("Stage", 1))
	if stage > math.floor(readNumber("StageCount", #stages)) then
		local client = jobState:GetAttribute("ClientName")
		local name = if type(client) == "string" and client ~= "" then client else "the client"
		hint.Text = string.format("All done! Hand the car over at %s's door", name)
		hint.Visible = true
		return
	end

	local info = stages[stage]
	if not info or isHolding(info.tool) then
		hint.Visible = false
		return
	end

	local toolConfig = TOOLS[info.tool]
	local toolName = if toolConfig then toolConfig.displayName else info.tool
	local text = "Equip the " .. toolName

	-- Add a device-specific suffix.
	local preferred = UserInputService.PreferredInput
	if preferred == Enum.PreferredInput.KeyboardAndMouse then
		local slot = table.find(toolOrder, info.tool)
		if slot then
			text ..= string.format(" (press %d)", slot)
		end
	elseif preferred == Enum.PreferredInput.Gamepad then
		text ..= " (switch tools with LB / RB)"
	elseif preferred == Enum.PreferredInput.Touch then
		text ..= " (tap it in the toolbar)"
	end

	hint.Text = text
	hint.Visible = true
end

-- Keep the hint right when the held tool changes (also after respawns).
local characterConnections: { RBXScriptConnection } = {}

local function onCharacterAdded(character: Model)
	for _, connection in characterConnections do
		connection:Disconnect()
	end
	table.clear(characterConnections)
	table.insert(characterConnections, character.ChildAdded:Connect(refreshHint))
	table.insert(characterConnections, character.ChildRemoved:Connect(refreshHint))
	refreshHint()
end

player.CharacterAdded:Connect(onCharacterAdded)
player.CharacterRemoving:Connect(function()
	for _, connection in characterConnections do
		connection:Disconnect()
	end
	table.clear(characterConnections)
end)

local function refreshAll()
	refreshSteps()
	refreshHint()
	applyLayout()
end

for _, name in { "Active", "Kit", "Stage", "StageCount", "StagePercent", "ClientName" } do
	jobState:GetAttributeChangedSignal(name):Connect(refreshAll)
end
JobView.onCityChanged(refreshAll)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshHint)
player:GetAttributeChangedSignal("InDialog"):Connect(applyLayout)
-- The phone menu covers the screen, so the job display steps aside.
player:GetAttributeChangedSignal("InMenu"):Connect(function()
	gui.Enabled = player:GetAttribute("InMenu") ~= true
end)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyLayout)

refreshAll()
if player.Character then
	onCharacterAdded(player.Character)
end

-- Events from the server ---------------------------------------------------------------

local popupId = 0 -- lets a newer popup cancel the fade-out of an older one

-- Flashes a checklist row green for a moment.
local function flashRow(index: number)
	local row = rows[index]
	if not row then
		return
	end
	row.BackgroundColor3 = COLOR_FLASH
	row.BackgroundTransparency = 0.1
	TweenService:Create(row, TweenInfo.new(0.7), { BackgroundColor3 = ROW_BACKGROUND, BackgroundTransparency = 0.4 })
		:Play()
end

local function showReward(amount: number)
	popupId += 1
	local myId = popupId

	reward.Text = "+" .. Goals.money(amount)
	reward.TextTransparency = 0
	reward.TextStrokeTransparency = 0.4

	-- Show for 2 seconds, then fade out over half a second.
	task.delay(2, function()
		if myId ~= popupId then
			return
		end
		local fadeInfo = TweenInfo.new(0.5)
		TweenService:Create(reward, fadeInfo, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	end)
end

jobEvent.OnClientEvent:Connect(function(kind: any, value: any)
	-- Server data is still checked: right type, sensible number.
	if type(kind) ~= "string" or type(value) ~= "number" or value ~= value then
		return
	end
	if kind == "StepDone" then
		local index = math.floor(value)
		if index >= 1 and index <= #rows then
			playFromStart(stepDoneAudio)
			flashRow(index)
		end
	elseif kind == "JobDone" then
		if value <= 0 or value > 1e9 then
			return
		end
		playFromStart(jobDoneAudio)
		showReward(value)
	end
end)
