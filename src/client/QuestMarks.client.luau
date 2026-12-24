--!strict
-- The floating "?" over each side quest board, drawn only on this player's screen: gold when
-- this player's level has unlocked it, grey with the level needed when not. Only near ones
-- are shown (one invisible part each, so never more than 14). The words and the rules are the
-- server's: see server/Roadside.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Progress = require(Shared:WaitForChild("Progress"))
local RegionLots = require(Shared:WaitForChild("RegionLots"))
local SideQuests = require(Shared:WaitForChild("SideQuests"))
local SaveStore = require(script.Parent:WaitForChild("SaveStore"))

local SHOW = 160 -- studs from the camera, measured flat
local HIDE = 190 -- a little further, so a mark does not flicker at the edge
local CHECK = 0.4 -- seconds
local HEIGHT = 7.5 -- above the spot
local GOLD = Color3.fromRGB(255, 200, 40)
local GREY = Color3.fromRGB(168, 172, 182)
local INK = Color3.fromRGB(40, 32, 20)

type Mark = { part: Part, sign: TextLabel, note: TextLabel, shown: boolean }

local folder = Instance.new("Folder")
folder.Name = "QuestMarks"
folder.Parent = Workspace

local marks: { [string]: Mark } = {}

local function level(): number
	local data = SaveStore.get()
	if not data then
		return 1
	end
	return math.max(Progress.levelOf(data.craftXp), Progress.levelOf(data.streetXp))
end

local function label(parent: Instance, name: string, y: number, height: number): TextLabel
	local text = Instance.new("TextLabel")
	text.Name = name
	text.BackgroundTransparency = 1
	text.Position = UDim2.fromScale(0, y)
	text.Size = UDim2.fromScale(1, height)
	text.Font = Enum.Font.GothamBlack
	text.TextScaled = true
	text.TextStrokeColor3 = INK
	text.TextStrokeTransparency = 0
	text.Parent = parent
	return text
end

local function paint(mark: Mark, unlocked: boolean, need: number)
	mark.sign.TextColor3 = if unlocked then GOLD else GREY
	mark.note.TextColor3 = GREY
	mark.note.Text = if unlocked then "" else "Level " .. need
end

local function make(id: string): Mark
	local pose = RegionLots.quests[id]
	local part = Instance.new("Part")
	part.Name = "Mark_" .. id
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.CFrame = CFrame.new(pose.x, pose.y + HEIGHT, pose.z)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false

	local gui = Instance.new("BillboardGui")
	gui.Name = "Question"
	gui.Size = UDim2.fromScale(5, 5) -- studs, so it shrinks with distance
	gui.LightInfluence = 0
	gui.MaxDistance = HIDE + 40
	gui.StudsOffsetWorldSpace = Vector3.zero
	gui.Parent = part

	local mark: Mark = { part = part, sign = label(gui, "Sign", 0, 0.74), note = label(gui, "Note", 0.74, 0.26), shown = false }
	mark.sign.Text = "?"

	if not GuiService.ReducedMotionEnabled then
		local bob = TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
		TweenService:Create(gui, bob, { StudsOffsetWorldSpace = Vector3.new(0, 0.9, 0) }):Play()
	end
	return mark
end

-- Shows the marks near the camera and puts the right colour on them. Made once, then reused.
local function update()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local have = level()
	for _, quest in SideQuests.list do
		local pose = RegionLots.quests[quest.id]
		local far = math.sqrt((pose.x - eye.X) ^ 2 + (pose.z - eye.Z) ^ 2)
		local mark = marks[quest.id]
		local show = far < (if mark and mark.shown then HIDE else SHOW)
		if show then
			if not mark then
				mark = make(quest.id)
				marks[quest.id] = mark
			end
			paint(mark, have >= quest.level, quest.level)
		end
		if mark and mark.shown ~= show then
			mark.shown = show
			mark.part.Parent = if show then folder else nil
		end
	end
end

SaveStore.onChanged(update)
task.spawn(function()
	while true do
		update()
		task.wait(CHECK)
	end
end)
