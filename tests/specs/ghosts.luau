-- Ghost life: when one appears, what it can't do, how it flies and when it goes.
local process = require("@lune/process")
local H = require("../harness")
local Vector3, Config, Grid = H.Vector3, H.Config, H.Grid
local check, step, send, near = H.check, H.step, H.send, H.near
local Ghosts, Targets = H.load(H.server.Ghosts), H.load(H.server.Targets)
local Round, Roster = H.Round, H.Roster

H.Round.setMode("trios")
local players = {}
for id = 1, 8 do
	players[id] = H.join(id)
end
local function startMatch()
	step(Config.Match.CountdownSeconds + 0.5)
	check(Round.phase() == "Playing", "match started")
end
local function teamOf(team)
	local result = {}
	for _, player in players do
		if Round.teamOf(player) == team then
			table.insert(result, player)
		end
	end
	return result
end
-- Bed gone, then dead: a final death.
local function finalKill(player, at)
	if at then
		H.moveTo(player, at)
	end
	local team = Round.teamOf(player)
	if Round.bedUp(team) then
		for _, other in players do
			if Round.activeTeam(other) and Round.teamOf(other) ~= team then
				Round.breakBed(team, other)
				break
			end
		end
	end
	player.Character.Humanoid.Health = 0
end
local function ghostFolder()
	return #H.workspace.Ghosts:GetChildren()
end
local function lobby(player)
	return player.Character ~= nil and H.rootOf(player).Position.Y > 100
end
local function lastGhostState(player)
	for i = #H.sent, 1, -1 do
		if H.sent[i].name == "GhostState" and H.sent[i].to == player then
			return H.sent[i].args[1]
		end
	end
	return nil
end

