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

-- Taking part: only the finish and win stars depend on it.
local part = tallyOf({ { 2 } }, 1)
check(Rules.tookPart(part) == 1, "with nothing seen, nothing is held")
for i = 0, 9 do
	Rules.seen(part, i * R.Stretch, false)
end
check(Rules.tookPart(part) == 0, "idle all match")
Rules.seen(part, 0, true)
Rules.seen(part, 1, false)
check(math.abs(Rules.tookPart(part) - 0.1 / R.FairShare) < 1e-9, "an active stretch stays active")
for i = 1, 4 do
	Rules.seen(part, i * R.Stretch, true)
end
check(Rules.tookPart(part) == 1, "active half the time is enough")
local idle, idleLines = Rules.earned(part, R.FullSeconds, true, 0)
check(idle == R.Kill + R.Bed and sum(idleLines) == idle, "idle keeps only what they did")
check(idleLines[3].text:find("standing still") ~= nil, "and is told why")
local some, someLines = Rules.earned(tallyOf({}), R.FullSeconds, true, 0.5)
check(some == (R.Finish + R.Win) // 2 and sum(someLines) == some, "in proportion")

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
local function stroll(player, i)
	if player.Character then
		H.moveTo(player, H.Vector3.new(if i % 2 == 0 then 0 else R.MoveStuds + 1, 0, 0))
	end
end
-- Lets time pass with these players walking about.
local function walk(seconds, ...)
	for i = 1, math.ceil(seconds / 2) do
		for _, player in { ... } do
			stroll(player, i)
		end
		step(2)
	end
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
-- Who took part. Only the reward code runs here (its own Step), so the real match below isn't aged.
local function play(behave, seconds, out)
	Signals.MatchStarted.fire(false)
	for i = 1, seconds or R.FullSeconds do
		H.advance(1)
		if behave then
			behave(i)
		end
		Signals.Step.fire(1)
	end
	if out then
		Signals.PlayerDied.fire(a, nil, true)
		H.advance(R.FullSeconds)
		Signals.Step.fire(1)
	end
	table.clear(H.sent)
	Signals.MatchEnded.fire(nil)
	return summaries(a)[1].stars
end
local saved, bSaved = Profiles.get(a).stars, Profiles.get(b).stars
check(play() == 0, "standing still all match earns nothing")
check(summaries(a)[1].lines[2].text:find("standing still") ~= nil, "and the card says so")
check(play(function(i)
	H.moveTo(a, H.Vector3.new(i % 2 * 3, i % 3 * 7, 0))
end) == 0, "nor do jumping and shuffling")
check(play(function(i)
	stroll(a, i)
end) == R.Finish, "walking does")
-- Something every 45 seconds is plenty.
local function now_and_then(act)
	return function(i)
		if i % (R.Stretch + R.Stretch // 2) == 5 then
			act()
		end
	end
end
local inventory = H.Roster.get(a).inventory
inventory.blocks.clay = 64
check(play(now_and_then(function()
	inventory.blocks.clay -= 1
end)) == R.Finish, "a defender who only builds")
check(play(now_and_then(function()
	inventory.resources.silver += 5
end)) == 0, "collecting at the generator isn't doing anything")
check(play(now_and_then(function()
	send(a, "Break", nil)
end)) == R.Finish, "nor is breaking missed")
check(play(now_and_then(function()
	Signals.Hit.fire(
		{ humanoid = b.Character:FindFirstChildOfClass("Humanoid"), root = H.rootOf(b), player = b },
		a,
		1,
		"sword"
	)
end)) == R.Finish, "or hitting")
check(play(now_and_then(function()
	H.Roster.get(a).cooldowns.ability = H.now()
end)) == R.Finish, "or using an ability")
check(play(function(i)
	stroll(a, i)
end, R.FullSeconds / 2, true) == R.Finish // 2, "out early, then a still ghost: paid for the time alive")
Profiles.get(a).stars, Profiles.get(a).stats = saved, Profile.new().stats
Profiles.get(b).stars, Profiles.get(b).stats = bSaved, Profile.new().stats
table.clear(H.sent)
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
walk(R.FullSeconds, a, b)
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
walk(R.FullSeconds, a)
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
