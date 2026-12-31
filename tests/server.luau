-- Plays whole matches with the real server scripts. Run with: lune run tests/server
local process = require("@lune/process")
local H = require("./harness")
local Vector3, Config, Grid, Map, Roster, Round = H.Vector3, H.Config, H.Grid, H.Map, H.Roster, H.Round
local workspace, step, join, leave, send, moveTo = H.workspace, H.step, H.join, H.leave, H.send, H.moveTo
local rootOf, baseOf, vec, lastState, check, near = H.rootOf, H.baseOf, H.vec, H.lastState, H.check, H.near

-- A full match ------------------------------------------------------------------
local a, b = join(1), join(2)
check(rootOf(a).Position.Y > 100, "players wait in the lobby")
send(a, "Place", Vector3.new(0, 1, 20), "clay") -- ignored before the match
send(a, "SelectKit", "gust")
send(a, "SelectKit", "nonsense")
check(Roster.get(a).kit == "gust", "kit choice")
step(Config.Match.CountdownSeconds + 1)
check(lastState().phase == "Playing", "match started")
local teamA, teamB = Round.teamOf(a), Round.teamOf(b)
check(teamA and teamB and teamA ~= teamB, "different teams")
local baseA, baseB = baseOf(teamA), baseOf(teamB)
check(near(rootOf(a).Position, Grid.standing(baseA.spawn)), "spawned in own base")

send(a, "SelectKit", "mender")
check(Roster.get(a).kit == "gust", "kit is locked during a match")

-- Generator and shop
moveTo(a, Grid.standing(baseA.generator))
step(14)
check(Roster.get(a).inventory.resources.silver >= 13, "collected silver")
moveTo(a, Vector3.new(0, 30, 0))
send(a, "Buy", "clay")
check(Roster.get(a).inventory.blocks.clay == 16, "cannot buy from far away")
moveTo(a, Grid.standing(baseA.shop))
send(a, "Buy", "clay")
check(Roster.get(a).inventory.blocks.clay == 32, "bought clay")
check(Roster.get(a).inventory.resources.silver >= 0, "never in debt")
send(a, "Buy", { "junk" })
send(a, "Buy", nil)

-- Building: the first cell off the front of an island, 9 studs from the player
local edge = { x = baseA.bed[1].x, y = 0, z = baseA.bed[1].z }
local out = { x = -math.sign(edge.x), z = -math.sign(edge.z) }
edge.x += out.x * 5
edge.z += out.z * 5
moveTo(a, Grid.toWorld(edge) + Vector3.new(0, 5, 0))
step(1)
send(a, "Place", vec(edge), "clay")
check(Roster.get(a).inventory.blocks.clay == 31, "placed a block")
step(1)
send(a, "Place", vec(edge), "clay")
check(Roster.get(a).inventory.blocks.clay == 31, "refused block is not charged")
step(1)
send(a, "Place", vec(edge) + Vector3.new(0, 20, 0), "clay")
send(a, "Place", Vector3.new(0 / 0, 0, 0), "clay")
send(a, "Place", vec(edge), "bed")
send(a, "Place", "junk", 5)
check(Roster.get(a).inventory.blocks.clay == 31, "bad requests ignored")

-- Beds
local bedA, bedB = baseA.bed[1], baseB.bed[1]
moveTo(a, Grid.toWorld(bedA) + Vector3.new(0, 5, 0))
for _ = 1, 20 do
	step(0.3)
	send(a, "Break", vec(bedA))
end
local function bedUp(team)
	for _, info in lastState().teams do
		if info.id == team then
			return info.bed
		end
	end
	return nil
end
check(bedUp(teamA), "cannot break your own bed")
moveTo(a, Grid.toWorld(bedB) + Vector3.new(0, 5, 0))
for _ = 1, 50 do
	send(a, "Break", vec(bedB)) -- no time passes, so only the first counts
end
check(bedUp(teamB), "break cooldown holds")

