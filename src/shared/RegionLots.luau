--!strict
-- Where everything with a purpose stands: the 26 lots, garage yards, vans, mission givers,
-- spawns, roadside places and side quest spots. Numbers only (no engine calls).
--
-- A pose is {x, y, z, yaw}; its local -Z looks at the road, local +X runs along the road.
--   lot, yard   16 studs from the road's middle, the plot runs back along local +Z
--   roadside    front edge of its plot, 6 studs outside the carriageway, runs back along +Z
--   van         middle of the parked van (long side along X); passengers arrive at local z -7
--   giver, spawn, quest: the spot itself, on the verge beside the pavement
-- The spots are found by tools/region and stored in LotsData; the ground under them is already
-- levelled (GroundData).

local Unpack = require("./Unpack")
local Shapes = require("./PlanShapes")

type Strings = { [string]: string }
local Data: {
	size: Strings, lots: Strings, vans: Strings, spawns: Strings, quests: Strings,
	yards: { string },
	givers: { [string]: Strings },
	areas: { { name: string, rect: string, home: boolean } },
	roadside: { { id: string, kind: string, name: string, pose: string } },
} = require("./LotsData") :: any

export type Pose = { x: number, y: number, z: number, yaw: number }
export type Area = { name: string, owner: string, rect: Shapes.Rect, y: number, home: boolean }
export type Place = { id: string, kind: "gas" | "plot" | "wash", name: string, pose: Pose }

-- A rectangle in pose-local numbers.
type Box = { x0: number, x1: number, z0: number, z1: number }

local RegionLots = {}

-- "x y z yaw" as a pose.
local function poseOf(text: string): Pose
	local n = Unpack.numbers(text)
	local p: Pose = { x = n[1], y = n[2], z = n[3], yaw = n[4] }
	table.freeze(p :: any)
	return p
end

local function poses(stored: { [string]: string }): { [string]: Pose }
	local out: { [string]: Pose } = {}
	for id, text in stored do
		out[id] = poseOf(text)
	end
	return out
end

local areas: { Area } = {}
RegionLots.areas = areas -- every reserved rectangle (read only)
local index = Shapes.newIndex()
for _, a in Data.areas do
	local n = Unpack.numbers(a.rect)
	local rect: Shapes.Rect = { x = n[1], z = n[2], ux = n[3], uz = n[4], hw = n[5], hd = n[6] }
	table.insert(areas, { name = a.name, owner = a.name, rect = rect, y = n[7], home = a.home })
	Shapes.add(index, rect)
end

-- House width and depth per lot: the same numbers as houseSize in Clients.
local SIZE: { [string]: { number } } = {}
for id, text in Data.size do
	SIZE[id] = Unpack.numbers(text)
end
RegionLots.SIZE = SIZE

local lots = poses(Data.lots)
local vans = poses(Data.vans)
local spawns = poses(Data.spawns)
local yards: { Pose } = {}
for i, text in Data.yards do
	yards[i] = poseOf(text)
end
local givers: { [string]: { [string]: Pose } } = {}
for city, pair in Data.givers do
	givers[city] = poses(pair)
end

local roadside: { Place } = {}
RegionLots.roadside = roadside
for _, p in Data.roadside do
	table.insert(roadside, { id = p.id, kind = p.kind :: any, name = p.name, pose = poseOf(p.pose) })
end

local quests = poses(Data.quests)
RegionLots.quests = quests

----------------------------------------------------------------------- questions

function RegionLots.lot(id: string): Pose
	return lots[id]
end

function RegionLots.yard(i: number): Pose
	return yards[i]
end

function RegionLots.van(city: string): Pose
	return vans[city]
end

function RegionLots.giver(city: string, track: "honest" | "shady"): Pose?
	local pair = givers[city]
	return if pair then pair[track] else nil
end

function RegionLots.spawn(city: string): Pose
	return spawns[city]
end

-- True if a building of this radius may stand here: off roads and water and every reserved area.
function RegionLots.keepClear(x: number, z: number, radius: number): boolean
	local r: Shapes.Rect = { x = x, z = z, ux = 1, uz = 0, hw = radius, hd = radius }
	return Shapes.offRoad(r, 1) and Shapes.dry(r, 4) and not Shapes.hits(index, r)
end

return RegionLots
