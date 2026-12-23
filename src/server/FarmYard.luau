--!strict
-- The garage yards at the west end of Rustwood: one per player, with the garage sign and
-- the plant beds. It only shows what is in the saved data; Growth does the buying and picking.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Cities = require(ReplicatedStorage.Shared.Cities)
local Farm = require(ReplicatedStorage.Shared.Farm)
local Skins = require(ReplicatedStorage.Shared.Skins)
local DialogService = require(script.Parent.DialogService)
local Growth = require(script.Parent.Growth)
local PlayerData = require(script.Parent.PlayerData)
local PlayerUtil = require(script.Parent.PlayerUtil)

local YARD_X = { -190, -230, -270, -310 } -- local to Rustwood, north side of the street
local BED_X = { -10.5, -3.5, 3.5, 10.5 }
local BED_Z = { 23, 33 }
local REFRESH_SECONDS = 5
local PROMPT_DISTANCE = 6

local PLANT_COLOURS: { [string]: Color3 } = {
	sprout = Color3.fromRGB(110, 190, 80),
	honey = Color3.fromRGB(240, 190, 50),
	candle = Color3.fromRGB(240, 120, 60),
	golden = Color3.fromRGB(255, 215, 80),
}

type Bed = {
	soil: Part,
	stem: Part,
	head: Part,
	prompt: ProximityPrompt,
}

type Yard = {
	x: number,
	folder: Folder,
	title: TextLabel,
	slogan: TextLabel,
	board: Part,
	beds: { Bed },
	owner: Player?,
}

local FarmYard = {}

local yards: { Yard } = {}
local origin = Vector3.zero
local started = false

