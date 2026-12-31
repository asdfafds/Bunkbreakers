--!strict
-- Soul orbs: the paths, and who can collect what.
local process = require("@lune/process")
local Config = require("../../src/shared/Config")
local Map = require("../../src/shared/Maps/Updraft")
local OrbPath = require("../../src/shared/Rules/OrbPath")
local H = require("../harness")
local check, step = H.check, H.step

-- Paths ----------------------------------------------------------------------
local size = Config.CellSize
local region = OrbPath.region(Map.Bounds, size)
check(region.high < require("../../src/shared/Maps/Lobby").Box.min.y * size, "never up at the lobby")
local towerCorner = 3.5 * size * math.sqrt(2)
local seeds = { 1, 2, 3, OrbPath.MaxSeed, 0 }
for i = 1, 500 do
	table.insert(seeds, i * 4294967)
end
for _, seed in seeds do
	local path, twin = OrbPath.new(region, seed), OrbPath.new(region, seed)
	local lastX, lastY, lastZ = OrbPath.at(path, 0)
	for i = 1, 40 do
		local x, y, z = OrbPath.at(path, i * 0.5)
		local tx, ty, tz = OrbPath.at(twin, i * 0.5)
		check(x == tx and y == ty and z == tz, "both sides get the same path")
		check(x > Map.Bounds.min.x * size and x < Map.Bounds.max.x * size, "x in bounds")
		check(z > Map.Bounds.min.z * size and z < Map.Bounds.max.z * size, "z in bounds")
		check(y > size / 2 and y < Map.Bounds.max.y * size, "above the islands, in bounds")
		check(math.sqrt(x * x + z * z) > towerCorner, "not inside the tower")
		check(math.sqrt((x - lastX) ^ 2 + (y - lastY) ^ 2 + (z - lastZ) ^ 2) < 2.5, "drifts gently")
		lastX, lastY, lastZ = x, y, z
	end
end
local a1, a2 = OrbPath.new(region, 1), OrbPath.new(region, 2)
check(math.abs(a1.x - a2.x) + math.abs(a1.z - a2.z) > 1, "neighbouring seeds differ")

-- In a match -----------------------------------------------------------------
local Ghosts, Round, Roster = H.load(H.server.Ghosts), H.Round, H.Roster

local function lastOrbs(player)
	for i = #H.sent, 1, -1 do
		local message = H.sent[i]
		if message.name == "Effect" and message.to == player and message.args[1] == "SoulOrbs" then
			return message.args[2]
		end
	end
	return nil
end
local function orbAt(info)
	local x, y, z = OrbPath.at(OrbPath.new(region, info.seed), H.now() - info.start)
	return H.Vector3.new(x, y, z)
end
local function silver(player)
	return Roster.get(player).inventory.resources.silver
end
local function notices(player)
	local count = 0
	for _, message in H.sent do
		if message.name == "Notice" and message.to == player and string.find(message.args[1], "ghost") then
			count += 1
		end
	end
	return count
end

Round.setMode("trios")
local players = {}
for id = 1, 12 do
	players[id] = H.join(id)
end
step(Config.Match.CountdownSeconds + 1)
check(Round.phase() == "Playing", "match started")

local byTeam = {}
for _, player in players do
	local team = Round.teamOf(player)
	byTeam[team] = byTeam[team] or {}
	table.insert(byTeam[team], player)
end
local mine, theirs = byTeam.Red, byTeam.Blue
local dead, mate1, mate2, enemy = mine[1], mine[2], mine[3], theirs[1]
check(lastOrbs(dead) == nil, "no orbs without a ghost")

