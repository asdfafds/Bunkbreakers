-- Saved progress: what everyone starts with, and that every change goes through one door.
local process = require("@lune/process")
local H = require("../harness")
local check = H.check
local Profiles, Signals = H.load(H.server.Profiles), H.load(H.server.Signals)

local changes = 0
Signals.ProfileChanged.on(function()
	changes += 1
end)
local function sent(player)
	local count = 0
	for _, message in H.sent do
		if message.name == "Profile" and message.to == player then
			count += 1
		end
	end
	return count
end

local player = H.join(1)
local data = Profiles.get(player)
check(data and data.stars == 0 and data.stats.wins == 0, "a new player starts from nothing")
local before = sent(player)
check(before >= 1, "they are told their progress on joining")

check(
	Profiles.update(player, function(d)
		d.stars += 5
		return nil
	end),
	"an update goes through"
)
check(Profiles.get(player).stars == 5 and sent(player) == before + 1 and changes == 1, "and is sent and announced")
check(not Profiles.update(player, function()
	return false
end), "a refused change says so")
check(sent(player) == before + 1 and changes == 1, "and is not sent")

H.send(player, "Ready")
check(sent(player) == before + 2, "asking again gets it again")
H.leave(player)
check(Profiles.get(player) == nil, "forgotten when they leave")
check(not Profiles.update(player, function()
	return nil
end), "nothing can change after that")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
