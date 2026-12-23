--!strict
-- The detailing job: keeps every client's car, hands out the current tool kit, checks every
-- hit the clients report and moves the active job through its steps.
-- The server decides everything here; clients can only ask "I used my tool on this patch".
-- Nothing is paid here: the job is paid when the car is handed over (see ClientService).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Growth = require(script.Parent.Growth)
local PlayerData = require(script.Parent.PlayerData)
local ToolFactory = require(script.Parent.ToolFactory)

local Clients = require(ReplicatedStorage.Shared.Clients)
local Config = require(ReplicatedStorage.Shared.Config)
local DirtGrid = require(ReplicatedStorage.Shared.DirtGrid)
local JobFlow = require(ReplicatedStorage.Shared.JobFlow)
local Pricing = require(ReplicatedStorage.Shared.Pricing)

type Grid = DirtGrid.Grid
type Flow = JobFlow.Flow

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ToolHit = Remotes:WaitForChild("ToolHit") :: RemoteEvent
local JobEvent = Remotes:WaitForChild("JobEvent") :: RemoteEvent
local JobState = ReplicatedStorage:WaitForChild("JobState")

local SERVER_MAX_RATE = Config.SERVER_MAX_RATE
local CLEAN_THRESHOLD = Config.CLEAN_THRESHOLD
local FACING_MIN_DOT = Config.FACING_MIN_DOT
local TOOLS = Config.TOOLS
local KITS = Config.KITS

local JobService = {}

local started = false

-- Per-player rate limit ("token bucket"): each hit costs one token, tokens refill over time.
type Bucket = { tokens: number, last: number }
local buckets: { [Player]: Bucket } = {}

-- When each player last used each tool (os.clock time), for tool cooldowns.
local lastToolUse: { [Player]: { [string]: number } } = {}

-- Event connections we made for each player (so we can disconnect them when they leave).
local playerConnections: { [Player]: { RBXScriptConnection } } = {}

-- Players who actually cleaned something this job, by UserId.
local contributors: { [number]: boolean } = {}

local currentKit = "basic"
local toolTemplates: { [string]: Tool } = {}

-- One set of patches (the body, or the tires) with its own dirt grid.
type Layer = {
	folder: Folder,
	patches: { BasePart },
	grid: Grid,
	indexOf: { [BasePart]: number },
	-- For each tool radius: for each patch, the numbers of all patches within that radius (itself included).
	neighbours: { [number]: { { number } } },
}

-- Returns true if this player may send another hit right now.
local function takeToken(player: Player): boolean
	local now = os.clock()
	local bucket = buckets[player]
	if not bucket then
		bucket = { tokens = SERVER_MAX_RATE, last = now }
		buckets[player] = bucket
	end
	local elapsed = now - bucket.last
	bucket.last = now
	bucket.tokens = math.min(SERVER_MAX_RATE, bucket.tokens + elapsed * SERVER_MAX_RATE)
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

-- One client's car.
type Car = {
	model: Model,
	layers: { [string]: Layer },
}

-- The job being worked on, if any.
type Active = {
	clientId: string,
	car: Car,
	flow: Flow,
	kit: string,
}

local cars: { [string]: Car } = {}
local active: Active? = nil

-- Gives one tool the player's skin, or its normal colours if they wear none.
local function styleTool(player: Player, tool: Instance, toolName: string)
	local template = toolTemplates[toolName]
	if not template then
		return
	end
	local skin = Growth.toolSkin(player)
	for _, part in tool:GetChildren() do
		if part:IsA("BasePart") and part:GetAttribute("SkinPart") then
			local plain = template:FindFirstChild(part.Name) :: BasePart?
			if plain then
				part.Color = if skin then skin.color else plain.Color
				part.Material = if skin and skin.material then skin.material else plain.Material
			end
		end
	end
end

-- Re-colours every tool the player is carrying.
local function restyle(player: Player)
	for _, container in { player:FindFirstChild("Backpack"), player.Character } do
		for _, child in container:GetChildren() do
			local kind = child:GetAttribute("DetailTool")
			if child:IsA("Tool") and type(kind) == "string" then
				styleTool(player, child, kind)
			end
		end
	end
end

