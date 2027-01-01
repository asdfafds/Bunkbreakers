--!strict
-- Who plays with whom. Pure: waiting groups go in, matches come out. A group is one player or a party in one
-- lobby server, and it is never split up.
local Queue = {}

export type Kind = "casual" | "ranked"

export type Group = {
	key: string,
	players: { number },
	kind: string,
	mode: string, -- the mode this group voted for
	map: string?,
	rating: number,
	joined: number, -- seconds, on a clock every server shares
}

export type Mode = { Id: string, TeamSize: number }

export type Settings = {
	modes: { Mode },
	teams: number,
	minPlayers: number, -- the fewest a match may start with, once the wait is over
	smallAfter: number, -- seconds to hold out for a full match
	window: number, -- ranked: how far apart ratings may be at first
	widen: number, -- ranked: how much further for every second waited
}

export type Match = { kind: string, mode: string, map: string?, groups: { Group }, players: number }

export type Seating = { teamOf: { [number]: number }, balanced: boolean }

local function headCount(groups: { Group }): number
	local count = 0
	for _, group in groups do
		count += #group.players
	end
	return count
end

-- Puts whole groups on teams numbered from 1. Fewest teams first (never under two), so teams are as full as
-- they can be. `balanced` means sizes differ by at most one. nil if the groups can't all be seated.
function Queue.seat(groups: { Group }, teamSize: number, teamCount: number): Seating?
	local total = headCount(groups)
	local order = table.clone(groups)
	table.sort(order, function(a: Group, b: Group)
		if #a.players ~= #b.players then
			return #a.players > #b.players
		elseif a.rating ~= b.rating then
			return a.rating > b.rating
		end
		return a.key < b.key
	end)
	local fallback: Seating? = nil
	local fallbackSpread = math.huge
	for used = math.min(teamCount, math.max(2, math.ceil(total / teamSize))), teamCount do
		local sizes, ratings = table.create(used, 0), table.create(used, 0)
		local teamOf: { [number]: number } = {}
		local fits = true
		for _, group in order do
			local size, best = #group.players, nil :: number?
			for team = 1, used do
				if
					sizes[team] + size <= teamSize
					and (
						not best
						or sizes[team] < sizes[best]
						or (sizes[team] == sizes[best] and ratings[team] < ratings[best])
					)
				then
					best = team
				end
			end
			if not best then
				fits = false
				break
			end
			sizes[best] += size
			ratings[best] += group.rating * size
			for _, id in group.players do
				teamOf[id] = best
			end
		end
		if fits then
			local low, high = math.huge, 0
			for _, size in sizes do
				low, high = math.min(low, size), math.max(high, size)
			end
			if high - low <= 1 then
				return { teamOf = teamOf, balanced = true }
			end
			if high - low < fallbackSpread then
				fallback, fallbackSpread = { teamOf = teamOf, balanced = false }, high - low
			end
		end
	end
	return fallback
end

-- Ranked is only fair with teams the same size.
local function level(seating: Seating): boolean
	local sizes: { [number]: number } = {}
	for _, team in seating.teamOf do
		sizes[team] = (sizes[team] or 0) + 1
	end
	local first: number? = nil
	for _, size in sizes do
		if first and size ~= first then
			return false
		end
		first = size
	end
	return true
end

-- A player listed twice (say, by a lobby server that crashed) only counts in their newest group.
local function newest(groups: { Group }): { Group }
	local order = table.clone(groups)
	table.sort(order, function(a: Group, b: Group)
		if a.joined ~= b.joined then
			return a.joined > b.joined
		end
		return a.key < b.key
	end)
	local seen: { [number]: boolean } = {}
	local kept = {}
	for _, group in order do
		local fresh = #group.players > 0
		for _, id in group.players do
			fresh = fresh and not seen[id]
		end
		if fresh then
			for _, id in group.players do
				seen[id] = true
			end
			table.insert(kept, 1, group) -- oldest first
		end
	end
	return kept
end

-- The mode most waiting players voted for, ties going to whoever has waited longest. A party too big for it
-- gets the smallest mode that holds them.
local function modeFor(anchor: Group, pool: { Group }, modes: { Mode }): Mode?
	local votes: { [string]: number } = {}
	for _, group in pool do
		votes[group.mode] = (votes[group.mode] or 0) + #group.players
	end
	local chosen: Mode? = nil
	local best = -1
	for _, mode in modes do
		local count = votes[mode.Id] or 0
		if count > best or (count == best and mode.Id == anchor.mode) then
			chosen, best = mode, count
		end
	end
	if chosen and chosen.TeamSize >= #anchor.players then
		return chosen
	end
	for _, mode in modes do
		if mode.TeamSize >= #anchor.players then
			return mode
		end
	end
	return nil
end

local function mapFor(groups: { Group }): string?
	local votes: { [string]: number } = {}
	local chosen, best = nil :: string?, 0
	for _, group in groups do
		local map = group.map
		if map then
			votes[map] = (votes[map] or 0) + #group.players
			if votes[map] > best then
				chosen, best = map, votes[map]
			end
		end
	end
	return chosen
end

local function matchAround(anchor: Group, pool: { Group }, now: number, settings: Settings): Match?
	local mode = modeFor(anchor, pool, settings.modes)
	if not mode then
		return nil
	end
	local full = mode.TeamSize * settings.teams
	local ranked = anchor.kind == "ranked"
	local window = settings.window + settings.widen * math.max(0, now - anchor.joined)

	local others = {}
	for _, group in pool do
		if group ~= anchor and (not ranked or math.abs(group.rating - anchor.rating) <= window) then
			table.insert(others, group)
		end
	end
	if ranked then
		table.sort(others, function(a: Group, b: Group)
			local near, far = math.abs(a.rating - anchor.rating), math.abs(b.rating - anchor.rating)
			if near ~= far then
				return near < far
			end
			return a.joined < b.joined
		end)
	end

	local chosen = { anchor }
	local total = #anchor.players
	local best: { Group }? = nil
	local bestCount = 0
	for _, group in others do
		if total >= full then
			break
		end
		if total + #group.players <= full then
			table.insert(chosen, group)
			local seating = Queue.seat(chosen, mode.TeamSize, settings.teams)
			if seating then
				total += #group.players
				if seating.balanced and (not ranked or level(seating)) then
					best, bestCount = table.clone(chosen), total
				end
			else
				table.remove(chosen)
			end
		end
	end
	if not best then
		return nil
	end
	local waitedEnough = now - anchor.joined >= settings.smallAfter
	if bestCount < full and not (waitedEnough and bestCount >= settings.minPlayers) then
		return nil
	end
	return { kind = anchor.kind, mode = mode.Id, map = mapFor(best), groups = best, players = bestCount }
end

-- Every match that can be made right now. No group is in more than one.
function Queue.form(groups: { Group }, now: number, settings: Settings): { Match }
	local matches: { Match } = {}
	for _, kind in { "ranked", "casual" } do
		local pool = {}
		for _, group in newest(groups) do
			if group.kind == kind then
				table.insert(pool, group)
			end
		end
		local i = 1
		while i <= #pool do
			local match = matchAround(pool[i], pool, now, settings)
			if match then
				table.insert(matches, match)
				for _, group in match.groups do
					table.remove(pool, table.find(pool, group) :: number)
				end
				i = 1
			else
				i += 1
			end
		end
	end
	return matches
end

return Queue
