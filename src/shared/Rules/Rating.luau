--!strict
-- The ranked rating: Elo between teams. A team is compared, by its average rating, with each other team and by
-- who finished above whom. Every member moves by the same comparison, faster while they are new.
local Config = require("../Config")

local Rating = {}

export type Rival = { average: number, score: number } -- score: 1 finished above them, 0.5 level, 0 below

function Rating.average(ratings: { number }): number
	local sum = 0
	for _, rating in ratings do
		sum += rating
	end
	return sum / #ratings
end

-- The score expected against a rival, between 0 and 1.
function Rating.expected(average: number, rival: number): number
	return 1 / (1 + 10 ^ ((rival - average) / Config.Ranked.Scale))
end

-- `mine` and `theirs` are places in the finishing order; the higher number finished better.
function Rating.score(mine: number, theirs: number): number
	return if mine > theirs then 1 elseif mine < theirs then 0 else 0.5
end

-- How far the rating of someone with `played` ranked matches behind them moves, in whole points. It is shared
-- out over the rivals, so that four teams don't move ratings three times as far as two.
function Rating.change(average: number, rivals: { Rival }, played: number): number
	if #rivals == 0 then
		return 0
	end
	local surprise = 0
	for _, rival in rivals do
		surprise += rival.score - Rating.expected(average, rival.average)
	end
	local k = if played < Config.Ranked.NewMatches then Config.Ranked.NewK else Config.Ranked.K
	return math.floor(k * surprise / #rivals + 0.5)
end

function Rating.apply(rating: number, change: number): number
	return math.max(0, rating + change)
end

return Rating
