--!strict
-- Shows conversations to players and collects their answers. The server keeps the only
-- record of what was asked, so a made-up or out-of-date answer is simply ignored.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PlayerUtil = require(script.Parent.PlayerUtil)

export type Quote = { min: number, max: number, step: number, suggested: number }

export type Request = {
	speaker: string,
	text: string,
	options: { string }?, -- 1 to 3 buttons
	quote: Quote?, -- price stepper instead of buttons
}

type Open = {
	id: number,
	request: Request,
	onChoice: (value: number) -> (),
	origin: Vector3,
	character: Model,
}

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Dialog = Remotes:WaitForChild("Dialog") :: RemoteEvent
local DialogChoice = Remotes:WaitForChild("DialogChoice") :: RemoteEvent
local Notify = Remotes:WaitForChild("Notify") :: RemoteEvent

local DialogService = {}

local openDialogs: { [Player]: Open } = {}
local lastAnswer: { [Player]: number } = {}
local nextId = 0
local started = false

function DialogService.isOpen(player: Player): boolean
	return openDialogs[player] ~= nil
end

-- Closes the player's dialog without calling its callback.
function DialogService.close(player: Player)
	if openDialogs[player] then
		openDialogs[player] = nil
		if player.Parent == Players then
			Dialog:FireClient(player, nil)
		end
	end
end

-- Opens a dialog, replacing any dialog the player already had.
-- onChoice gets the button number (or the quoted price); 0 means "closed".
-- It is never called if the player leaves, dies or walks away.
function DialogService.ask(player: Player, request: Request, onChoice: (value: number) -> ())
	local root = PlayerUtil.aliveRoot(player)
	local character = player.Character
	if not root or not character then
		return
	end
	nextId += 1
	openDialogs[player] = {
		id = nextId,
		request = request,
		onChoice = onChoice,
		origin = root.Position,
		character = character,
	}
	Dialog:FireClient(player, {
		id = nextId,
		speaker = request.speaker,
		text = request.text,
		options = request.options,
		quote = request.quote,
	})
end

function DialogService.notify(player: Player, text: string, tone: "good" | "bad" | "info")
	if player.Parent == Players then
		Notify:FireClient(player, text, tone)
	end
end

function DialogService.notifyAll(text: string, tone: "good" | "bad" | "info")
	Notify:FireAllClients(text, tone)
end

-- Is this number an answer this dialog allows?
local function isAllowed(request: Request, value: number): boolean
	if value == 0 then
		return true
	end
	local quote = request.quote
	if quote then
		return value >= quote.min and value <= quote.max and (value - quote.min) % quote.step == 0
	end
	local options = request.options
	return options ~= nil and value >= 1 and value <= #options
end

local function onChoiceReceived(player: Player, id: unknown, value: unknown)
	local now = os.clock()
	if now - (lastAnswer[player] or 0) < 0.1 then
		return
	end
	lastAnswer[player] = now

	if type(id) ~= "number" or type(value) ~= "number" then
		return
	end
	local entry = openDialogs[player]
	if not entry or entry.id ~= id then
		return
	end
	-- Whole, finite numbers only (NaN fails the first test).
	if value ~= value or math.abs(value) == math.huge or value % 1 ~= 0 then
		return
	end
	if not isAllowed(entry.request, value) then
		return
	end
	if not PlayerUtil.aliveRoot(player) or player.Character ~= entry.character then
		DialogService.close(player)
		return
	end
	-- Remove first, so the same answer can never be used twice.
	DialogService.close(player)
	entry.onChoice(value)
end

function DialogService.start()
	if started then
		return
	end
	started = true
	DialogChoice.OnServerEvent:Connect(onChoiceReceived)
	Players.PlayerRemoving:Connect(function(player)
		openDialogs[player] = nil
		lastAnswer[player] = nil
	end)
	-- One permanent loop closes dialogs for players who died or walked away.
	task.spawn(function()
		while true do
			task.wait(0.5)
			for player, entry in openDialogs do
				local root = PlayerUtil.aliveRoot(player)
				if
					not root
					or player.Character ~= entry.character
					or (root.Position - entry.origin).Magnitude > Config.HANDOVER_DISTANCE * 2
				then
					DialogService.close(player)
				end
			end
		end
	end)
end

return DialogService
