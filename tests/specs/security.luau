-- One test per exploit that was fixed.
local process = require("@lune/process")
local H = require("../harness")
local Vector3, check, step, send, moveTo, Grid = H.Vector3, H.check, H.step, H.send, H.moveTo, H.Grid
local World, Signals = H.load(H.server.World), H.load(H.server.Signals)

H.Round.setMode("solos")
local a, b = H.join(1), H.join(2)
step(H.Config.Match.CountdownSeconds + 1)
local teamB = H.Round.teamOf(b)

-- Breaking through a wall that leaves an air gap around the target
local clay = { x = 0, y = 1, z = 7 }
check(World.place(clay, "clay", teamB), "target placed")
local wall = H.newInstance("Part")
wall.Position = Vector3.new(0, 3, 15)
H.methods.Raycast = function()
	return { Instance = wall, Position = wall.Position }
end
moveTo(a, Vector3.new(0, 4, 9))
send(a, "Break", H.vec(clay))
check(World.at(clay).hp == 20, "cannot break through a wall")
local own
for _, part in H.workspace.Blocks:GetChildren() do
	if H.near(part.Position, Grid.toWorld(clay)) then
		own = part
	end
end
H.methods.Raycast = function()
	return { Instance = own, Position = own.Position }
end
step(1)
send(a, "Break", H.vec(clay))
check(World.at(clay) == nil or World.at(clay).hp < 20, "a block in view can be broken")
H.methods.Raycast = function()
	return nil
end

-- Flooding Equip and SelectKit does not redo the work for every message, and the last value still arrives
local changes = 0
Signals.InventoryChanged.on(function(player)
	if player == a then
		changes += 1
	end
end)
step(1)
for i = 1, 1000 do
	send(a, "Equip", if i % 2 == 0 then "sword" else "tools")
end
send(a, "Equip", "clay")
check(changes == 1, `equip flood announced {changes} times`)
step(0.3)
check(changes == 2 and H.Roster.get(a).equipped == "clay", "latest equip announced once")

local late = H.join(3)
local lateChanges = 0
Signals.InventoryChanged.on(function(player)
	if player == late then
		lateChanges += 1
	end
end)
for i = 1, 1000 do
	send(late, "SelectKit", if i % 2 == 0 then "gust" else "mender")
end
step(0.3)
check(lateChanges == 2 and H.Roster.get(late).kit == "gust", `kit flood announced {lateChanges} times`)
for _ = 1, 100 do
	send(late, "SelectKit", "gust")
end
check(lateChanges == 2, "same kit again does nothing")

-- An ability that does nothing cannot be retried every message
local state = H.Roster.get(a)
state.kit = "mender"
send(a, "UseAbility", Vector3.new(1, 0, 0)) -- full health, so nothing to heal
a.Character.Humanoid.Health = 50
send(a, "UseAbility", Vector3.new(1, 0, 0))
check(a.Character.Humanoid.Health == 50, "retry is throttled")
step(0.5)
send(a, "UseAbility", Vector3.new(1, 0, 0))
check(a.Character.Humanoid.Health == 85, "and works shortly after")

-- Leaving mid-fight hands the loot to the attacker; leaving untouched does not
local victimState = H.Roster.get(b)
victimState.inventory.resources.red = 5
victimState.lastHitBy, victimState.lastHitAt = a.UserId, H.now()
local before = state.inventory.resources.red
H.leave(b)
check(state.inventory.resources.red == before + 5, "combat logging still drops to the attacker")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
