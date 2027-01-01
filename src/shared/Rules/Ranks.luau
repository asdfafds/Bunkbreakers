--!strict
-- What a ranked rating is called. Pure: the colour is a hex string.
local Ranks = {}

Ranks.Placement = 10 -- ranked matches before a rank is shown

export type Rank = {
	index: number,
	name: string,
	color: string,
	next: string?, -- nil at the top
	toNext: number, -- rating points still needed
	progress: number, -- 0..1 through this rank
}

-- `from` is the lowest rating that holds the rank. A new player (1000) starts in the middle of the second.
local LIST = {
	{ from = 0, name = "Driftwood", color = "B8A38A" },
	{ from = 900, name = "Plank Walker", color = "D9975B" },
	{ from = 1100, name = "Rope Bridger", color = "84CC16" },
	{ from = 1250, name = "Bunk Keeper", color = "2DD4BF" },
	{ from = 1400, name = "Isle Captain", color = "60A5FA" },
	{ from = 1600, name = "Sky Warden", color = "C084FC" },
	{ from = 1800, name = "Bunkbreaker", color = "F87171" },
}
Ranks.List = LIST
local FIRST_BAR = 600 -- where the lowest rank's bar starts, so it doesn't look nearly full from 0

function Ranks.of(rating: number): Rank
	if rating ~= rating or math.abs(rating) == math.huge then
		rating = 1000
	end
	local index = 1
	for i, rank in LIST do
		if rating >= rank.from then
			index = i
		end
	end
	local rank, above = LIST[index], LIST[index + 1]
	local low = if index == 1 then FIRST_BAR else rank.from
	return {
		index = index,
		name = rank.name,
		color = rank.color,
		next = if above then above.name else nil,
		toNext = if above then math.ceil(above.from - rating) else 0,
		progress = if above then math.clamp((rating - low) / (above.from - low), 0, 1) else 1,
	}
end

return Ranks
