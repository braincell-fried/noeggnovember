--!strict
-- Tests for Pricing. Plain Luau, no test framework.
-- Run this file with a Luau runner that supports require-by-string.

local Pricing = require("../src/shared/Pricing")

local passed = 0
local failed = 0

-- Records one result and prints the name of any failed check.
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. name)
	end
end

-- Zero divided by zero gives NaN (not a number).
local NAN = 0 / 0
local INF = math.huge

-- maxPrice
check("maxPrice: rep 0 gives 90% of fair", Pricing.maxPrice(100, 0) == 90)
check("maxPrice: rep 50 gives 130% of fair", Pricing.maxPrice(100, 50) == 130)
check("maxPrice: rep 100 gives 170% of fair", Pricing.maxPrice(100, 100) == 170)
check("maxPrice: reputation below 0 is clamped to 0", Pricing.maxPrice(100, -5) == 90)
check("maxPrice: reputation above 100 is clamped to 100", Pricing.maxPrice(100, 150) == 170)
check("maxPrice: NaN reputation counts as 0", Pricing.maxPrice(100, NAN) == 90)
check("maxPrice: result is rounded down", Pricing.maxPrice(7, 0) == 6)
check("maxPrice: fair 0 gives 0", Pricing.maxPrice(0, 50) == 0)
check("maxPrice: NaN fair gives 0", Pricing.maxPrice(NAN, 50) == 0)
check("maxPrice: infinite fair gives 0", Pricing.maxPrice(INF, 50) == 0)

-- quoteRange
local lo, hi, step = Pricing.quoteRange(100)
check("quoteRange: fair 100 min is 50", lo == 50)
check("quoteRange: fair 100 max is 300", hi == 300)
check("quoteRange: step is 5", step == 5)

lo, hi, step = Pricing.quoteRange(50)
check("quoteRange: fair 50 is 25 to 150", lo == 25 and hi == 150 and step == 5)

lo, hi = Pricing.quoteRange(1)
check("quoteRange: tiny fair keeps the minimum of 5", lo == 5 and hi == 5)

lo, hi = Pricing.quoteRange(2)
check("quoteRange: fair 2 is 5 to 10", lo == 5 and hi == 10)

lo, hi = Pricing.quoteRange(0)
check("quoteRange: fair 0 has no valid range", lo > hi)

lo, hi = Pricing.quoteRange(-10)
check("quoteRange: negative fair has no valid range", lo > hi)

lo, hi = Pricing.quoteRange(NAN)
check("quoteRange: NaN fair has no valid range", lo > hi)

lo, hi = Pricing.quoteRange(INF)
check("quoteRange: infinite fair has no valid range", lo > hi)

-- isValidQuote
check("isValidQuote: the minimum is valid", Pricing.isValidQuote(100, 50))
check("isValidQuote: one below the minimum is not valid", not Pricing.isValidQuote(100, 49))
check("isValidQuote: the maximum is valid", Pricing.isValidQuote(100, 300))
check("isValidQuote: one above the maximum is not valid", not Pricing.isValidQuote(100, 301))
check("isValidQuote: a fraction is not valid", not Pricing.isValidQuote(100, 50.5))
check("isValidQuote: NaN is not valid", not Pricing.isValidQuote(100, NAN))
check("isValidQuote: infinity is not valid", not Pricing.isValidQuote(100, INF))
check("isValidQuote: negative infinity is not valid", not Pricing.isValidQuote(100, -INF))
check("isValidQuote: fair 1 allows only 5", Pricing.isValidQuote(1, 5) and not Pricing.isValidQuote(1, 6))
check("isValidQuote: fair 0 allows nothing", not Pricing.isValidQuote(0, 5) and not Pricing.isValidQuote(0, 0))
check("isValidQuote: NaN fair allows nothing", not Pricing.isValidQuote(NAN, 5))

-- answer: accept at or below max, counter up to 40% above, refuse beyond
local verdict, number = Pricing.answer(100, 0, 90)
check("answer: quote equal to max is accepted", verdict == "accept" and number == 90)

verdict, number = Pricing.answer(100, 0, 40)
check("answer: quote below max is accepted at that price", verdict == "accept" and number == 40)

verdict, number = Pricing.answer(100, 0, 91)
check("answer: one above max is countered", verdict == "counter" and number == 90)

verdict, number = Pricing.answer(100, 0, 126)
check("answer: exactly 40% above max is countered", verdict == "counter" and number == 90)

