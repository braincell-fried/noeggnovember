--!strict
-- Pricing: the math for quotes, answers, stars, pay and tips.
-- Money is whole numbers. Bad input never crashes; it gives the safest answer (usually 0).
-- This file makes no engine calls, so it can be tested outside Studio.

-- What the client says to a quote.
export type Answer = "accept" | "counter" | "refuse"

-- The shape of this module, so every function has a typed signature.
type PricingModule = {
	maxPrice: (fair: number, reputation: number) -> number,
	quoteRange: (fair: number) -> (number, number, number),
	isValidQuote: (fair: number, quote: number) -> boolean,
	answer: (fair: number, reputation: number, quote: number) -> (Answer, number),
	quality: (stage: number, stageCount: number, percent: number) -> number,
	stars: (quality: number, price: number, fair: number) -> number,
	payout: (quality: number, price: number, stars: number) -> (number, number),
	reputationChange: (stars: number) -> number,
	split: (total: number, people: number) -> number,
}

-- True for a normal number: not NaN and not infinity.
local function isFinite(x: number): boolean
	return x == x and x ~= math.huge and x ~= -math.huge
end

-- True for a normal number that is also a whole number.
local function isWhole(x: number): boolean
	return isFinite(x) and x % 1 == 0
end

-- Keeps x between lo and hi. NaN is treated as lo.
local function clampOr(x: number, lo: number, hi: number): number
	if x ~= x then
		return lo
	end
	return math.clamp(x, lo, hi)
end

-- The most a client will pay. Better reputation means they accept a higher price.
-- Reputation is kept between 0 and 100. A bad fair price gives 0.
local function maxPrice(fair: number, reputation: number): number
	if not isFinite(fair) then
		return 0
	end
	local rep = clampOr(reputation, 0, 100)
	return math.floor(fair * (0.9 + rep / 100 * 0.8))
end

-- The lowest and highest quote the player may type, and the step between them.
-- A bad fair price (NaN, infinity, zero or below) gives a range with no valid quote in it.
local function quoteRange(fair: number): (number, number, number)
	if not isFinite(fair) or fair <= 0 then
		return 5, 0, 5
	end
	local lowest = math.max(5, math.floor(fair * 0.5 / 5) * 5)
	local highest = math.ceil(fair * 3 / 5) * 5
	return lowest, highest, 5
end

-- True when the quote is a whole number inside the allowed range for this fair price.
local function isValidQuote(fair: number, quote: number): boolean
	if not isWhole(quote) then
		return false
	end
	local lowest, highest = quoteRange(fair)
	return quote >= lowest and quote <= highest
end

-- The client's answer to a quote.
-- At or below the max price: accept it. Up to 40% above the max: counter with the max.
-- Anything higher, or a NaN or infinite quote: refuse with 0.
-- The quote is not range-checked here, so the server should call isValidQuote first.
local function answer(fair: number, reputation: number, quote: number): (Answer, number)
	if not isFinite(fair) or fair <= 0 then
		return "refuse", 0
	end
	local top = maxPrice(fair, reputation)
	if quote <= top then
		return "accept", quote
	end
	-- Written as 5 * quote <= 7 * top (same as quote <= top * 1.4) so the 40% edge is exact, not a rounding guess.
	if quote * 5 <= top * 7 then
		return "counter", top
	end
	return "refuse", 0
end

-- How clean the car is, from 0 to 100.
-- Finished stages count fully. The current stage counts by its percent.
-- Past the last stage is 100. A bad stage, stage count or percent gives 0.
local function quality(stage: number, stageCount: number, percent: number): number
	if not isWhole(stageCount) or stageCount < 1 then
		return 0
	end
	if not isWhole(stage) or stage < 1 then
		return 0
	end
	if percent ~= percent then
		return 0
	end
	if stage > stageCount then
		return 100
	end
	local progress = math.clamp(percent, 0, 100)
	return math.floor(((stage - 1) * 100 + progress) / stageCount)
end

-- Star rating from 1 to 5. Quality sets the base stars.
-- A price above 125% of fair takes one star off, unless the quality is 95 or more.
-- The rating never goes below 1.
local function stars(q: number, price: number, fair: number): number
	local base: number
	if q >= 95 then
		base = 5
	elseif q >= 80 then
		base = 4
	elseif q >= 60 then
		base = 3
	elseif q >= 35 then
		base = 2
	else
		base = 1
	end
	if price > fair * 1.25 and q < 95 then
		base -= 1
	end
	return math.max(1, base)
end

-- What the player gets paid, and the tip on top.
-- Pay: the full price at 60 quality or more, half at 35 or more, nothing below that.
-- Tip: 20% at 5 stars, 10% at 4 stars, nothing otherwise.
-- A bad price (NaN, infinity or below zero) pays nothing.
local function payout(q: number, price: number, starCount: number): (number, number)
	if not isFinite(price) or price < 0 then
		return 0, 0
	end
	local pay = 0
	if q >= 60 then
		pay = price
	elseif q >= 35 then
		pay = math.floor(price / 2)
	end
	local tip = 0
	if starCount == 5 then
		tip = math.floor(price * 0.2)
	elseif starCount == 4 then
		tip = math.floor(price * 0.1)
	end
	return pay, tip
end

-- How much the neighbourhood reputation moves after a job, from the star count.
local function reputationChange(starCount: number): number
	if starCount == 5 then
		return 6
	elseif starCount == 4 then
		return 3
	elseif starCount == 3 then
		return 0
	elseif starCount == 2 then
		return -5
	elseif starCount == 1 then
		return -10
	end
	return 0
end

-- Splits a total between people, rounding down. Each share is at least 1 when there is money.
-- No money, no people, or a bad number gives 0.
local function split(total: number, people: number): number
	if not isFinite(total) or total <= 0 then
		return 0
	end
	if not isFinite(people) or people < 1 then
		return 0
	end
	return math.max(1, math.floor(total / people))
end

local Pricing: PricingModule = {
	maxPrice = maxPrice,
	quoteRange = quoteRange,
	isValidQuote = isValidQuote,
	answer = answer,
	quality = quality,
	stars = stars,
	payout = payout,
	reputationChange = reputationChange,
	split = split,
}

return Pricing