-- Knock one player out for good and make them a ghost.
Round.breakBed("Red", enemy)
dead.Character.Humanoid.Health = 0
step(3.5)
check(Round.activeTeam(dead) == nil, "out of the match")
local root = (Ghosts.get(dead) :: any).root -- made by Features/GhostLife
root.Position = H.Vector3.new(0, 500, 0)
local silverBefore = { silver(mate1), silver(mate2), silver(enemy), silver(dead) }
step(0.2)
local first = lastOrbs(dead)
check(first and #first.orbs == Config.Ghosts.OrbCount, "a full set for the ghost")
for _, player in players do
	check(player == dead or lastOrbs(player) == nil, "only ghosts are told")
end

-- Not close enough
local target = first.orbs[1]
root.Position = orbAt(target) + H.Vector3.new(0, Config.Ghosts.OrbRadius + 3, 0)
step(0.1)
check(silver(mate1) == silverBefore[1], "too far to collect")

-- Collected: each living teammate gets the full amount
root.Position = orbAt(target)
step(0.1)
root.Position = H.Vector3.new(0, 500, 0)
check(silver(mate1) == silverBefore[1] + Config.Ghosts.OrbSilver, "first teammate paid")
check(silver(mate2) == silverBefore[2] + Config.Ghosts.OrbSilver, "second teammate paid in full")
check(silver(enemy) == silverBefore[3], "enemies get nothing")
check(silver(dead) == silverBefore[4], "the ghost gets nothing")
local after = lastOrbs(dead)
check(after.taken == target.id and #after.orbs == Config.Ghosts.OrbCount - 1, "orb gone, once")
check(notices(mate1) == 1, "told once")

-- A second orb straight away pays, but is not announced yet
root.Position = orbAt(after.orbs[1])
step(0.1)
root.Position = H.Vector3.new(0, 500, 0)
check(silver(mate1) == silverBefore[1] + 2 * Config.Ghosts.OrbSilver, "paid again")
check(notices(mate1) == 1, "no spam")
step(9)
check(notices(mate1) == 2, "the rest is announced later")

-- It comes back
step(Config.Ghosts.OrbRespawnSeconds)
check(#lastOrbs(dead).orbs == Config.Ghosts.OrbCount, "respawned")

-- A ghost can't pick up from generators
for _, spot in H.Map.Generators do
	root.Position = H.Grid.standing(spot.cell)
	local before = table.clone(Roster.get(dead).inventory.resources)
	step(Config.Generators.red.Interval + 1)
	for resource, count in Roster.get(dead).inventory.resources do
		check(count == before[resource], `ghost picked up {resource}`)
	end
end

-- A junk position collects nothing
local held = silver(mate1)
root.Position = H.Vector3.new(0 / 0, 0 / 0, 0 / 0)
step(0.2)
root.Position = H.Vector3.new(math.huge, 0, 0)
step(0.2)
check(silver(mate1) == held, "bad positions")

-- A ghost that stops being one stops seeing them
Ghosts.set(dead, nil)
step(0.2)
check(#lastOrbs(dead).orbs == 0, "cleared")
local count = #H.sent
step(2)
for i = count + 1, #H.sent do
	check(not (H.sent[i].name == "Effect" and H.sent[i].args[1] == "SoulOrbs"), "quiet with no ghosts")
end

-- Nobody to pay: the orb stays
Ghosts.set(enemy, { player = enemy, team = "Nobody", root = root })
root.Position = H.Vector3.new(0, 500, 0)
step(0.2)
local set = lastOrbs(enemy)
root.Position = orbAt(set.orbs[1])
step(0.1)
check(lastOrbs(enemy) == set, "left where it is")

-- Leaving, then the end of the match, clear everything
root.Position = H.Vector3.new(0, 500, 0)
H.leave(mate2)
step(0.2)
for _ = 1, Config.Match.HardEndAt + 60 do
	if Round.phase() ~= "Playing" then
		break
	end
	step(1)
end
step(0.1)
check(Round.phase() ~= "Playing", "match over")
check(#lastOrbs(enemy).orbs == 0, "cleared at the end even if still listed as a ghost")
check(#H.warnings == 0, table.concat(H.warnings, "\n"))

print("soul orbs: ok")
process.exit(0)
