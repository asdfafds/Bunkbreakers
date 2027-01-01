-- Healing Apple, Speed Potion and Teleport Pearl, including the requests a cheat would send.
local process = require("@lune/process")
local H = require("../harness")
local check, step, send, V = H.check, H.step, H.send, H.Vector3

local World = H.load(H.server.World)
local Pearl = H.load(H.shared.Rules.Pearl)
local SIZE = H.Config.CellSize
local ITEMS = H.Config.Items

-- Stand-in raycast against block cells: walk the segment and report the first filled cell and the face entered.
H.methods.Raycast = function(_, origin, direction)
	local before = H.Grid.toCell(origin)
	local samples = math.max(1, math.ceil(direction.Magnitude / 0.1))
	for i = 1, samples do
		local point = origin + direction * (i / samples)
		local cell = H.Grid.toCell(point)
		if World.at(cell) then
			local normal = if before.y > cell.y
				then V.new(0, 1, 0)
				elseif before.y < cell.y then V.new(0, -1, 0)
				elseif before.x ~= cell.x then V.new(math.sign(before.x - cell.x), 0, 0)
				else V.new(0, 0, math.sign(before.z - cell.z))
			return { Position = point, Normal = normal }
		end
		before = cell
	end
	return nil
end

H.Round.setMode("solos")
local a, b = H.join(1), H.join(2)
local function humanoidOf(player)
	return player.Character.FindFirstChildOfClass(player.Character, "Humanoid")
end
local function state(player)
	return H.Roster.get(player)
end
local function items(player)
	return state(player).inventory.items
end
local function use(player, id, aim)
	send(player, "UseItem", id, aim or V.new(0, 0, 1))
end

-- Not in a match yet: nothing happens.
items(a).apple, items(a).speed, items(a).pearl = 1, 1, 1
humanoidOf(a).Health = 50
for _, id in { "apple", "speed", "pearl" } do
	use(a, id)
end
check(items(a).apple == 1 and items(a).speed == 1 and items(a).pearl == 1, "no items in the lobby")

step(H.Config.Match.CountdownSeconds + 1)
check(H.Round.activeTeam(a) ~= nil, "match started")
humanoidOf(a).WalkSpeed = 16

-- Junk
for _, junk in { 1, true, "tnt", "fireball", "arrows", "nope", V.new(0, 0, 0), {} } do
	use(a, junk)
end
send(a, "UseItem")

-- Apple
items(a).apple = 3
use(a, "apple")
check(items(a).apple == 3, "an apple is not wasted at full health")
humanoidOf(a).Health = 50
for _ = 1, 20 do
	use(a, "apple")
end
check(humanoidOf(a).Health == 80 and items(a).apple == 2, "spam eats one apple per cooldown")
step(ITEMS.apple.Cooldown + 0.1)
use(a, "apple")
check(humanoidOf(a).Health == 100 and items(a).apple == 1, "heal stops at full health")
items(a).apple = 0
humanoidOf(a).Health = 40
step(2)
use(a, "apple")
check(humanoidOf(a).Health == 40 and items(a).apple == 0, "no apple, no healing")
humanoidOf(a).Health = 100

-- Speed
items(a).speed = 3
for _ = 1, 20 do
	use(a, "speed")
end
check(math.abs(humanoidOf(a).WalkSpeed - 20.8) < 1e-6 and items(a).speed == 2, "one potion despite spam")
local function aura()
	for i = #H.sent, 1, -1 do
		local message = H.sent[i]
		if message.name == "Effect" and message.args[1] == "SpeedAura" then
			return message.args[2].seconds
		end
	end
	return nil
end
check(aura() == ITEMS.speed.Seconds, "everyone is told about the aura")
step(10)
use(a, "speed")
check(math.abs(humanoidOf(a).WalkSpeed - 20.8) < 1e-6 and items(a).speed == 1, "a second potion does not stack")
step(ITEMS.speed.Seconds - 1)
check(humanoidOf(a).WalkSpeed > 16, "the timer was refreshed")
step(1.5)
check(humanoidOf(a).WalkSpeed == 16, "speed ends on time")
check(aura() == 0, "and the aura with it")

-- Pearl: a clear throw onto the island
local function home()
	local base = H.baseOf(H.Round.teamOf(a))
	H.moveTo(a, H.Grid.standing(base.spawn))
	return base
end
local base = home()
local toMiddle = V.new(-base.spawn.x, 0, -base.spawn.z).Unit
local function throw(aim)
	step(ITEMS.pearl.Cooldown + 0.1)
	use(a, "pearl", aim)
end

items(a).pearl = 0
throw(toMiddle)
step(3)
check(H.near(H.rootOf(a).Position, H.Grid.standing(base.spawn)), "no pearl, no teleport")

