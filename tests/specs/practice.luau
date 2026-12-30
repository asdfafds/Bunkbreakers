-- Practice activities: what is accepted, the bridging timer, bots, bed rounds and handing over to a real match.
local process = require("@lune/process")
local H = require("../harness")
local check, step, send, Grid, Config, Map = H.check, H.step, H.send, H.Grid, H.Config, H.Map
local World, Signals = H.load(H.server.World), H.load(H.server.Signals)
local Course = H.load(H.shared.Rules.PracticeCourse)

local function last(name)
	for i = #H.sent, 1, -1 do
		if H.sent[i].name == name then
			return H.sent[i].args[1]
		end
	end
	return nil
end

-- Before the real module is added: activities must work with no bots at all.
local realBots = H.server:FindFirstChild("Bots")
if realBots then
	realBots:Destroy()
end

-- Live rules need two players, so let the start see one player twice: one member, one team.
local a = H.join(1)
local getPlayers = H.methods.GetPlayers
H.methods.GetPlayers = function()
	return { a, a }
end
step(Config.Match.CountdownSeconds + 1)
H.methods.GetPlayers = getPlayers
check(H.Round.isPractice(), "practice match")
check(last("Practice").kind == "free", "starts in free")

local team = H.Round.teamOf(a)
local base = H.baseOf(team)
local enemy = if team == "Red" then "Blue" else "Red"
local enemyBase = H.baseOf(enemy)
local function inventory()
	return H.Roster.get(a).inventory
end
local function set(...)
	step(1.1)
	send(a, "SetPractice", ...)
end

-- Junk is refused
for _, junk in
	{ { nil }, { 5 }, { {} }, { "lobby" }, { "pvp", "insane" }, { "beds", 3 }, { "pvp", {} }, { "beds", "steel" } }
do
	set(table.unpack(junk))
	check(last("Practice").kind == "free", "junk accepted")
end
set("pvp", "hard")
check(last("Practice").noBots, "says there are no bots")
send(a, "SetPractice", "bridging")
check(last("Practice").kind == "pvp", "cooldown ignored")

local stub = H.newInstance("ModuleScript", "Bots")
stub.File = "tests/stubs/PracticeBot.luau"
stub.Parent = H.server
local Bots = H.load(stub)

-- Bridging: unlimited clay, timed from leaving the island to landing elsewhere
H.moveTo(a, H.Vector3.new(0, 40, 0))
set("bridging")
check(H.near(H.rootOf(a).Position, Grid.standing(base.spawn)), "taken to own base")
check(inventory().blocks.clay == Config.Practice.ClayStock, "clay stocked")
local edge = Course.inFront(base, 5)
edge.y = 0
H.moveTo(a, Grid.toWorld(edge) + H.Vector3.new(0, 5, 0))
step(1)
send(a, "Place", H.vec(edge), "clay")
step(0.2)
check(World.at(edge) ~= nil, "bridge block placed")
check(inventory().blocks.clay == Config.Practice.ClayStock, "clay refilled")
check(last("Practice").blocks == 1, "blocks counted")
local gap = Course.inFront(base, 8)
H.moveTo(a, Grid.toWorld(gap) + H.Vector3.new(0, 5, 0))
step(2)
check(last("Practice").elapsed > 0, "timer running")
H.moveTo(a, Grid.standing(base.spawn))
step(0.2)
check(last("Practice").elapsed == nil, "back home cancels the run")
H.moveTo(a, Grid.toWorld(gap) + H.Vector3.new(0, 5, 0))
step(3)
H.moveTo(a, H.Vector3.new(0, 60, 22))
step(0.2)
check(last("Practice").last == nil, "flying over the middle is not touching it")
H.moveTo(a, Grid.standing({ x = 0, y = 1, z = 7 }))
step(0.2)
local first = last("Practice").best
check(first and first > 3 and first < 4, `best time, got {first}`)
set("bridging")
check(World.at(edge) == nil, "reset clears the bridge")
check(last("Practice").blocks == 0 and last("Practice").best == first, "best kept, count cleared")
check(H.near(H.rootOf(a).Position, Grid.standing(base.spawn)), "reset returns you")
H.moveTo(a, Grid.toWorld(gap) + H.Vector3.new(0, 5, 0))
step(1)
H.moveTo(a, Grid.standing(enemyBase.spawn))
step(0.2)
check(last("Practice").best < first, "another base also finishes, and best improves")