verdict, number = Pricing.answer(100, 0, 127)
check("answer: above 40% over max is refused", verdict == "refuse" and number == 0)

verdict, number = Pricing.answer(100, 100, 170)
check("answer: reputation 100 accepts 170", verdict == "accept" and number == 170)

verdict, number = Pricing.answer(100, 100, 171)
check("answer: reputation 100 counters 171 with 170", verdict == "counter" and number == 170)

verdict, number = Pricing.answer(100, 0, NAN)
check("answer: NaN quote is refused", verdict == "refuse" and number == 0)

verdict, number = Pricing.answer(100, 0, INF)
check("answer: infinite quote is refused", verdict == "refuse" and number == 0)

verdict, number = Pricing.answer(0, 50, 5)
check("answer: fair 0 refuses everything", verdict == "refuse" and number == 0)

-- quality: finished stages count fully, current stage by percent
check("quality: start of stage 1 is 0", Pricing.quality(1, 3, 0) == 0)
check("quality: half of stage 1 of 3 is 16", Pricing.quality(1, 3, 50) == 16)
check("quality: all of stage 1 of 3 is 33", Pricing.quality(1, 3, 100) == 33)
check("quality: start of stage 2 is 33", Pricing.quality(2, 3, 0) == 33)
check("quality: stage 2 at 50 of 2 stages is 75", Pricing.quality(2, 2, 50) == 75)
check("quality: start of last stage is 66", Pricing.quality(3, 3, 0) == 66)
check("quality: all of last stage is 100", Pricing.quality(3, 3, 100) == 100)
check("quality: a fractional percent is rounded down", Pricing.quality(2, 3, 33.3) == 44)
check("quality: percent below 0 is clamped", Pricing.quality(1, 3, -20) == 0)
check("quality: percent above 100 is clamped", Pricing.quality(1, 3, 150) == 33)
check("quality: infinite percent is clamped to 100", Pricing.quality(1, 3, INF) == 33)
check("quality: negative infinite percent is clamped to 0", Pricing.quality(1, 3, -INF) == 0)
check("quality: stage past the last gives 100", Pricing.quality(4, 3, 0) == 100)
check("quality: stage far past the last gives 100", Pricing.quality(9, 3, 50) == 100)
check("quality: stage 0 is bad input", Pricing.quality(0, 3, 50) == 0)
check("quality: fractional stage is bad input", Pricing.quality(1.5, 3, 50) == 0)
check("quality: NaN stage is bad input", Pricing.quality(NAN, 3, 50) == 0)
check("quality: infinite stage is bad input", Pricing.quality(INF, 3, 50) == 0)
check("quality: stage count 0 is bad input", Pricing.quality(1, 0, 50) == 0)
check("quality: fractional stage count is bad input", Pricing.quality(1, 1.5, 50) == 0)
check("quality: infinite stage count is bad input", Pricing.quality(1, INF, 50) == 0)
check("quality: NaN percent is bad input", Pricing.quality(1, 3, NAN) == 0)
check("quality: NaN stage past the last is still bad input", Pricing.quality(4, 3, NAN) == 0)

-- stars: quality sets the base, a high price takes one away
check("stars: quality 95 gives 5 stars", Pricing.stars(95, 50, 50) == 5)
check("stars: quality 94 gives 4 stars", Pricing.stars(94, 50, 50) == 4)
check("stars: quality 80 gives 4 stars", Pricing.stars(80, 50, 50) == 4)
check("stars: quality 79 gives 3 stars", Pricing.stars(79, 50, 50) == 3)
check("stars: quality 60 gives 3 stars", Pricing.stars(60, 50, 50) == 3)
check("stars: quality 59 gives 2 stars", Pricing.stars(59, 50, 50) == 2)
check("stars: quality 35 gives 2 stars", Pricing.stars(35, 50, 50) == 2)
check("stars: quality 34 gives 1 star", Pricing.stars(34, 50, 50) == 1)
check("stars: quality 0 gives 1 star", Pricing.stars(0, 50, 50) == 1)
check("stars: quality above 100 gives 5 stars", Pricing.stars(150, 50, 50) == 5)
check("stars: high price takes one star off", Pricing.stars(90, 100, 50) == 3)
check("stars: price exactly 125% of fair is not high", Pricing.stars(94, 62.5, 50) == 4)
check("stars: price just over 125% of fair is high", Pricing.stars(94, 63, 50) == 3)
check("stars: quality 95 ignores a high price", Pricing.stars(95, 100, 50) == 5)
check("stars: stars never drop below 1", Pricing.stars(10, 100, 50) == 1)
check("stars: NaN quality gives 1 star", Pricing.stars(NAN, 10, 10) == 1)
check("stars: fair 0 with a price above 0 takes a star off", Pricing.stars(65, 1, 0) == 2)
check("stars: fair 0 and price 0 does not take a star off", Pricing.stars(95, 0, 0) == 5)

