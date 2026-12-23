--!strict
-- Short pop-up messages from the server. They have their own layer so that they also
-- show above the phone menu.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudLayout = require(script.Parent.HudLayout)

local TOAST_SECONDS = 4
local TOAST_QUEUE_LIMIT = 6 -- older ones are dropped, so messages never lag far behind
local TONES: { [string]: Color3 } = {
	good = Color3.fromRGB(30, 110, 55),
	bad = Color3.fromRGB(150, 40, 40),
	info = Color3.fromRGB(35, 65, 115),
}

type Message = { text: string, tone: string }

local Toasts = {}

local function makeToast(message: Message): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = "Toast"
	label.BackgroundColor3 = TONES[message.tone]
	label.BackgroundTransparency = 0.05
	label.BorderSizePixel = 0
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.TextStrokeTransparency = 0.6
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextWrapped = true
	label.Text = message.text

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = label

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 5)
	padding.PaddingRight = UDim.new(0, 5)
	padding.PaddingTop = UDim.new(0, 3)
	padding.PaddingBottom = UDim.new(0, 3)
	padding.Parent = label

	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 18
	limit.Parent = label
	return label
end

-- rows() says how many job checklist rows are on screen (the layout depends on it).
function Toasts.start(playerGui: Instance, rows: () -> number): { refresh: () -> () }
	local player = Players.LocalPlayer
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent

	local gui = Instance.new("ScreenGui")
	gui.Name = "StoryToasts"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 20

	local holder = Instance.new("Frame")
	holder.Name = "Toasts"
	holder.BackgroundTransparency = 1
	holder.Parent = gui

	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, HudLayout.TOAST_GAP)
	list.Parent = holder
	gui.Parent = playerGui

	local waiting: { Message } = {}
	local showing: { TextLabel } = {}
	local order = 0

	-- Fills free slots from the queue, and places and sizes what is on screen.
	local function pump()
		local size = gui.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		local layout = HudLayout.compute(
			size.X,
			size.Y,
			rows(),
			player:GetAttribute("InDialog") == true,
			player:GetAttribute("InMenu") == true
		)
		holder.Position = UDim2.fromOffset(layout.toasts.x, layout.toasts.y)
		holder.Size = UDim2.fromOffset(layout.toasts.w, layout.toasts.h)

		while #showing < layout.toastMax and #waiting > 0 do
			local message = table.remove(waiting, 1) :: Message
			order += 1
			local toast = makeToast(message)
			toast.LayoutOrder = order
			toast.Parent = holder
			table.insert(showing, toast)
			task.delay(TOAST_SECONDS, function()
				local index = table.find(showing, toast)
				if index then
					table.remove(showing, index)
				end
				toast:Destroy()
				pump()
			end)
		end

		for index, toast in showing do
			toast.Size = UDim2.new(1, 0, 0, layout.toastHeight)
			toast.Visible = index <= layout.toastMax
		end
	end

	remote.OnClientEvent:Connect(function(text: any, tone: any)
		if type(text) ~= "string" or text == "" or type(tone) ~= "string" or not TONES[tone] then
			return
		end
		if #waiting >= TOAST_QUEUE_LIMIT then
			table.remove(waiting, 1)
		end
		table.insert(waiting, { text = text, tone = tone })
		pump()
	end)

	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(pump)
	return { refresh = pump }
end

return Toasts
