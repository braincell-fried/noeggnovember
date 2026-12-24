--!strict
-- The Map tab: the whole region drawn with plain frames from the same shared data the world
-- is built from, so it never needs the 3D world to be loaded. The drawing is made once and
-- kept; the menu only puts it in the page and takes it out again. Tapping something shows
-- what it is and marks it on the screen (player attribute "MapPin", read by StoryHud).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Goals = require(script.Parent.Goals)
local HudLayout = require(script.Parent.HudLayout)
local MapArt = require(script.Parent.MapArt)
local MapFacts = require(script.Parent.MapFacts)
local MapInput = require(script.Parent.MapInput)
local MapPanel = require(script.Parent.MapPanel)
local UiKit = require(script.Parent.UiKit)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cities = require(Shared:WaitForChild("Cities"))
local Clients = require(Shared:WaitForChild("Clients"))
local EntryRules = require(Shared:WaitForChild("EntryRules"))
local SaveTypes = require(Shared:WaitForChild("SaveTypes"))
local SideQuests = require(Shared:WaitForChild("SideQuests"))

local player = Players.LocalPlayer
local gameState = ReplicatedStorage:WaitForChild("GameState")

local REACH = 24 -- a tap this many pixels from a marker still hits it
local OPEN = Color3.fromRGB(80, 235, 110)
local DARK = Color3.fromRGB(20, 20, 26)
local CLOSED = Color3.fromRGB(150, 150, 162)

type Item = {
	key: string,
	x: number,
	y: number,
	z: number,
	mark: GuiObject,
	pin: boolean, -- may be marked on the screen
	title: () -> string,
	words: () -> string,
}

type Map = {
	root: Frame,
	view: CanvasGroup,
	content: Frame,
	side: Frame,
	title: TextLabel,
	info: TextLabel,
	cross: Frame,
	clear: TextButton,
	items: { Item },
	byKey: { [string]: Item },
	world: MapArt.World,
}

local MenuMap = {}

local map: Map? = nil
local data: SaveTypes.SaveData? = nil
local zooms = { 1, 2, 3 }
local zoom = 2
local centreX, centreZ = 0, 0 -- world spot in the middle of the window
local viewW, viewH = 0, 0
local fresh = true -- the next time it is shown, start at the player
local selected: string? = nil
local nextClient = 0

----------------------------------------------------------------------- the goal

-- Where the current goal is: the intro's marker, a waiting caller, or whoever hands out a finished mission.
local function goalSpot(m: Map): (Vector3?, string)
	local position = gameState:GetAttribute("ObjectivePos")
	if typeof(position) == "Vector3" then
		local text = gameState:GetAttribute("Objective")
		return position, if type(text) == "string" then text else ""
	end
	local caller, untilTime = player:GetAttribute("CallClient"), player:GetAttribute("CallUntil")
	if player:GetAttribute("CallKind") == "visit" and type(caller) == "string" and type(untilTime) == "number" then
		local item = m.byKey["client_" .. caller]
		if item and untilTime > Workspace:GetServerTimeNow() then
			return Vector3.new(item.x, item.y, item.z), item.title() .. " is waiting for you."
		end
	end
	local save = data
	local mission = if save then Goals.active(save, MapFacts.myCity())[1] else nil
	if save and mission and (save.missions.progress[mission.id] or 0) >= mission.goal.count then
		return m.world.giver(mission.city, mission.track), "Done! Go see " .. Goals.giver(mission) .. "."
	end
	return nil, ""
end

----------------------------------------------------------------------- moving about

local function scale(): number
	return zooms[zoom]
end

-- Puts the drawing so that the wanted spot is in the middle, without showing past its edges.
local function place(m: Map)
	local s, world = scale(), m.world
	local w, h = math.floor(world.width * s), math.floor(world.height * s)
	m.content.Size = UDim2.fromOffset(w, h)
	local px = HudLayout.mapPan((centreX - world.minX) * s, viewW, w)
	local pz = HudLayout.mapPan((centreZ - world.minZ) * s, viewH, h)
	m.content.Position = UDim2.fromOffset(px, pz)
	-- Remember what is really in the middle, so dragging back from an edge answers at once.
	centreX = world.minX + (viewW / 2 - px) / s
	centreZ = world.minZ + (viewH / 2 - pz) / s
