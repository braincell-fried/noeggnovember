--!strict
-- Everything that fills the region: landmarks, towers, filler houses, flats, trees and lamps,
-- as data only. Numbers only (no engine calls). Deterministic: the same plan every time.
--
--   Building: (x, y, z) is the middle of its footprint on the ground; w runs along local X,
--   d along local Z, h is its height; its front (local -Z) faces a street.
--   Landmark pose: the middle of its w x d footprint, front to local -Z. The pier and the
--   marina start on the shore and reach into the sea towards local +Z.
-- The plan is worked out by tools/region and stored in CityData; the ground under buildings and
-- landmarks is already levelled (GroundData). Trees and lamps are read when first asked for.

local Unpack = require("./Unpack")
local Lots = require("./RegionLots")

local Data: {
	downtown: { x: number, z: number },
	buildings: string, towers: string, landmarks: string, trees: string, lamps: string,
} = require("./CityData") :: any

export type Building = {
	style: string, -- "rust" | "maple" | "neon" | "gold" | "flats" | "tower_neon" | "tower_gold"
	x: number, y: number, z: number, yaw: number,
	w: number, d: number, h: number,
	city: string,
	seed: number,
}
export type Tree = {
	x: number, y: number, z: number,
	scale: number,
	style: string, -- "round" | "blossom" | "pine" | "dry" | "palm" | "topiary"
	seed: number,
}
export type Landmark = { id: string, kind: string, pose: Lots.Pose, w: number, d: number }

type Plan = {
	buildings: { Building },
	towers: { Building },
	trees: { Tree },
	lamps: { Lots.Pose },
	landmarks: { Landmark },
	downtown: { x: number, z: number },
}

local function num(word: string): number
	return tonumber(word) :: number
end

local function poseOf(x: number, y: number, z: number, yaw: number): Lots.Pose
	local p: Lots.Pose = { x = x, y = y, z = z, yaw = yaw }
	table.freeze(p :: any)
	return p
end

-- "style city x y z yaw w d h seed" per line.
local function buildingList(text: string): { Building }
	local out: { Building } = {}
	for _, r in Unpack.rows(text) do
		table.insert(out, {
			style = r[1], city = r[2],
			x = num(r[3]), y = num(r[4]), z = num(r[5]), yaw = num(r[6]),
			w = num(r[7]), d = num(r[8]), h = num(r[9]), seed = num(r[10]),
		})
	end
	return out
end

local landmarks: { Landmark } = {}
for _, r in Unpack.rows(Data.landmarks) do
	local pose = poseOf(num(r[3]), num(r[4]), num(r[5]), num(r[6]))
	table.insert(landmarks, { id = r[1], kind = r[2], pose = pose, w = num(r[7]), d = num(r[8]) })
end

local CityPlan = {
	buildings = buildingList(Data.buildings),
	towers = buildingList(Data.towers),
	landmarks = landmarks,
	-- the middle of Neon Bay's downtown, where the towers are tallest
	downtown = table.freeze({ x = Data.downtown.x, z = Data.downtown.z }),
}

-- The long lists only the server needs: read on first use.
local later: { [string]: () -> { any } } = {
	-- "style x y z scale seed" per line
	trees = function(): { any }
		local out: { Tree } = {}
		for _, r in Unpack.rows(Data.trees) do
			table.insert(out, { style = r[1], x = num(r[2]), y = num(r[3]), z = num(r[4]), scale = num(r[5]), seed = num(r[6]) })
		end
		return out
	end,
	-- "x y z yaw" per line
	lamps = function(): { any }
		local out: { Lots.Pose } = {}
		for _, r in Unpack.rows(Data.lamps) do
			table.insert(out, poseOf(num(r[1]), num(r[2]), num(r[3]), num(r[4])))
		end
		return out
	end,
}

setmetatable(CityPlan :: any, {
	__index = function(plan: any, key: string): any
		local read = later[key]
		if not read then
			return nil
		end
		local list = read()
		rawset(plan, key, list)
		return list
	end,
})

return (CityPlan :: any) :: Plan
