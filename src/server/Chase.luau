--!strict
-- How an angry owner runs after somebody without going through houses: straight at them while
-- nothing solid is in between, otherwise in their footsteps. Whoever leaves no such way has got away.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Npc = require(script.Parent.Npc)

local APART = 3 -- studs between two footsteps
local MOST = 40 -- footsteps remembered

local Chase = {}

export type Trail = { Vector3 }

-- Remembers where they are now.
function Chase.note(trail: Trail, at: Vector3)
	local last = trail[#trail]
	if last == nil or (at - last).Magnitude >= APART then
		table.insert(trail, at)
		if #trail > MOST then
			table.remove(trail, 1)
		end
	end
end

-- Is there nothing solid between these two points? People do not count.
local function clear(from: Vector3, to: Vector3): boolean
	local ignore: { Instance } = CollectionService:GetTagged("Person")
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	return Workspace:Raycast(from, to - from, params) == nil
end

-- Sends the owner on towards `at`. False: they have lost them.
function Chase.step(npc: Npc.Npc, trail: Trail, at: Vector3, speed: number): boolean
	local from = npc.root.Position
	if clear(from, at) then
		table.clear(trail)
		npc:walk({ at }, speed)
		return true
	end
	-- the newest footstep in sight, and on from there
	for index = #trail, 1, -1 do
		if clear(from, trail[index]) then
			local way = table.move(trail, index, #trail, 1, {})
			npc:walk(way, speed)
			return true
		end
	end
	return false
end

return Chase
