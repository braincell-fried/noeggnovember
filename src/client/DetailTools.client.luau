--!strict
-- Client side of the detailing tools (Sponge, Bucket, TireBrush, PressureWasher,
-- FoamCannon). While the player uses a tool, aim a ray from the middle of the screen
-- (where the crosshair is), show effects and sounds, and tell the server which patch is
-- being worked on.
-- The server re-checks everything, so this is only a request.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ToolHit = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ToolHit") :: RemoteEvent

local SEND_INTERVAL: number = 1 / Config.CLIENT_SEND_RATE
local MAX_RAY_DISTANCE = 200
local MISS_DISTANCE = 6 -- where the bucket splash lands when nothing was hit
-- The client waits a little longer than the server's cooldown, so network timing
-- never makes the server throw away a splash the player saw.
local COOLDOWN_MARGIN = 0.1

-- Which tag a tool works on: tools of "Body" steps hit dirt patches, "Tires" steps hit tire patches.
local toolTags: { [string]: string } = {}
for _, kit in Config.KITS do
	for _, stage in kit.stages do
		toolTags[stage.tool] = if stage.layer == "Tires" then Config.TIRE_TAG else Config.DIRT_TAG
	end
end

-- Which sound each tool plays, and whether it loops while held.
local toolSounds: { [string]: { asset: string, looping: boolean } } = {
	Sponge = { asset = Config.SOUNDS.SPONGE_LOOP, looping = true },
	Bucket = { asset = Config.SOUNDS.BUCKET_SPLASH, looping = false },
	TireBrush = { asset = Config.SOUNDS.BRUSH_LOOP, looping = true },
	PressureWasher = { asset = Config.SOUNDS.WASHER_LOOP, looping = true },
	FoamCannon = { asset = Config.SOUNDS.FOAM_LOOP, looping = true },
}

-- Tools that spray a visible stream from the handle to where you aim.
local streamLooks: { [string]: { color: Color3, width0: number, width1: number } } = {
	PressureWasher = { color = Color3.fromRGB(170, 215, 255), width0 = 0.12, width1 = 0.55 },
	FoamCannon = { color = Color3.fromRGB(255, 255, 255), width0 = 0.25, width1 = 1.3 },
}

-- The tool settings this script uses (same shape as Config.TOOLS entries).
type ToolSettings = {
	displayName: string,
	range: number,
	radius: number,
	amount: number,
	cooldown: number,
	hold: boolean,
}

-- Everything we create for one tool (all local, other players never see it).
type ToolTrack = {
	tool: Tool,
	name: string,
	settings: ToolSettings,
	tag: string,
	connections: { RBXScriptConnection },
	attachment: Attachment, -- effect spot in Terrain, moved to where the tool is aimed
	emitter: ParticleEmitter,
	audio: AudioPlayer?,
	wire: Wire?,
	soundPlaying: boolean,
	lastThrow: number, -- bucket only: os.clock() of the last throw
	beam: Beam?, -- washer and foam cannon only
	nozzle: Attachment?, -- where the stream starts, on the tool's handle
}

local tracked: { [Tool]: ToolTrack } = {}
local characterConnections: { RBXScriptConnection } = {}
local backpackConnection: RBXScriptConnection? = nil
local activeTrack: ToolTrack? = nil
local heartbeatConnection: RBXScriptConnection? = nil

-- One shared 2D speaker for every tool sound (sounds are only for this player).
local audioFolder = Instance.new("Folder")
audioFolder.Name = "DetailToolAudio"
audioFolder.Parent = SoundService
local audioOutput = Instance.new("AudioDeviceOutput")
audioOutput.Name = "Output"
audioOutput.Parent = audioFolder

local function disconnectAll(list: { RBXScriptConnection })
	for _, connection in list do
		connection:Disconnect()
	end
	table.clear(list)
end

-- Aiming ------------------------------------------------------------------

-- Ray settings that ignore our own character. Made once and reused every frame;
-- the character to ignore is updated whenever a new character spawns.
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function setRayCharacter(character: Model?)
	local ignore: { Instance } = {}
	if character then
		table.insert(ignore, character)
	end
	rayParams.FilterDescendantsInstances = ignore
end

