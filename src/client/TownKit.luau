--!strict
-- What the parts of TownLife share: the camera, what is in the way, and how parts are made
-- and moved. Client only (used by TownCars, TownPeople, TownAnimals and TownLife).

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Kit = {}

local TOUCH = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	or (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
Kit.TOUCH = TOUCH
Kit.CARS = if TOUCH then 3 else 5
Kit.PEOPLE = if TOUCH then 3 else 7
Kit.BIRDS = if TOUCH then 3 else 6
Kit.UNSEEN = 40 -- nothing appears or fades closer than this to the camera
Kit.GONE = 230 -- a car this far off is put away, so that the few there are stay close

-- Set by TownLife every frame or check.
Kit.eye = Vector3.zero -- the camera
Kit.place = "country" -- the city the camera is in, or the country between them
Kit.busy = 0 -- how busy it is here, 0 to 1
Kit.dark = false

Kit.random = Random.new(7)

local folder = Instance.new("Folder")
folder.Name = "TownLife"
Kit.folder = folder

-- Parts to move this frame, all at once.
Kit.moved = {} :: { BasePart }
Kit.places = {} :: { CFrame }
function Kit.move(part: BasePart, cframe: CFrame)
	table.insert(Kit.moved, part)
	table.insert(Kit.places, cframe)
end

-- Makes sure a part can never be bumped into, hit by a ray or touched.
function Kit.harmless(part: BasePart)
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = not TOUCH and part.CastShadow
end

function Kit.newPart(parent: Instance, name: string, size: Vector3, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CastShadow = false
	Kit.harmless(part)
	part.Parent = parent
	return part
end

function Kit.fromEye(x: number, z: number): number
	return math.sqrt((x - Kit.eye.X) ^ 2 + (z - Kit.eye.Z) ^ 2)
end

-- Things cars and walkers must not run into: players, people about and the vans.
export type Obstacle = { x: number, z: number, r: number, player: boolean, jumped: boolean }
local obstacles: { Obstacle } = {}
Kit.obstacles = obstacles
Kit.persons = {} :: { Instance }
Kit.vans = {} :: { BasePart }
local lastAt: { [Player]: Vector3 } = {}

function Kit.obstacle(x: number, z: number, r: number, player: boolean?, jumped: boolean?)
	table.insert(obstacles, { x = x, z = z, r = r, player = player == true, jumped = jumped == true })
end

function Kit.gather()
	table.clear(obstacles)
	for _, other in Players:GetPlayers() do
		local character = other.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local at = root.Position
			local before = lastAt[other]
			lastAt[other] = at
			-- someone who has just appeared or been moved across the map
			local jumped = before == nil or (at - before).Magnitude > 10
			Kit.obstacle(at.X, at.Z, 1, true, jumped)
		else
			lastAt[other] = nil
		end
	end
	for _, model in Kit.persons do
		local root = model:IsA("Model") and model.PrimaryPart
		if root and Kit.fromEye(root.Position.X, root.Position.Z) < Kit.GONE then
			Kit.obstacle(root.Position.X, root.Position.Z, 1)
		end
	end
	for _, body in Kit.vans do
		if body.Parent and Kit.fromEye(body.Position.X, body.Position.Z) < Kit.GONE then
			-- the cargo box and the cab that sticks out past its +x end, as a row of circles
			local at, along = body.Position, body.CFrame.RightVector
			local half, wide = body.Size.X / 2, body.Size.Z / 2
			local x = -half + 1
			while x <= half + 3.5 do
				Kit.obstacle(at.X + along.X * x, at.Z + along.Z * x, wide)
				x += 2.5
			end
		end
	end
end

function Kit.forget(player: Player)
	lastAt[player] = nil
end

function Kit.forgetAll()
	table.clear(lastAt)
end

function Kit.playerWithin(x: number, z: number, range: number): Obstacle?
	for _, thing in obstacles do
		if thing.player and (thing.x - x) ^ 2 + (thing.z - z) ^ 2 < range * range then
			return thing
		end
	end
	return nil
end

return Kit
