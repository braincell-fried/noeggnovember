--!strict
-- Over-the-shoulder camera while a detailing tool is held. It zooms in, offsets the
-- camera to the side, shows a crosshair, locks the mouse to the centre (mouse users)
-- and turns the character to face where the camera looks. Everything is put back
-- the moment the tool is put away or the character goes, and while a dialog or the
-- phone menu is open.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local CAMERA_OFFSET: Vector3 = Config.CAMERA.OFFSET
local CAMERA_ZOOM: number = Config.CAMERA.ZOOM
local BIND_NAME = "DetailShoulderCam"

-- Crosshair ----------------------------------------------------------------------
-- It must sit at the true centre of the viewport (where the aim ray goes), so this one
-- gui ignores the safe-area insets.
local crosshairGui = Instance.new("ScreenGui")
crosshairGui.Name = "Crosshair"
crosshairGui.ResetOnSpawn = false
crosshairGui.ScreenInsets = Enum.ScreenInsets.None
crosshairGui.Enabled = false

local dot = Instance.new("Frame")
dot.Name = "Dot"
dot.Size = UDim2.fromOffset(8, 8)
dot.AnchorPoint = Vector2.new(0.5, 0.5)
dot.Position = UDim2.fromScale(0.5, 0.5)
dot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
dot.BorderSizePixel = 0
dot.Parent = crosshairGui

local dotCorner = Instance.new("UICorner")
dotCorner.CornerRadius = UDim.new(0.5, 0)
dotCorner.Parent = dot

local dotStroke = Instance.new("UIStroke")
dotStroke.Color = Color3.fromRGB(20, 20, 20)
dotStroke.Thickness = 1.5
dotStroke.Parent = dot

crosshairGui.Parent = playerGui

-- State ----------------------------------------------------------------------------

-- What we changed, so we can put it back.
type CameraState = {
	humanoid: Humanoid,
	root: BasePart,
	character: Model,
	oldMinZoom: number,
	oldMaxZoom: number,
	oldAutoRotate: boolean,
	changedAutoRotate: boolean,
	offsetTween: Tween?,
	mouseLocked: boolean, -- true while we are holding the mouse in the centre
	diedConnection: RBXScriptConnection?,
}

local state: CameraState? = nil
local characterConnections: { RBXScriptConnection } = {}

local function disconnectAll(list: { RBXScriptConnection })
	for _, connection in list do
		connection:Disconnect()
	end
	table.clear(list)
end

-- Is the character holding one of our detailing tools?
local function holdsDetailTool(character: Model): boolean
	for _, child in character:GetChildren() do
		if child:IsA("Tool") and child:GetAttribute("DetailTool") ~= nil then
			return true
		end
	end
	return false
end

-- Runs every frame while active: lock the mouse and turn the character to face the camera.
local function onRenderStep()
	local current = state
	local camera = Workspace.CurrentCamera
	if not current or not camera then
		return
	end

	-- The default camera resets the mouse every frame, so we set it again every frame.
	if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		current.mouseLocked = true
	elseif current.mouseLocked then
		-- The player switched to a gamepad or touch: let go of the mouse.
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		current.mouseLocked = false
	end

	local look = camera.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 0.001 then
		return -- looking straight up or down: keep the current facing
	end
	flatLook = flatLook.Unit

	local controllerManager = current.character:FindFirstChildWhichIsA("ControllerManager")
	if controllerManager then
		-- Character Controller Library characters turn through their ControllerManager.
		controllerManager.FacingDirection = flatLook
	elseif current.root.Parent ~= nil then
		-- Plain Humanoid characters: turn the root part ourselves.
		local position = current.root.Position
		current.root.CFrame = CFrame.lookAt(position, position + flatLook)
	end
end

local function deactivate()
	local current = state
	if not current then
		return
	end
	state = nil

	if current.diedConnection then
		current.diedConnection:Disconnect()
	end
	RunService:UnbindFromRenderStep(BIND_NAME)
	crosshairGui.Enabled = false
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default

	-- Put the zoom limits back (max first, so min never ends up above max).
	player.CameraMaxZoomDistance = current.oldMaxZoom
	player.CameraMinZoomDistance = current.oldMinZoom

	if current.changedAutoRotate and current.humanoid.Parent ~= nil then
		current.humanoid.AutoRotate = current.oldAutoRotate
	end

	-- Slide the camera back to the middle (if the humanoid still exists).
	if current.offsetTween then
		current.offsetTween:Cancel()
	end
	if current.humanoid.Parent ~= nil then
		TweenService:Create(current.humanoid, TweenInfo.new(0.2), { CameraOffset = Vector3.zero }):Play()
	end
end

local function activate(character: Model)
	if state then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") then
		return
	end
	if humanoid.Health <= 0 then
		return -- dead characters get the normal camera
	end

	local usesControllerManager = character:FindFirstChildWhichIsA("ControllerManager") ~= nil
	local offsetTween = TweenService:Create(humanoid, TweenInfo.new(0.2), { CameraOffset = CAMERA_OFFSET })

	local newState: CameraState = {
		humanoid = humanoid,
		root = root,
		character = character,
		oldMinZoom = player.CameraMinZoomDistance,
		oldMaxZoom = player.CameraMaxZoomDistance,
		oldAutoRotate = humanoid.AutoRotate,
		changedAutoRotate = not usesControllerManager,
		offsetTween = offsetTween,
		mouseLocked = false,
		diedConnection = nil,
	}
	state = newState

	-- Put everything back the moment the character dies.
	newState.diedConnection = humanoid.Died:Connect(deactivate)

	-- Fix the zoom distance (min and max the same).
	player.CameraMinZoomDistance = math.min(newState.oldMinZoom, CAMERA_ZOOM)
	player.CameraMaxZoomDistance = CAMERA_ZOOM
	player.CameraMinZoomDistance = CAMERA_ZOOM

	if not usesControllerManager then
		humanoid.AutoRotate = false
	end

	offsetTween:Play()
	crosshairGui.Enabled = true
	RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Camera.Value + 1, onRenderStep)
end

-- A dialog or the phone menu needs the mouse and the normal camera.
local function screenBusy(): boolean
	return player:GetAttribute("InDialog") == true or player:GetAttribute("InMenu") == true
end

-- Turn the camera on or off depending on what the character is holding.
local function refresh(character: Model)
	if holdsDetailTool(character) and not screenBusy() then
		activate(character)
	else
		deactivate()
	end
end

local function onCharacterAdded(character: Model)
	deactivate()
	disconnectAll(characterConnections)
	table.insert(
		characterConnections,
		character.ChildAdded:Connect(function()
			refresh(character)
		end)
	)
	table.insert(
		characterConnections,
		character.ChildRemoved:Connect(function()
			refresh(character)
		end)
	)
	refresh(character)
end

player.CharacterRemoving:Connect(function()
	deactivate()
	disconnectAll(characterConnections)
end)
player.CharacterAdded:Connect(onCharacterAdded)
local function refreshCurrent()
	local character = player.Character
	if character then
		refresh(character)
	end
end
player:GetAttributeChangedSignal("InDialog"):Connect(refreshCurrent)
player:GetAttributeChangedSignal("InMenu"):Connect(refreshCurrent)
if player.Character then
	onCharacterAdded(player.Character)
end

-- Never leave the mouse locked if this script's player leaves or the game closes.
player.AncestryChanged:Connect(function()
	if player.Parent == nil then
		deactivate()
	end
end)
