-- Hostile calls to every remote in Net, including ones added later: wrong types, bad numbers, junk tables,
-- every phase, dead, without a character and just after leaving. Seeded, so a failure repeats.
local process = require("@lune/process")
local H = require("../harness")
local Vector3, Config, check, step, send = H.Vector3, H.Config, H.check, H.step, H.send
local Ghosts = H.load(H.server.Ghosts)
local Shop = H.load(H.shared.Rules.Shop)

local SEED = 90210
local RANDOM_CALLS = 120 -- per remote and scenario
math.randomseed(SEED)

local remotes = {}
for _, remote in H.services.ReplicatedStorage.Remotes:GetChildren() do
	table.insert(remotes, remote.Name)
end
table.sort(remotes)

H.Round.setMode("solos")
local attacker, victim = H.join(1), H.join(2)
local FAR = Vector3.new(0, 60, 0) -- nothing to reach from here

-- What the pool of arguments is drawn from --------------------------------------
local nan, inf = 0 / 0, math.huge
local cyclic = {}
cyclic.self, cyclic[1] = cyclic, cyclic
local deep = {}
for _ = 1, 500 do
	deep = { deep }
end
local numbers = { 0, 1, -1, 0.5, -0.5, 2 ^ 31, 2 ^ 53, -2 ^ 53, 1e308, -1e308, nan, inf, -inf, 1e-308, 2, 5, 1000000 }
local strings = {
	"",
	" ",
	"\0",
	"__index",
	"__proto__",
	"nil",
	"1",
	"-1",
	"sword",
	"hammer",
	"tools",
	"bed",
	"map",
	"Red",
	"Blue",
	"solos",
	"quints",
	"bulwark",
	"gust",
	"mender",
	"bow",
	"crossbow",
	"arrows",
	"tnt",
	"fireball",
	"pearl",
	"speed",
	"apple",
	"bridge",
	"pvp",
	"CLAY",
	string.rep("a", 100000),
	string.rep("é", 5000),
}
for id in Shop.ById do
	table.insert(strings, id)
end
for _, id in Config.BlockOrder do
	table.insert(strings, id)
end
table.sort(strings)

local part = H.newInstance("Part")
part.Position = Vector3.zero
local pool: { any } = {
	true,
	false,
	{},
	{ 1, 2, 3 },
	{ X = 1, Y = 2, Z = 3 },
	{ x = 1, y = 1, z = 7 },
	{ Id = "clay", Cost = -100 },
	cyclic,
	deep,
	part,
	attacker,
	victim,
	function() end,
	coroutine.create(function() end),
	buffer.create(64),
	H.CFrame.new(1, 2, 3),
	require("@lune/roblox").Vector2.new(1, 1),
	Vector3.zero,
	Vector3.new(nan, nan, nan),
	Vector3.new(inf, -inf, inf),
	Vector3.new(1e30, 0, 1),
	Vector3.new(0.5, 1.25, 7),
	Vector3.new(0, 1, 0),
	Vector3.new(1, 0, 0),
	Vector3.new(0, 1e9, 0),
}
for _, n in numbers do
	table.insert(pool, n)
end
for _, s in strings do
	table.insert(pool, s)
end

