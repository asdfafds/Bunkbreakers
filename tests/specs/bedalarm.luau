-- The Bed Alarm: island footprints, sides, who is warned and how often.
local process = require("@lune/process")
local H = require("../harness")
local check, step, send = H.check, H.step, H.send
local Targets = H.load(H.server.Targets)
local Island = H.load(H.shared.Rules.Island)
local Config, Map = H.Config, H.Map

-- Footprints and sides, for all four bases ------------------------------------
local islands = {}
for _, base in Map.Bases do
	local island = Island.new(Map.Boxes, base.bed, Map.Bounds, Config.Alarm.Margin, Config.Alarm.Headroom)
	islands[base.team] = island
	check(#island.areas == 1, `{base.team} has its own island`)
	local f = island.forward
	-- Forward points at the middle, right is to the right of it.
	local expected = { front = { f.x, f.z }, back = { -f.x, -f.z }, right = { -f.z, f.x }, left = { f.z, -f.x } }
	for side, way in expected do
		local point = { x = island.bed.x + way[1] * 4, y = 1, z = island.bed.z + way[2] * 4 }
		check(Island.contains(island, point), `{base.team} {side} is on the island`)
		check(Island.side(island, point) == side, `{base.team} {side}, got {Island.side(island, point)}`)
		local x, z = Island.direction(island, side)
		check(math.abs(x - way[1]) < 1e-6 and math.abs(z - way[2]) < 1e-6, `{side} direction`)
	end
	check(not Island.contains(island, { x = 0, y = 1, z = 0 }), "the middle is not part of it")
	check(Island.contains(island, { x = base.spawn.x, y = 6, z = base.spawn.z }), "a little above counts")
	check(not Island.contains(island, { x = base.spawn.x, y = 30, z = base.spawn.z }), "far above does not")
	check(not Island.contains(island, { x = base.spawn.x, y = -9, z = base.spawn.z }), "far below does not")
end
-- Red looks down -z from its bed, so its right hand side is +x. A bridge end just off the edge counts.
check(islands.Red.forward.z == -1, "Red faces the middle")
check(Island.side(islands.Red, { x = 6, y = 1, z = 28 }) == "right", "Red right is +x")
check(Island.contains(islands.Red, { x = 0, y = 1, z = 22 }), "margin")
check(not Island.contains(islands.Red, { x = 0, y = 1, z = 20 }), "past the margin")
-- Boxes joined to the home box belong to the island, separate ones don't.
local joined = Island.new({
	{ min = { x = 0, y = 0, z = 10 }, max = { x = 4, y = 0, z = 14 } },
	{ min = { x = 5, y = 0, z = 10 }, max = { x = 8, y = 2, z = 14 } },
	{ min = { x = 20, y = 0, z = 10 }, max = { x = 24, y = 0, z = 14 } },
}, { { x = 2, y = 1, z = 12 } }, { min = { x = -30, y = 0, z = -30 }, max = { x = 30, y = 0, z = 30 } }, 0, 4)
check(#joined.areas == 2, "connected boxes only")

-- The server ----------------------------------------------------------------
H.Round.setMode("doubles")
local players = {}
for id = 1, 8 do
	players[id] = H.join(id)
end
step(Config.Match.CountdownSeconds + 1)

local teams = {}
for _, player in players do
	local team = H.Round.teamOf(player)
	teams[team] = teams[team] or {}
	table.insert(teams[team], player)
end
local a, mate = teams.Red[1], teams.Red[2]
local enemy, second = teams.Blue[1], teams.Green[1]

local function alarms()
	local list = {}
	for _, message in H.sent do
		if message.name == "Alarm" then
			table.insert(list, message)
		end
	end
	return list
end
local function clearSent()
	table.clear(H.sent)
end
-- Cells relative to the Red bed, which sits at (0, 1, 28.5) facing -z.
local function onRed(x, z)
	return H.Vector3.new(x, 1, 28.5 + z) * Config.CellSize
end
local middle = H.Vector3.new(0, 100, 0)
for _, player in players do
	if player.Character then
		H.moveTo(player, middle)
	end
end

H.moveTo(enemy, onRed(-5, 0))
step(1)
check(#alarms() == 0, "no upgrade, no alarm")

-- Buying at the shop, while the enemy is already there, warns straight away.
local shop = H.baseOf("Red").shop
H.moveTo(a, H.Grid.toWorld(shop))
local inventory = H.Roster.get(a).inventory
for resource in inventory.resources do
	inventory.resources[resource] = 100
end
clearSent()
send(a, "Buy", "alarm")
check(H.Round.upgradesOf("Red").alarm == 1, "bought")
step(0.5)
local got = alarms()
check(#got == 2, `both living Red players, got {#got}`)
for _, message in got do
	check(message.to == a or message.to == mate, "only teammates")
	check(message.args[1].side == "left", `left, got {message.args[1].side}`)
	check(message.args[1].several == false, "one enemy")
	check(H.near(message.args[1].position, onRed(-5, 0)), "where they crossed")
end

clearSent()
step(Config.Alarm.Cooldown + 2)
check(#alarms() == 0, "standing still does not repeat")

-- A second attacker still alerts
H.moveTo(second, onRed(0, -5))
step(0.5)
check(#alarms() == 2 and alarms()[1].args[1].several == true, "second attacker, several")
check(alarms()[1].args[1].side == "front", "front")

-- Hopping in and out is limited by the cooldown
H.moveTo(second, middle)
step(0.5)
clearSent()
H.moveTo(second, onRed(5, 0))
step(0.5)
check(#alarms() == 0, "cooldown")
H.moveTo(second, middle)
step(Config.Alarm.Cooldown)
H.moveTo(second, onRed(5, 0))
step(0.5)
check(#alarms() == 2 and alarms()[1].args[1].side == "right", "alerts again after the cooldown")

-- Back within the cooldown and staying: warned once, when the cooldown ends
H.moveTo(second, middle)
step(0.5)
H.moveTo(second, onRed(5, 0))
step(0.5)
clearSent()
step(Config.Alarm.Cooldown)
check(#alarms() == 2, `warned when the cooldown ends, got {#alarms()}`)
clearSent()
step(Config.Alarm.Cooldown)
check(#alarms() == 0, "and only once")

-- No island takes in another team's home or the middle, on any map
local Catalog = H.load(H.shared.Maps.Catalog)
for _, map in Catalog do
	for _, base in map.Bases do
		local island = Island.new(map.Boxes, base.bed, map.Bounds, Config.Alarm.Margin, Config.Alarm.Headroom)
		check(Island.contains(island, base.spawn), `{map.Id} {base.team}: own spawn is on the island`)
		for _, other in map.Bases do
			if other.team ~= base.team then
				check(not Island.contains(island, other.spawn), `{map.Id}: {base.team} island reaches {other.team}`)
			end
		end
	end
end

-- Teammates and bots
H.moveTo(enemy, middle)
H.moveTo(second, middle)
step(0.5)
clearSent()
H.moveTo(a, onRed(0, 4))
H.moveTo(mate, onRed(1, 4))
step(0.5)
check(#alarms() == 0, "teammates do not trigger it")

local humanoid, root = H.newInstance("Humanoid"), H.newInstance("Part")
humanoid.Health = 100
root.Position = onRed(0, 6)
local botTeam = "Yellow"
Targets.addBot(-7, function()
	return { id = -7, name = "Bot", team = botTeam, humanoid = humanoid, root = root, armor = 1, isProtected = false }
end)
step(0.5)
check(#alarms() == 2 and alarms()[1].args[1].side == "back", "bots count, from the back")

-- A ghost does not trigger it
local Ghosts = H.load(H.server.Ghosts)
Targets.removeBot(-7)
step(Config.Alarm.Cooldown)
clearSent()
Ghosts.set(enemy, { player = enemy, team = "Blue", root = enemy.Character.HumanoidRootPart })
H.moveTo(enemy, onRed(-5, 0))
step(0.5)
check(#alarms() == 0, "ghosts are ignored")
Ghosts.set(enemy, nil)
H.moveTo(enemy, middle)
step(0.5)

-- The bed being gone does not turn it off
H.Round.breakBed("Red", enemy)
clearSent()
H.moveTo(enemy, onRed(-5, 0))
step(0.5)
check(#alarms() == 2, "still works without a bed")

-- A dead teammate is not sent it
H.moveTo(enemy, middle)
step(Config.Alarm.Cooldown)
mate.Character.Humanoid.Health = 0
clearSent()
H.moveTo(enemy, onRed(-5, 0))
step(0.5)
check(#alarms() == 1 and alarms()[1].to == a, "living teammates only")

-- Reset: nothing is carried over, and the upgrade has to be bought again
for _, player in players do
	if player ~= a then
		H.leave(player)
	end
end
step(Config.Match.EndedSeconds + 2)
step(Config.Match.CountdownSeconds + 1)
clearSent()
step(1)
check(#alarms() == 0, "no alarm after a reset")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
