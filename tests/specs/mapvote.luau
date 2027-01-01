-- The map vote: what is offered, how it is decided, and when the world is swapped.
local process = require("@lune/process")
local H = require("../harness")
local Config, check, step, send, join, leave = H.Config, H.check, H.step, H.send, H.join, H.leave
local Round, Vector3 = H.Round, H.Vector3

local Rules = H.load(H.shared.Rules.MapVote)
local HudLayout = H.load(H.shared.Rules.HudLayout)
local Catalog = H.load(H.shared.Maps.Catalog)
local ids = {}
for _, map in Catalog do
	table.insert(ids, map.Id)
end

-- Rules -----------------------------------------------------------------------
for i = 1, 300 do
	local last = ids[i % #ids + 1]
	local offer = Rules.offer(ids, last, 3, math.random)
	check(#offer == 3 and not table.find(offer, last), "three maps, not the last one")
	check(offer[1] ~= offer[2] and offer[2] ~= offer[3] and offer[1] ~= offer[3], "no repeats")
end
check(#Rules.offer({ "a", "b", "c" }, "a", 3, math.random) == 3, "too few maps: the last one comes back")
check(#Rules.offer({ "a" }, "a", 3, math.random) == 1, "one map")
local offer = { "a", "b", "c" }
local all = { "a", "b", "c", "d" }
check(Rules.isChoice(offer, "a") and Rules.isChoice(offer, "random"), "choices")
for _, junk in { "d", "", 1, true, {}, 0 / 0 } do
	check(not Rules.isChoice(offer, junk), "junk is no choice")
end
check(Rules.decide(all, offer, {}, nil, 0) == nil, "nothing played, nobody voted: stay")
check(Rules.decide(all, offer, {}, "b", 0) == "c" and Rules.decide(all, offer, {}, "d", 0.9) == "a", "rotation")
check(Rules.decide(all, offer, { "b", "b", "a" }, "d", 0) == "b", "majority")
check(Rules.decide(all, offer, { "a", "c" }, "d", 0) == "a", "tie, low roll")
check(Rules.decide(all, offer, { "a", "c" }, "d", 0.99) == "c", "tie, high roll")
for _, roll in { 0, 0.3, 0.6, 0.999 } do
	check(Rules.decide(all, offer, { "random" }, "b", roll) ~= "b", "random is never the last map")
end

for _, size in { { 360, 740 }, { 375, 812 }, { 667, 375 }, { 812, 375 }, { 1920, 1080 } } do
	local place = HudLayout.lobby(size[1], size[2], 0, 0)
	check(place.left + place.width <= size[1], `card fits {size[1]} wide`)
	check(place.y - place.height / 2 >= 0 and place.y + place.height / 2 <= size[2], `card fits {size[2]} tall`)
	check(place.wide == (size[1] >= 531), "tabs only when narrow")
end
check(HudLayout.lobby(1920, 1080, 400, 500).y == 626, "clears the chat like the kit picker")

-- In a match -------------------------------------------------------------------
local COUNTDOWN = Config.Match.CountdownSeconds
local LOCK = Config.MapVote.LockSeconds
local MIN = Config.Match.MinPlayers

local swaps = 0
local realSetMap = Round.setMap
Round.setMap = function(id)
	swaps += 1
	return realSetMap(id)
end

local function state(to)
	for i = #H.sent, 1, -1 do
		local message = H.sent[i]
		if message.name == "MapVotes" and message.to == to then
			return message.args[1]
		end
	end
	return nil
end
local function vote(player, choice)
	step(0.4)
	send(player, "VoteMap", choice)
end
local function mapId()
	return H.Map.Id
end

local a = join(1)
send(a, "Ready")
local first = state(a)
check(#first.offer == 3 and first.locked == nil and first.fixed == nil, "offer on arrival")
local pick = if first.offer[1] ~= mapId() then first.offer[1] else first.offer[2]
vote(a, pick)
check(state(a).mine == pick and state(a).counts[pick] == 1 and state(a).leading == pick, "counted")
local notOffered
for _, id in ids do
	if not table.find(first.offer, id) then
		notOffered = id
		break
	end
end
for _, junk in { notOffered, "Nowhere", "", 7, true, { pick }, 0 / 0, math.huge, Vector3.zero } do
	vote(a, junk)
end
vote(a, nil)
check(state(a).mine == pick and state(a).counts[pick] == 1, "junk ignored")
vote(a, "random")
check(state(a).mine == "random" and state(a).counts[pick] == 0, "one vote, changeable")
send(a, "VoteMap", pick)
check(state(a).mine == "random", "spamming is rate limited")
vote(a, pick)

local before = mapId()
for i = 2, MIN do
	join(i)
end
step(1)
check(Round.phase() == "Countdown", "counting down")
for _ = 1, 4 do
	vote(a, "random")
	vote(a, pick)
end
check(swaps == 0 and mapId() == before, "voting never swaps")

local b = H.services.Players:GetPlayers()[2]
vote(b, pick)
step(COUNTDOWN - LOCK - (COUNTDOWN - Round.countdown()) + 0.3)
check(state(a).locked == pick and mapId() == pick and swaps == 1, "locked and swapped once")
check(Round.countdown() > LOCK - 1, "with time to spare")
vote(a, "random")
check(state(a).mine == pick, "no voting after the lock")

-- Late joiner and leaver while locked
local late = join(50)
send(late, "Ready")
check(state(late).locked == pick, "late joiner sees the lock")
leave(late)
check(state(a).locked == pick, "a leaver does not reopen the vote")

-- The countdown is called off, then starts again
local others = H.services.Players:GetPlayers()
for i = #others, 2, -1 do
	leave(others[i])
end
step(0.5)
check(Round.phase() == "Waiting" and state(a).locked == nil and mapId() == pick, "reopened")
check(state(a).counts[pick] == 1, "the leaver's vote is gone")
for i = 2, MIN do
	join(10 + i)
end
step(COUNTDOWN + 1)
check(Round.phase() == "Playing" and mapId() == pick and swaps == 1, "same map, no second swap")
check(H.lastState().map == pick, "clients are told")
local second = state(a)
check(second.mine == nil and second.locked == nil, "votes cleared")
check(not table.find(second.offer, pick), "the map just played is not offered")
vote(a, second.offer[1])
check(state(a).mine == second.offer[1] or state(a).mine == nil, "vote during a match")
check(state(a).counts[second.offer[1]] == 0, "no voting during a match")

-- Second match, nobody voting: on to the next map
local function endMatch()
	local list = H.services.Players:GetPlayers()
	for i = #list, 2, -1 do
		leave(list[i])
	end
	step(Config.Match.EndedSeconds + 1)
	check(Round.phase() == "Waiting", "back to the lobby")
end
endMatch()
check(mapId() == pick, "no swap before the lock")
for i = 2, MIN do
	join(20 + i)
end
step(COUNTDOWN + 1)
local expected = ids[table.find(ids, pick) % #ids + 1]
check(Round.phase() == "Playing" and mapId() == expected and swaps == 2, `rotated to {expected}`)

-- StudioMap is never overridden
endMatch()
H.methods.IsStudio = function()
	return true
end
H.workspace:SetAttribute("StudioMap", expected)
for i = 2, MIN do
	join(30 + i)
end
step(COUNTDOWN + 1)
check(Round.phase() == "Playing" and mapId() == expected and swaps == 2, "StudioMap kept")
send(a, "Ready")
check(state(a).fixed == expected, "clients are told it is fixed")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
