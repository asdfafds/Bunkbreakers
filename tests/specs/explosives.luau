-- TNT and fireballs: placement, blasts, knockback, team protection and abusive requests.
local process = require("@lune/process")
local H = require("../harness")
local check, step, send, V = H.check, H.step, H.send, H.Vector3
local Config, Roster, Round = H.Config, H.Roster, H.Round
local World, Signals = H.load(H.server.World), H.load(H.server.Signals)
local Rules = H.load(H.shared.Rules.Explosives)
local TNT, FIREBALL = Config.Items.tnt, Config.Items.fireball

-- Pure rules
check(Rules.direction(0 / 0, 0, 1) == nil, "NaN")
check(Rules.direction(math.huge, 0, 0) == nil, "infinity")
check(Rules.direction(0, 0, 0) == nil, "zero")
check(Rules.push(V.zero, V.new(20, 0, 0), 11, 75, 0.5) == nil, "out of range")
local push = Rules.push(V.zero, V.new(5, 0, 0), 11, 75, 0.5)
check(push.X > 0 and push.Y > 0 and push.Magnitude <= 75, "away and up")
check(Rules.push(V.zero, V.zero, 11, 75, 0.5).Y > 0, "at the centre goes straight up")

H.Round.setMode("doubles")
local players = {}
for id = 1, 8 do
	players[id] = H.join(id)
end
step(Config.Match.CountdownSeconds + 1)
step(Config.Combat.SpawnProtection + 1)

local byTeam = {}
for _, player in players do
	local team = Round.teamOf(player)
	byTeam[team] = byTeam[team] or {}
	table.insert(byTeam[team], player)
end
local me, mate, foe, other = byTeam.Red[1], byTeam.Red[2], byTeam.Blue[1], byTeam.Blue[2]
check(me and mate and foe and other, "two red and two blue")

local function explosives()
	return #H.workspace.Explosives:GetChildren()
end
local function park()
	for i, player in players do
		H.moveTo(player, V.new(90 + i * 8, 60, 90))
	end
end
local function calm(player)
	H.rootOf(player).AssemblyLinearVelocity = V.zero
	player.Character.Humanoid.Health = 100
end
local function give(player, id, count)
	Roster.get(player).inventory.items[id] = count
end
local function held(player, id)
	return Roster.get(player).inventory.items[id]
end

park()
-- Red's island: the floor is cell y = 0, so a root stands at y = 4.5.
H.moveTo(me, V.new(0, 4.5, 99))
local forward = V.new(0, 0, -1)

-- Refused requests
send(me, "UseItem", "tnt", forward)
check(explosives() == 0, "none owned")
give(me, "tnt", 5)
for _, aim in { V.new(0 / 0, 0, 1), V.new(math.huge, 0, 0), V.zero, "north", 5, {} } do
	send(me, "UseItem", "tnt", aim)
end
send(me, "UseItem", "tnt", nil)
send(me, "UseItem", "apple", forward)
send(me, "UseItem", {}, forward)
check(explosives() == 0 and held(me, "tnt") == 5, "bad requests spend nothing")

H.moveTo(me, V.new(0, 45, 99))
send(me, "UseItem", "tnt", forward)
check(explosives() == 0 and held(me, "tnt") == 5, "nowhere to put it in mid air")
H.moveTo(me, V.new(0, 4.5, 99))

-- One TNT, however fast it is asked for
for _ = 1, 20 do
	send(me, "UseItem", "tnt", forward)
end
check(explosives() == 1 and held(me, "tnt") == 4, "cooldown holds against spam")
local placed = H.workspace.Explosives:GetChildren()[1]
check(H.near(placed.Position, V.new(0, 3, 93)), `two cells ahead, got {placed.Position}`)

-- Blocks, bed, bedrock and the map
check(World.place({ x = 1, y = 1, z = 31 }, "clay", "Blue"), "clay")
check(World.place({ x = -1, y = 1, z = 31 }, "bedrock", "Blue"), "bedrock")
check(World.at({ x = 0, y = 1, z = 29 }).kind == "bed", "the bed is in range")
H.moveTo(mate, V.new(3, 4.5, 93))
H.moveTo(foe, V.new(-3, 4.5, 93))
for _, player in { me, mate, foe } do
	calm(player)
end
step(TNT.FuseSeconds - 0.5)
check(explosives() == 1, "fuse still burning")
step(0.6)
check(explosives() == 0, "exploded")
check(World.at({ x = 1, y = 1, z = 31 }) == nil, "clay blown up")
check(World.at({ x = -1, y = 1, z = 31 }).hp == Config.Blocks.bedrock.Hp, "bedrock immune")
check(World.at({ x = 0, y = 1, z = 29 }).hp == Config.Blocks.bed.Hp, "bed immune")
check(World.at({ x = 0, y = 0, z = 31 }).kind == "map", "map immune")
check(me.Character.Humanoid.Health == 100, "thrower is not hurt")
check(mate.Character.Humanoid.Health == 100, "teammate is not hurt")
local health = foe.Character.Humanoid.Health
local distance = (V.new(-3, 4.5, 93) - V.new(0, 3, 93)).Magnitude
local expected = TNT.Damage * (1 - distance / (TNT.RadiusCells * 3 + 3)) * 0.95
check(math.abs(health - (100 - expected)) < 1e-4, `falloff, got {100 - health} want {expected}`)
for _, player in { me, mate, foe } do
	check(H.rootOf(player).AssemblyLinearVelocity.Y > 10, "everyone near is thrown, TNT jumps work")