-- Fires a ray from the middle of the screen (the crosshair). Returns the ray and what it hit.
local function aim(camera: Camera, params: RaycastParams): (Ray, RaycastResult?)
	local size = camera.ViewportSize
	local ray = camera:ViewportPointToRay(size.X / 2, size.Y / 2)
	local direction = ray.Direction.Unit
	local result = Workspace:Raycast(ray.Origin, direction * MAX_RAY_DISTANCE, params)
	return ray, result
end

-- Is this hit one of the patches this tool works on, and close enough?
local function isValidTarget(track: ToolTrack, result: RaycastResult?, root: BasePart): boolean
	if not result then
		return false
	end
	if not CollectionService:HasTag(result.Instance, track.tag) then
		return false
	end
	return (root.Position - result.Position).Magnitude <= track.settings.range
end

local function getRoot(): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- Sounds ------------------------------------------------------------------

local function startLoop(track: ToolTrack)
	local audio = track.audio
	if audio and not track.soundPlaying then
		track.soundPlaying = true
		audio:Play()
	end
end

local function stopLoop(track: ToolTrack)
	local audio = track.audio
	if audio and track.soundPlaying then
		track.soundPlaying = false
		audio:Stop()
	end
end

-- Holding a tool ------------------------------------------------------------

-- The front-most point of the tool (the tip of a lance or bottle), measured from its handle.
local function nozzlePosition(tool: Tool, handle: BasePart): Vector3
	local front = Vector3.new(0, 0, -handle.Size.Z / 2)
	for _, child in tool:GetChildren() do
		if child:IsA("BasePart") and child ~= handle then
			local offset = handle.CFrame:PointToObjectSpace(child.Position)
			local tip = offset.Z - child.Size.Z / 2
			if tip < front.Z then
				front = Vector3.new(offset.X, offset.Y, tip)
			end
		end
	end
	return front
end

-- Turns the stream on. The handle may arrive late, so the nozzle is made on first use.
local function showStream(track: ToolTrack)
	local beam = track.beam
	if not beam then
		return
	end
	if not track.nozzle then
		local handle = track.tool:FindFirstChild("Handle")
		if not handle or not handle:IsA("BasePart") then
			return
		end
		local nozzle = Instance.new("Attachment")
		nozzle.Name = "DetailNozzle"
		nozzle.Position = nozzlePosition(track.tool, handle)
		nozzle.Parent = handle
		track.nozzle = nozzle
		beam.Attachment0 = nozzle
	end
	beam.Enabled = true
end

local function hideStream(track: ToolTrack)
	local beam = track.beam
	if beam then
		beam.Enabled = false
	end
end

local function stopWorking()
	local connection = heartbeatConnection
	if connection then
		connection:Disconnect()
		heartbeatConnection = nil
	end
	local track = activeTrack
	if track then
		stopLoop(track)
		hideStream(track)
		activeTrack = nil
	end
end

-- Every tool except the bucket: keep working while the button is held.
local function startWorking(track: ToolTrack)
	stopWorking()
	activeTrack = track
	local timeSinceSend = SEND_INTERVAL -- lets the first hit go out right away

	heartbeatConnection = RunService.Heartbeat:Connect(function(dt: number)
		local camera = Workspace.CurrentCamera
		local root = getRoot()
		if not camera or not root then
			return
		end

		local _, result = aim(camera, rayParams)
		timeSinceSend += dt

		local valid = result ~= nil and isValidTarget(track, result, root)
		-- A stream is visible on anything in range; other tools only react on their patches.
		local spraying = valid
		if track.beam and result then
			spraying = (root.Position - result.Position).Magnitude <= track.settings.range
		end

		if result and spraying then
			track.attachment.WorldPosition = result.Position
			showStream(track)
			startLoop(track)
			if timeSinceSend >= SEND_INTERVAL then
				timeSinceSend = 0
				track.emitter:Emit(if track.beam then 5 else 3)
				if valid then
					ToolHit:FireServer(result.Instance)
				end
			end
		else
			hideStream(track)
			stopLoop(track)
		end
	end)
end

-- Bucket: one splash per click/tap, limited by the tool's cooldown.
local function throwBucket(track: ToolTrack)
	local now = os.clock()
	if now - track.lastThrow < track.settings.cooldown + COOLDOWN_MARGIN then
		return
	end
	track.lastThrow = now

	local camera = Workspace.CurrentCamera
	local root = getRoot()
	if not camera or not root then
		return
	end

	local ray, result = aim(camera, rayParams)
	if result and isValidTarget(track, result, root) then
		track.attachment.WorldPosition = result.Position
		ToolHit:FireServer(result.Instance)
	else
		-- Nothing valid hit: splash a few studs ahead of the player.
		track.attachment.WorldPosition = root.Position + ray.Direction.Unit * MISS_DISTANCE
	end

	-- Restart the splash sound and burst the water.
	local audio = track.audio
	if audio then
		audio.TimePosition = 0
		audio:Play()
	end
	track.emitter:Emit(30)
