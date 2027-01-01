-- The five kits: Bulwark, Gust, Mender, Lookout and Bramble, including the requests a cheat would send.
local process = require("@lune/process")
local H = require("../harness")
local check, step, send, V = H.check, H.step, H.send, H.Vector3
local Config, Roster, Round = H.Config, H.Roster, H.Round
local World, Signals = H.load(H.server.World), H.load(H.server.Signals)
local Kits = H.load(H.shared.Kits)
local Bots = nil

H.Round.setMode("doubles")
local players = {}
for id = 1, 8 do
	players[id] = H.join(id)
end

local function rootOf(player)
	return H.rootOf(player)
end
local function humanoidOf(player)
	return player.Character.FindFirstChildOfClass(player.Character, "Humanoid")
end
local function count(name, to)
	local n = 0
	for _, message in H.sent do
		if message.name == "Effect" and message.args[1] == name and (not to or message.to == to) then
			n += 1
		end
	end
	return n
end
local function lastEffect(name)
	for i = #H.sent, 1, -1 do
		local message = H.sent[i]
		if message.name == "Effect" and message.args[1] == name then
			return message.args[2]
		end
	end
	return nil
end
local function used(player)
	local n = 0
	for _, message in H.sent do
		if message.name == "AbilityUsed" and message.to == player then
			n += 1
		end
	end
	return n
end
local function ready(player)
	Roster.get(player).cooldowns.ability = 0
end
local function cast(player, kit, aim)
	Roster.get(player).kit = kit
	ready(player)
	local before = used(player)
	send(player, "UseAbility", aim or V.new(0, 0, 1))
	return used(player) > before
end

check(Kits.ById.lookout.Price == 100 and Kits.ById.bramble.Price == 160, "prices")
for _, id in Kits.Order do
	check(Kits.ById[id] and Kits.ById[id].Cooldown > 0, id)
end

-- Nothing works in the lobby.
for _, id in Kits.Order do
	check(not cast(players[1], id), "lobby " .. id)
end

step(Config.Match.CountdownSeconds + 1)
step(Config.Combat.SpawnProtection + 1)
local byTeam = {}
for _, player in players do
	local team = Round.teamOf(player)
	byTeam[team] = byTeam[team] or {}
	table.insert(byTeam[team], player)
end
local me, mate, foe, foe2 = byTeam.Red[1], byTeam.Red[2], byTeam.Blue[1], byTeam.Blue[2]
local function park()
	for i, player in players do
		H.moveTo(player, V.new(90 + i * 8, 90, 90))
		rootOf(player).AssemblyLinearVelocity = V.zero
		humanoidOf(player).Health = 100
		humanoidOf(player).WalkSpeed = 16
	end
end
-- Red's island floor is cell y = 0, so a root stands at y = 4.5.
local function stand(player, x, z)
	H.moveTo(player, V.new(x * 3, 4.5, z * 3))
end
local function block(x, y, z)
	return World.at({ x = x, y = y, z = z })
end

-- Bad aim, dead and unknown values ----------------------------------------
park()
stand(me, -3, 31)
for _, aim in { V.new(0 / 0, 0, 1), V.new(math.huge, 0, 0), V.new(0, 1, 0), V.zero, "north", 5, false } do
	for _, id in Kits.Order do
		Roster.get(me).kit = id
		ready(me)
		local before = used(me)
		send(me, "UseAbility", aim)
		check(used(me) == before, "bad aim " .. id)
	end
end
humanoidOf(me).Health = 0
for _, id in Kits.Order do
	check(not cast(me, id), "dead " .. id)
end
step(Config.Match.RespawnSeconds + 5)
park()