end

local function setZoom(m: Map, step: number)
	zoom = math.clamp(step, 1, #zooms)
	for _, item in m.items do
		MapArt.fit(item.mark, zoom)
	end
	for _, mark in m.world.extras do
		MapArt.fit(mark, zoom)
	end
	place(m)
end

local function lookAt(m: Map, x: number, z: number)
	centreX, centreZ = x, z
	place(m)
end

local function findMe(m: Map)
	local root = MapFacts.rootOf(player)
	if root then
		lookAt(m, root.Position.X, root.Position.Z)
	else
		local city = m.world.city(MapFacts.myCity())
		lookAt(m, city.x, city.z)
	end
end

----------------------------------------------------------------------- choosing

local function pinned(): Vector3?
	local value = player:GetAttribute("MapPin")
	return if typeof(value) == "Vector3" then value else nil
end

local function describe(m: Map)
	local item = if selected then m.byKey[selected] else nil
	if item and item.mark.Visible then
		m.title.Text = item.title()
		m.info.Text = item.words()
	else
		m.title.Text = "The region"
		local gamepad = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
		m.info.Text = "Green dot: will hire you. Grey: not yet.\n? side quest   M mall\nG fuel   P plot   W car wash\n"
			.. (if gamepad then "Right stick moves, L2 / R2 zoom, X picks the middle." else "Tap anything to mark it.")
	end
end

-- Moves the small ring to the marked spot.
local function showPin(m: Map)
	local position = pinned()
	local ring = m.world.pin
	ring.Visible = position ~= nil
	if position then
		ring.Position = m.world.at(position.X, position.Z)
	end
	m.clear.BackgroundColor3 = if position then UiKit.BLUE else UiKit.GREY
	m.clear.TextColor3 = if position then UiKit.WHITE else UiKit.MUTED
end

local function select(m: Map, item: Item)
	selected = item.key
	if item.pin then
		player:SetAttribute("MapPin", Vector3.new(item.x, item.y, item.z))
	end
	describe(m)
	showPin(m)
end

-- The thing nearest to a spot in the window, or else the city under it.
local function pick(m: Map, sx: number, sy: number)
	local s, world = scale(), m.world
	local x, z = centreX + (sx - viewW / 2) / s, centreZ + (sy - viewH / 2) / s
	local best: Item? = nil
	local bestFar = REACH
	local named: Item? = nil -- the city name under the finger
	for _, item in m.items do
		if string.sub(item.key, 1, 5) == "city_" then
			if math.abs(item.mark.Position.X.Scale * world.width + world.minX - x) * s <= 52
				and math.abs(item.mark.Position.Y.Scale * world.height + world.minZ - z) * s <= 11
			then
				named = item
			end
		elseif item.mark.Visible then
			local far = math.sqrt((item.x - x) ^ 2 + (item.z - z) ^ 2) * s
			if far < bestFar then
				best, bestFar = item, far
			end
		end
	end
	-- A finger on a city's name means the city, unless a mark is right under it too.
	if named and (not best or bestFar > 10) then
		best = named
	end
	if not best then
		local city = world.cityAt(x, z)
		best = if city then m.byKey["city_" .. city] else nil
	end
	if best then
		select(m, best)
	else
		selected = nil
		describe(m)
	end
end

-- Goes through the clients who would hire you, nearest first.
local function showNext(m: Map)
	local root = MapFacts.rootOf(player)
	local from = if root then root.Position else Vector3.zero
	local open: { Item } = {}
	for _, lot in Clients.lots do
		local item = m.byKey["client_" .. lot.id]
		if item and MapFacts.willHire(data, lot) then
			table.insert(open, item)
		end
	end
	table.sort(open, function(a: Item, b: Item)
		return (a.x - from.X) ^ 2 + (a.z - from.Z) ^ 2 < (b.x - from.X) ^ 2 + (b.z - from.Z) ^ 2
	end)
	if #open == 0 then
		return
	end
	nextClient = nextClient % #open + 1
	local item = open[nextClient]
	if zoom == 1 then
		setZoom(m, 2)
	end
	lookAt(m, item.x, item.z)
	select(m, item)
end

----------------------------------------------------------------------- showing what changes

-- You, your teammates, the goal and the marked spot. Once a second while on screen.
local function live(m: Map)
	local world = m.world
	local root = MapFacts.rootOf(player)
	world.you.Visible = root ~= nil
	if root then
		world.you.Position = world.at(root.Position.X, root.Position.Z)
		local look = root.CFrame.LookVector
		world.arrow.Rotation = math.deg(math.atan2(look.X, -look.Z))
		local item = m.byKey.you
		item.x, item.z = root.Position.X, root.Position.Z
	end
	m.byKey.you.mark.Visible = root ~= nil

	local used = 0
	for _, other in Players:GetPlayers() do
		-- With streaming, a far teammate's character may simply not be on this device.
		local theirs = if other ~= player then MapFacts.rootOf(other) else nil
		if theirs and used < #world.mates then
			used += 1
			local item = m.byKey["mate_" .. used]
			item.x, item.z = theirs.Position.X, theirs.Position.Z
			item.title = function()
				return other.DisplayName
			end
			local mark = world.mates[used]
			mark.Text = string.upper(string.sub(other.DisplayName, 1, 1))
			mark.Position = world.at(item.x, item.z)
			mark.Visible = true
		end
	end
	for index = used + 1, #world.mates do
		world.mates[index].Visible = false
	end

	local position, text = goalSpot(m)
	local goal = m.byKey.goal
	goal.mark.Visible = position ~= nil
	if position then
		goal.x, goal.y, goal.z = position.X, position.Y, position.Z
		goal.mark.Position = world.at(goal.x, goal.z)
		goal.words = function()
			return text
		end
	end
	showPin(m)
end

local function refresh(m: Map)
	local craft, street = MapFacts.levels(data)
	for _, lot in Clients.lots do
		local item = m.byKey["client_" .. lot.id]
		if item then
			local open = MapFacts.willHire(data, lot)
			item.mark.BackgroundColor3 = if open then OPEN else CLOSED
			item.mark.ZIndex = if open then MapArt.Z.open else MapArt.Z.closed
		end
	end
	for _, quest in SideQuests.list do
		local item = m.byKey["quest_" .. quest.id]
		item.mark.BackgroundColor3 = if math.max(craft, street) >= quest.level then UiKit.GOLD else CLOSED
	end
	live(m)
	describe(m)
end

----------------------------------------------------------------------- building, once

local function build(): Map
	local panel = MapPanel.build()
	local root, content, side, title, info = panel.root, panel.content, panel.side, panel.title, panel.info
	local world = MapArt.draw(content)
	local m: Map
	m = {
		root = root,
		view = panel.view,
		content = content,
		side = side,
		title = title,
		info = info,
		cross = panel.cross,
		clear = panel.clear,
		items = {},
		byKey = {},
		world = world,
	}

	local function add(key: string, mark: GuiObject, x: number, y: number, z: number, pin: boolean, name: () -> string, words: () -> string)
		local item: Item = { key = key, x = x, y = y, z = z, mark = mark, pin = pin, title = name, words = words }
		table.insert(m.items, item)
		m.byKey[key] = item
	end
	local function says(text: string): () -> string
		return function()
			return text
		end
	end

	for _, place_ in world.places do
		add(place_.key, place_.mark, place_.x, place_.y, place_.z, true, says(place_.name), says(place_.words))
	end
	for _, lot in Clients.lots do
		if lot.kind == "client" then
			local spot = world.lot(lot.id)
			local mark = MapArt.dot(content, "client_" .. lot.id, world.at(spot.X, spot.Z), 14, OPEN, MapArt.Z.open)
			add("client_" .. lot.id, mark, spot.X, spot.Y, spot.Z, true, says(lot.name), function()
				local open, why = MapFacts.willHire(data, lot)
				local fair = lot.fair
				local price = if fair then "\nJobs worth about " .. Goals.money(fair) else ""
				return Goals.cityName(lot.city) .. (if open then "\nOpen to you." .. price else ". Not yet.\n" .. why)
			end)
		end
	end
	for _, quest in SideQuests.list do
		local spot = world.quest(quest.id)
		local mark = MapArt.sign(content, "quest_" .. quest.id, world.at(spot.X, spot.Z), "?", CLOSED, DARK, MapArt.Z.quest)
		local function unlocked(): boolean
			local craft, street = MapFacts.levels(data)
			return math.max(craft, street) >= quest.level
		end
		add("quest_" .. quest.id, mark, spot.X, spot.Y, spot.Z, true, function()
			return if unlocked() then quest.title else "Side quest"
		end, function()
			return if unlocked() then quest.teaser .. "\nComing soon." else string.format("Come back at level %d.", quest.level)
		end)
	end
	for _, city in Cities.list do
		local spot = world.spawn(city.id)
		local need = (EntryRules.LEVEL :: { [string]: number })[city.id]
		add("city_" .. city.id, content:FindFirstChild("Name_" .. city.id) :: GuiObject, spot.X, spot.Y, spot.Z, true, says(city.name), function()
			local craft, street = MapFacts.levels(data)
			return if EntryRules.mayWork(city.id, craft, street)
				then "Open to you."
				else string.format("Clients here want Craft or Street level %d.", need)
		end)
	end
	add("goal", world.goal, 0, 0, 0, true, says("Your goal"), says(""))
	add("you", world.you, 0, 0, 0, false, says("You"), says("The arrow shows which way you face."))
	for index, mark in world.mates do
		add("mate_" .. index, mark, 0, 0, 0, false, says("Teammate"), says("Your teammate."))
	end

	panel.wire({
		out = function()
			setZoom(m, zoom - 1)
		end,
		into = function()
			setZoom(m, zoom + 1)
		end,
		me = function()
			if zoom == 1 then
				setZoom(m, 2)
			end
			findMe(m)
		end,
		next = function()
			showNext(m)
		end,
		clear = function()
			player:SetAttribute("MapPin", nil)
			selected = nil
			describe(m)
			showPin(m)
		end,
	})
	MapInput.connect({
		view = panel.view,
		touch = panel.touch,
		shown = function()
			return root.Parent ~= nil
		end,
		start = function()
			return centreX, centreZ
		end,
		scale = scale,
		lookAt = function(x: number, z: number)
			lookAt(m, x, z)
		end,
		zoomBy = function(steps: number)
			setZoom(m, zoom + steps)
		end,
		pick = function(x: number, y: number)
			pick(m, x, y)
		end,
	})
	return m
end

----------------------------------------------------------------------- the tab

function MenuMap.render(context: UiKit.Context)
	local m = map or build()
	map = m
	data = context.data
	local gui = context.page:FindFirstAncestorOfClass("ScreenGui")
	local size = if gui then gui.AbsoluteSize else Vector2.new(812, 375)
	local pageW, pageH = HudLayout.menuPage(HudLayout.compute(size.X, size.Y, 0, false).menu)
	local layout = HudLayout.map(pageW, pageH)
	viewW, viewH = layout.view.w, layout.view.h
	zooms = HudLayout.mapZooms(viewW, viewH, m.world.width, m.world.height)

	context.page.ScrollingEnabled = false -- dragging moves the map, not the page
	m.root.Size = UDim2.fromOffset(pageW, pageH)
	m.view.Size = UDim2.fromOffset(viewW, viewH)
	m.side.Position = UDim2.fromOffset(layout.side.x, layout.side.y)
	m.side.Size = UDim2.fromOffset(layout.side.w, layout.side.h)
	m.cross.Visible = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
	m.root.LayoutOrder = context.nextOrder()
	m.root.Parent = context.page
	MapInput.listen(true)

	local starting = fresh
	fresh = false
	if starting then
		zoom, selected, nextClient = 2, nil, 0
	end
	refresh(m)
	setZoom(m, zoom)
	if starting then
		findMe(m)
	end
	context.onTick(function()
		live(m)
	end)
end

-- Takes the drawing out of the page, so that a redraw does not destroy it.
function MenuMap.detach()
	local m = map
	if m and m.root.Parent then
		m.root.Parent = nil
		MapInput.listen(false)
	end
end

-- The phone was put away: next time the map starts at the player again.
function MenuMap.close()
	MenuMap.detach()
	fresh = true
end

return MenuMap
