-- Practice bots: what the brain decides, and the life of a bot in the real server.
local process = require("@lune/process")
local H = require("../harness")
local Brain = require("../../src/shared/Rules/BotBrain")
local Config = require("../../src/shared/Config")
local check, step, send, Vector3 = H.check, H.step, H.send, H.Vector3

-- The brain -------------------------------------------------------------------------
local function v(x, y, z)
	return { X = x, Y = y, Z = z }
end
local function input(over)
	local result = {
		now = 10,
		position = v(0, 3, 0),
		role = "fighter",
		level = "normal",
		enemies = {},
		staggered = false,
		canWalk = function()
			return true
		end,
		obstacle = function()
			return false
		end,
		random = function()
			return 0
		end,
	}
	for key, value in over do
		result[key] = value
	end
	return result
end

local memory = Brain.new()
local out = Brain.think(memory, input({}))
check(out.move.X == 0 and out.move.Z == 0 and not out.attack, "nothing to do")

local far = { { id = 1, position = v(0, 3, 30) } }
out = Brain.think(memory, input({ enemies = far }))
check(out.move.Z == 0 and out.face.Z == 1, "looks before it reacts")
out = Brain.think(memory, input({ enemies = far, now = 11 }))
check(out.move.Z > 0.99 and not out.attack, "chases")

local close = { { id = 1, position = v(0, 3, 7) } }
out = Brain.think(memory, input({ enemies = close, now = 12 }))
check(out.attack and out.attack.id == 1 and out.attack.hits, "swings in reach")
check(math.abs(out.move.X) > 0.3 and math.abs(out.move.Z) < 0.01, "strafes")
out = Brain.think(memory, input({ enemies = close, now = 12.1 }))
check(not out.attack, "swing interval")
out = Brain.think(
	memory,
	input({
		enemies = close,
		now = 13,
		random = function()
			return 0.99
		end,
	})
)
check(out.attack and not out.attack.hits, "can miss")
out = Brain.think(memory, input({ enemies = { { id = 1, position = v(0, 3, 2) } }, now = 14 }))
check(out.move.Z < 0, "backs off when crowded")

out = Brain.think(memory, input({ enemies = close, now = 15, staggered = true }))
check(out.move.X == 0 and out.move.Z == 0 and not out.attack, "staggered")

out = Brain.think(
	memory,
	input({
		enemies = far,
		now = 16,
		canWalk = function()
			return false
		end,
	})
)
check(out.move.X == 0 and out.move.Z == 0 and not out.jump, "never walks into nothing")
out = Brain.think(
	memory,
	input({
		enemies = far,
		now = 16,
		canWalk = function(x)
			return x > 0.5
		end,
	})
)
check(out.move.X > 0.5, "goes round an edge")
out = Brain.think(
	memory,
	input({
		enemies = far,
		now = 16,
		obstacle = function()
			return true
		end,
	})
)
check(out.jump, "hops low walls")

for level, settings in Config.Bots.Levels do
	check(settings.SwingEvery >= Config.Combat.SwingCooldown, level .. " swings no faster than a player")
end

local guard = Brain.new()
local home = v(0, 3, 0)
local function guardInput(position, enemies, now)
	return input({ role = "defender", home = home, position = position, enemies = enemies, now = now })
end
out = Brain.think(guard, guardInput(v(0, 3, 0), { { id = 1, position = v(0, 3, 50) } }, 10))
check(out.move.Z == 0 and not out.face, "ignores enemies far from home")
out = Brain.think(guard, guardInput(v(10, 3, 0), {}, 11))
check(out.move.X < -0.99, "walks home")
Brain.think(guard, guardInput(v(0, 3, 28), { { id = 1, position = v(0, 3, 29) } }, 12))
out = Brain.think(guard, guardInput(v(0, 3, 28), { { id = 1, position = v(0, 3, 29) } }, 13))
check(out.move.Z < -0.99, "leashed to home")

-- The lifecycle -----------------------------------------------------------------------
local ground = true
H.methods.Raycast = function(_, _, direction)
	-- Only the downward ground probes can hit anything.
	return if ground and direction.Y < -5 then {} else nil
end
H.methods.Move = function(self, direction)
	self.MoveDirection = direction