-- Makes the player carry exactly the current kit, in hotbar order. If anything they have
-- is from another kit, everything is handed out again, so the slot numbers match the HUD's hints.
local function giveTools(player: Player)
	local backpack = player:WaitForChild("Backpack", 5)
	if not backpack or player.Parent == nil then
		return
	end
	-- Read the kit only after waiting, in case it changed meanwhile.
	local order = KITS[currentKit].toolOrder
	local character = player.Character
	local containers: { Instance } = { backpack }
	if character then
		table.insert(containers, character)
	end
	local owned: { Instance } = {}
	local wrongKit = false
	for _, container in containers do
		for _, child in container:GetChildren() do
			local kind = child:GetAttribute("DetailTool")
			if child:IsA("Tool") and type(kind) == "string" then
				table.insert(owned, child)
				wrongKit = wrongKit or not table.find(order, kind)
			end
		end
	end
	if wrongKit then
		for _, tool in owned do
			tool:Destroy()
		end
	end
	for _, toolName in order do
		local template = toolTemplates[toolName]
		if template then
			local hasIt = backpack:FindFirstChild(toolName) or (character and character:FindFirstChild(toolName))
			if not hasIt then
				local tool = template:Clone()
				styleTool(player, tool, toolName)
				tool.Parent = backpack
			end
		end
	end
end

-- Cars of the same kind have the same patches in the same places, so these lists are worked
-- out for the first one only and shared. Keyed by kind of car and layer ("sedanBody").
local sharedNeighbours: { [string]: { [number]: { { number } } } } = {}

local function neighboursFor(listKey: string, patches: { BasePart }, radii: { number }): { [number]: { { number } } }
	local shared = sharedNeighbours[listKey]
	if shared then
		return shared
	end
	local count = #patches
	local centres: { Vector3 } = {}
	for index, patch in patches do
		centres[index] = patch.Position
	end

	-- Worked out once now so each hit is cheap.
	local neighbours: { [number]: { { number } } } = {}
	for _, radius in radii do
		local perPatch: { { number } } = {}
		for i = 1, count do
			local list: { number } = {}
			if radius <= 0 then
				table.insert(list, i) -- radius 0: only the patch itself
			else
				for j = 1, count do
					if (centres[i] - centres[j]).Magnitude <= radius then
						table.insert(list, j)
					end
				end
			end
			perPatch[i] = list
		end
		neighbours[radius] = perPatch
	end
	sharedNeighbours[listKey] = neighbours
	return neighbours
end