local function randomValue(): any
	local roll = math.random(10)
	if roll <= 2 then
		return nil
	elseif roll == 3 then
		-- A plausible cell or aim near the attacker, so some calls get past the first checks.
		local at = attacker.Character and attacker.Character:FindFirstChild("HumanoidRootPart")
		local from = if at then at.Position else FAR
		local cell = Vector3.new(
			math.round(from.X / 3) + math.random(-8, 8),
			math.round(from.Y / 3) + math.random(-3, 3),
			math.round(from.Z / 3) + math.random(-8, 8)
		)
		return cell
	elseif roll == 4 then
		return math.random(-10, 10)
	end
	return pool[math.random(#pool)]
end

-- Invariants --------------------------------------------------------------------
local function whole(n, max, what)
	check(type(n) == "number" and n >= 0 and n % 1 == 0 and n <= max, `{what} became {n}`)
end

-- Everything a player owns, as one comparable string.
local function fingerprint(player)
	local state = H.Roster.get(player)
	if not state then
		return "gone"
	end
	local inv, out = state.inventory, {}
	for _, group in { "resources", "blocks", "items", "owned" } do
		for id, value in inv[group] do
			table.insert(out, `{group}.{id}={value}`)
		end
	end
	table.sort(out)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChild("Humanoid")
	table.insert(out, `{inv.sword},{inv.armor},{state.kit},{state.equipped}`)
	table.insert(out, if root then `{root.Position},{root.AssemblyLinearVelocity},{humanoid.Health}` else "nobody")
	return table.concat(out, ";")
end

-- The attacker owns nothing, so nothing may ever be gained. Blocks may only be used up.
local limits
local function record()
	local inv = H.Roster.get(attacker).inventory
	limits = { sword = inv.sword, armor = inv.armor, blocks = {}, items = {}, owned = {}, resources = {} }
	for _, group in { "blocks", "items", "owned", "resources" } do
		for id, value in inv[group] do
			limits[group][id] = value
		end
	end
end

local function invariants(label)
	local state = H.Roster.get(attacker)
	if not state then
		return
	end
	local inv = state.inventory
	for id, count in inv.resources do
		whole(count, 1e9, `{label}: resource {id}`)
		-- Ghosts may collect iron for their team, so silver can rise once someone is a ghost.
		local ghostly = id == "silver" and next(Ghosts.all()) ~= nil
		check(count <= limits.resources[id] or ghostly, `{label}: free {id}`)
	end
	for _, group in { "blocks", "items" } do
		for id, count in inv[group] do
			whole(count, Config.MaxStack, `{label}: {group} {id}`)
			check(count <= limits[group][id], `{label}: free {group} {id}`)
		end
	end
	for id, has in inv.owned do
		check(not has or limits.owned[id], `{label}: free {id}`)
	end
	check(inv.sword <= limits.sword and inv.armor <= limits.armor, `{label}: free gear`)
end

local calls, failures = 0, {}
local function fire(player, remote, label, ...)
	calls += 1
	local ok, message = pcall(send, player, remote, ...)
	if not ok and #failures < 10 then
		table.insert(failures, `{label} {remote}: {message}`)
	end
end

local function hostile(label, prepare)
	local before
	local function ready()
		if prepare then
			prepare()
		end
	end
	ready()
	if H.Roster.get(attacker) then
		record()
		before = fingerprint(victim)
	end
	local function after(remote)
		invariants(`{label} {remote}`)
		if before then
			check(fingerprint(victim) == before, `{label} {remote}: changed another player`)
		end
	end
	for _, remote in remotes do
		fire(attacker, remote, label)
		for _, value in pool do
			-- Skipping the cooldowns lets every value reach the validation behind them.
			local state = H.Roster.get(attacker)
			if state then
				table.clear(state.cooldowns)
			end
			fire(attacker, remote, label, value)
			fire(attacker, remote, label, value, value)
		end
		after(remote)
		for i = 1, RANDOM_CALLS do
			local state = H.Roster.get(attacker)
			if state and math.random(4) > 1 then
				table.clear(state.cooldowns)
			end
			local args = table.create(5)
			local n = math.random(0, 5)
			for index = 1, n do
				args[index] = randomValue()
			end
			fire(attacker, remote, label, table.unpack(args, 1, n))
			if i % 60 == 0 then
				step(0.1)
				ready()
			end
		end
		after(remote)
	end
end

-- Keep the two players apart and the attacker away from generators and shops.
local function apart()
	if attacker.Character then
		H.moveTo(attacker, FAR)
		attacker.Character.HumanoidRootPart.AssemblyLinearVelocity = Vector3.zero
	end
end
local function empty(player)
	local inv = H.Roster.get(player).inventory
	for _, group in { inv.resources, inv.items } do
		for id in group do
			group[id] = 0
		end
	end
end

local function phase()
	return H.lastState().phase
end

step(0.1)
check(phase() == "Countdown", "countdown")
H.moveTo(victim, Vector3.new(30, 114, 0))
hostile("countdown", nil)

step(Config.Match.CountdownSeconds + 1)
check(phase() == "Playing", "playing")
empty(attacker)
H.moveTo(victim, Vector3.new(200, 60, 200))
victim.Character.HumanoidRootPart.AssemblyLinearVelocity = Vector3.zero
hostile("playing", apart)

-- At the shop with nothing to spend
hostile("broke at shop", function()
	H.moveTo(attacker, H.Grid.standing(H.baseOf(H.Round.teamOf(attacker)).shop))
end)

local character = attacker.Character
attacker.Character = nil
hostile("no character", nil)
attacker.Character = character

character.Humanoid.Health = 0 -- dies; respawning
hostile("respawning", nil)
step(Config.Match.RespawnSeconds + 1)
check(H.Round.activeTeam(attacker), "respawned")

-- Dead for good
H.Round.breakBed(H.Round.teamOf(attacker), victim)
H.join(3) -- joins as a spectator
attacker.Character.Humanoid.Health = 0
check(phase() == "Ended", "match ended")
empty(attacker)
hostile("ended", apart)

-- Only just back, so that the whole countdown is left for the calls below.
for _ = 1, Config.Match.EndedSeconds * 10 + 5 do
	if phase() ~= "Ended" then
		break
	end
	step(0.1)
end
check(phase() ~= "Playing" and phase() ~= "Ended", "back in the lobby")
empty(attacker)
hostile("lobby", apart)
check(phase() ~= "Playing", "the lobby calls ended before the next match")

-- Just after leaving
step(Config.Match.CountdownSeconds + 1)
H.leave(attacker)
hostile("after leaving", nil)
check(H.Roster.get(attacker) == nil and H.Round.teamOf(attacker) == nil, "leaving left state behind")
step(1)

check(#failures == 0, "errors:\n" .. table.concat(failures, "\n"))
check(#H.warnings == 0, "warnings:\n" .. table.concat(H.warnings, "\n", 1, math.min(#H.warnings, 10)))
print(`{calls} hostile calls to {#remotes} remotes, seed {SEED}`)
process.exit(0)
