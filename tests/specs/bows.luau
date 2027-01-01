-- Bows: requests are checked, ammo is spent once, and arrows obey walls, teams, armor and resets.
local process = require("@lune/process")
local H = require("../harness")
local Vector3, Config, check, step, send = H.Vector3, H.Config, H.check, H.step, H.send
local Targets, Signals = H.load(H.server.Targets), H.load(H.server.Signals)
local Projectiles = H.load(H.server.Projectiles)
local Ghosts = H.load(H.server.Ghosts)

local a, b = H.join(1), H.join(2)
local AHEAD = Vector3.new(0, 0, 1)
local function arrows(player)
	return H.Roster.get(player).inventory.items.arrows
end
local function health(player)
	return player.Character:FindFirstChildOfClass("Humanoid").Health
end
local sources = {}
Signals.Hit.on(function(_, _, _, source)
	table.insert(sources, source)
end)

H.Roster.get(a).inventory.owned.bow = true
H.Roster.get(a).inventory.items.arrows = 5
send(a, "Shoot", "bow", AHEAD)
check(arrows(a) == 5 and Projectiles.count() == 0, "no shooting in the lobby")

step(Config.Match.CountdownSeconds + 1)
step(Config.Combat.SpawnProtection + 1)
local inventory = H.Roster.get(a).inventory
inventory.owned.bow, inventory.items.arrows = false, 40

local function reset()
	step(Config.Arrow.Lifetime + 1) -- clears cooldowns and arrows in flight
	for _, player in { a, b } do
		player.Character:FindFirstChildOfClass("Humanoid").Health = 100
		H.rootOf(player).AssemblyLinearVelocity = Vector3.zero
	end
	H.moveTo(a, Vector3.new(0, 60, 0))
	H.moveTo(b, Vector3.new(0, 60, 30))
end
reset()

-- Rejected requests cost nothing
local function hold(bowId)
	H.Roster.get(a).equipped = bowId
end
hold("bow")
send(a, "Shoot", "bow", AHEAD)
check(arrows(a) == 40, "bow not owned")
inventory.owned.bow = true
hold("sword")
send(a, "Shoot", "bow", AHEAD)
check(arrows(a) == 40 and Projectiles.count() == 0, "a bow that isn't in hand can't shoot")
send(a, "Equip", "bow")
check(H.Roster.get(a).equipped == "bow", "equipping the bow")
for _, bad in
	{
		Vector3.new(0 / 0, 0, 1),
		Vector3.new(math.huge, 0, 0),
		Vector3.zero,
		Vector3.new(0, 0, 50),
		"north",
		{},
		5,
	}
do
	send(a, "Shoot", "bow", bad)
end
send(a, "Shoot", "bow")
send(a, "Shoot", "Damage", AHEAD)
send(a, "Shoot", "sword", AHEAD)
send(a, "Shoot", { "bow" }, AHEAD)
send(a, "Shoot", nil, AHEAD)
send(a, "Shoot", "crossbow", AHEAD)
send(a, "Shoot", "redBow", AHEAD)
check(arrows(a) == 40 and Projectiles.count() == 0, "bad requests are ignored")
inventory.items.arrows = 0
send(a, "Shoot", "bow", AHEAD)
check(arrows(a) == 0 and Projectiles.count() == 0, "no arrows")
inventory.items.arrows = 40

-- One arrow per shot, cooldown, damage, knockback
send(a, "Shoot", "bow", AHEAD)
send(a, "Shoot", "bow", AHEAD)
check(arrows(a) == 39 and Projectiles.count() == 1, "spam spends one arrow")
step(1)
check(H.rootOf(b).AssemblyLinearVelocity.Z > 0, "knocked back")
check(Projectiles.count() == 0, "arrow used up")
check(arrows(a) == 39, "hitting costs nothing more")

reset()
send(a, "Shoot", "bow", AHEAD)
step(0.5)
send(a, "Shoot", "bow", AHEAD)
check(arrows(a) == 38, "still reloading")
step(0.5)
send(a, "Shoot", "bow", AHEAD)
check(arrows(a) == 37, "reloaded")

