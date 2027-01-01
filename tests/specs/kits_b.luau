-- Trestle, Stalwart and Quartermaster: what they do, what they refuse, and cleaning up.
local process = require("@lune/process")
local H = require("../harness")
local check, step, send, V = H.check, H.step, H.send, H.Vector3
local Config, Roster, Round = H.Config, H.Roster, H.Round
local World, Signals = H.load(H.server.World), H.load(H.server.Signals)
local Damage, Targets = H.load(H.server.Damage), H.load(H.server.Targets)
local Kits = H.load(H.shared.Kits)

for id, price in { trestle = 220, stalwart = 280, quartermaster = 340 } do
	check(Kits.ById[id].Price == price and table.find(Kits.Order, id), id)
end

H.Round.setMode("doubles")
local players = {}
for id = 1, 8 do
	players[id] = H.join(id)
end
local ahead = V.new(0, 0, -1)
-- The lobby: nothing happens.
for _, id in { "trestle", "stalwart", "quartermaster" } do
	Roster.get(players[1]).kit = id
	send(players[1], "UseAbility", ahead)
end
check(#H.workspace.Blocks:GetChildren() == 0 and not H.workspace:FindFirstChild("Pennants"), "lobby")
step(Config.Match.CountdownSeconds + 1)
step(Config.Combat.SpawnProtection + 1)

local byTeam = {}
for _, player in players do
	local team = Round.teamOf(player)
	byTeam[team] = byTeam[team] or {}
	table.insert(byTeam[team], player)
end
local me, mate, foe = byTeam.Red[1], byTeam.Red[2], byTeam.Blue[1]

local function park()
	for i, player in players do
		H.moveTo(player, V.new(90 + i * 20, 60, 90))
		player.Character.Humanoid.Health = 100
		H.rootOf(player).AssemblyLinearVelocity = V.zero
	end
end
local function use(player, kit, aim)
	local state = Roster.get(player)
	state.kit = kit
	state.cooldowns.ability = nil
	send(player, "UseAbility", aim or ahead)
end
local function clay(player, count)
	if count then
		Roster.get(player).inventory.blocks.clay = count
	end
	return Roster.get(player).inventory.blocks.clay
end
local function laid()
	local n = 0
	for _, part in H.workspace.Blocks:GetChildren() do
		if part.Name == "clay" then
			n += 1
		end
	end
	return n
end
local function reset()
	World.reset({ Red = true, Blue = true, Green = true, Yellow = true })
end

-- Red's island: find where the ground ends going towards the middle, from x = -4.
park()
local edge = 33
while World.at({ x = -4, y = 0, z = edge - 1 }) do
	edge -= 1
end
local function atEdge(player)
	H.moveTo(player, V.new(-12, 4.5, edge * 3))
end

-- Catwalk
atEdge(me)
clay(me, 16)
for _, aim in { V.new(0 / 0, 0, 1), V.new(math.huge, 0, 0), V.zero, V.new(0, 1, 0), "north", 7, {} } do
	use(me, "trestle", aim)
end
send(me, "UseAbility", nil)
check(laid() == 0 and clay(me) == 16, "bad aim does nothing")
for _ = 1, 20 do
	send(me, "UseAbility", ahead)
	step(0.1)
end
Roster.get(me).cooldowns.ability = nil
reset()
clay(me, 16)
use(me, "trestle")
for _ = 1, 20 do
	send(me, "UseAbility", ahead)
end
check(laid() == 5 and clay(me) == 11, `five blocks once, got {laid()} and {clay(me)}`)
for i = 1, 5 do
	check(World.at({ x = -4, y = 0, z = edge - i }).team == "Red", `block {i} in a line`)
end
check(World.at({ x = -4, y = 0, z = edge - 6 }) == nil, "no further")
reset()
clay(me, 2)
use(me, "trestle")
check(laid() == 2 and clay(me) == 0, "only the clay you have")
reset()
use(me, "trestle")
check(laid() == 0, "no clay, no walkway")
check(Roster.get(me).cooldowns.ability <= H.now() + 1, "and no cooldown spent")
clay(me, 16)
H.moveTo(me, V.new(-12, 15, edge * 3))
use(me, "trestle")
H.moveTo(me, V.new(-12, 4.5, (edge - 4) * 3))
use(me, "trestle")
check(laid() == 0 and clay(me) == 16, "not from mid air")
-- A wall built across the path stops it: nothing is laid beyond.
atEdge(me)
check(World.place({ x = -4, y = 0, z = edge - 1 }, "brick", "Blue"), "step")
for _, x in { -4, -5, -3, -6, -2 } do
	for y = 1, 8 do
		check(World.place({ x = x, y = y, z = edge - 1 }, "brick", "Blue"), "wall")
	end
end
use(me, "trestle")
for i = 3, 6 do
	check(World.at({ x = -4, y = 0, z = edge - i }) == nil, `nothing laid behind the wall at {i}`)
end
reset()
-- The map's limit
local bounds = H.Map.Bounds
for x = -3, bounds.max.x - 2 do
	World.place({ x = x, y = 0, z = edge }, "clay", "Red")
end
check(World.at({ x = bounds.max.x - 2, y = 0, z = edge }), "built out to the limit")
H.moveTo(me, V.new((bounds.max.x - 2) * 3, 4.5, edge * 3))
local before = clay(me)
use(me, "trestle", V.new(1, 0, 0))
check(before - clay(me) == 2, `stops at the bounds, laid {before - clay(me)}`)
check(World.at({ x = bounds.max.x + 1, y = 0, z = edge }) == nil, "nothing outside")
reset()

-- Dead and ghost
atEdge(me)
me.Character.Humanoid.Health = 0
for _, id in { "trestle", "stalwart", "quartermaster" } do
	use(me, id)
end
step(Config.Match.RespawnSeconds + 1 + Config.Combat.SpawnProtection)
check(laid() == 0 and not (H.workspace:FindFirstChild("Pennants") and #H.workspace.Pennants:GetChildren() > 0), "dead")

-- Brace
local function hit(target, source, attacker)
	local t = Targets.ofPlayer(target)
	t.humanoid.Health = 100
	t.root.AssemblyLinearVelocity = V.zero
	Damage.apply({
		target = t,
		base = 40,
		source = source,
		attacker = attacker,
		team = "Blue",
		knockback = V.new(30, 20, 0),
	})
	return 100 - t.humanoid.Health, t.root.AssemblyLinearVelocity.Magnitude
end
park()
local full = hit(me, "sword", foe)
use(me, "stalwart")
local taken, push = hit(me, "sword", foe)
check(math.abs(taken - full * 0.4) < 1e-4 and push == 0, `guarded, took {taken} of {full}`)
taken, push = hit(me, "sword", foe)
check(taken == full and push > 0, "one hit only")
use(me, "stalwart")
for _ = 1, 10 do
	send(me, "UseAbility", ahead)
end
taken, push = hit(me, "hammer", foe)
check(taken == full and push > 0, "a hammer goes through")
check(hit(me, "sword", foe) == full, "and breaks it")
use(me, "stalwart")
step(1.7)
check(hit(me, "sword", foe) == full, "runs out")
use(me, "stalwart")
send(me, "Swing", ahead, "sword")
check(hit(me, "sword", foe) == full, "swinging drops it")
use(me, "stalwart")
me.Character.Humanoid.Health = 0
step(Config.Match.RespawnSeconds + 1 + Config.Combat.SpawnProtection)
check(hit(me, "sword", foe) == full, "dying drops it")
use(me, "stalwart")
Signals.WorldReset.fire()
check(hit(me, "sword", foe) == full, "reset drops it")

-- Pennant
local function pennants()
	local folder = H.workspace:FindFirstChild("Pennants")
	return if folder then #folder:GetChildren() else 0
end
local function silver(player)
	return Roster.get(player).inventory.resources.silver
end
local function purse()
	for _, player in players do
		Roster.get(player).inventory.resources.silver = 0
	end
end
park()
reset()
H.moveTo(me, V.new(0, 60, 0))
use(me, "quartermaster")
check(pennants() == 0, "needs ground")
local function plant()
	H.moveTo(me, V.new(-12, 4.5, 99))
	use(me, "quartermaster")
end
plant()
for _ = 1, 10 do
	send(me, "UseAbility", ahead)
end
check(pennants() == 1, "one pennant")
H.moveTo(mate, V.new(-6, 4.5, 99))
H.moveTo(foe, V.new(-12, 4.5, 93))
purse()
step(3.2)
check(silver(me) == 1 and silver(mate) == 1 and silver(foe) == 0, "teammates near it are paid")
H.moveTo(mate, V.new(30, 4.5, 99))
step(3)
check(silver(me) == 2 and silver(mate) == 1, "not from far away")
step(17)
check(silver(me) <= 8, "capped")
step(3)
check(pennants() == 0, "expires")
plant()
purse()
-- Teammates and far or backwards swings do nothing to it; three sword swings from an enemy cut it down.
local function swing(player, aim, weapon)
	step(Config.Combat.SwingCooldown + 0.05)
	Roster.get(player).equipped = weapon or "sword"
	send(player, "Swing", aim, weapon or "sword")
end
H.moveTo(mate, V.new(-12, 4.5, 93))
for _ = 1, 5 do
	swing(mate, V.new(0, 0, 1))
end
H.moveTo(foe, V.new(-12, 4.5, 93))
for _ = 1, 3 do
	swing(foe, V.new(0, 0, -1))
end
H.moveTo(foe, V.new(-12, 4.5, 60))
swing(foe, V.new(0, 0, 1))
check(pennants() == 1, "only an enemy in reach and facing it")
H.moveTo(foe, V.new(-12, 4.5, 93))
swing(foe, V.new(0, 0, 1))
swing(foe, V.new(0, 0, 1))
check(pennants() == 1, "two hits")
swing(foe, V.new(0, 0, 1))
check(pennants() == 0, "three hits cut it down")
-- A hammer is quicker.
plant()
Roster.get(foe).inventory.owned.hammer = true
H.moveTo(foe, V.new(-12, 4.5, 93))
swing(foe, V.new(0, 0, 1), "hammer")
swing(foe, V.new(0, 0, 1), "hammer")
check(pennants() == 0, "two hammer hits")
-- Death, reset, match end, leaving
plant()
me.Character.Humanoid.Health = 0
check(pennants() == 0, "falls with its owner")
step(Config.Match.RespawnSeconds + 1 + Config.Combat.SpawnProtection)
for _, signal in { Signals.WorldReset, Signals.MatchEnded } do
	plant()
	check(pennants() == 1, "planted")
	signal.fire()
	check(pennants() == 0, "cleared")
end
plant()
H.leave(me)
check(pennants() == 0, "leaver")

-- Arrows, explosions and bots damage it too: enemies only, and not through walls.
H.load(H.server.Features.Bows).start()
H.load(H.server.Features.Explosives).start()
local Bramble = H.load(H.server.Features.Bramble)
Bramble.start()
H.methods.Move = function() end
local Bots = H.load(H.server.Bots)
local function wall(there)
	H.methods.Raycast = function()
		return if there then { Position = V.new(-12, 4.5, 96), Normal = V.new(0, 0, 1) } else nil
	end
end
step(Config.Match.RespawnSeconds + 1 + Config.Combat.SpawnProtection)
park()
reset()
me = mate -- the first owner has left
local archer, ally = foe, byTeam.Red[3] or mate -- with two a side the owner shoots at their own
local function replant()
	H.moveTo(me, V.new(-12, 4.5, 99))
	Signals.MatchStarted.fire()
	step(20) -- the ability cools down
	use(me, "quartermaster")
	H.moveTo(me, V.new(60, 4.5, 99))
	check(pennants() == 1, "replanted")
end
local function shoot(player)
	local state = Roster.get(player)
	state.inventory.owned.bow = true
	state.inventory.items.arrows = 5
	state.equipped = "bow"
	step(Config.Bows.bow.Cooldown + 0.05)
	send(player, "Shoot", "bow", V.new(0, 0, 1))
	step(0.05)
	step(0.05)
end
replant()
H.moveTo(ally, V.new(-12, 4.5, 93))
for _ = 1, 3 do
	shoot(ally)
end
check(pennants() == 1, "a teammate's arrows pass")
H.moveTo(ally, V.new(40, 4.5, 60))
H.moveTo(archer, V.new(-12, 4.5, 93))
wall(true)
for _ = 1, 3 do
	shoot(archer)
end
check(pennants() == 1, "no arrows through a wall")
wall(false)
shoot(archer)
shoot(archer)
check(pennants() == 1, "two arrows")
shoot(archer)
check(pennants() == 0, "three arrows cut it down")
local function bomb(player)
	Roster.get(player).inventory.items.tnt = 1
	step(Config.Items.tnt.Cooldown + 0.05)
	H.moveTo(player, V.new(-12, 4.5, 93))
	send(player, "UseItem", "tnt", V.new(0, 0, 1))
	H.moveTo(player, V.new(40, 4.5, 60))
end
local function fuse()
	step(Config.Items.tnt.FuseSeconds + 0.1)
end
replant()
bomb(ally)
fuse()
check(pennants() == 1, "own team's TNT spares it")
bomb(archer)
wall(true)
fuse()
check(pennants() == 1, "no blast through a wall")
wall(false)
bomb(archer)
fuse()
check(pennants() == 0, "TNT destroys it")
replant()
H.moveTo(archer, V.new(-12, 4.5, 85))
Roster.get(archer).inventory.items.fireball = 1
send(archer, "UseItem", "fireball", V.new(0, 0, 1))
for _ = 1, 20 do
	step(0.05)
end
check(pennants() == 0, "a fireball destroys it")
-- Thorns: only an enemy's explosion reaches them.
local function thorns()
	local folder = H.workspace:FindFirstChild("Brambles")
	return if folder then #folder:GetChildren() else 0
end
local Hittables = H.load(H.server.Hittables)
H.moveTo(me, V.new(-12, 4.5, 99))
check(Bramble.use(me, me.Character.HumanoidRootPart, "Red", ahead), "thorns laid")
local at = me.Character.HumanoidRootPart.Position
check(Hittables.touching(at, at - V.new(0, 3, 0), 2, "Blue") == nil, "arrows pass over thorns")
Hittables.blast(at, 20, "Red")
check(thorns() == 1, "own blast")
Hittables.blast(at, 20, "Blue")
check(thorns() == 0, "enemy blast clears thorns")
-- A practice bot with nobody in reach cuts it down.
replant()
park()
Bots.spawn({ team = "Blue", position = V.new(-12, 4.5, 95), level = "normal", role = "defender" })
for _ = 1, 20 do
	step(0.5)
end
check(pennants() == 0, "a bot cuts it down")
Bots.clear()

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
