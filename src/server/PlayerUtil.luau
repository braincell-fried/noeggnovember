--!strict
-- Small shared checks about players, used by several server scripts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerData = require(script.Parent.PlayerData)

local Notify = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent

local PlayerUtil = {}

-- The player's root part, but only if they are still in the game and alive.
function PlayerUtil.aliveRoot(player: Player): BasePart?
	if player.Parent ~= Players then
		return nil
	end
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- True when the player is alive and no further than `distance` from `position`.
function PlayerUtil.isNear(player: Player, position: Vector3, distance: number): boolean
	local root = PlayerUtil.aliveRoot(player)
	return root ~= nil and (root.Position - position).Magnitude <= distance
end

-- The city this player is in. Travel keeps the attribute right.
function PlayerUtil.cityOf(player: Player): string
	local id = player:GetAttribute("City")
	return if type(id) == "string" then id else "rustwood"
end

-- Makes a press-to-use prompt on a part. The server still re-checks range when it is used.
function PlayerUtil.makePrompt(parent: BasePart, action: string, object: string, hold: number): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.HoldDuration = hold
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = parent
	return prompt
end

-- Connects a prompt, ignoring players who are dead or too far from it. Nothing can be used
-- before the save has loaded, because pay and progress would have nowhere to go.
function PlayerUtil.onPrompt(prompt: ProximityPrompt, callback: (player: Player) -> ())
	prompt.Triggered:Connect(function(player: Player)
		local part = prompt.Parent
		if not prompt.Enabled or not part or not part:IsA("BasePart") then
			return
		end
		-- A few extra studs allow for network delay.
		if not PlayerUtil.isNear(player, part.Position, prompt.MaxActivationDistance + 5) then
			return
		end
		if not PlayerData.get(player) then
			Notify:FireClient(player, "One moment, your save is still loading.", "info")
			return
		end
		callback(player)
	end)
end

return PlayerUtil