-- Every bow: its damage through cloth and diamond armor, its source and its own reload
local count = 0
for bowId, bow in Config.Bows do
	count += 1
	inventory.owned[bowId] = true
	for _, tier in { 1, 4 } do
		reset()
		hold(bowId)
		H.Roster.get(b).inventory.armor = tier
		local before = arrows(a)
		send(a, "Shoot", bowId, AHEAD)
		step(bow.Cooldown - 0.3)
		send(a, "Shoot", bowId, AHEAD)
		check(arrows(a) == before - 1, `{bowId} reload`)
		local expected = 100 - bow.Damage * (1 - Config.Combat.ArmorReduction[tier])
		check(math.abs(health(b) - expected) < 1e-4, `{bowId} damage at tier {tier}, got {health(b)}`)
		check(sources[#sources] == bowId, `{bowId} source`)
	end
end
check(count == 3, "three bows")
check(Config.Bows.redBow.Damage == 40 and Config.Bows.crossbow.Cooldown == 1.25, "numbers")
H.Roster.get(b).inventory.armor = 1

-- Each bow has its own look, and the faster crossbow reload is honoured
for bowId, look in { bow = "Arrow", crossbow = "Bolt", redBow = "RedArrow" } do
	reset()
	hold(bowId)
	send(a, "Shoot", bowId, AHEAD)
	check(H.sent[#H.sent].args[1] == look, `{bowId} look`)
end
reset()
hold("crossbow")
send(a, "Shoot", "crossbow", AHEAD)
local before = arrows(a)
step(1.3)
send(a, "Shoot", "crossbow", AHEAD)
check(arrows(a) == before - 1, "crossbow reloads in 1.25 s")

-- Owning every bow doesn't let a client shoot the ones it isn't holding
reset()
hold("bow")
local held = arrows(a)
send(a, "Shoot", "crossbow", AHEAD)
send(a, "Shoot", "redBow", AHEAD)
check(arrows(a) == held and Projectiles.count() == 0, "only the bow in hand")

-- One reload for all the bows: changing bow never beats the wait of the bow just shot
for first, a1 in Config.Bows do
	for second in Config.Bows do
		reset()
		hold(first)
		send(a, "Shoot", first, AHEAD)
		local had = arrows(a)
		hold(second)
		H.advance(a1.Cooldown - Config.Arrow.EarlyAllowance - 0.02)
		send(a, "Shoot", second, AHEAD)
		check(arrows(a) == had, `{second} right after {first} beat its reload`)
		H.advance(0.04)
		send(a, "Shoot", second, AHEAD)
		check(arrows(a) == had - 1, `{second} after {first}'s reload`)
	end
end

-- Uneven ping: a shot that arrives a little early is taken
reset()
hold("bow")
send(a, "Shoot", "bow", AHEAD)
local had = arrows(a)
H.advance(Config.Bows.bow.Cooldown - 0.08)
send(a, "Shoot", "bow", AHEAD)
check(arrows(a) == had - 1, "a slightly early shot is honoured")

-- ...but a spammer gains nothing by it. Every bow, asked for every frame over a minute, never gets ahead of
-- one shot per reload by more than the allowance, which is a single head start and does not add up.
inventory.items.arrows = 1000
for bowId, bow in Config.Bows do
	reset()
	hold(bowId)
	local shots, elapsed, frame = 0, 0, 1 / 60
	while elapsed < 60 do
		local before = arrows(a)
		send(a, "Shoot", bowId, AHEAD)
		if arrows(a) < before then
			local earliest = shots * bow.Cooldown - Config.Arrow.EarlyAllowance
			check(elapsed >= earliest - 1e-6, `{bowId} shot {shots + 1} at {elapsed}, due {shots * bow.Cooldown}`)
			shots += 1
		end
		H.advance(frame)
		elapsed += frame
	end
	local honest = math.floor(60 / bow.Cooldown) + 1
	check(shots <= honest + 1 and shots >= honest - 1, `{bowId}: {shots} spammed shots, honest {honest}`)
	print(`{bowId}: {shots} shots in 60 s of spam; one per reload would be {honest}`)
end
-- Alternating bows is no faster than the reloads of the bows shot
reset()
local order, shots, elapsed, waited = { "bow", "crossbow", "redBow" }, 0, 0, 0
while elapsed < 30 do
	local bowId = order[shots % 3 + 1]
	hold(bowId)
	local before = arrows(a)
	send(a, "Shoot", bowId, AHEAD)
	if arrows(a) < before then
		check(elapsed >= waited - Config.Arrow.EarlyAllowance - 1e-6, "switching beat a reload")
		waited += Config.Bows[bowId].Cooldown
		shots += 1
	end
	H.advance(1 / 60)
	elapsed += 1 / 60
end
check(shots > 20, "switching still shoots")
inventory.items.arrows = 40

-- Teammates, spawn protection and ghosts
local function bot(id, team, position, isProtected)
	local humanoid, root = H.newInstance("Humanoid"), H.newInstance("Part")
	humanoid.Health, humanoid.MaxHealth = 100, 100
	root.Position, root.AssemblyLinearVelocity = position, Vector3.zero
	Targets.addBot(id, function()
		return {
			id = id,
			name = "Bot",
			team = team,
			humanoid = humanoid,
			root = root,
			armor = 1,
			isProtected = isProtected,
			hitBy = function() end,
		}
	end)
	return humanoid
end
reset()
hold("bow")
local mate = bot(-1, H.Round.teamOf(a), Vector3.new(0, 61, 10), false)
local shielded = bot(-2, "Nobody", Vector3.new(0, 61, 16), true)
local ghostRoot = H.newInstance("Part")
ghostRoot.Position = Vector3.new(0, 61, 20)
Ghosts.set(H.newInstance("Player"), { player = a, team = "Nobody", root = ghostRoot })
send(a, "Shoot", "bow", AHEAD)
step(1)
check(mate.Health == 100, "no friendly fire")
check(shielded.Health == 100, "spawn protection")
check(health(b) < 100, "passed through them and the ghost")
Targets.removeBot(-1)
Targets.removeBot(-2)

-- A wall in the way stops the arrow
reset()
local raycast = H.methods.Raycast
H.methods.Raycast = function(_, origin, direction)
	if origin.Z <= 15 and origin.Z + direction.Z >= 15 then
		local position = origin + direction * ((15 - origin.Z) / direction.Z)
		return { Position = position, Normal = Vector3.new(0, 0, -1) }
	end
	return nil
end
send(a, "Shoot", "bow", AHEAD)
step(1)
check(health(b) == 100 and Projectiles.count() == 0, "wall blocks the arrow")
H.methods.Raycast = raycast

-- Gravity and lifetime, through the stepper itself
reset()
local hit
local function launch(origin)
	Projectiles.launch({
		origin = origin,
		velocity = Vector3.new(0, 0, 100),
		gravity = 50,
		radius = 2,
		team = "Nobody",
		lifetime = 2,
		onHit = function(target)
			hit = target
		end,
	})
end
local low = bot(-3, "Other", Vector3.new(500, 75, 100), false)
launch(Vector3.new(500, 100, 0))
step(3)
check(hit and hit.id == -3 and low.Health == 100, "arrow drops 25 studs over one second")
check(Projectiles.count() == 0, "gone")
hit = nil
launch(Vector3.new(900, 100, 0))
step(1.5)
check(Projectiles.count() == 1, "still flying")
step(1)
check(Projectiles.count() == 0 and hit == nil, "expires without a hit")
Targets.removeBot(-3)

-- Reset and leaving remove arrows in flight, and tell clients
reset()
hold("redBow")
send(a, "Shoot", "redBow", AHEAD)
check(Projectiles.count() == 1, "in flight")
check(H.sent[#H.sent].args[1] == "RedArrow", "red arrow look")
local sentBefore = #H.sent
Signals.WorldReset.fire()
check(Projectiles.count() == 0, "cleared on reset")
local told = false
for i = sentBefore + 1, #H.sent do
	told = told or H.sent[i].args[1] == "RedArrowEnd"
end
check(told, "clients told")
step(1)
check(health(b) == 100, "a cleared arrow hurts nobody")
hold("bow")
send(a, "Shoot", "bow", AHEAD)
Signals.PlayerRemoving.fire(a)
check(Projectiles.count() == 0, "cleared when the shooter leaves")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