end

local Bots, Targets = H.load(H.server.Bots), H.load(H.server.Targets)
local Signals = H.load(H.server.Signals)
local player, rival = H.join(1), H.join(2)
step(Config.Match.CountdownSeconds + 1)
check(H.Round.activeTeam(player), "in a match")
local team = H.Round.teamOf(player)
local other = "Green"
if team == "Green" or H.Round.teamOf(rival) == "Green" then
	other = if team == "Yellow" or H.Round.teamOf(rival) == "Yellow" then "Blue" else "Yellow"
end
local root = H.rootOf(player)
local at = root.Position

local function spawn(over)
	local spec = { team = other, position = at + Vector3.new(0, 0, 8), level = "hard", role = "fighter" }
	for key, value in over or {} do
		spec[key] = value
	end
	return pcall(Bots.spawn, spec)
end
for _, bad in
	{
		{ team = 5 },
		{ level = "godlike" },
		{ role = "boss" },
		{ position = "here" },
		{ position = Vector3.new(0 / 0, 0, 0) },
		{ position = Vector3.new(math.huge, 0, 0) },
		{ home = Vector3.new(0 / 0, 0, 0) },
	}
do
	check(not spawn(bad), "bad spawn refused")
end
check(Bots.count() == 0 and not pcall(Bots.spawn, nil), "nothing was made")

local ok, id = spawn()
check(ok and id < 0 and Bots.count() == 1, "spawned")
local bot = Targets.find(id)
check(bot and bot.team == other and bot.humanoid.Health == 100 and bot.isProtected, "is a protected target")

-- The player's spawn protection keeps the bot off them, then it hits.
step(1)
check(H.Roster.body(player).Health == 100, "respects spawn protection")
step(5)
local humanoid = H.Roster.body(player)
check(humanoid.Health < 100, "hits the player")
check(root.AssemblyLinearVelocity.Y > 0, "knocks them back")
root.AssemblyLinearVelocity = Vector3.zero

-- A player's sword hurts it and knocks it back.
bot = Targets.find(id)
root.Position = bot.root.Position - Vector3.new(0, 0, 5)
send(player, "Swing", Vector3.new(0, 0, 1), "sword")
check(bot.humanoid.Health < 100, "takes sword damage")
check(bot.root.AssemblyLinearVelocity.Z > 0, "takes knockback")
bot.humanoid.MoveDirection = nil
step(0.2)
check(bot.humanoid.MoveDirection == nil, "does not steer while thrown")

-- Death, then back after a few seconds.
bot.humanoid.Health = 0
step(0.3)
check(Targets.find(id) == nil and Bots.count() == 1, "dead but not gone")
root.Position = Vector3.new(0, 300, 0) -- out of its sight
step(Config.Bots.RespawnSeconds + 0.3)
bot = Targets.find(id)
check(bot and bot.humanoid.Health == 100 and bot.isProtected, "respawned")

-- The void counts as a death.
bot.root.Position = Vector3.new(0, -100, 0)
step(0.3)
check(Targets.find(id) == nil, "died in the void")
step(Config.Bots.RespawnSeconds + 0.3)
check(Targets.find(id).root.Position.Y > 0, "came back on land")

-- No ground means no walking.
ground = false
root.Position = Targets.find(id).root.Position + Vector3.new(0, 0, 30)
step(3.5)
check(Targets.find(id).humanoid.MoveDirection.Magnitude == 0, "stays put at an edge")
ground = true
step(0.5)
check(Targets.find(id).humanoid.MoveDirection.Magnitude > 0, "chases over ground")

Bots.remove(id)
Bots.remove(id)
Bots.remove(12)
check(Bots.count() == 0 and Targets.find(id) == nil, "removed")
step(6)
check(Bots.count() == 0, "stays removed")

for _ = 1, Config.Bots.Max do
	check(spawn(), "up to the limit")
end
check(not spawn(), "limit")
Signals.MatchEnded.fire(nil)
check(Bots.count() == 0, "cleared when the match ends")
spawn({ role = "defender" })
Signals.WorldReset.fire()
check(Bots.count() == 0 and #H.workspace.Bots:GetChildren() == 0, "cleared on reset")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
print("bots passed")
process.exit(0)