-- Builds a Layer from a folder of patches. `radii` lists every tool radius that works on it.
local function buildLayer(listKey: string, folder: Folder, patches: { BasePart }, radii: { number }): Layer
	local indexOf: { [BasePart]: number } = {}
	for index, patch in patches do
		indexOf[patch] = index
	end

	return {
		folder = folder,
		patches = patches,
		grid = DirtGrid.new(#patches),
		indexOf = indexOf,
		neighbours = neighboursFor(listKey, patches, radii),
	}
end

-- Shows one patch the way the current step wants it.
local function updatePatchVisual(look: Config.Look, layer: Layer, index: number)
	local patch = layer.patches[index]
	local value = DirtGrid.getDirt(layer.grid, index)
	if look.fade then
		patch.Color = look.from
		patch.Transparency = 1 - value * 0.95
		patch.CanQuery = value > 0
	else
		patch.Color = look.from:Lerp(look.to, 1 - value)
		patch.Transparency = 0
		patch.CanQuery = true
	end
end

-- Publishes the step numbers so every client's HUD can show them.
local function publishState(job: Active)
	local stages = KITS[job.kit].stages
	local stageIndex = JobFlow.current(job.flow)
	local percent = 100
	if not JobFlow.isDone(job.flow) then
		local layer = job.car.layers[stages[stageIndex].layer]
		percent = math.floor(DirtGrid.cleanPercent(layer.grid))
	end
	JobState:SetAttribute("Stage", stageIndex)
	JobState:SetAttribute("StageCount", #stages)
	JobState:SetAttribute("StagePercent", percent)
end

-- Finishes the current step: final look, tell clients, move on.
local function finishStage(job: Active, stageIndex: number)
	local stages = KITS[job.kit].stages
	local stage = stages[stageIndex]
	local layer = job.car.layers[stage.layer]

	for index = 1, #layer.patches do
		DirtGrid.clean(layer.grid, index, 1)
		updatePatchVisual(stage.look, layer, index)
	end

	print("[Job] Step done: " .. stage.label)
	JobEvent:FireAllClients("StepDone", stageIndex)

	-- The grid means "left to do", so fill it again for the next step (it may work on
	-- patches an earlier step already finished, like waxing the body after the tires).
	if not JobFlow.advance(job.flow) then
		local nextStage = stages[JobFlow.current(job.flow)]
		local nextLayer = job.car.layers[nextStage.layer]
		DirtGrid.reset(nextLayer.grid)
		for index = 1, #nextLayer.patches do
			updatePatchVisual(nextStage.look, nextLayer, index)
		end
	end
end

-- Hits from clients. Anything a client sends is untrusted, so every check below must pass.
local function onToolHit(player: Player, patch: unknown)
	-- 1. A job must be running and not finished.
	local job = active
	if not job or JobFlow.isDone(job.flow) then
		return
	end
	-- 2. Rate limit. The save must be loaded too, or this work could not be paid.
	if player.Parent == nil or not takeToken(player) or not PlayerData.get(player) then
		return
	end

	local stageIndex = JobFlow.current(job.flow)
	local stage = KITS[job.kit].stages[stageIndex]
	local layer = job.car.layers[stage.layer]
	local toolConfig = TOOLS[stage.tool]

	-- 3. The argument must be a patch of the layer we are working on right now.
	if typeof(patch) ~= "Instance" or not patch:IsA("BasePart") or patch.Parent ~= layer.folder then
		return
	end
	local hitPatch = patch :: BasePart
	local hitIndex = layer.indexOf[hitPatch]
	if hitIndex == nil then
		return
	end

	-- 4. The player must be alive.
	local character = player.Character
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end

	-- 5. The player must be holding the tool for this step.
	local holdingRightTool = false
	for _, child in character:GetChildren() do
		if child:IsA("Tool") and child:GetAttribute("DetailTool") == stage.tool then
			holdingRightTool = true
			break
		end
	end
	if not holdingRightTool then
		return
	end

	-- 6. The player must be close enough.
	local offset = hitPatch.Position - root.Position
	if offset.Magnitude > toolConfig.range then
		return
	end

	-- 7. The player must be facing the patch (flat on the ground plane).
	local flatOffset = Vector3.new(offset.X, 0, offset.Z)
	local look = root.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatOffset.Magnitude >= 1 and flatLook.Magnitude > 0.001 then
		if flatOffset.Unit:Dot(flatLook.Unit) < FACING_MIN_DOT then
			return
		end
	end

	-- 8. Tool cooldown.
	local now = os.clock()
	if toolConfig.cooldown > 0 then
		local uses = lastToolUse[player]
		if not uses then
			uses = {}
			lastToolUse[player] = uses
		end
		local last = uses[stage.tool]
		if last ~= nil and now - last < toolConfig.cooldown then
			return
		end
		uses[stage.tool] = now
	end

	-- Clean the hit patch and everything near it (for this tool's radius).
	-- Upgraded tools remove more with each hit.
	local amount = toolConfig.amount * Growth.toolPower(player, stage.tool)
	local cleanedSomething = false
	for _, index in layer.neighbours[toolConfig.radius][hitIndex] do
		if DirtGrid.getDirt(layer.grid, index) > 0 then
			DirtGrid.clean(layer.grid, index, amount)
			updatePatchVisual(stage.look, layer, index)
			cleanedSomething = true
		end
	end
	if cleanedSomething then
		contributors[player.UserId] = true
	end

	if DirtGrid.isClean(layer.grid, CLEAN_THRESHOLD) then
		finishStage(job, stageIndex)
	end
	publishState(job)
end

-- Sets up the tools, the hit remote and per-player cleanup. Call once, before anything else.
function JobService.init()
	if started then
		return
	end
	started = true

	toolTemplates = ToolFactory.build()
	ToolHit.OnServerEvent:Connect(onToolHit)

	local function setupPlayer(player: Player)
		if playerConnections[player] then
			return
		end
		local connections: { RBXScriptConnection } = {}
		playerConnections[player] = connections

		-- Every time the character spawns, give the tools again.
		table.insert(
			connections,
			player.CharacterAdded:Connect(function()
				task.spawn(giveTools, player)
			end)
		)
		if player.Character then
			task.spawn(giveTools, player)
		end
	end

	-- Forget everything we stored about a player who left.
	local function cleanupPlayer(player: Player)
		local connections = playerConnections[player]
		if connections then
			for _, connection in connections do
				connection:Disconnect()
			end
		end
		playerConnections[player] = nil
		buckets[player] = nil
		lastToolUse[player] = nil
		contributors[player.UserId] = nil
	end

	Growth.onStyleChanged(restyle)
	-- Their skin is only known once the save has loaded.
	PlayerData.onLoaded(restyle)

	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(cleanupPlayer)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end

	JobState:SetAttribute("Active", false)
	JobState:SetAttribute("Kit", currentKit)
	JobState:SetAttribute("Stage", 1)
	JobState:SetAttribute("StageCount", #KITS[currentKit].stages)
	JobState:SetAttribute("StagePercent", 0)
	JobState:SetAttribute("ClientName", "")
end

-- Registers one client's car. Works out, once, which patches each tool radius reaches.
function JobService.prepare(clientId: string, car: Model, body: { BasePart }, tires: { BasePart })
	local radii: { [string]: { number } } = { Body = {}, Tires = {} }
	for _, kit in KITS do
		for _, stage in kit.stages do
			local toolConfig = TOOLS[stage.tool]
			assert(toolConfig ~= nil, "Config.KITS uses unknown tool " .. stage.tool)
			if not table.find(radii[stage.layer], toolConfig.radius) then
				table.insert(radii[stage.layer], toolConfig.radius)
			end
		end
	end
	local kind = tostring(car:GetAttribute("CarType"))
	cars[clientId] = {
		model = car,
		layers = {
			Body = buildLayer(kind .. "Body", car:FindFirstChild("Dirt") :: Folder, body, radii.Body),
			Tires = buildLayer(kind .. "Tires", car:FindFirstChild("Tires") :: Folder, tires, radii.Tires),
		},
	}
end

-- Dirties a car again (not allowed for the car being worked on).
function JobService.makeDirty(clientId: string)
	local car = cars[clientId]
	if not car or (active and active.clientId == clientId) then
		return
	end
	local stages = KITS[currentKit].stages
	local seen: { [string]: boolean } = {}
	for _, stage in stages do
		if not seen[stage.layer] then
			seen[stage.layer] = true
			local layer = car.layers[stage.layer]
			DirtGrid.reset(layer.grid)
			for index = 1, #layer.patches do
				updatePatchVisual(stage.look, layer, index)
			end
		end
	end
end

-- Hides every patch so the car looks spotless.
function JobService.makeClean(clientId: string)
	local car = cars[clientId]
	if not car then
		return
	end
	for _, layer in car.layers do
		for index, patch in layer.patches do
			DirtGrid.clean(layer.grid, index, 1)
			patch.Transparency = 1
			patch.CanQuery = false
		end
	end
end

function JobService.isActive(): boolean
	return active ~= nil
end

function JobService.activeClient(): string?
	local job = active
	return if job then job.clientId else nil
end

-- Changes everyone's tools. Refused while a job is running.
function JobService.setKit(kit: string): boolean
	if active or not KITS[kit] then
		return false
	end
	currentKit = kit
	JobState:SetAttribute("Kit", kit)
	for _, player in Players:GetPlayers() do
		task.spawn(giveTools, player)
	end
	return true
end

-- Starts a job on a client's car. Returns false if that is not possible right now.
function JobService.start(clientId: string, clientName: string, kit: string): boolean
	local car = cars[clientId]
	if active or not car or not KITS[kit] then
		return false
	end
	if kit ~= currentKit then
		JobService.setKit(kit)
	end
	JobService.makeDirty(clientId)
	table.clear(contributors)
	local job: Active = { clientId = clientId, car = car, flow = JobFlow.new(#KITS[kit].stages), kit = kit }
	active = job
	JobState:SetAttribute("ClientName", clientName)
	local lot = Clients.byId[clientId]
	JobState:SetAttribute("City", if lot then lot.city else nil)
	publishState(job)
	JobState:SetAttribute("Active", true)
	return true
end

-- How clean the active car is, 0 to 100.
function JobService.quality(): number
	local job = active
	if not job then
		return 0
	end
	local stages = KITS[job.kit].stages
	local stageIndex = JobFlow.current(job.flow)
	local percent = 100
	if not JobFlow.isDone(job.flow) then
		percent = math.floor(DirtGrid.cleanPercent(job.car.layers[stages[stageIndex].layer].grid))
	end
	return Pricing.quality(stageIndex, #stages, percent)
end

-- True once every step is finished.
function JobService.isComplete(): boolean
	local job = active
	return job ~= nil and JobFlow.isDone(job.flow)
end

-- The players still in the game who cleaned something in this job.
function JobService.contributors(): { Player }
	local list: { Player } = {}
	for userId in contributors do
		local player = Players:GetPlayerByUserId(userId)
		if player then
			table.insert(list, player)
		end
	end
	return list
end

-- True while a job is running that this player has cleaned on.
function JobService.isContributor(player: Player): boolean
	return active ~= nil and contributors[player.UserId] == true
end

-- Ends the job (the car keeps its look) and returns the contributors.
function JobService.stop(): { Player }
	local list = JobService.contributors()
	active = nil
	table.clear(contributors)
	JobState:SetAttribute("Active", false)
	return list
end

-- The middle of a client's car.
function JobService.carCentre(clientId: string): Vector3?
	local car = cars[clientId]
	local body = car and car.model.PrimaryPart
	return if body then body.Position else nil
end

-- The car model, so sight checks can look straight past it.
function JobService.carModel(clientId: string): Model?
	local car = cars[clientId]
	return if car then car.model else nil
end

return JobService
