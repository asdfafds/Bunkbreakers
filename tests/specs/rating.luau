-- The ranked rating: the maths, a long season of simulated matches, and who the server moves and when.
local process = require("@lune/process")
local H = require("../harness")
local check, step, Config = H.check, H.step, H.Config
local R = Config.Ranked

local Rules = H.load(H.shared.Rules.Rating)
local Profiles, Signals = H.load(H.server.Profiles), H.load(H.server.Signals)

-- The maths ------------------------------------------------------------------
check(Rules.expected(1000, 1000) == 0.5, "equals expect half")
check(math.abs(Rules.expected(1400, 1000) - 10 / 11) < 1e-9, "the scale")
check(Rules.score(2, 1) == 1 and Rules.score(1, 2) == 0 and Rules.score(1, 1) == 0.5, "scores")
local even = { { average = 1000, score = 1 } }
check(Rules.change(1000, even, R.NewMatches) == R.K / 2, "an even win")
check(Rules.change(1000, even, 0) == R.NewK / 2, "new players move faster")
check(Rules.change(1000, { even[1], even[1], even[1] }, R.NewMatches) == R.K / 2, "three rivals move no further")
check(Rules.change(1000, {}, 0) == 0, "no rivals, no change")
check(Rules.apply(5, -32) == 0, "never below nothing")

-- A season ---------------------------------------------------------------------
math.randomseed(7)
local people = {}
for i = 1, 300 do
	people[i] = { skill = 600 + math.random() * 800, rating = 1000, played = 0 }
end
for _ = 1, 400 do -- rounds; everyone plays once in each
	for i = #people, 2, -1 do
		local j = math.random(i)
		people[i], people[j] = people[j], people[i]
	end
	local at = 1
	while at <= #people do
		local sides, size = math.random(2, 4), math.random(1, 4)
		if at + sides * size - 1 > #people then
			break
		end
		local teams = {}
		for t = 1, sides do
			local members, ratings, skill = {}, {}, 0
			for s = 1, size do
				members[s] = people[at]
				ratings[s] = people[at].rating
				skill += people[at].skill / size
				at += 1
			end
			-- The more skilled usually, but not always, finish higher.
			local luck = -math.log(-math.log(math.random() * 0.999998 + 1e-6)) * 400 / math.log(10)
			teams[t] = { members = members, average = Rules.average(ratings), place = skill + luck }
		end
		for _, team in teams do
			local rivals = {}
			for _, other in teams do
				if other ~= team then
					table.insert(rivals, { average = other.average, score = Rules.score(team.place, other.place) })
				end
			end
			for _, one in team.members do
				one.rating = Rules.apply(one.rating, Rules.change(team.average, rivals, one.played))
				one.played += 1
			end
		end
	end
end
table.sort(people, function(a, b)
	return a.skill < b.skill
end)
local mean, low, high, top = 0, 0, 0, 0
local sx, sy, sxy, sxx, syy = 0, 0, 0, 0, 0
for i, one in people do
	mean += one.rating / #people
	if i <= 75 then
		low += one.rating / 75
	elseif i > 225 then
		high += one.rating / 75
	end
	sx += one.skill
	sy += one.rating
	sxy += one.skill * one.rating
	sxx += one.skill ^ 2
	syy += one.rating ^ 2
end
local n = #people
top = (n * sxy - sx * sy) / math.sqrt((n * sxx - sx * sx) * (n * syy - sy * sy))
print(`season: mean {math.floor(mean)}, bottom quarter {math.floor(low)}, top quarter {math.floor(high)}, r {top}`)
check(top > 0.85, `ratings sort by skill, r = {top}`)
check(high - low > 200, "and spread out")
check(math.abs(mean - 1000) < 40, `the average stays put, {mean}`)

-- The server -------------------------------------------------------------------
local function phase()
	return H.Round.phase()
end
local function waitFor(wanted)
	for _ = 1, 3000 do
		if phase() == wanted or (wanted == "Lobby" and phase() ~= "Playing" and phase() ~= "Ended") then
			return
		end
		step(0.5)
	end
	error(`never got to {wanted}`)
end
local nextId = 0
local players = {}
-- Four solo players at 1000, none of them new, in a fresh match.
local function fresh(ranked)
	for _, player in players do
		if player.Parent then
			H.leave(player)
		end
	end
	step(Config.Match.EndedSeconds + 1)
	H.Round.ranked = ranked
	H.Round.setMode("solos") -- the lobby vote may have changed it
	players = {}
	for i = 1, 4 do
		nextId += 1
		players[i] = H.join(nextId)
	end
	step(1)
	for _, player in players do
		local data = Profiles.get(player)
		data.rating, data.ranked = 1000, R.NewMatches
	end
	waitFor("Playing")
	check(H.Round.teamOf(players[4]) ~= nil and not H.Round.isPractice(), "four play")
	return players[1], players[2], players[3], players[4]
