--!strict
-- Each player's bed colour pick, and which colour a team ends up with. The most picked colour wins;
-- a tie goes to the colour picked first.
type Pick = { color: string, order: number }
export type Votes = { picks: { [number]: Pick }, count: number }

local BedColorVote = {}

-- Sent to drop a pick and go back to the team's colour.
BedColorVote.Default = "team"

function BedColorVote.new(): Votes
	return { picks = {}, count = 0 }
end

function BedColorVote.pickOf(votes: Votes, userId: number): string?
	local pick = votes.picks[userId]
	return if pick then pick.color else nil
end

function BedColorVote.remove(votes: Votes, userId: number)
	votes.picks[userId] = nil
end

-- `known` is the palette. Returns false for anything else.
function BedColorVote.pick(votes: Votes, userId: number, colorId: any, known: { [string]: any }): boolean
	if colorId == BedColorVote.Default then
		votes.picks[userId] = nil
		return true
	end
	if type(colorId) ~= "string" or known[colorId] == nil then
		return false
	end
	-- Choosing the same colour again keeps its place in the queue.
	if BedColorVote.pickOf(votes, userId) ~= colorId then
		votes.count += 1
		votes.picks[userId] = { color = colorId, order = votes.count }
	end
	return true
end

-- nil when none of them has picked.
function BedColorVote.winner(votes: Votes, userIds: { number }): string?
	local totals: { [string]: number } = {}
	local first: { [string]: number } = {}
	for _, userId in userIds do
		local pick = votes.picks[userId]
		if pick then
			totals[pick.color] = (totals[pick.color] or 0) + 1
			first[pick.color] = math.min(first[pick.color] or math.huge, pick.order)
		end
	end
	local best: string? = nil
	for color, total in totals do
		if not best or total > totals[best] or (total == totals[best] and first[color] < first[best]) then
			best = color
		end
	end
	return best
end

return BedColorVote
