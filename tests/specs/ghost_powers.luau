-- Ghost ping, spook and shimmer, including everything a cheating client might send.
local process = require("@lune/process")
local H = require("../harness")
local check, step, send, Vector3 = H.check, H.step, H.send, H.Vector3
local Config, Ghosts, Targets = H.Config, H.load(H.server.Ghosts), H.load(H.server.Targets)
local S = Config.Ghosts

H.Round.setMode("doubles")
local players = {}
for id = 1, 8 do
	players[id] = H.join(id)
end
step(Config.Match.CountdownSeconds + 1)

local byTeam = {}
for _, player in players do
	local team = H.Round.teamOf(player)
	byTeam[team] = byTeam[team] or {}
	table.insert(byTeam[team], player)
end
local ghostA, mateA = byTeam.Red[1], byTeam.Red[2]
local enemy, enemy2 = byTeam.Blue[1], byTeam.Blue[2]
local ghostB, ghostB2 = byTeam.Green[1], byTeam.Green[2]

-- Spread everyone far apart, high up so nothing else touches them.
for i, player in players do
	H.moveTo(player, Vector3.new(i * 500, 200, 0))
end

local function ghostAt(player, team, position)
	local root = H.newInstance("Part")
	root.Position = position
	Ghosts.set(player, { player = player, team = team, root = root })
	return root
end

-- Messages sent since `from`, by effect name.
local function effects(from, name)
	local result = {}
	for i = from + 1, #H.sent do
		local message = H.sent[i]
		if message.name == "Effect" and message.args[1] == name then
			table.insert(result, message)
		end
	end
	return result
end
local function to(list, player)
	for _, message in list do
		if message.to == player then
			return message.args[2]
		end
	end
	return nil
end
local function cooldown(player, action)
	return H.Roster.get(player).cooldowns[action]
end

local origin = Vector3.new(0, 200, 0)
H.moveTo(enemy, origin)
H.moveTo(mateA, origin + Vector3.new(100, 0, 0))

