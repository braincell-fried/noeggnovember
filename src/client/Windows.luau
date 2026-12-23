--!strict
-- What has to step aside while one of our windows (phone menu, dialog, gift) is open:
--  * Roblox's hotbar. It is always drawn on top of game screens, and on phones it sits
--    exactly where our buttons are, so a tap would pick up a tool instead.
--  * The "press E" prompts, so a key press can't start a second conversation.
-- Each window uses its own name, so one closing never brings them back under another.

local ProximityPromptService = game:GetService("ProximityPromptService")
local StarterGui = game:GetService("StarterGui")

local Windows = {}

local isShown: { [string]: boolean } = {}
local hotbarWasOn = true

function Windows.opened(window: string)
	if next(isShown) == nil then
		hotbarWasOn = StarterGui:GetCoreGuiEnabled(Enum.CoreGuiType.Backpack)
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
		ProximityPromptService.Enabled = false
	end
	isShown[window] = true
end

function Windows.closed(window: string)
	if not isShown[window] then
		return
	end
	isShown[window] = nil
	if next(isShown) == nil then
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, hotbarWasOn)
		ProximityPromptService.Enabled = true
	end
end

function Windows.isOpen(window: string): boolean
	return isShown[window] == true
end

return Windows