end
check(H.rootOf(foe).AssemblyLinearVelocity.X < 0, "thrown away from the blast")
check(H.rootOf(other).AssemblyLinearVelocity.Magnitude == 0, "far away is untouched")
local function carried(player)
	return H.rootOf(player):FindFirstChild("BlastCarry") ~= nil
end
check(carried(foe) and not carried(other), "the sideways shove is held in the air")
step(1)
check(not carried(foe) and not carried(me), "and let go after the hop")

-- A wall ahead keeps it on this side, and spawn protection covers the shove
check(World.place({ x = -4, y = 1, z = 32 }, "clay", "Red"), "wall")
H.moveTo(me, V.new(-12, 4.5, 99))
H.moveTo(foe, V.new(-12, 4.5, 93))
calm(me)
calm(foe)
send(me, "UseItem", "tnt", forward)
placed = H.workspace.Explosives:GetChildren()[1]
check(H.near(placed.Position, V.new(-12, 3, 99)), `not inside or past the wall, got {placed.Position}`)
Roster.get(foe).protectedUntil = H.now() + 60
step(TNT.FuseSeconds + 0.5)
check(foe.Character.Humanoid.Health == 100 and H.rootOf(foe).AssemblyLinearVelocity.Magnitude == 0, "protected")
Roster.get(foe).protectedUntil = 0

-- Reset and match end clear live TNT without it going off
for _, signal in { Signals.WorldReset, Signals.MatchEnded } do
	step(1)
	send(me, "UseItem", "tnt", forward)
	check(explosives() == 1, "placed")
	calm(me)
	signal.fire()
	check(explosives() == 0, "cleared")
	step(TNT.FuseSeconds + 0.5)
	check(H.rootOf(me).AssemblyLinearVelocity.Magnitude == 0, "never went off")
end

-- Fireball: flies, passes teammates, bursts on the first enemy
park()
H.moveTo(me, V.new(0, 30, 0))
H.moveTo(mate, V.new(0, 30, 8))
H.moveTo(foe, V.new(0, 30, 30))
for _, player in { me, mate, foe } do
	calm(player)
end
local ahead = V.new(0, 0, 1)
send(me, "UseItem", "fireball", ahead)
check(explosives() == 0, "none owned")
give(me, "fireball", 3)
send(me, "UseItem", "fireball", V.new(0, 0 / 0, 0))
for _ = 1, 10 do
	send(me, "UseItem", "fireball", ahead)
end
check(explosives() == 1 and held(me, "fireball") == 2, "one per cooldown")
step(1)
check(explosives() == 0, "burst")
check(mate.Character.Humanoid.Health == 100, "teammate unhurt")
check(math.abs(foe.Character.Humanoid.Health - (100 - FIREBALL.Damage * 0.95)) < 1e-4, "small damage")
check(H.rootOf(foe).AssemblyLinearVelocity.Z > 30, "big knockback along the flight")
check(H.rootOf(me).AssemblyLinearVelocity.Magnitude == 0, "thrower was out of range")

-- Bursting on a surface at your own feet throws you, and only clay is damaged
park()
H.moveTo(me, V.new(-12, 4.5, 99))
calm(me)
check(World.place({ x = -3, y = 1, z = 33 }, "clay", "Red"), "clay")
check(World.place({ x = -5, y = 1, z = 33 }, "lumber", "Red"), "lumber")
local realRaycast = H.methods.Raycast
H.methods.Raycast = function(_, origin, direction)
	return if origin.Y + direction.Y <= 1.5 then { Position = V.new(origin.X, 1.5, origin.Z) } else nil
end
step(1)
send(me, "UseItem", "fireball", V.new(0, -1, 0))
step(0.3)
check(explosives() == 0, "burst on contact")
check(H.rootOf(me).AssemblyLinearVelocity.Y > 40, "thrower is launched")
check(me.Character.Humanoid.Health == 100, "and not hurt")
check(World.at({ x = -3, y = 1, z = 33 }).hp == Config.Blocks.clay.Hp - FIREBALL.ClayPower, "clay chipped")
check(World.at({ x = -5, y = 1, z = 33 }).hp == Config.Blocks.lumber.Hp, "lumber untouched")
H.methods.Raycast = realRaycast

-- It gives up after its lifetime
H.moveTo(me, V.new(0, 60, 0))
step(1)
send(me, "UseItem", "fireball", ahead)
step(FIREBALL.Lifetime - 0.3)
check(explosives() == 1, "still flying")
step(0.6)
check(explosives() == 0 and held(me, "fireball") == 0, "expired")

-- Leaving doesn't break a live TNT, and the dead can't throw
H.moveTo(me, V.new(0, 4.5, 99))
send(me, "UseItem", "tnt", forward)
H.moveTo(foe, V.new(0, 4.5, 93))
calm(foe)
H.leave(me)
step(TNT.FuseSeconds + 0.5)
check(explosives() == 0 and foe.Character.Humanoid.Health < 100, "still goes off")
give(mate, "tnt", 2)
H.moveTo(mate, V.new(0, 4.5, 99))
mate.Character.Humanoid.Health = 0
send(mate, "UseItem", "tnt", forward)
check(explosives() == 0, "the dead can't use items")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