-- A living player is not a ghost
local mark = #H.sent
send(mateA, "GhostPing", enemy.UserId)
send(mateA, "GhostSpook", enemy.UserId)
check(#effects(mark, "GhostPinged") == 0 and #effects(mark, "GhostSpooked") == 0, "non-ghost refused")
check(cooldown(mateA, "ghostPing") == nil, "and not charged")

local rootA = ghostAt(ghostA, "Red", origin + Vector3.new(10, 0, 0))

-- Junk ids
mark = #H.sent
for _, junk in { "1", {}, true, 0 / 0, math.huge, -math.huge, 1.5, 999999, -77, 0 } do
	send(ghostA, "GhostPing", junk)
	send(ghostA, "GhostSpook", junk)
end
send(ghostA, "GhostPing")
send(ghostA, "GhostSpook", nil)
check(#effects(mark, "GhostPinged") == 0 and #effects(mark, "GhostSpooked") == 0, "junk refused")

-- Teammates, themself, and enemies out of range
H.moveTo(mateA, origin)
send(ghostA, "GhostPing", mateA.UserId)
send(ghostA, "GhostSpook", mateA.UserId)
send(ghostA, "GhostPing", ghostA.UserId)
rootA.Position = origin + Vector3.new(S.PingRange + 1, 0, 0)
send(ghostA, "GhostPing", enemy.UserId)
rootA.Position = origin + Vector3.new(S.SpookRange + 1, 0, 0)
send(ghostA, "GhostSpook", enemy.UserId)
check(#effects(mark, "GhostPinged") == 0 and #effects(mark, "GhostSpooked") == 0, "teammate and range refused")
check(cooldown(ghostA, "ghostPing") == nil and cooldown(ghostA, "ghostSpook") == nil, "refusals cost nothing")

-- A good ping reaches only living teammates and the team's ghosts
rootA.Position = origin + Vector3.new(S.PingRange, 0, 0)
mark = #H.sent
send(ghostA, "GhostPing", enemy.UserId)
local pinged = effects(mark, "GhostPinged")
check(#pinged == 2, `ping goes to two, got {#pinged}`)
local data = to(pinged, mateA)
check(data and to(pinged, ghostA), "teammate and ghost told")
check(data.id == enemy.UserId and data.seconds == 3 and H.near(data.position, origin), "ping data")
check(data.model == enemy.Character, "model sent")
mark = #H.sent
rootA.Position = origin + Vector3.new(10, 0, 0)
send(ghostA, "GhostPing", enemy2.UserId)
check(#effects(mark, "GhostPinged") == 0, "15 second cooldown")

-- Only one ghost per team on the same enemy at a time; another team is not held back
step(S.PingCooldown + 0.1)
local ghostRed2 = mateA
ghostAt(ghostRed2, "Red", origin + Vector3.new(0, 0, 10))
send(ghostA, "GhostPing", enemy.UserId)
mark = #H.sent
send(ghostRed2, "GhostPing", enemy.UserId)
check(#effects(mark, "GhostPinged") == 0, "teammate ghost already pinged them")
check(cooldown(ghostRed2, "ghostPing") == nil, "no cooldown for that refusal")
ghostAt(ghostB, "Green", origin + Vector3.new(0, 0, -10))
send(ghostB, "GhostPing", enemy.UserId)
check(#effects(mark, "GhostPinged") > 0, "another team can ping them")
step(S.PingSeconds + 0.1)
mark = #H.sent
send(ghostRed2, "GhostPing", enemy.UserId)
check(#effects(mark, "GhostPinged") > 0, "free again once the ping ends")
Ghosts.set(ghostRed2, nil)

-- Bots have negative ids
local humanoid, botRoot = H.newInstance("Humanoid"), H.newInstance("Part")
humanoid.Health, humanoid.MaxHealth = 100, 100
botRoot.Position = origin + Vector3.new(0, 0, 20)
Targets.addBot(-3, function()
	return {
		id = -3,
		name = "Bot",
		team = "Yellow",
		humanoid = humanoid,
		root = botRoot,
		armor = 1,
		isProtected = false,
		hitBy = function() end,
	}
end)
step(S.PingCooldown)
mark = #H.sent
send(ghostA, "GhostPing", -3)
check(to(effects(mark, "GhostPinged"), ghostA).id == -3, "bot pinged")
mark = #H.sent
send(ghostA, "GhostSpook", -3)
check(#effects(mark, "GhostSpooked") == 0 and cooldown(ghostA, "ghostSpook") > H.now(), "bot spooked, silently")
humanoid.Health = 0
step(S.SpookCooldown + 0.1)
send(ghostA, "GhostSpook", -3)
check(cooldown(ghostA, "ghostSpook") < H.now(), "dead bot refused")
Targets.removeBot(-3)

-- Spook: only the victim hears it, on its own cooldown
mark = #H.sent
send(ghostA, "GhostSpook", enemy.UserId)
local spooked = effects(mark, "GhostSpooked")
check(#spooked == 1 and spooked[1].to == enemy, "only the victim")
step(S.PingCooldown)
mark = #H.sent
send(ghostA, "GhostSpook", enemy.UserId)
check(#effects(mark, "GhostSpooked") == 0, "30 second cooldown")
send(ghostA, "GhostPing", enemy.UserId)
check(#effects(mark, "GhostPinged") > 0, "ping cooldown is separate")

-- The ghost is told its cooldowns and who is nearby
mark = #H.sent
step(S.ShimmerInterval + 0.1)
local powers = to(effects(mark, "GhostPowers"), ghostA)
check(powers.active and powers.pingIn > 10 and powers.spookIn > 0, "cooldowns sent")
check(#powers.targets == 1 and powers.targets[1].id == enemy.UserId, "only nearby enemies listed")

-- Shimmer: enemies only, on change only, and it says nothing else
Ghosts.set(ghostB, nil)
rootA.Position = origin + Vector3.new(0, 0, 900)
step(1)
mark = #H.sent
rootA.Position = origin + Vector3.new(S.ShimmerRange, 0, 0)
step(3)
local shimmer = effects(mark, "GhostShimmer")
check(#shimmer == 1 and shimmer[1].to == enemy, `one message to one enemy, got {#shimmer}`)
local fields = 0
for _ in shimmer[1].args[2] do
	fields += 1
end
check(shimmer[1].args[2].near == true and fields == 1, "no position or name")
mark = #H.sent
rootA.Position = origin + Vector3.new(S.ShimmerRange + 1, 0, 0)
step(3)
shimmer = effects(mark, "GhostShimmer")
check(#shimmer == 1 and shimmer[1].args[2].near == false, "cleared once")

-- Teammates of the ghost never shimmer
H.moveTo(mateA, rootA.Position)
mark = #H.sent
step(1)
check(to(effects(mark, "GhostShimmer"), mateA) == nil, "no shimmer for own team")

-- Stops being a ghost: buttons go away
mark = #H.sent
Ghosts.set(ghostA, nil)
step(1)
check(to(effects(mark, "GhostPowers"), ghostA).active == false, "powers removed")
ghostAt(ghostB2, "Green", origin)
step(1)
H.leave(ghostB2)
Ghosts.set(ghostB2, nil)
step(1)

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
print("ghost powers test passed")
process.exit(0)