-- Dying brings you back quickly, even with no bed
H.Round.breakBed(team, a)
a.Character.Humanoid.Health = 0
step(Config.Practice.RespawnSeconds + 0.3)
check(H.Round.isPractice() and H.Round.activeTeam(a) == team, "respawned without a bed")
check(inventory().blocks.clay == Config.Practice.ClayStock, "loadout after respawn")

-- PvP: a fighter near you, kills and deaths, a new bot each time
set("pvp", "hard")
local request = Bots.requests[#Bots.requests]
check(request.role == "fighter" and request.level == "hard" and request.team == enemy, "fighter request")
check(Bots.count() == 1 and H.Round.bedUp(team), "one bot, bed back")
local id = next(Bots.alive)
step(0.2)
Bots.alive[id].humanoid.Health = 0
step(1)
check(last("Practice").kills == 1 and Bots.count() == 0, "kill scored")
step(Config.Practice.BotRespawnSeconds)
check(Bots.count() == 1, "next bot")
a.Character.Humanoid.Health = 0
step(0.2)
check(last("Practice").deaths == 1 and Bots.count() == 0, "death scored")
step(Config.Practice.RespawnSeconds + 1.5)
check(Bots.count() == 1, "bot again after respawn")

-- Beds: covered bed, a defender, timed, rebuilt
set("beds", "brick")
request = Bots.requests[#Bots.requests]
check(Bots.count() == 1 and request.role == "defender" and request.home ~= nil, "one defender")
check(inventory().owned.pickaxe, "tools given")
check(H.near(H.rootOf(a).Position, Grid.standing(Course.inFront(enemyBase, 4))), "placed by the bed")
local bed = enemyBase.bed[1]
local function above(n)
	return { x = bed.x, y = bed.y + n, z = bed.z }
end
check(World.at(above(1)).kind == "brick" and World.at(above(2)).kind == "lumber", "layers")
check(World.at(above(3)).kind == "clay", "outer layer")
step(2)
World.damage(above(1), 1e9, team)
H.Round.breakBed(enemy, a)
check(last("Practice").last >= 2 and last("Practice").best == last("Practice").last, "bed time recorded")
step(Config.Practice.RebuildSeconds + 0.3)
check(H.Round.bedUp(enemy) and World.at(bed).kind == "bed", "bed rebuilt")
check(World.at(above(1)).kind == "brick", "cover rebuilt")
set("beds", "clay")
check(World.at(above(1)).kind == "clay" and World.at(above(2)) == nil, "lighter cover replaces heavy")
set("free")
check(World.at(above(1)) == nil and World.at(bed).kind == "bed" and Bots.count() == 0, "free is clean")

-- A real opponent: practice ends after a warning, and nothing carries over
set("pvp")
local b = H.join(2)
send(b, "SetPractice", "beds")
check(last("Practice").kind == "pvp", "spectator refused")
step(Config.Practice.OpponentNoticeSeconds + 0.5)
check(H.Round.phase() == "Ended" and Bots.count() == 0, "practice over")
send(a, "SetPractice", "pvp")
check(Bots.count() == 0, "refused after the end")
step(Config.Match.EndedSeconds + Config.Match.CountdownSeconds + 2)
check(H.Round.phase() == "Playing" and not H.Round.isPractice(), "real match")
send(a, "SetPractice", "pvp")
send(b, "SetPractice", "beds")
step(1)
check(Bots.count() == 0, "refused in a real match")
check(last("Practice") == nil, "menu cleared")
H.Round.breakBed(H.Round.teamOf(a), b)
a.Character.Humanoid.Health = 0
step(0.3)
check(H.Round.phase() == "Ended", "no free respawns in a real match")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