-- Bulwark -----------------------------------------------------------------
stand(me, -3, 31)
check(cast(me, "bulwark"), "wall on flat ground")
check(block(-3, 1, 33) and block(-4, 2, 33) and block(-2, 3, 33), "three wide and three high")
check(#lastEffect("Rampart").blocks == 9, "nine shown")
send(me, "UseAbility", V.new(0, 0, 1))
check(used(me) >= 1 and Roster.get(me).cooldowns.ability > H.now(), "cooldown running")
ready(me)
World.reset({})

-- Mid-jump it still stands on the ground.
stand(me, -3, 31)
H.moveTo(me, V.new(-9, 11, 93))
check(cast(me, "bulwark"), "wall from mid-air")
check(block(-3, 1, 33), "on the floor")
World.reset({})

-- Nothing to stand on: refused, and the cooldown is not spent.
H.moveTo(me, V.new(0, 60, 150))
check(not cast(me, "bulwark"), "no room in open sky")
check(Roster.get(me).cooldowns.ability - H.now() < 1, "refusal keeps the ability")

-- It will not build on the far side of a wall.
stand(me, -3, 30)
for y = 1, 6 do
	for x = -6, 0 do
		World.place({ x = x, y = y, z = 31 }, "brick", "Blue")
	end
end
cast(me, "bulwark")
for y = 1, 3 do
	check(not block(-3, y, 32), "nothing through a wall")
end
World.reset({})

-- It never buries somebody standing there.
stand(me, -3, 31)
stand(foe, -3, 33)
check(cast(me, "bulwark"), "around them")
check(not block(-3, 1, 33) and not block(-3, 2, 33), "not inside a body")
World.reset({})
park()

-- Gust --------------------------------------------------------------------
stand(me, -3, 31)
check(cast(me, "gust"), "gust")
local velocity = rootOf(me).AssemblyLinearVelocity
check(velocity.Y > 70 and velocity.Z > 40 and velocity.X == 0, "up and forward")
local attachment = rootOf(me):FindFirstChild("GustCarry")
check(attachment and attachment:FindFirstChild("LinearVelocity"), "carried")
step(1)
check(not rootOf(me):FindFirstChild("GustCarry"), "carry let go")
send(me, "UseAbility", V.new(0, 0, 1))
check(count("Gust") == 1, "spam within cooldown")
cast(me, "gust")
Signals.WorldReset.fire()
check(not rootOf(me):FindFirstChild("GustCarry"), "reset drops it")
park()

-- Mender ------------------------------------------------------------------
stand(me, -3, 31)
stand(mate, -1, 31)
stand(foe, -3, 30)
check(not cast(me, "mender"), "nobody hurt")
check(Roster.get(me).cooldowns.ability - H.now() < 1, "no cooldown spent")
humanoidOf(me).Health, humanoidOf(mate).Health, humanoidOf(foe).Health = 40, 90, 40
check(cast(me, "mender"), "heals")
check(humanoidOf(me).Health == 75 and humanoidOf(mate).Health == 100, "self and mate, capped")
check(humanoidOf(foe).Health == 40, "not the enemy")
check(#lastEffect("Mend").healed == 2, "shows both")
humanoidOf(mate).Health = 40
stand(mate, 10, 31)
humanoidOf(me).Health = 100
check(not cast(me, "mender"), "out of range")
check(humanoidOf(mate).Health == 40, "untouched")
park()

-- Lookout -----------------------------------------------------------------
stand(me, -3, 31)
stand(mate, -1, 31)
stand(foe, 3, 31)
H.moveTo(foe2, V.new(0, 4.5, -90))
check(cast(me, "lookout"), "flare")
local shown = lastEffect("Flare")
check(#shown.targets == 1 and shown.targets[1] == foe.Character, "only the near enemy")
check(count("Flare", me) == 1 and count("Flare", mate) == 1, "the team sees")
check(count("Flare", foe) == 0 and count("Flare", foe2) == 0, "enemies do not")
check(count("Spotted", foe) == 1 and count("Spotted", foe2) == 0, "the found are told")
check(count("FlareUp") == 1, "everyone sees it go up")
send(me, "UseAbility", V.new(0, 0, 1))
check(count("FlareUp") == 1, "spam")
stand(foe, 40, 40)
check(cast(me, "lookout"), "an empty result still costs the cooldown, or it is free radar")
check(#lastEffect("Flare").targets == 0, "nobody")
park()

-- Bramble -----------------------------------------------------------------
local function patches()
	local folder = H.workspace:FindFirstChild("Brambles")
	return if folder then #folder:GetChildren() else 0
end
H.moveTo(me, V.new(0, 60, 150))
check(not cast(me, "bramble"), "no floor")
check(patches() == 0, "nothing laid")
stand(me, -3, 31)
check(cast(me, "bramble"), "laid")
check(patches() == 1, "one")
check(not cast(me, "bramble", V.new(0, 0, 1)) or patches() == 2, "not stacked on the same cell")
World.reset({})
Signals.WorldReset.fire()
check(patches() == 0, "reset clears")

stand(me, -3, 31)
cast(me, "bramble") -- lands at cell (-3, 1, 33) or so
local at = lastEffect("Thorns").position
H.moveTo(me, V.new(-9, 60, 60))
local function onPatch(player, height)
	H.moveTo(player, at + V.new(0, height or 3, 0))
end
onPatch(mate)
step(0.2)
check(humanoidOf(mate).WalkSpeed == 16, "own team walks freely")
onPatch(mate, 40)
onPatch(foe, 9)
step(0.2)
check(humanoidOf(foe).WalkSpeed == 16, "jumped over")
onPatch(foe)
local health = humanoidOf(foe).Health
step(0.3)
check(humanoidOf(foe).WalkSpeed == 8, "slowed once, not stacking")
check(humanoidOf(foe).Health == health, "no damage")
H.moveTo(foe, V.new(90, 90, 90))
step(3)
check(humanoidOf(foe).WalkSpeed == 16, "wears off")

-- A speed potion composes with it, drunk before or during.
Roster.get(foe).inventory.items.speed = 2
send(foe, "UseItem", "speed")
onPatch(foe)
step(0.2)
check(math.abs(humanoidOf(foe).WalkSpeed - 10.4) < 1e-6, "slowed with potion")
H.moveTo(foe, V.new(90, 90, 90))
step(3)
check(math.abs(humanoidOf(foe).WalkSpeed - 20.8) < 1e-6, "potion speed back")
onPatch(foe)
step(Config.Items.speed.Seconds)
H.moveTo(foe, V.new(90, 90, 90))
step(3)
check(math.abs(humanoidOf(foe).WalkSpeed - 16) < 1e-6, "no leftover speed")
onPatch(foe)
step(0.2)
send(foe, "UseItem", "speed")
H.moveTo(foe, V.new(90, 90, 90))
step(Config.Items.speed.Seconds + 3)
check(math.abs(humanoidOf(foe).WalkSpeed - 16) < 1e-6, "no leftover slow")

-- Limit of two, and an enemy swing clears one.
park()
stand(me, -4, 31)
cast(me, "bramble")
stand(me, -2, 31)
cast(me, "bramble")
stand(me, 2, 31)
cast(me, "bramble")
check(patches() == 2, "two at most")
at = lastEffect("Thorns").position
H.moveTo(me, V.new(-9, 60, 60))
H.moveTo(mate, at + V.new(0, 3, -6))
Signals.Swung.fire(mate, V.new(0, 0, 1))
check(patches() == 2, "own team cannot clear")
H.moveTo(foe, at + V.new(0, 3, -6))
Signals.Swung.fire(foe, V.new(0, 0, -1))
check(patches() == 2, "facing away")
send(foe, "Swing", V.new(0, 0, 1), "sword")
check(patches() == 1, "one swing clears")

-- Breaking the floor, dying and leaving.
park()
Signals.WorldReset.fire()
World.reset({})
World.place({ x = -3, y = 1, z = 31 }, "clay", "Red")
H.moveTo(me, V.new(-9, 7.5, 93))
cast(me, "bramble", V.new(1, 0, 0))
check(patches() == 1, "on a block or beside it")
for x = -3, -1 do
	World.damage({ x = x, y = 1, z = 31 }, 1e9, "Blue")
	Signals.BlockBroken.fire({ x = x, y = 0, z = 31 }, "clay", "Red")
end
check(patches() == 0, "floor gone")
stand(me, -3, 31)
cast(me, "bramble")
onPatch(foe)
at = lastEffect("Thorns").position
onPatch(foe)
step(0.2)
humanoidOf(me).Health = 0
check(patches() == 0, "owner died")
step(Config.Match.RespawnSeconds + 5)
check(humanoidOf(foe).WalkSpeed == 16, "slow still ends")
stand(me, -3, 31)
cast(me, "bramble")
H.leave(me)
check(patches() == 0, "owner left")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
print("kits_a passed")
process.exit(0)
