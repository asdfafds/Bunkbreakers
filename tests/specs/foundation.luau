-- Bots as targets, the hammer, blasts, modes and the feature hooks.
local process = require("@lune/process")
local H = require("../harness")
local check, step, send = H.check, H.step, H.send
local Targets, World, Signals = H.load(H.server.Targets), H.load(H.server.World), H.load(H.server.Signals)

local started = 0
Signals.MatchStarted.on(function()
	started += 1
end)
H.Round.setMode("solos")
local players = {}
for id = 1, 6 do
	players[id] = H.join(id)
end
step(H.Config.Match.CountdownSeconds + 1)
check(started == 1, "MatchStarted fired")
local playing = 0
for _, player in players do
	if H.Round.teamOf(player) then
		playing += 1
	end
end
check(playing == 4, `solos seats four, got {playing}`)

local a
for _, player in players do
	if H.Round.teamOf(player) then
		a = player
	end
end
-- The bot
local humanoid, root = H.newInstance("Humanoid"), H.newInstance("Part")
humanoid.Health, humanoid.MaxHealth = 100, 100
root.Position, root.AssemblyLinearVelocity = H.Vector3.new(0, 100, 5), H.Vector3.zero
Targets.addBot(-1, function()
	return {
		id = -1,
		name = "Bot",
		team = "Nobody",
		humanoid = humanoid,
		root = root,
		armor = 4,
		isProtected = false,
		hitBy = function() end,
	}
end)
H.moveTo(a, H.Vector3.new(0, 100, 0))
send(a, "Swing", H.Vector3.new(0, 0, 1), "sword")
check(math.abs(humanoid.Health - (100 - 15 * 0.57)) < 1e-4, "sword damage")
humanoid.Health = 100
step(1)
send(a, "Equip", "hammer")
send(a, "Swing", H.Vector3.new(0, 0, 1), "hammer")
check(humanoid.Health == 100, "no hammer owned, no hit")
H.Roster.get(a).inventory.owned.hammer = true
send(a, "Equip", "clay")
send(a, "Swing", H.Vector3.new(0, 0, 1), "hammer")
send(a, "Swing", H.Vector3.new(0, 0, 1), "sword")
send(a, "Swing", H.Vector3.new(0, 0, 1))
check(humanoid.Health == 100, "only the weapon in hand can hit")
send(a, "Equip", "hammer")
send(a, "Swing", H.Vector3.new(0, 0, 1), "hammer")
check(math.abs(humanoid.Health - (100 - 22 * 1.15 * 0.57)) < 1e-4, "hammer bonus")

-- A blast clears weak blocks and leaves bedrock and the map
check(World.place({ x = 1, y = 1, z = 7 }, "clay", "Red"), "clay placed")
check(World.place({ x = 2, y = 1, z = 7 }, "bedrock", "Red"), "bedrock placed")
World.blast(H.Vector3.new(3, 3, 21), 3, 130, "Blue")
check(World.at({ x = 1, y = 1, z = 7 }) == nil, "clay gone")
check(World.at({ x = 2, y = 1, z = 7 }).hp == 500, "bedrock untouched")
check(World.at({ x = 1, y = 0, z = 7 }).kind == "map", "ground untouched")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
