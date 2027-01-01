-- The red diamond generator over a whole match, and teammates handing red diamonds to each other.
local process = require("@lune/process")
local H = require("../harness")
local Generator = require("../../src/shared/Rules/Generator")
local Shop = require("../../src/shared/Rules/Shop")
local check, step, send = H.check, H.step, H.send
local Config = H.Config
local Ghosts = H.load(H.server.Ghosts)

local players = {}
for id = 1, 8 do
	players[id] = H.join(id)
end

local function startMatch()
	for _ = 1, 600 do
		if H.Round.phase() == "Playing" then
			return
		end
		step(1)
	end
	error("no match started")
end

local function red(player)
	return H.Roster.get(player).inventory.resources.red
end

local function pad()
	for _, spot in H.Map.Generators do
		if spot.resource == "red" then
			return H.Grid.toWorld(spot.cell)
		end
	end
	error("no red pad")
end

local function padText(resource)
	for _, part in H.workspace.Map:GetChildren() do
		if part.Name == "Generator" and part:GetAttribute("Resource") == resource then
			return part:FindFirstChildOfClass("BillboardGui"):FindFirstChildOfClass("TextLabel").Text
		end
	end
	error(`no {resource} pad`)
end

-- A whole match with one player standing in the middle and taking everything ------------------
startMatch()
local collector = players[1]
check(H.Round.teamOf(collector), "collector is playing")
H.moveTo(collector, pad())
step(0.1)
check(padText("red") == "Red Diamond 0/3\nNext in 39s", `red label: {padText("red")}`)
check(padText("diamond") == "Diamond 0/4\nNext in 19s", `diamond label: {padText("diamond")}`)
check(padText("silver"):find("Next") == nil, "no countdown on silver")

local times, seen = {}, 0
while H.Round.phase() == "Playing" do
	step(1)
	while H.Round.phase() == "Playing" and red(collector) > seen do
		seen += 1
		times[seen] = H.Round.time()
	end