startMatch()
local red, blue = teamOf("Red"), teamOf("Blue")
check(#red >= 2 and #blue >= 2, "teams of two")

-- Bed up: a normal death respawns, no ghost
red[1].Character.Humanoid.Health = 0
step(Config.Match.RespawnSeconds + 0.5)
check(Round.activeTeam(red[1]) == "Red" and ghostFolder() == 0, "respawned, not a ghost")
send(red[1], "GhostMove", Vector3.new(1, 0, 0)) -- the living can't use it

-- Final death with a teammate alive: ghost after the delay, above the spot
local spot = Vector3.new(10, 6, 20)
finalKill(red[1], spot)
step(Config.Ghosts.Delay - 0.5)
check(Ghosts.get(red[1]) == nil, "not before the delay")
check(lastGhostState(red[1]).returningIn == Config.Ghosts.Delay, "told it is coming")
send(red[1], "GhostMove", Vector3.new(1, 0, 0))
step(1)
local ghost = Ghosts.get(red[1])
check(ghost and ghost.team == "Red" and ghost.player == red[1], "registered")
check(Ghosts.all()[red[1]] == ghost, "listed")
check(near(ghost.root.Position, spot + Vector3.new(0, 4, 0)), "near where they died, unmoved")
check(red[1].Character == nil, "old body gone")
check(red[1].ReplicationFocus == ghost.root, "streams around the ghost")
check(lastGhostState(red[1]).active == true, "client told")
local model = H.workspace.Ghosts:FindFirstChild(`Ghost_{red[1].UserId}`)
check(model and model:FindFirstChildOfClass("Humanoid") == nil, "no humanoid")
local parts = 0
for _, part in model:GetDescendants() do
	if part.ClassName == "Part" then
		parts += 1
		check(part.Anchored and part.CanCollide == false, part.Name .. " collides")
		check(part.CanTouch == false and part.CanQuery == false, part.Name .. " can be touched or hit")
		check(part.Transparency > 0, part.Name .. " is solid")
	end
end
check(parts >= 5, "has a shape")

-- Flying
local function at()
	return Ghosts.get(red[1]).root.Position
end
local start = at()
send(red[1], "GhostMove", Vector3.new(1, 0, 0))
step(0.3)
check(math.abs(at().X - start.X - Config.Ghosts.Speed * 0.3) < 0.01, "moves at the set speed")
step(1)
check(at().X - start.X <= Config.Ghosts.Speed * 0.6, "a direction that isn't repeated stops")
start = at()
for _, bad in
	{
		Vector3.new(5, 0, 0),
		Vector3.new(1, 1, 0),
		Vector3.new(0 / 0, 0, 0),
		Vector3.new(math.huge, 0, 0),
		Vector3.new(0, -math.huge, 0),
		"east",
		7,
		{ X = 1 },
		true,
	}
do
	step(0.1)
	send(red[1], "GhostMove", bad)
	step(0.1)
end
send(red[1], "GhostMove", nil)
step(0.1)
check(near(at(), start), "bad directions ignored")
step(1)
send(red[1], "GhostMove", Vector3.new(0, 1, 0))
send(red[1], "GhostMove", Vector3.new(0, -1, 0)) -- too soon
step(0.1)
check(at().Y > start.Y, "rate limit keeps the first")
send(red[1], "GhostMove", Vector3.zero) -- stopping is never refused
start = at()
step(0.3)
check(near(at(), start), "stopped")
-- Clamped to the map
for _ = 1, 100 do
	send(red[1], "GhostMove", Vector3.new(0, 1, 0))
	step(0.2)
end
check(at().Y == H.Map.Bounds.max.y * Config.CellSize, "ceiling")
for _ = 1, 100 do
	send(red[1], "GhostMove", Vector3.new(-1, 0, 0))
	step(0.2)
end
check(at().X == H.Map.Bounds.min.x * Config.CellSize, "west edge")

-- Every other remote is refused
local enemy = blue[1]
local root = Ghosts.get(red[1]).root
root.Position = Grid.standing(H.baseOf("Red").shop)
H.moveTo(enemy, root.Position + Vector3.new(0, 0, 4))
step(Config.Combat.SpawnProtection)
local state = Roster.get(red[1])
state.inventory.resources.silver = 500
state.inventory.blocks.clay = 16
local health, blocks, kit = enemy.Character.Humanoid.Health, #H.workspace.Blocks:GetChildren(), state.kit
send(red[1], "Swing", Vector3.new(0, 0, 1), "sword")
send(red[1], "Buy", "sword2")
send(red[1], "Place", H.vec(Grid.toCell(root.Position - Vector3.new(0, 3, 6))), "clay")
send(red[1], "Place", Vector3.new(0, 1, 9), "clay")
send(red[1], "UseAbility", Vector3.new(1, 0, 0))
send(red[1], "SelectKit", if kit == "gust" then "mender" else "gust")
for _ = 1, 8 do
	step(0.3)
	send(red[1], "Break", H.vec(H.baseOf("Blue").bed[1]))
end
check(enemy.Character.Humanoid.Health == health, "no damage")
check(state.inventory.resources.silver == 500 and state.inventory.sword == 1, "no shopping")
check(#H.workspace.Blocks:GetChildren() == blocks and state.inventory.blocks.clay == 16, "no building")
check(state.kit == kit, "no kit change")
check(Targets.ofPlayer(red[1]) == nil and Round.activeTeam(red[1]) == nil, "not a target, not active")
-- No diamonds
local diamond
for _, spotInfo in H.Map.Generators do
	if spotInfo.resource == "diamond" then
		diamond = spotInfo.cell
		break
	end
end
state.inventory.resources.diamond = 0
root.Position = Grid.standing(diamond)
step(45)
check(state.inventory.resources.diamond == 0, "no pickups")

-- A second final death elsewhere: the void puts you over the middle
finalKill(blue[1], Vector3.new(0, -60, 60))
step(Config.Ghosts.Delay + 0.3)
check(near(Ghosts.get(blue[1]).root.Position, Vector3.new(0, 36, 0)), "void goes to the middle")

-- The last living teammate's final death takes the ghosts with it
local survivors = {}
for _, player in teamOf("Blue") do
	if player ~= blue[1] then
		table.insert(survivors, player)
	end
end
for _, player in survivors do
	finalKill(player)
end
step(2.5)
check(Ghosts.get(blue[1]) == nil and lobby(blue[1]), "blue ghost sent to the lobby")
check(lastGhostState(blue[1]).active == false, "client told it ended")
check(blue[1].ReplicationFocus == nil, "streaming focus handed back")
for _, player in survivors do
	check(Ghosts.get(player) == nil and lobby(player), "the last ones don't become ghosts")
end
check(Ghosts.get(red[1]) ~= nil, "other teams keep theirs")

-- Team wiped during the delay: no ghost at all
local green = teamOf("Green")
check(#green >= 2, "green has two")
finalKill(green[1])
step(1)
for i = 2, #green do
	finalKill(green[i])
end
step(Config.Ghosts.Delay + 2.5)
for _, player in green do
	check(Ghosts.get(player) == nil and lobby(player), "no ghost after a wipe")
end

-- Leaving mid-ghost
local leaver = red[1]
H.leave(leaver)
table.remove(players, table.find(players, leaver))
check(Ghosts.get(leaver) == nil and ghostFolder() == 0, "leaver's ghost removed")
step(1)

-- Match end and reset
if Round.phase() == "Playing" then
	for _, player in players do
		if Round.activeTeam(player) and Round.teamOf(player) ~= "Red" then
			finalKill(player)
		end
	end
end
step(Config.Match.EndedSeconds + 1)
check(Round.phase() ~= "Playing", "over")
startMatch()
red = teamOf("Red")
finalKill(red[1])
step(Config.Ghosts.Delay + 0.3)
check(Ghosts.get(red[1]), "ghost in the second match")
-- The last enemies leave, which ends the match: the ghost goes too
for _, player in table.clone(players) do
	if Round.teamOf(player) ~= "Red" then
		H.leave(player)
		table.remove(players, table.find(players, player))
	end
end
check(Round.phase() == "Ended", "match ended")
check(Ghosts.get(red[1]) == nil and ghostFolder() == 0 and lobby(red[1]), "match end removes ghosts")

-- Leaving during the delay
step(Config.Match.EndedSeconds + 0.5)
for id = 11, 14 do
	table.insert(players, H.join(id))
end
startMatch()
red = teamOf("Red")
check(#red >= 2, "red pair")
finalKill(red[1])
H.leave(red[1])
step(Config.Ghosts.Delay + 1)
check(Ghosts.get(red[1]) == nil and ghostFolder() == 0, "no ghost for someone who left")

-- The Studio doorway does nothing on a live server
check(H.load(H.server.GhostDebug).force(red[2]) == false, "debug is Studio only")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
