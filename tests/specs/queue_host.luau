-- The feature on the real game as a match server: one match with the planned map, mode and teams, and everyone
-- sent back.
local process = require("@lune/process")
local H = require("../harness")
local check, step = H.check, H.step

local Servers = H.load(H.server.Features.Servers)
local Services = H.load(H.server.ServerServices)

local store = Services.fakeStore()
local backend, fake = Services.fake(store, H.now, "match", "m1")
backend.update("matches", "m1", function()
	return {
		status = "go",
		kind = "casual",
		mode = "doubles",
		map = "Skyline",
		groups = { { players = { 1, 2 }, rating = 1000 }, { players = { 3 }, rating = 1000 } },
	}
end, 3600)
local host = Servers.match(backend)

local a = H.join(1)
step(30)
check(H.Round.phase() == "Waiting", "waits for its players")
check(H.Map.Id == "Skyline", "on the planned map")
check(not H.Round.setMap("Orbit"), "which a vote cannot change")
local b, c, d = H.join(2), H.join(3), H.join(9)
step(3)
check(H.Round.phase() == "Countdown", "then counts down")
step(H.Config.Match.CountdownSeconds)
check(H.Round.phase() == "Playing" and not H.Round.isPractice(), "and plays")
check(H.Round.mode().Id == "doubles", "in the planned mode")
check(H.Round.teamOf(a) == H.Round.teamOf(b) and H.Round.teamOf(a) ~= H.Round.teamOf(c), "the party is a team")
check(H.Round.teamOf(d) == nil, "the uninvited player is not seated")
local function home(id)
	for _, trip in fake.teleports do
		if trip.reservedId == nil and table.find(trip.players, id) then
			return true
		end
	end
	return false
end
check(home(9) and not home(1), "and is sent back")

H.leave(c)
step(H.Config.Match.EndedSeconds + 5)
check(H.Round.phase() == "Waiting", "no second match")
step(30)
check(home(1) and home(2), "everyone goes back to the lobby")
check(host.state == "home", "finished")
for _, warning in H.warnings do
	check(not warning:find("Signal listener") and not warning:find("Feature "), warning)
end
process.exit(0)