-- Kill with the bed up: they come back, and the killer takes their silver
Roster.get(b).inventory.resources.silver = 25
local function kill(killer, victim)
	local limit = 0
	while victim.Character.Humanoid.Health > 0 do
		moveTo(killer, rootOf(victim).Position + Vector3.new(0, 0, 5))
		send(killer, "Swing", Vector3.new(0, 0, -1), "sword")
		send(killer, "Swing", Vector3.new(0, 0, -1), "sword") -- spam is ignored
		step(0.5)
		limit += 1
		check(limit < 60, "kill took too long")
	end
	return limit
end
local silverBefore = Roster.get(a).inventory.resources.silver
moveTo(b, Vector3.new(0, 30, 0))
step(4)
local swings = kill(a, b)
check(swings == 8, `wood sword on cloth should need 8 hits, took {swings}`)
check(Roster.get(a).inventory.resources.silver >= silverBefore + 25, "killer takes resources")
check(lastState().members["2"].status == "respawning", "respawning")
step(Config.Match.RespawnSeconds + 0.5)
check(Round.activeTeam(b) == teamB, "came back")
check(near(rootOf(b).Position, Grid.standing(baseB.spawn)), "respawned at base")

-- Spawn protection
moveTo(a, rootOf(b).Position + Vector3.new(0, 0, 5))
send(a, "Swing", Vector3.new(0, 0, -1), "sword")
check(b.Character.Humanoid.Health == 100, "spawn protection")

-- Vent and ability
moveTo(a, Grid.standing(Map.Vents[1]))
step(0.1)
check(rootOf(a).AssemblyLinearVelocity.Y == Config.VentSpeed, "vent launches")
moveTo(a, Vector3.new(0, 60, 0))
rootOf(a).AssemblyLinearVelocity = Vector3.zero
send(a, "UseAbility", Vector3.new(1, 0, 0))
check(rootOf(a).AssemblyLinearVelocity.Y > 0, "gust launches")
rootOf(a).AssemblyLinearVelocity = Vector3.zero
send(a, "UseAbility", Vector3.new(1, 0, 0))
check(rootOf(a).AssemblyLinearVelocity.Y == 0, "ability cooldown")
Roster.get(b).kit = "bulwark"
moveTo(b, Grid.standing(baseB.bed[1]) + Vector3.new(0, 0, 0))
local before = #workspace.Blocks:GetChildren()
send(b, "UseAbility", vec(baseB.bed[1]))
check(#workspace.Blocks:GetChildren() > before, "rampart places blocks")
Roster.get(b).kit = "mender"
Roster.get(b).cooldowns.ability = 0
b.Character.Humanoid.Health = 50
send(b, "UseAbility", Vector3.new(1, 0, 0))
check(b.Character.Humanoid.Health == 85, "mend heals")

-- Bed broken, final kill, win, reset
moveTo(a, Grid.toWorld(bedB) + Vector3.new(0, 5, 0))
for _ = 1, 8 do
	step(0.3)
	send(a, "Break", vec(bedB))
end
check(not bedUp(teamB), "bed broken")
moveTo(b, Vector3.new(0, -60, 0)) -- into the void
step(0.2)
check(lastState().phase == "Ended" and lastState().winner == teamA, "last team wins")
step(Config.Match.EndedSeconds + 0.5)
check(#workspace.Blocks:GetChildren() == 0, "blocks cleared")
check(rootOf(a).Position.Y > 100 and rootOf(b).Position.Y > 100, "back in the lobby")

-- Second match, late joiner, and a rival leaving
step(Config.Match.CountdownSeconds + 1)
check(lastState().phase == "Playing", "second match starts")
check(Roster.get(a).inventory.blocks.clay == 16, "fresh inventory")
local late = join(3)
step(1)
check(Round.teamOf(late) == nil and rootOf(late).Position.Y > 100, "late joiner waits in the lobby")
send(late, "Place", vec(edge), "clay")
leave(b)
check(lastState().phase == "Ended", "leaving ends a two-player match")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
print("server match test passed")
process.exit(0)
