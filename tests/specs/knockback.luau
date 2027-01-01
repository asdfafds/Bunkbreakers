-- Knockback: a hit's sideways push is held briefly, never the fall, and cleans up after itself.
local process = require("@lune/process")
local H = require("../harness")
local Vector3, Config, check, step, send = H.Vector3, H.Config, H.check, H.step, H.send
local Damage, Targets, Signals = H.load(H.server.Damage), H.load(H.server.Targets), H.load(H.server.Signals)

local a, b = H.join(1), H.join(2)
H.Round.setMode("solos")
step(Config.Match.CountdownSeconds + 1)
step(Config.Combat.SpawnProtection + 1)
H.moveTo(a, Vector3.new(0, 60, 0))
H.moveTo(b, Vector3.new(0, 60, 5))

local root = H.rootOf(b)
local PUSH = Vector3.new(0, Config.Combat.KnockbackUp, Config.Combat.KnockbackForward)
local FLAT = Vector3.new(0, 0, PUSH.Z)
local function held()
	return root:FindFirstChild("HitCarry")
end
local function speed(attachment)
	return attachment:FindFirstChildOfClass("LinearVelocity").VectorVelocity
end
local function still(velocity: any?)
	step(1)
	b.Character:FindFirstChildOfClass("Humanoid").Health = 100
	root.AssemblyLinearVelocity = velocity or Vector3.zero
end
local function push(team: string?)
	return Damage.apply({
		target = assert(Targets.ofPlayer(b)),
		base = 1,
		source = "sword",
		team = team or "Nobody",
		knockback = PUSH,
	})
end
local function near(expected, label)
	local got = root.AssemblyLinearVelocity
	check((got - expected).Magnitude < 1e-4, `{label}: {got}`)
end

-- A real swing pushes away from the attacker and holds only the sideways part, briefly
still()
send(a, "Swing", Vector3.new(0, 0, 1), "sword")
near(PUSH, "sword knockback")
check(held(), "held")
check(speed(held()) == FLAT, "sideways only")
step(Config.Combat.KnockbackHold + 0.1)
check(not held(), "let go")

-- A follow-up hit still pushes but isn't held; after a rest it is held again
still()
push()
step(0.4)
root.AssemblyLinearVelocity = Vector3.zero
push()
near(PUSH, "follow-up still pushes")
check(not held(), "follow-up not held")
step(Config.Combat.KnockbackRest + 0.1)
push()
check(held(), "held again after a rest")

-- Two hits at once don't add to what is held, and a falling body keeps falling
still(Vector3.new(0, -50, 0))
push()
near(Vector3.new(0, -50 + PUSH.Y, PUSH.Z), "falling")
push()
check(speed(held()) == FLAT, "no stacking")

-- A blast already carrying them keeps its flight, bent by the hit
still()
H.load(H.server.Carry).hold(root, Vector3.new(60, 0, 0), 0.5, "BlastCarry")
push()
local blast = root:FindFirstChild("BlastCarry")
check(blast and not held(), "the blast keeps hold")
check(speed(blast) == Vector3.new(60, 0, PUSH.Z), "and is bent")

-- A reset leaves nothing behind
still()
push()
Signals.WorldReset.fire()
check(not held(), "cleared on reset")

-- A softened hit with no push, or one that doesn't count, holds nothing
still()
table.insert(Damage.guards, function(_, damage)
	return damage, false
end)
push()
check(not held(), "braced")
near(Vector3.zero, "braced hits don't push")
table.remove(Damage.guards)
check(push(H.Round.teamOf(b)) == nil and not held(), "teammate")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