end
-- Bed gone and dead: out for good.
local function knockOut(victim, by)
	H.Round.breakBed(H.Round.teamOf(victim), by)
	H.Roster.get(victim).protectedUntil = 0
	H.Roster.get(victim).lastHitBy = nil
	victim.Character.Humanoid.Health = 0
	victim.Character.Humanoid.Died:Fire()
end
local function rating(player)
	local data = Profiles.get(player)
	return data and data.rating
end
-- Reads what was written even after the profile has been released.
local written = {}
Signals.ProfileChanged.on(function(player, data)
	written[player] = { data.rating, data.ranked }
end)

-- A whole match: out in turn, and each result lands as its team goes out.
local a, b, c, d = fresh(true)
step(R.MinSeconds + 1)
knockOut(d, a)
check(rating(d) == 1000 - R.K / 2, `last place at once, got {rating(d)}`)
check(d:GetAttribute("RankBefore") == 1000 and d:GetAttribute("RankAfter") == rating(d), "attributes")
check(rating(a) == 1000, "nobody else yet")
H.leave(d)
check(written[d][1] == 1000 - R.K / 2 and written[d][2] == R.NewMatches + 1, "leaving after being out changes nothing")
knockOut(c, a)
knockOut(b, a)
check(phase() == "Ended", "over")
check(rating(c) < 1000 and rating(b) > 1000 and rating(a) == 1000 + R.K / 2, "by finishing order")
check(rating(a) > rating(b) and rating(b) > rating(c), "in order")
check(Profiles.get(a).ranked == R.NewMatches + 1, "counted once")

-- Leaving while still in it is a loss, written before release.
a, b, c, d = fresh(true)
check(a:GetAttribute("RankBefore") == nil and a:GetAttribute("RankAfter") == nil, "no stale result")
for _, player in { b, c } do
	player:SetAttribute("RankBefore", 1)
	player:SetAttribute("RankAfter", 2)
end
Signals.MatchStarted.fire(true)
check(b:GetAttribute("RankBefore") == nil and c:GetAttribute("RankAfter") == nil, "cleared when nothing will count")
Signals.MatchStarted.fire(false)
step(R.MinSeconds + 1)
H.leave(a)
check(written[a] and written[a][1] == 1000 - R.K / 2 and written[a][2] == R.NewMatches + 1, "a leaver loses")
check(a:GetAttribute("RankAfter") == 1000 - R.K / 2, "and was told")

-- Time runs out with several standing: they finish level.
a, b, c, d = fresh(true)
step(R.MinSeconds + 1)
knockOut(d, a)
step(Config.Match.HardEndAt - R.MinSeconds - 5)
waitFor("Ended")
check(phase() == "Ended", "timed out")
check(rating(a) == rating(b) and rating(b) == rating(c) and rating(a) > 1000, "survivors level")

-- Over within a minute: nobody moves.
a, b, c, d = fresh(true)
knockOut(d, a)
knockOut(c, a)
knockOut(b, a)
check(phase() == "Ended", "over quickly")
for _, player in { a, b, c, d } do
	check(rating(player) == 1000 and Profiles.get(player).ranked == R.NewMatches, "a false start")
end

-- Out early in a match that goes on: settled once the minute has passed.
a, b, c, d = fresh(true)
knockOut(d, a)
check(rating(d) == 1000, "not yet")
step(R.MinSeconds + 1)
check(rating(d) == 1000 - R.K / 2, "now")
check(Profiles.get(d).ranked == R.NewMatches + 1, "once")

-- Casual matches and practice never count.
a, b, c, d = fresh(false)
step(R.MinSeconds + 1)
knockOut(d, a)
H.leave(c)
check(rating(d) == 1000 and rating(a) == 1000 and written[c] == nil, "casual")
fresh(true)
Signals.MatchStarted.fire(true)
step(R.MinSeconds + 1)
H.leave(players[1])
check(written[players[1]] == nil, "practice")

-- Floor.
a, b, c, d = fresh(false)
H.Round.ranked = true
for _, player in { a, b, c, d } do
	Profiles.get(player).rating = 3
end
Signals.MatchStarted.fire(false)
step(R.MinSeconds + 1)
knockOut(d, a)
check(rating(d) == 0, "floor")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
