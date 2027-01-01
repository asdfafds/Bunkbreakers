-- The queue lobby's practice corner: absent unless this is a queueing lobby, and it changes nothing in the game.
local process = require("@lune/process")
local H = require("../harness")
local check, step, send, Config = H.check, H.step, H.send, H.Config
local SIZE = Config.CellSize
local Vector3 = H.Vector3

local function corner()
	return H.workspace:FindFirstChild("LobbyPractice")
end
local function count(name)
	local n = 0
	for _, child in corner():GetChildren() do
		if child.Name == name and not child.Destroyed then
			n += 1
		end
	end
	return n
end
local function hits()
	local list = {}
	for _, message in H.sent do
		if message.name == "HitConfirmed" then
			table.insert(list, message.args[1])
		end
	end
	return list
end
local function cells(x, y, z)
	return Vector3.new(x, y, z) * SIZE
end
local north, east = Vector3.new(0, 0, -1), Vector3.new(1, 0, 0)

local a = H.join(1)
local function use(aim)
	step(0.3)
	send(a, "LobbyPractice", aim)
end

-- Off: no corner, and the request does nothing.
step(1)
H.moveTo(a, cells(-4, 39, -4))
use(north)
check(not corner() and #hits() == 0, "nothing while servers are off")

local Services = H.load(H.server.ServerServices)
local Servers = H.load(H.server.Features.Servers)
local backend = Services.fake(Services.fakeStore(), H.now, "lobby")
H.Round.held = false
Servers.lobby(backend)
step(60)
check(H.Round.held and corner() ~= nil, "the corner appears once queueing works")

local inventory = H.Roster.get(a).inventory
local clay = inventory.blocks.clay
H.moveTo(a, cells(-4, 39, -4))
use(north)
check(#hits() == 1, "a dummy can be hit")
send(a, "LobbyPractice", north)
check(#hits() == 1, "cooldown")
for _, junk in { 5, "north", {}, Vector3.new(0 / 0, 0, 0) } do
	use(junk)
end
use(nil)
use(Vector3.new(0, 0, 1))
check(#hits() == 1, "junk or facing away hits nothing")
H.moveTo(a, cells(2, 39, -4))
use(north)
check(hits()[2] < hits()[1], "more armor, less damage")

-- Bridging: only from up on the strip.
H.moveTo(a, cells(0, 39, 0))
use(east)
H.moveTo(a, cells(5, 39, -2))
use(east)
check(count("PracticeBlock") == 0, "no blocks away from the strip or from the floor")
H.moveTo(a, cells(5, 40, -3))
use(east)
check(count("PracticeBlock") == 1, "a block is laid from the ledge")
use(east)
check(count("PracticeBlock") == 1, "no second block out of reach")
H.moveTo(a, cells(5, 40, -2))
use(east)
check(count("PracticeBlock") == 2, "then the next one")
local World = H.load(H.server.World)
check(not World.at({ x = 5, y = 39, z = -2 }), "not a match block")
check(inventory == H.Roster.get(a).inventory and inventory.blocks.clay == clay, "inventory untouched")
step(5)
check(count("PracticeBlock") == 0, "blocks clear themselves")

-- Someone underneath keeps the space free.
local b = H.join(2)
H.moveTo(b, cells(5, 39, -2))
use(east)
check(count("PracticeBlock") == 0, "no block inside a player")

H.workspace:SetAttribute("QueueLobby", false)
step(0.5)
check(corner() == nil or corner().Destroyed, "cleared away when queueing stops")

print("lobby_practice: ok")
process.exit(0)