-- payout: pay by quality, tip by stars
local pay, tip = Pricing.payout(60, 100, 3)
check("payout: quality 60 pays the full price", pay == 100 and tip == 0)

pay, tip = Pricing.payout(59, 100, 2)
check("payout: quality 59 pays half", pay == 50 and tip == 0)

pay, tip = Pricing.payout(35, 100, 2)
check("payout: quality 35 pays half", pay == 50)

pay, tip = Pricing.payout(34, 100, 1)
check("payout: quality 34 pays nothing", pay == 0 and tip == 0)

pay, tip = Pricing.payout(40, 15, 2)
check("payout: half of an odd price rounds down", pay == 7)

pay, tip = Pricing.payout(95, 100, 5)
check("payout: 5 stars tips 20%", pay == 100 and tip == 20)

pay, tip = Pricing.payout(80, 100, 4)
check("payout: 4 stars tips 10%", pay == 100 and tip == 10)

pay, tip = Pricing.payout(80, 100, 3)
check("payout: 3 stars gives no tip", pay == 100 and tip == 0)

pay, tip = Pricing.payout(95, 99, 5)
check("payout: tip is rounded down", tip == 19)

pay, tip = Pricing.payout(95, 0, 5)
check("payout: price 0 pays and tips nothing", pay == 0 and tip == 0)

pay, tip = Pricing.payout(95, -10, 5)
check("payout: negative price pays nothing", pay == 0 and tip == 0)

pay, tip = Pricing.payout(95, NAN, 5)
check("payout: NaN price pays nothing", pay == 0 and tip == 0)

pay, tip = Pricing.payout(95, INF, 5)
check("payout: infinite price pays nothing", pay == 0 and tip == 0)

pay, tip = Pricing.payout(NAN, 100, 5)
check("payout: NaN quality pays nothing", pay == 0)

-- reputationChange
check("reputationChange: 5 stars is +6", Pricing.reputationChange(5) == 6)
check("reputationChange: 4 stars is +3", Pricing.reputationChange(4) == 3)
check("reputationChange: 3 stars is 0", Pricing.reputationChange(3) == 0)
check("reputationChange: 2 stars is -5", Pricing.reputationChange(2) == -5)
check("reputationChange: 1 star is -10", Pricing.reputationChange(1) == -10)
check("reputationChange: 0 stars is 0", Pricing.reputationChange(0) == 0)
check("reputationChange: 6 stars is 0", Pricing.reputationChange(6) == 0)
check("reputationChange: fractional stars is 0", Pricing.reputationChange(4.5) == 0)
check("reputationChange: NaN is 0", Pricing.reputationChange(NAN) == 0)
check("reputationChange: infinity is 0", Pricing.reputationChange(INF) == 0)

-- split
check("split: 100 between 4 is 25 each", Pricing.split(100, 4) == 25)
check("split: 10 between 3 rounds down to 3", Pricing.split(10, 3) == 3)
check("split: a tiny total still gives each person 1", Pricing.split(2, 3) == 1)
check("split: exactly 1 between 1 is 1", Pricing.split(1, 1) == 1)
check("split: 100 for one person is 100", Pricing.split(100, 1) == 100)
check("split: zero total gives 0", Pricing.split(0, 3) == 0)
check("split: negative total gives 0", Pricing.split(-5, 3) == 0)
check("split: zero people gives 0", Pricing.split(100, 0) == 0)
check("split: a fraction under 1 person gives 0", Pricing.split(100, 0.5) == 0)
check("split: NaN people gives 0", Pricing.split(100, NAN) == 0)
check("split: NaN total gives 0", Pricing.split(NAN, 2) == 0)
check("split: infinite total gives 0", Pricing.split(INF, 2) == 0)
check("split: infinite people gives 0", Pricing.split(100, INF) == 0)

-- Summary
print(string.format("Pricing tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d Pricing test(s) failed", failed))
end
