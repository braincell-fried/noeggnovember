--!strict
-- How the phone map is moved about: a finger or the mouse drags and taps it, the wheel zooms,
-- and on a gamepad the right stick moves, L2 / R2 zoom and X picks what is in the middle.

local ContextActionService = game:GetService("ContextActionService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local PAD_ACTION, STICK_ACTION = "PhoneMapButtons", "PhoneMapStick"
local DRAG = 8 -- moving further than this is a drag, not a tap
local STICK_SPEED = 420 -- pixels a second

export type Controls = {
	view: GuiObject, -- the window the map is seen through
	touch: GuiButton, -- lies over it and takes the finger
	shown: () -> boolean,
	start: () -> (number, number), -- the world spot in the middle now
	scale: () -> number, -- pixels per stud
	lookAt: (x: number, z: number) -> (),
	zoomBy: (steps: number) -> (),
	pick: (x: number, y: number) -> (), -- pixels from the window's corner
}

type Drag = { input: InputObject, sx: number, sy: number, cx: number, cz: number, moved: boolean }

local MapInput = {}

local controls: Controls? = nil
local drag: Drag? = nil
local stick = Vector2.zero
local stickLoop: RBXScriptConnection? = nil

-- Called once, when the map is first built.
function MapInput.connect(c: Controls)
	controls = c
	c.touch.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 then
			local x, z = c.start()
			drag = { input = input, sx = input.Position.X, sy = input.Position.Y, cx = x, cz = z, moved = false }
		end
	end)
	c.touch.InputChanged:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			c.zoomBy(if input.Position.Z > 0 then 1 else -1)
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		local d = drag
		if not d then
			return
		end
		local mouse = d.input.UserInputType == Enum.UserInputType.MouseButton1
		if input ~= d.input and not (mouse and input.UserInputType == Enum.UserInputType.MouseMovement) then
			return
		end
		local dx, dy = input.Position.X - d.sx, input.Position.Y - d.sy
		d.moved = d.moved or math.sqrt(dx * dx + dy * dy) > DRAG
		if d.moved then
			c.lookAt(d.cx - dx / c.scale(), d.cz - dy / c.scale())
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		local d = drag
		if not d or input.UserInputType ~= d.input.UserInputType then
			return
		end
		drag = nil
		if not d.moved and c.shown() then
			local origin = c.view.AbsolutePosition
			c.pick(input.Position.X - origin.X, input.Position.Y - origin.Y)
		end
	end)
end

local function onStick(_name: string, _state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	local value = Vector2.new(input.Position.X, -input.Position.Y)
	stick = if value.Magnitude > 0.2 then value else Vector2.zero
	return Enum.ContextActionResult.Sink
end

local function onPad(_name: string, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	local c = controls
	if c and state == Enum.UserInputState.Begin then
		if input.KeyCode == Enum.KeyCode.ButtonX then
			c.pick(c.view.Size.X.Offset / 2, c.view.Size.Y.Offset / 2)
		else
			c.zoomBy(if input.KeyCode == Enum.KeyCode.ButtonR2 then 1 else -1)
		end
	end
	return Enum.ContextActionResult.Sink
end

-- The gamepad's keys belong to the map only while it is on screen.
function MapInput.listen(on: boolean)
	ContextActionService:UnbindAction(PAD_ACTION)
	ContextActionService:UnbindAction(STICK_ACTION)
	if stickLoop then
		stickLoop:Disconnect()
		stickLoop = nil
	end
	stick, drag = Vector2.zero, nil
	if not on then
		return
	end
	ContextActionService:BindAction(PAD_ACTION, onPad, false, Enum.KeyCode.ButtonX, Enum.KeyCode.ButtonL2, Enum.KeyCode.ButtonR2)
	ContextActionService:BindAction(STICK_ACTION, onStick, false, Enum.KeyCode.Thumbstick2)
	stickLoop = RunService.RenderStepped:Connect(function(dt: number)
		local c = controls
		if c and stick ~= Vector2.zero then
			local x, z = c.start()
			local step = STICK_SPEED * dt / c.scale()
			c.lookAt(x + stick.X * step, z + stick.Y * step)
		end
	end)
end

return MapInput
