--!strict
-- The rules of the map vote: what is offered, and which map wins. Plain values in and out.
-- "Rolls" are numbers in [0, 1) chosen by the caller, so the same inputs always give the same answer.
local MapVote = {}

MapVote.Random = "random"

local function pick<T>(list: { T }, roll: number): T
	return list[math.clamp(math.floor(roll * #list) + 1, 1, #list)]
end

local function without(ids: { string }, id: string?): { string }
	local rest = {}
	for _, other in ids do
		if other ~= id then
			table.insert(rest, other)
		end
	end
	return rest
end

-- `count` different maps. The one just played is left out unless there would be too few without it.
function MapVote.offer(ids: { string }, lastPlayed: string?, count: number, roll: () -> number): { string }
	local pool = without(ids, lastPlayed)
	if #pool < count then
		pool = table.clone(ids)
	end
	local offer = {}
	while #offer < count and #pool > 0 do
		local id = pick(pool, roll())
		table.remove(pool, table.find(pool, id))
		table.insert(offer, id)
	end
	return offer
end

function MapVote.isChoice(offer: { string }, choice: unknown): boolean
	return type(choice) == "string" and (choice == MapVote.Random or table.find(offer, choice) ~= nil)
end

-- Votes per choice, and every choice sharing first place (none when nobody has voted).
function MapVote.tally(offer: { string }, votes: { [any]: string }): ({ [string]: number }, { string })
	local choices = table.clone(offer)
	table.insert(choices, MapVote.Random)
	local counts: { [string]: number } = {}
	for _, choice in choices do
		counts[choice] = 0
	end
	for _, choice in votes do
		if counts[choice] then
			counts[choice] += 1
		end
	end
	local best, leaders = 0, {}
	for _, choice in choices do
		local count = counts[choice]
		if count > best then
			best, leaders = count, { choice }
		elseif count == best and best > 0 then
			table.insert(leaders, choice)
		end
	end
	return counts, leaders
end

-- The map after this one in catalog order.
local function nextAfter(ids: { string }, id: string): string
	local at = table.find(ids, id) or 0
	return ids[at % #ids + 1]
end

-- The map to play, or nil to stay on the current one (nobody voted and nothing has been played yet).
function MapVote.decide(
	ids: { string },
	offer: { string },
	votes: { [any]: string },
	lastPlayed: string?,
	roll: number
): string?
	local _, leaders = MapVote.tally(offer, votes)
	if #leaders == 0 then
		return if lastPlayed then nextAfter(ids, lastPlayed) else nil
	end
	local winner = pick(leaders, roll)
	if winner ~= MapVote.Random then
		return winner
	end
	local pool = without(ids, lastPlayed)
	return pick(if #pool > 0 then pool else ids, roll)
end

return MapVote
