--!strict
-- Builds the 17 landmarks of CityPlan: malls, parks, the waterfront, the factory, the school
-- and the rest. Looks only; walls, floors and stairs can be walked on and bumped into.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.LandmarkKit)
local Malls = require(script.Parent.Malls)
local Harbour = require(script.Parent.LandmarksHarbour)
local Works = require(script.Parent.LandmarksWorks)
local Civic = require(script.Parent.LandmarksCivic)
local Parks = require(script.Parent.LandmarksParks)

local CityPlan = require(ReplicatedStorage:WaitForChild("Shared").CityPlan)

type Landmark = CityPlan.Landmark

local NEAR = 600 -- this and all of Rustwood is built before build() returns

local Landmarks = {}

local BUILDERS: { [string]: (Kit.Pen, Landmark) -> () } = {
	mall = function(pen, l) Malls.build(pen, l.id, l.w) end,
	park = function(pen, l) Parks.build(pen, l.id, l.w, l.d) end,
	pier = function(pen) Harbour.pier(pen) end,
	marina = function(pen) Harbour.marina(pen) end,
	wheel = function(pen) Harbour.wheel(pen) end,
	factory = function(pen) Works.factory(pen) end,
	market = function(pen) Works.market(pen) end,
	railway = function(pen) Works.railway(pen) end,
	highway = function(pen) Works.highway(pen) end,
	school = function(pen) Civic.school(pen) end,
	square = function(pen) Civic.square(pen) end,
	hall = function(pen) Civic.hall(pen) end,
}

-- One landmark as a Model, standing where its pose says.
function Landmarks.make(parent: Instance, l: Landmark): Model
	local model = Instance.new("Model")
	model.Name = l.id
	model:SetAttribute("Kind", l.kind)
	local p = l.pose
	local pen: Kit.Pen = { model = model, base = CFrame.new(p.x, p.y, p.z) * CFrame.Angles(0, p.yaw, 0) }
	local build = BUILDERS[l.kind]
	if build then
		build(pen, l)
	else
		warn("Landmarks: nothing to build for " .. l.kind)
	end
	model.Parent = parent
	return model
end

local started = false

-- Builds Rustwood's landmarks and those within 600 studs of `near`, then returns; the rest
-- follow. One a frame, nearest first.
function Landmarks.build(parent: Instance, near: Vector3): ()
	if started then
		return
	end
	started = true

	local folder = Instance.new("Folder")
	folder.Name = "Landmarks"
	folder.Parent = parent

	local function far(l: Landmark): number
		return math.sqrt((l.pose.x - near.X) ^ 2 + (l.pose.z - near.Z) ^ 2)
	end
	local list = table.clone(CityPlan.landmarks)
	table.sort(list, function(a: Landmark, b: Landmark): boolean
		return far(a) < far(b)
	end)
	local later: { Landmark } = {}
	for _, l in list do
		if far(l) < NEAR or string.sub(l.id, 1, 9) == "rustwood_" then
			Landmarks.make(folder, l)
			task.wait()
		else
			table.insert(later, l)
		end
	end
	task.spawn(function()
		for _, l in later do
			task.wait()
			Landmarks.make(folder, l)
		end
	end)
end

return Landmarks
