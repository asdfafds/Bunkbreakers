-- The mode vote, and match starts at every team size.
local process = require("@lune/process")
local H = require("../harness")
local Config, check, step, send, join, leave = H.Config, H.check, H.step, H.send, H.join, H.leave
local Round, Grid, Vector3 = H.Round, H.Grid, H.Vector3

local COUNTDOWN = Config.Match.CountdownSeconds
local MIN = Config.Match.MinPlayers

local function lastVotes(to)
	for i = #H.sent, 1, -1 do
		local message = H.sent[i]
		if message.name == "Votes" and (not to or message.to == to) then
			return message.args[1], message.args[2], message.args[3]
		end
	end
	return nil
end
local function vote(player, id)
	step(0.4)
	send(player, "VoteMode", id)
end
local function endMatch(players)
	for _, player in players do
		leave(player)
	end
	step(Config.Match.EndedSeconds + 1)
	check(Round.phase() == "Waiting", "back to waiting")
end

-- Voting ----------------------------------------------------------------------
local a = join(1)
step(1)
check(Round.phase() == "Waiting", "one player waits")
vote(a, "squads")
local counts, leading, mine = lastVotes(a)
check(counts.squads == 1 and leading == "squads" and mine == "squads", "vote counted")
check(Round.mode().Id == "squads" and H.lastState().mode == "squads", "applied at once")
for _, junk in { "duos", "", 5, true, { "solos" }, 0 / 0, math.huge, Vector3.zero } do
	vote(a, junk)
end
vote(a, nil)
counts, leading = lastVotes(a)
check(counts.squads == 1 and leading == "squads", "junk ignored")
vote(a, "trios")
counts, leading = lastVotes(a)
check(counts.squads == 0 and counts.trios == 1 and leading == "trios", "one vote, changeable")
send(a, "VoteMode", "solos")
check(Round.mode().Id == "trios", "spamming is rate limited")

local b = join(2)
vote(b, "quints")
counts, leading, mine = lastVotes(a)
check(counts.quints == 1 and mine == "trios", "each player is told their own vote")
check(leading == Config.DefaultMode, "a tie keeps the current mode")
send(b, "Ready")
check(select(3, lastVotes(b)) == "quints", "state on request")

local c = join(3)
vote(c, "quints")
check(Round.mode().Id == "quints", "majority")
leave(c)
check(Round.mode().Id == Config.DefaultMode, "a leaver's vote is dropped")
vote(b, "trios")
check(Round.phase() == "Countdown" and Round.mode().Id == "trios", "vote during countdown")

step(COUNTDOWN + 1)
check(Round.phase() == "Playing" and H.lastState().mode == "trios", "match used the vote")
counts = lastVotes(a)
check(counts.trios == 0 and select(3, lastVotes(a)) == nil, "votes cleared at the start")
vote(a, "solos")
check(Round.mode().Id == "trios" and lastVotes(a).solos == 0, "no voting during a match")

leave(b)
check(Round.phase() == "Ended", "ended")
vote(a, "solos")
check(Round.mode().Id == "trios", "no voting at the end screen")
step(Config.Match.EndedSeconds + 1)
check(Round.mode().Id == Config.DefaultMode, "no votes means the default")

-- A tie after a match keeps the mode just played.
b = join(2)
vote(a, "solos")
vote(b, "solos")
step(COUNTDOWN + 1)
endMatch({ a, b })
a, b = join(1), join(2)
vote(a, "quints")
vote(b, "squads")
check(Round.mode().Id == "solos", "tie keeps the last played mode")
endMatch({ a, b })

-- Every mode at many sizes ---------------------------------------------------
local nextId = 100
for _, mode in Config.Modes do
	for _, count in { 1, 2, 4, 5, 8, 13, 20, 21 } do
		local label = `{mode.Id} with {count}`
		local players = {}
		for i = 1, count do
			nextId += 1
			players[i] = join(nextId)
		end
		for _, player in players do
			send(player, "VoteMode", mode.Id)
		end
		step(COUNTDOWN + 1)
		check(Round.mode().Id == mode.Id, `{label}: mode`)
		if count < MIN then
			check(Round.phase() == "Waiting", `{label}: waits for players`)
			endMatch(players)
			continue
		end
		check(Round.phase() == "Playing" and not Round.isPractice(), `{label}: started`)

		local sizes, seated, spots = {}, 0, {}
		for _, player in players do
			local team = Round.teamOf(player)
			local position = H.rootOf(player).Position
			if not team then
				check(position.Y > 100, `{label}: spectators stay in the lobby`)
				continue
			end
			seated += 1
			sizes[team] = (sizes[team] or 0) + 1
			local offset = position - Grid.standing(H.baseOf(team).spawn)
			check(math.abs(offset.X) <= 3 and math.abs(offset.Z) <= 3 and offset.Y == 0, `{label}: on the spawn`)
			for _, other in spots do
				check((other - position).Magnitude >= 3, `{label}: stacked`)
			end
			table.insert(spots, position)
		end
		check(seated == math.min(count, 4 * mode.TeamSize), `{label}: seated {seated}`)
		local smallest, largest, occupied = math.huge, 0, 0
		for _, size in sizes do
			smallest, largest, occupied = math.min(smallest, size), math.max(largest, size), occupied + 1
		end
		check(occupied == math.min(seated, math.max(2, math.ceil(seated / mode.TeamSize))), `{label}: {occupied} teams`)
		check(largest - smallest <= 1 and largest <= mode.TeamSize, `{label}: uneven {smallest}-{largest}`)

		-- Someone joining now only watches.
		nextId += 1
		local late = join(nextId)
		check(not Round.teamOf(late) and H.rootOf(late).Position.Y > 100, `{label}: late joiner`)
		table.insert(players, late)
		endMatch(players)
	end
end

-- A lone player only ever starts in Studio, as practice.
local Match = H.load(H.shared.Rules.Match)
for _, mode in Config.Modes do
	local match = Match.new()
	match:begin(Match.assignTeams({ 1 }, mode.TeamSize))
	check(match.practice and match.members[1] ~= nil, `{mode.Id}: practice alone`)
end

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