end

-- Tool tracking -----------------------------------------------------------

-- Makes the particle emitter for a tool (Enabled false: we only use Emit).
local function makeEmitter(toolName: string, parent: Attachment): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Effect"
	emitter.Enabled = false
	emitter.Rate = 0
	if toolName == "Sponge" then
		-- White bubbles floating up.
		emitter.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
		emitter.Size = NumberSequence.new(0.25, 0.4)
		emitter.Lifetime = NumberRange.new(0.4, 0.8)
		emitter.Speed = NumberRange.new(1, 3)
		emitter.Acceleration = Vector3.new(0, 2, 0)
		emitter.SpreadAngle = Vector2.new(60, 60)
	elseif toolName == "Bucket" then
		-- Blue water burst.
		emitter.Color = ColorSequence.new(Color3.fromRGB(110, 170, 255))
		emitter.LightEmission = 0.3
		emitter.Size = NumberSequence.new(0.35, 0.15)
		emitter.Lifetime = NumberRange.new(0.4, 0.8)
		emitter.Speed = NumberRange.new(6, 12)
		emitter.Acceleration = Vector3.new(0, -25, 0)
		emitter.SpreadAngle = Vector2.new(70, 70)
	elseif toolName == "PressureWasher" then
		-- Fine fast splash where the stream lands.
		emitter.Color = ColorSequence.new(Color3.fromRGB(180, 220, 255))
		emitter.LightEmission = 0.3
		emitter.Size = NumberSequence.new(0.2, 0.1)
		emitter.Lifetime = NumberRange.new(0.25, 0.5)
		emitter.Speed = NumberRange.new(8, 14)
		emitter.Acceleration = Vector3.new(0, -30, 0)
		emitter.SpreadAngle = Vector2.new(80, 80)
	elseif toolName == "FoamCannon" then
		-- Big slow foam puffs.
		emitter.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
		emitter.Size = NumberSequence.new(0.6, 1.1)
		emitter.Transparency = NumberSequence.new(0.1, 1)
		emitter.Lifetime = NumberRange.new(0.5, 0.9)
		emitter.Speed = NumberRange.new(0.5, 2)
		emitter.Acceleration = Vector3.new(0, -3, 0)
		emitter.SpreadAngle = Vector2.new(90, 90)
	else
		-- Dark droplets.
		emitter.Color = ColorSequence.new(Color3.fromRGB(50, 40, 30))
		emitter.Size = NumberSequence.new(0.2, 0.3)
		emitter.Lifetime = NumberRange.new(0.3, 0.6)
		emitter.Speed = NumberRange.new(2, 5)
		emitter.Acceleration = Vector3.new(0, -15, 0)
		emitter.SpreadAngle = Vector2.new(70, 70)
	end
	emitter.Parent = parent
	return emitter
end

-- Removes everything we made for one tool.
local function untrackTool(tool: Tool)
	local track = tracked[tool]
	if not track then
		return
	end
	tracked[tool] = nil
	if activeTrack == track then
		stopWorking()
	end
	disconnectAll(track.connections)
	track.attachment:Destroy() -- also destroys the emitter and stream inside it
	if track.nozzle then
		track.nozzle:Destroy()
	end
	if track.wire then
		track.wire:Destroy()
	end
	if track.audio then
		track.audio:Destroy()
	end
end