end
local function at(n)
	return if times[n] then string.format("%d:%02d", times[n] // 60, times[n] // 1 % 60) else "never"
end
local armorPrice = Shop.ById.armor5.Cost
print(`red diamonds in a full match, one collector: {seen}; 3rd at {at(3)}, armor ({armorPrice}) at {at(armorPrice)}`)
check(seen >= 30 and seen <= 32, `expected about 31 in 15 minutes, got {seen}`)
check(times[1] > 39 and times[1] < 42, `first after 40 seconds, got {times[1]}`)
check(Generator.intervalAt(Config.Generators.red, Config.Match.HardEndAt - 1) == 19, "19 seconds in the last stretch")
check(times[armorPrice], `one collector can afford Red Diamond armor in a match: {seen} made, it costs {armorPrice}`)

-- Nobody collecting: the pad stops at its cap and says so.
step(Config.Match.EndedSeconds + 1)
startMatch()
step(200)
check(padText("red") == "Red Diamond 3/3\nFull", `full label: {padText("red")}`)

-- Giving ------------------------------------------------------------------------------------
local byTeam = {}
for _, player in players do
	local team = H.Round.teamOf(player)
	byTeam[team] = byTeam[team] or {}
	table.insert(byTeam[team], player)
end
local a, b = byTeam.Red[1], byTeam.Red[2]
local enemy = byTeam.Blue[1]
local home = H.Vector3.new(0, 30, 60)
local function huddle()
	H.moveTo(a, home)
	H.moveTo(b, home + H.Vector3.new(5, 0, 0))
	H.moveTo(enemy, home + H.Vector3.new(0, 0, 5))
end
huddle()
H.Roster.get(a).inventory.resources.red = 10
H.Roster.get(b).inventory.resources.red = 2
H.Roster.get(enemy).inventory.resources.red = 0

local function total()
	local sum = 0
	for _, player in players do
		sum += red(player)
	end
	return sum
end
local start = total()

local function rejected(label, from, to, count)
	step(1) -- clear the cooldown, so only the request itself can be at fault
	local before, after = red(from), #H.sent
	send(from, "GiveRed", to, count)
	check(red(from) == before and total() == start, `{label}: diamonds moved`)
	for i = after + 1, #H.sent do
		check(H.sent[i].name ~= "Inventory" and H.sent[i].name ~= "Notice", `{label}: something was sent`)
	end
end

local nan = 0 / 0
for label, count in
	{
		zero = 0,
		negative = -1,
		["huge negative"] = -1e300,
		fraction = 0.5,
		["one and a half"] = 1.5,
		NaN = nan,
		infinity = math.huge,
		["minus infinity"] = -math.huge,
		huge = 1e300,
		["more than held"] = 11,
		string = "1",
		boolean = true,
		table = { 1 },
	}
do
	rejected(`count {label}`, a, b.UserId, count)
end
rejected("no count", a, b.UserId, nil)
for label, to in
	{
		nan = nan,
		infinity = math.huge,
		fraction = b.UserId + 0.5,
		unknown = 999,
		name = "P2",
		table = { b.UserId },
		instance = b,
	}
do
	rejected(`receiver {label}`, a, to, 1)
end
rejected("no receiver", a, nil, 1)
rejected("to yourself", a, a.UserId, 1)
rejected("to an enemy", a, enemy.UserId, 1)
rejected("from an enemy with none", enemy, a.UserId, 1)

H.moveTo(b, home + H.Vector3.new(Config.GiveRadius + 0.5, 0, 0))
rejected("too far", a, b.UserId, 1)
H.moveTo(b, H.Vector3.new(nan, nan, nan))
rejected("receiver at NaN", a, b.UserId, 1)
huddle()

Ghosts.set(a, { player = a, team = "Red", root = H.rootOf(a) })
rejected("giver is a ghost", a, b.UserId, 1)
Ghosts.set(a, nil)
Ghosts.set(b, { player = b, team = "Red", root = H.rootOf(b) })
rejected("receiver is a ghost", a, b.UserId, 1)
Ghosts.set(b, nil)

-- A good gift, told to both, with both inventories resent
step(1)
H.moveTo(b, home + H.Vector3.new(Config.GiveRadius, 0, 0))
local mark = #H.sent
send(a, "GiveRed", b.UserId, 1)
check(red(a) == 9 and red(b) == 3 and total() == start, "gave one")
local told, resent = {}, {}
for i = mark + 1, #H.sent do
	local message = H.sent[i]
	if message.name == "Notice" then
		told[message.to] = message.args[1]
	elseif message.name == "Inventory" then
		resent[message.to] = true
	end
end
check(told[a] == `You gave 1 Red Diamond to {b.DisplayName}`, `giver told: {told[a]}`)
check(told[b] == `{a.DisplayName} gave you 1 Red Diamond`, `receiver told: {told[b]}`)
check(resent[a] and resent[b], "inventories resent")

-- Rate limit: a burst moves one gift only
send(a, "GiveRed", b.UserId, 1)
send(a, "GiveRed", b.UserId, 1)
check(red(a) == 9 and total() == start, "rate limited")
step(Config.GiveCooldown + 0.1)
send(a, "GiveRed", b.UserId, 9)
check(red(a) == 0 and red(b) == 12 and total() == start, "gave all")
rejected("nothing left", a, b.UserId, 1)
step(1)
send(b, "GiveRed", a.UserId, 12)
check(red(a) == 12 and red(b) == 0 and total() == start, "and back")

-- Waiting to respawn: neither end works
huddle()
b.Character.Humanoid.Health = 0
start = total()
rejected("receiver is respawning", a, b.UserId, 1)
H.Roster.get(b).inventory.resources.red = 4
start = total()
rejected("giver is respawning", b, a.UserId, 1)
step(Config.Match.RespawnSeconds + 1)
huddle()
step(1)
send(b, "GiveRed", a.UserId, 4)
check(red(a) == 16 and total() == start, "works again after respawn")

-- Out for good
H.Round.breakBed("Red", enemy)
b.Character.Humanoid.Health = 0
start = total()
rejected("receiver is out", a, b.UserId, 1)
H.Roster.get(b).inventory.resources.red = 1
start = total()
rejected("giver is out", b, a.UserId, 1)

-- Gone from the server, and between matches
H.leave(b)
table.remove(players, table.find(players, b))
start = total()
step(1)
send(a, "GiveRed", b.UserId, 1)
check(red(a) == 16, "receiver left")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
