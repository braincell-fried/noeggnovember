--!strict
-- Who may work where. Clients of a richer city refuse you until your level is high enough,
-- with a small lucky chance of a one-off trial. Numbers only (no engine calls).

local EntryRules = {}

-- The higher of Craft and Street level needed to work in each city.
EntryRules.LEVEL = table.freeze({ rustwood = 1, maple = 4, neon = 12, goldcrest = 20 })

-- One game day in real seconds (the same length as the day in DayCycle).
EntryRules.DAY = 1440

function EntryRules.day(seconds: number): number
	return math.floor(seconds / EntryRules.DAY)
end

-- The one lucky try somebody has at one client each game day. `tries` remembers the day of the
-- last try per key, `roll` is 0 up to 1. True: the client gives it a go.
function EntryRules.tryLuck(tries: { [string]: number }, key: string, day: number, roll: number, reputation: number): boolean
	if tries[key] == day then
		return false
	end
	tries[key] = day
	return roll < EntryRules.luckyChance(reputation)
end

function EntryRules.mayWork(city: string, craftLevel: number, streetLevel: number): boolean
	local need = (EntryRules.LEVEL :: { [string]: number })[city]
	if not need then
		return false
	end
	return craftLevel >= need or streetLevel >= need
end

-- Chance that a client who would refuse gives you a try anyway.
function EntryRules.luckyChance(reputation: number): number
	return if reputation >= 80 then 0.15 else 0.10
end

-- The one-off trial pays half the fair price, in whole dollars.
function EntryRules.trialPrice(fair: number): number
	if fair ~= fair or fair <= 0 or fair == math.huge then
		return 0
	end
	return math.floor(fair / 2)
end

return table.freeze(EntryRules)
