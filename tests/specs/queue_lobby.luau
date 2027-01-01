-- The match-server feature on the real game, as a lobby: nothing changes while it is off, and once on, players
-- queue instead of playing here.
local process = require("@lune/process")
local H = require("../harness")
local check, step, send = H.check, H.step, H.send

local Servers = H.load(H.server.Features.Servers)
local Services = H.load(H.server.ServerServices)

local function states(player)
	local list = {}
	for _, message in H.sent do
		if message.name == "QueueState" and message.to == player then
			table.insert(list, message.args[1])
		end
	end
	return list
end
local function last(player)
	local list = states(player)
	return list[#list]
end

-- Off: a normal match, and not a word about queues.
local a, b = H.join(1), H.join(2)
send(a, "Ready")
send(a, "Queue", "casual")
step(H.Config.Match.CountdownSeconds + 1)
check(H.Round.phase() == "Playing", "the ordinary match starts")
check(#states(a) == 0 and not H.Round.held, "no queue while off")
H.leave(b)
step(H.Config.Match.EndedSeconds + 2)
check(H.Round.phase() == "Waiting", "back in the lobby")

local store = Services.fakeStore()
local backend, fake = Services.fake(store, H.now, "lobby")
Servers.lobby(backend)
b = H.join(2)
step(60)
check(H.Round.held and H.Round.phase() == "Waiting", "the lobby server plays no matches of its own")
check(last(a).enabled and last(a).status == "idle", "the button is offered")

send(a, "Queue", 5)
send(a, "Queue", "nonsense")
send(a, "Queue", "leave")
check(last(a).status == "idle", "junk does nothing")
send(a, "VoteMode", "solos")
step(1.1)
send(a, "Queue", "casual")
check(last(a).status == "queued", "queued")
step(1.1)
send(a, "Queue", "leave")
check(last(a).status == "idle", "left")
step(1.1)
send(a, "Queue", "casual")
send(b, "Queue", "casual")
step(60)
check(#fake.teleports >= 1, "sent to a match server")
local record = store.maps.matches[fake.teleports[1].reservedId].value
check(record.mode == "solos" or record.mode == "doubles", "the mode came from the lobby vote")

-- The store fails: this server plays its own matches again.
local c = H.join(3)
H.leave(a)
H.leave(b)
store.down = true
step(100)
check(not H.Round.held and last(c).enabled == false, "matchmaking is withdrawn")
check(H.Round.phase() == "Waiting" or H.Round.phase() == "Playing", "local play")
H.join(4)
step(H.Config.Match.CountdownSeconds + 2)
check(H.Round.phase() == "Playing", "a local match starts")
store.down = false
step(60)
check(last(c).enabled, "and matchmaking returns")

check(not table.find(H.warnings, "Signal listener failed"), "no listener errors")
for _, warning in H.warnings do
	check(not warning:find("Signal listener") and not warning:find("Feature "), warning)
end
process.exit(0)
