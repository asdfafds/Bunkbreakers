-- Stars and kit unlocks: what a match pays, what it must never pay, and that a locked kit stays locked.
local process = require("@lune/process")
local H = require("../harness")
local check, step, send, Config = H.check, H.step, H.send, H.Config

local Rules = H.load(H.shared.Rules.Rewards)
local Kits = H.load(H.shared.Kits)
local Profile = H.load(H.shared.Rules.Profile)
local Profiles, Signals = H.load(H.server.Profiles), H.load(H.server.Signals)
local R = Config.Rewards

-- The maths ------------------------------------------------------------------
local function tallyOf(victims, beds)
	local tally = Rules.tally()
	for _, kill in victims do
		Rules.kill(tally, kill[1], kill[2] == true)
	end
	tally.beds = beds or 0
	return tally
end
local function sum(lines)
	local total = 0
	for _, line in lines do
		total += line.stars
	end
	return total
end

local stars, lines = Rules.earned(tallyOf({ { 2 }, { 2, true } }, 1), R.FullSeconds, true)
check(stars == R.Finish + R.Win + 2 * R.Kill + R.Final + R.Bed, `an ordinary win pays {stars}`)
check(sum(lines) == stars, "the lines add up")
check(Rules.earned(tallyOf({}), R.MinSeconds - 1, true) == 0, "a very short match pays nothing")
check(Rules.earned(tallyOf({}), 0 / 0, true) == 0, "nonsense time pays nothing")
local half = Rules.earned(tallyOf({}), R.FullSeconds / 2, false)
check(half == R.Finish // 2, "time played counts")
check(Rules.earned(tallyOf({}), 1e9, false) == R.Finish, "but only up to the full length")

local farmed = {}
for _ = 1, 50 do
	table.insert(farmed, { 2 })
end
local fed = Rules.earned(tallyOf(farmed), R.FullSeconds, false)
check(fed == R.Finish + R.KillsPerVictim * R.Kill, `killing one friend over and over pays {fed}`)
check(tallyOf(farmed).kills == 50, "though the kills are still counted")
local many = {}
for victim = 1, 40 do
	table.insert(many, { victim, true })
end
local most, mostLines = Rules.earned(tallyOf(many, 20), R.FullSeconds, true)
check(most == R.MostStars and sum(mostLines) == most, `a match is capped, not {most}`)

-- Prices against earnings: a typical player's match, once there are paid kits.
local typical = Rules.earned(tallyOf({ { 2 }, { 3 }, { 4, true } }, 0), R.FullSeconds, false)
	+ 0.3 * R.Win
	+ 0.4 * R.Bed
local cheapest, everything = math.huge, 0
for _, id in Kits.Order do
	local price = Kits.ById[id].Price
	if price > 0 then
		cheapest, everything = math.min(cheapest, price), everything + price
	end
end
if everything > 0 then
	local first, all = cheapest / typical, everything / typical
	check(first >= 2.5 and first <= 6, `first paid kit after {first} matches`)
	check(all >= 35 and all <= 65, `all kits after {all} matches`)
end

-- Two paid kits of our own, so the rest doesn't depend on the real prices.
Kits.ById.trial = { Name = "Trial", Ability = "None", Description = "", Cooldown = 1, Price = 30 }
Kits.ById.dear = { Name = "Dear", Ability = "None", Description = "", Cooldown = 1, Price = 500 }

local data = Profile.new()
check(Rules.owns(nil, "bulwark") and Rules.owns(data, "gust"), "free kits are everyone's")
check(not Rules.owns(nil, "trial") and not Rules.owns(data, "trial"), "paid ones aren't")
check(not Rules.owns(data, "nope") and not Rules.owns(data, "__index"), "unknown kits are nobody's")
data.stars = 29
check(not Rules.unlock(data, "trial") and data.stars == 29, "too few stars changes nothing")
data.stars = 0 / 0
check(not Rules.unlock(data, "trial"), "broken numbers buy nothing")

-- The server --------------------------------------------------------------------
local messages = {}
local function summaries(player)
	table.clear(messages)
	for _, message in H.sent do
		if message.name == "MatchSummary" and message.to == player then
			table.insert(messages, message.args[1])
		end
	end
	return messages
end
local function phase()
	return H.Round.phase()
end
local function waitFor(wanted)
	for _ = 1, 600 do
		if phase() == wanted or (wanted == "Lobby" and (phase() == "Waiting" or phase() == "Countdown")) then
			return
		end
		step(0.5)
	end
	error(`never reached {wanted}`)
end
local function kill(victim, killer)
	local state = H.Roster.get(victim)
	state.protectedUntil = 0
	state.lastHitBy, state.lastHitAt = killer.UserId, H.now()
	victim.Character:FindFirstChildOfClass("Humanoid").Health = 0
end
local function teamOf(player)
	return H.Round.teamOf(player)
end

H.Round.setMode("solos")
local a = H.join(1)

-- Unlocking while in the lobby.
local function unlock(player, id)
	step(0.6)
	send(player, "UnlockKit", id)
end
send(a, "SelectKit", "trial")
check(H.Roster.get(a).kit == Kits.Default, "a locked kit cannot be chosen")
unlock(a, "trial")
check(not Profiles.get(a).kits.trial, "nor bought without stars")
unlock(a, "nope")
unlock(a, 7)
unlock(a, nil)
unlock(a, { "trial" })
Profiles.get(a).stars = 100
unlock(a, "gust")
check(Profiles.get(a).stars == 100 and not Profiles.get(a).kits.gust, "a free kit costs nothing")
unlock(a, "dear")
check(Profiles.get(a).stars == 100, "nor a dear one")
step(1)
for _ = 1, 100 do
	send(a, "UnlockKit", "trial")
end
check(Profiles.get(a).stars == 70 and Profiles.get(a).kits.trial, "bought once however often asked")
send(a, "SelectKit", "trial")
step(0.3)
check(H.Roster.get(a).kit == "trial" and Profiles.get(a).kit == "trial", "and can then be chosen, and is remembered")

-- A practice match (the only kind with bots) pays and counts nothing, however it goes.
local b = H.join(2)
waitFor("Playing")
check(not H.Round.isPractice(), "two is a real match")
Signals.MatchStarted.fire(true) -- as the server announces a practice
kill(b, a)
step(R.MinSeconds) -- short enough that the beds outlast the real match below
Signals.MatchEnded.fire(teamOf(a))
check(Profiles.get(a).stars == 70 and Profiles.get(a).stats.matches == 0, "practice pays and counts nothing")
check(#summaries(a) == 0, "and has no summary")
Signals.MatchStarted.fire(false) -- and now for real
step(6)
Profiles.get(a).stars = 600
unlock(a, "dear")
check(Profiles.get(a).stars == 600, "no shopping during a match")
for _ = 1, 4 do
	kill(b, a)
	step(Config.Match.RespawnSeconds + 1)
end
kill(a, a) -- falling on your own earns nobody anything
step(R.FullSeconds)
H.Round.breakBed(teamOf(b), a)
kill(b, a)
check(phase() == "Ended", "the match is over")
local mine, theirs = summaries(a)[1], nil
local expected = R.Finish + R.Win + R.KillsPerVictim * R.Kill + R.Final + R.Bed
check(mine and mine.won and mine.stars == expected, `the winner earned {mine and mine.stars}, expected {expected}`)
check(Profiles.get(a).stars == 600 + expected and mine.total == 600 + expected, "and has them")
local stats = Profiles.get(a).stats
check(stats.matches == 1 and stats.wins == 1 and stats.kills == 5 and stats.finals == 1 and stats.beds == 1, "stats")
theirs = summaries(b)[1]
check(theirs and not theirs.won and theirs.stars == R.Finish, "the loser is paid for playing")
check(Profiles.get(b).stats.wins == 0 and Profiles.get(b).stats.matches == 1, "and their match counted")

-- Leaving early forfeits it all, and a quick surrender is worth nothing.
waitFor("Playing")
local before, bBefore = Profiles.get(a).stars, Profiles.get(b)
local bStars = bBefore.stars
step(R.FullSeconds)
H.leave(b)
check(phase() == "Ended", "leaving ends it")
check(bBefore.stars == bStars and #summaries(b) == 1, "nothing for leaving")
check(Profiles.get(a).stars == before + R.Finish + R.Win, "the one who stayed is paid")

waitFor("Lobby")
local c = H.join(3)
waitFor("Playing")
before = Profiles.get(a).stars
H.Round.breakBed(teamOf(c), a)
kill(c, a)
check(Profiles.get(a).stars == before and Profiles.get(c).stars == 0, "an instant win pays nobody")

-- The remembered kit comes back on joining, if it is still owned.
waitFor("Lobby")
local function rejoin(id, change)
	local player = H.join(id)
	local state = H.Roster.get(player)
	local saved = Profiles.get(player)
	change(saved)
	Signals.ProfileLoaded.fire(player, saved)
	return state
end
check(rejoin(4, function(d)
	d.kit, d.kits.trial = "trial", true
end).kit == "trial", "restored")
check(rejoin(5, function(d)
	d.kit = "trial"
end).kit == Kits.Default, "not if it isn't owned")
check(rejoin(6, function(d)
	d.kit = "gone"
end).kit == Kits.Default, "nor if it no longer exists")

-- Before the save loads only free kits work.
waitFor("Lobby")
local d = H.join(7)
Profiles.remove(d)
send(d, "SelectKit", "trial")
unlock(d, "trial")
check(H.Roster.get(d).kit == Kits.Default, "nothing paid without a profile")
send(d, "SelectKit", "gust")
check(H.Roster.get(d).kit == "gust", "free kits work without one")
Profiles.add(d)
check(Profiles.get(d).kit == "gust", "and that choice is kept when it arrives")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