local function block(parent: Instance, name: string, size: Vector3, position: Vector3, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = CFrame.new(position)
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanTouch = false
	part.Parent = parent
	return part
end

local function label(parent: Instance, height: number, top: number): TextLabel
	local text = Instance.new("TextLabel")
	text.Size = UDim2.new(1, 0, height, 0)
	text.Position = UDim2.new(0, 0, top, 0)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBold
	text.TextScaled = true
	text.TextColor3 = Color3.new(1, 1, 1)
	text.Parent = parent
	return text
end

-- A small open garage with a sign over the door, facing the street.
local function buildYard(index: number, parent: Instance): Yard
	local x = YARD_X[index]
	local folder = Instance.new("Folder")
	folder.Name = "Yard" .. index
	folder.Parent = parent
	local function at(dx: number, y: number, z: number): Vector3
		return origin + Vector3.new(x + dx, y, z)
	end
	local wall = Color3.fromRGB(170, 160, 150)
	block(folder, "Floor", Vector3.new(32, 0.1, 34), at(0, 0.05, 33), Color3.fromRGB(125, 120, 105))
	block(folder, "Back", Vector3.new(24, 10, 1), at(0, 5, 49.5), wall)
	block(folder, "Left", Vector3.new(1, 10, 9), at(-11.5, 5, 44.5), wall)
	block(folder, "Right", Vector3.new(1, 10, 9), at(11.5, 5, 44.5), wall)
	block(folder, "Roof", Vector3.new(26, 0.6, 11), at(0, 10.3, 44.5), Color3.fromRGB(110, 80, 70))
	local board = block(folder, "Sign", Vector3.new(20, 3.6, 0.4), at(0, 12.4, 39.4), Color3.fromRGB(60, 60, 70))

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = board
	local title = label(gui, 0.6, 0.02)
	local slogan = label(gui, 0.34, 0.63)
	title.Text = "Garage for rent"
	slogan.Text = ""

	return { x = x, folder = folder, title = title, slogan = slogan, board = board, beds = {}, owner = nil }
end

local function paintSign(yard: Yard)
	local owner = yard.owner
	local data = owner and PlayerData.get(owner)
	if not owner or not data then
		yard.board.Color = Color3.fromRGB(60, 60, 70)
		yard.title.TextColor3 = Color3.new(1, 1, 1)
		yard.title.Text = "Garage for rent"
		yard.slogan.Text = ""
		return
	end
	local sign = Skins.byId[data.skins.sign]
	local slogan = Skins.byId[data.skins.slogan]
	local background = if sign then sign.color else Color3.fromRGB(40, 70, 110)
	local ink = if sign and sign.accent then sign.accent else Color3.new(1, 1, 1)
	local icon = if sign and sign.text then sign.text .. " " else ""
	yard.board.Color = background
	yard.title.TextColor3 = ink
	yard.slogan.TextColor3 = ink
	yard.title.Text = icon .. owner.DisplayName .. "'s Garage"
	yard.slogan.Text = if slogan and slogan.text then slogan.text else ""
end

-- Makes one bed match its plot.
local function paintBed(bed: Bed, seedId: string, planted: number)
	local seed = Farm.seed(seedId)
	local grown = if seed then Farm.growth(seedId, planted, os.time()) else 0
	local ready = seed ~= nil and Farm.isReady(seedId, planted, os.time())

	local height = 0.4 + grown * 2.4
	local ball = 0.3 + grown * 1.5
	local base = bed.soil.Position + Vector3.new(0, 0.3, 0)
	bed.stem.Size = Vector3.new(0.4, height, 0.4)
	bed.stem.CFrame = CFrame.new(base + Vector3.new(0, height / 2, 0))
	bed.head.Size = Vector3.new(ball, ball, ball)
	bed.head.CFrame = CFrame.new(base + Vector3.new(0, height + ball / 2, 0))
	bed.head.Color = PLANT_COLOURS[seedId] or PLANT_COLOURS.sprout
	bed.head.Material = if ready then Enum.Material.Neon else Enum.Material.SmoothPlastic
	bed.stem.Transparency = if seed then 0 else 1
	bed.head.Transparency = if seed then 0 else 1

	bed.prompt.ActionText = if seed then "Harvest" else "Plant"
	bed.prompt.ObjectText = if seed then seed.name else "Plant bed"
	bed.prompt.Enabled = not seed or ready
end

local function choose(yard: Yard, player: Player, plot: number, page: number)
	local level = Growth.levelOf(player, "craft")
	local unlocked: { Farm.Seed } = {}
	for _, seed in Farm.SEEDS do
		if level >= seed.craftLevel then
			table.insert(unlocked, seed)
		end
	end
	-- A dialog has room for three buttons, so a long list is shown two seeds at a time.
	local paged = #unlocked > 3
	local first = 1
	local count = #unlocked
	if paged then
		local pages = math.ceil(#unlocked / 2)
		first = ((page - 1) % pages) * 2 + 1
		count = math.min(2, #unlocked - first + 1)
	end
	local options: { string } = {}
	for i = first, first + count - 1 do
		local seed = unlocked[i]
		table.insert(options, string.format("%s $%d (%d min)", seed.name, seed.cost, seed.minutes))
	end
	if paged then
		table.insert(options, "More seeds...")
	end
	DialogService.ask(player, { speaker = "Plant bed", text = "What shall we grow?", options = options }, function(choice)
		if yard.owner ~= player or not yard.beds[plot] then
			return
		end
		if paged and choice == count + 1 then
			choose(yard, player, plot, page + 1)
		elseif choice >= 1 and choice <= count then
			Growth.plantSeed(player, plot, unlocked[first + choice - 1].id)
		end
	end)
end

local function onBed(yard: Yard, player: Player, plot: number)
	local data = PlayerData.get(player)
	if yard.owner ~= player then
		DialogService.notify(player, "That is someone else's garage.", "info")
		return
	end
	if not data then
		return
	end
	if data.farm.plots[plot] == "" then
		choose(yard, player, plot, 1)
	else
		Growth.harvest(player, plot)
	end
end

local function addBed(yard: Yard, plot: number, owner: Player)
	local column = (plot - 1) % #BED_X + 1
	local row = (plot - 1) // #BED_X + 1
	local position = origin + Vector3.new(yard.x + BED_X[column], 0.4, BED_Z[row])
	local soil = block(yard.folder, "Bed" .. plot, Vector3.new(5, 0.6, 5), position, Color3.fromRGB(105, 70, 45))
	local stem = block(soil, "Stem", Vector3.one, position, Color3.fromRGB(70, 130, 60))
	local head = block(soil, "Head", Vector3.one, position, PLANT_COLOURS.sprout)
	head.Shape = Enum.PartType.Ball
	for _, part in { stem, head } do
		part.CanCollide = false
		part.CanQuery = false
	end
	local prompt = PlayerUtil.makePrompt(soil, "Plant", "Plant bed", 0)
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt:SetAttribute("OwnerId", owner.UserId) -- lets the client hide other people's prompts
	PlayerUtil.onPrompt(prompt, function(player)
		onBed(yard, player, plot)
	end)
	yard.beds[plot] = { soil = soil, stem = stem, head = head, prompt = prompt }
end

local function refresh(yard: Yard)
	local owner = yard.owner
	local data = owner and PlayerData.get(owner)
	if not owner or not data then
		return
	end
	for plot, seedId in data.farm.plots do
		if not yard.beds[plot] then
			addBed(yard, plot, owner)
		end
		paintBed(yard.beds[plot], seedId, data.farm.planted[plot])
	end
end

local function yardOf(player: Player): Yard?
	for _, yard in yards do
		if yard.owner == player then
			return yard
		end
	end
	return nil
end

local function assign(player: Player)
	if player.Parent ~= Players or yardOf(player) then
		return
	end
	for _, yard in yards do
		if not yard.owner then
			yard.owner = player
			paintSign(yard)
			refresh(yard)
			return
		end
	end
end

local function free(player: Player)
	local yard = yardOf(player)
	if not yard then
		return
	end
	yard.owner = nil
	for _, bed in yard.beds do
		bed.soil:Destroy()
	end
	table.clear(yard.beds)
	paintSign(yard)
end

function FarmYard.start()
	if started then
		return
	end
	started = true
	local rustwood = Cities.byId.rustwood
	origin = if rustwood then rustwood.origin else Vector3.zero

	local parent = Instance.new("Folder")
	parent.Name = "Yards"
	parent.Parent = Workspace
	for index = 1, #YARD_X do
		yards[index] = buildYard(index, parent)
	end

	Players.PlayerRemoving:Connect(function(player)
		free(player)
		-- Someone who had no free yard gets this one.
		for _, other in Players:GetPlayers() do
			if other ~= player and PlayerData.get(other) and not yardOf(other) then
				assign(other)
				break
			end
		end
	end)
	PlayerData.onLoaded(assign)
	Growth.onFarmChanged(function(player)
		local yard = yardOf(player)
		if yard then
			refresh(yard)
		end
	end)
	Growth.onStyleChanged(function(player)
		local yard = yardOf(player)
		if yard then
			paintSign(yard)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(REFRESH_SECONDS)
			for _, yard in yards do
				refresh(yard)
			end
		end
	end)
end

return FarmYard