-- Sets up effects, sound and input events for one detailing tool.
local function trackTool(tool: Tool)
	if tracked[tool] then
		return
	end
	local toolName = tool:GetAttribute("DetailTool")
	if type(toolName) ~= "string" then
		return
	end
	local settings = Config.TOOLS[toolName]
	local tag = toolTags[toolName]
	if not settings or not tag then
		return
	end

	-- Effect spot lives in Terrain so we can move it freely in the world.
	local attachment = Instance.new("Attachment")
	attachment.Name = "DetailEffect_" .. toolName
	attachment.Parent = Workspace.Terrain
	local emitter = makeEmitter(toolName, attachment)

	-- Sound: AudioPlayer -> Wire -> shared 2D output.
	local audio: AudioPlayer? = nil
	local wire: Wire? = nil
	local soundInfo = toolSounds[toolName]
	if soundInfo then
		local newAudio = Instance.new("AudioPlayer")
		newAudio.Name = "Sound_" .. toolName
		newAudio.Asset = soundInfo.asset
		newAudio.Looping = soundInfo.looping
		newAudio.Volume = 0.6
		newAudio.Parent = audioFolder

		local newWire = Instance.new("Wire")
		newWire.Name = "Wire_" .. toolName
		newWire.SourceInstance = newAudio
		newWire.TargetInstance = audioOutput
		newWire.Parent = audioFolder

		audio = newAudio
		wire = newWire
	end

	local beam: Beam? = nil
	local look = streamLooks[toolName]
	if look then
		local newBeam = Instance.new("Beam")
		newBeam.Name = "Stream"
		newBeam.Color = ColorSequence.new(look.color)
		newBeam.Transparency = NumberSequence.new(0.15, 0.5)
		newBeam.Width0 = look.width0
		newBeam.Width1 = look.width1
		newBeam.FaceCamera = true
		newBeam.LightEmission = 0.3
		newBeam.Enabled = false
		newBeam.Attachment1 = attachment
		newBeam.Parent = attachment
		beam = newBeam
	end

	local connections: { RBXScriptConnection } = {}
	local track: ToolTrack = {
		tool = tool,
		name = toolName,
		settings = settings,
		tag = tag,
		connections = connections,
		attachment = attachment,
		emitter = emitter,
		audio = audio,
		wire = wire,
		soundPlaying = false,
		lastThrow = -math.huge,
		beam = beam,
		nozzle = nil,
	}
	tracked[tool] = track

	if settings.hold then
		-- Press "use": start working. Release or put the tool away: stop.
		table.insert(
			connections,
			tool.Activated:Connect(function()
				startWorking(track)
			end)
		)
		table.insert(
			connections,
			tool.Deactivated:Connect(function()
				if activeTrack == track then
					stopWorking()
				end
			end)
		)
		table.insert(
			connections,
			tool.Unequipped:Connect(function()
				if activeTrack == track then
					stopWorking()
				end
			end)
		)
	else
		-- One splash per click/tap.
		table.insert(
			connections,
			tool.Activated:Connect(function()
				throwBucket(track)
			end)
		)
	end
	-- Tool deleted (for example on respawn): clean up.
	table.insert(
		connections,
		tool.Destroying:Connect(function()
			untrackTool(tool)
		end)
	)
end

-- Looks for detailing tools inside a container (Backpack or character), now and later.
-- Returns the connection so the caller can disconnect it.
local function watchContainer(container: Instance): RBXScriptConnection
	local function check(child: Instance)
		if child:IsA("Tool") and child:GetAttribute("DetailTool") ~= nil then
			task.spawn(trackTool, child :: Tool)
		end
	end
	local connection = container.ChildAdded:Connect(check)
	for _, child in container:GetChildren() do
		check(child)
	end
	return connection
end

-- Watches the player's current Backpack (only one at a time, old watcher is dropped).
local function watchBackpack(backpack: Instance)
	local old = backpackConnection
	if old then
		old:Disconnect()
	end
	backpackConnection = watchContainer(backpack)
end

-- Stops working and removes every tool effect (used when the character goes away).
local function cleanupCharacter()
	stopWorking()
	local toolsToRemove: { Tool } = {}
	for tool in tracked do
		table.insert(toolsToRemove, tool)
	end
	for _, tool in toolsToRemove do
		untrackTool(tool)
	end
	disconnectAll(characterConnections)
end

local function onCharacterAdded(character: Model)
	-- Only drop the old character's watcher here. Tools from the old character were
	-- already cleaned up when it was removed, and the new Backpack's tools must stay tracked.
	stopWorking()
	disconnectAll(characterConnections)
	setRayCharacter(character)
	table.insert(characterConnections, watchContainer(character))
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		watchBackpack(backpack)
	end
end

-- The Backpack is replaced when the character respawns, so watch for new ones.
player.ChildAdded:Connect(function(child: Instance)
	if child:IsA("Backpack") then
		watchBackpack(child)
	end
end)
player.CharacterRemoving:Connect(cleanupCharacter)
player.CharacterAdded:Connect(onCharacterAdded)
if player.Character then
	onCharacterAdded(player.Character)
end