items(a).pearl = 5
for _, bad in
	{
		V.new(0 / 0, 0, 1),
		V.new(math.huge, 0, 0),
		V.zero,
		V.new(1e9, 0, 0),
		"forward",
		7,
	}
do
	throw(bad)
end
check(items(a).pearl == 5, "a bad aim costs nothing")

throw((toMiddle + V.new(0, 0.2, 0)).Unit)
for _ = 1, 10 do
	use(a, "pearl", toMiddle)
end
check(items(a).pearl == 4, "spam throws one pearl")
H.rootOf(a).AssemblyLinearVelocity = V.new(5, -40, 5)
step(3)
local landed = H.rootOf(a).Position
local cell = H.Grid.toCell(landed - V.new(0, 1, 0))
check((landed - H.Grid.standing(base.spawn)).Magnitude > 6, "teleported away from spawn")
check(World.at(cell) == nil and World.at({ x = cell.x, y = cell.y + 1, z = cell.z }) == nil, "not inside a block")
check(World.at({ x = cell.x, y = cell.y - 1, z = cell.z }) ~= nil, "standing on something")
check(H.rootOf(a).AssemblyLinearVelocity == V.zero, "arrives at rest")
check(items(a).pearl == 4, "spent once")

-- Into the void: refunded, not moved
home()
local before = H.rootOf(a).Position
throw(-toMiddle)
step(6)
check(items(a).pearl == 4 and H.rootOf(a).Position == before, "a pearl lost to the void comes back")
throw(V.new(0, 1, 0))
check(items(a).pearl == 3, "thrown straight up")
H.moveTo(a, before + V.new(0, 0, 0))
step(6)
check(items(a).pearl >= 3, "straight up lands or is returned")

-- The match reset while a pearl is flying, and death in flight
home()
items(a).pearl = 2
throw((toMiddle + V.new(0, 1, 0)).Unit)
humanoidOf(a).Health = 0
check(items(a).pearl == 0, "death drops items")
step(H.Config.Match.RespawnSeconds + 0.5)
check(H.Round.activeTeam(a) ~= nil, "respawned")
local respawned = H.rootOf(a).Position
step(4)
check(H.rootOf(a).Position == respawned and items(a).pearl == 0, "a dead thrower's pearl does nothing")

-- Speed ends on death
humanoidOf(a).WalkSpeed = 16
items(a).speed = 1
step(2)
use(a, "speed")
local old = humanoidOf(a)
old.Health = 0
step(0.2)
check(old.WalkSpeed == 16, "speed ends on death")
step(H.Config.Match.RespawnSeconds + 0.5)

-- Speed and pearl end with the match
humanoidOf(a).WalkSpeed = 16
items(a).speed, items(a).pearl = 1, 1
home()
use(a, "speed")
throw((toMiddle + V.new(0, 1, 0)).Unit)
local midThrow = H.rootOf(a).Position
H.leave(b)
H.Round.breakBed(H.Round.teamOf(a), a)
humanoidOf(a).Health = 0
step(1)
check(H.rootOf(a).Position == midThrow, "no teleport once the thrower is out")

-- Landing rules on their own
local filled = {}
local function key(c)
	return `{c.x},{c.y},{c.z}`
end
local function solid(c)
	return filled[key(c)] == true
end
local function fits(c)
	return not solid(c) and not solid({ x = c.x, y = c.y + 1, z = c.z })
end
local function fill(x, y, z)
	filled[`{x},{y},{z}`] = true
end
local function at(x, y, z)
	return { x = x, y = y, z = z }
end
fill(0, 0, 0)
check(key(Pearl.landing(at(0, 1, 0), at(0, 0, 0), solid, fits)) == "0,1,0", "floor")
check(key(Pearl.landing(at(1, 0, 0), at(0, 0, 0), solid, fits)) == "0,1,0", "side of a ledge climbs on top")
check(Pearl.landing(at(8, 8, 8), at(8, 8, 9), solid, fits) == nil, "nothing nearby")
-- A wall three high with floor only behind it must not be passed through.
filled = {}
for x = -3, 3 do
	for y = 1, 4 do
		fill(x, y, 1)
	end
	fill(x, 0, 2)
	fill(x, 0, 3)
end
check(Pearl.landing(at(0, 2, 0), at(0, 2, 1), solid, fits) == nil, "never through a wall")
-- A one-cell gap is too small to stand in.
filled = {}
fill(0, 0, 0)
fill(0, 2, 0)
local spot = Pearl.landing(at(0, 1, 0), at(0, 0, 0), solid, fits)
check(spot == nil or fits(spot), "never squeezed into a gap")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
