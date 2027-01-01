-- Requests that arrive bunched together are taken, but never faster on average than the cooldown allows, and
-- a player can't keep the server busy refusing blocks. Also: a team whose last player leaves is gone.
local process = require("@lune/process")
local H = require("../harness")
local check, step, send, moveTo, Vector3, Grid, Config = H.check, H.step, H.send, H.moveTo, H.Vector3, H.Grid, H.Config
local Burst = H.load(H.shared.Rules.Burst)
local Match = H.load(H.shared.Rules.Match)

-- The rule: however the requests are timed, t seconds never allow more than burst + t / gap.
math.randomseed(11)
for _, case in { { gap = 0.08, burst = 4 }, { gap = 0.25, burst = 3 } } do
	local gap, burst = case.gap, case.burst
	local due: number? = nil
	local now, taken = 100, {}
	for _ = 1, 20000 do
		now += if math.random() < 0.02 then math.random() * 3 else math.random() * gap / 4
		if Burst.ready(due, now, gap, burst) then
			due = Burst.spend(due, now, gap)
			table.insert(taken, now)
		end
	end
	for i = 1, #taken, 7 do
		for j = i, math.min(#taken, i + 60) do
			check(j - i + 1 <= burst + (taken[j] - taken[i]) / gap + 1e-4, "never faster than the cooldown")
		end
	end
	local at = now + 100
	local count = 0
	while count < 100 and Burst.ready(due, at, gap, burst) do
		due = Burst.spend(due, at, gap)
		count += 1
	end
	check(count == burst, `a long rest earns {burst} and no more, got {count}`)
	-- An honest player on the cooldown who stalls for three of them loses nothing.
	due, at = nil, 1000
	for i = 0, 30 do
		local arrives = 1000 + gap * 1.2 * i
		if i >= 10 and i < 10 + burst - 1 then
			arrives = 1000 + gap * 1.2 * (10 + burst - 2) -- held back, then all at once
		end
		check(Burst.ready(due, arrives, gap, burst), "nothing honest is dropped")
		due = Burst.spend(due, arrives, gap)
	end
end

-- Through the real remotes.
local World = H.load(H.server.World)
H.Round.setMode("solos")
local a = H.join(1)
H.join(2)
H.join(3)
step(Config.Match.CountdownSeconds + 1)
local state = H.Roster.get(a)
local team = H.Round.teamOf(a)
state.inventory.blocks.clay = 200
for x = -6, 6 do
	check(World.at({ x = x, y = 0, z = 27 }), "ground to build on")
end
moveTo(a, Grid.toWorld({ x = 0, y = 0, z = 28 }) + Vector3.new(0, 4.5, 0))
step(2)

local function place(x: number, y: number, z: number): boolean
	send(a, "Place", H.vec({ x = x, y = y, z = z }), "clay")
	return World.at({ x = x, y = y, z = z }) ~= nil
end
for i = 1, 4 do
	check(place(i - 3, 1, 27), `bunched block {i} is taken`)
end
check(not place(2, 1, 27), "a fifth at once is not")
step(0.1)
check(place(2, 1, 27), "one more after a cooldown")

-- Breaking: three hits at once on wool-strength blocks count, a fourth does not.
step(2)
for x = -2, 2 do
	check(World.place({ x = x, y = 1, z = 26 }, "steel", "none"), "something to hit")
end
state.inventory.owned.pickaxe = true
H.methods.Raycast = function()
	return nil
end
local cell = { x = 0, y = 1, z = 26 }
local function hp(): number
	local entry = World.at(cell)
	return if entry then entry.hp else 0
end
moveTo(a, Grid.toWorld(cell) + Vector3.new(0, 4.5, 0))
local full = hp()
send(a, "Break", H.vec(cell))
local one = full - hp()
check(one > 0, "a hit does damage")
for _ = 1, 5 do
	send(a, "Break", H.vec(cell))
end
check(hp() == full - math.min(full, 3 * one), "three at once, no more")

-- Refusals: a flood of blocks the server finds out of sight (tests/specs/reach.luau covers what that is).
step(3)
local checked, refusing = 0, true
local real = World.canReach
World.canReach = function(at, root)
	checked += 1
	return not refusing and real(at, root)
end
local spot = { x = 3, y = 1, z = 27 }
check(not World.at(spot), "an open cell beside the others")
local SECONDS = 10
for _ = 1, SECONDS * 10 do
	step(0.1)
	for _ = 1, 10 do
		check(not place(spot.x, spot.y, spot.z), "refused")
	end
end
check(checked <= 12 + SECONDS * 4 + 2, `refusals checked: {checked} of {SECONDS * 1000} asked`)
check(checked >= 12, "the first ones are checked properly")
-- And an honest block is taken again within a moment of stopping.
refusing = false
step(0.5)
check(place(spot.x, spot.y, spot.z), "building works again straight after")

-- Out of all possible reach is turned down without searching.
local Reach = H.load(H.shared.Rules.Reach)
local looked = 0
local function solid(_, y)
	looked += 1
	return if y == 0 then 1 else 0
end
local here, still = { x = 0, y = 1.5, z = 0 }, { x = 0, y = 0, z = 0 }
check(not Reach.canReach(here, still, { x = 60, y = 1, z = 0 }, 6, solid), "far away")
check(looked <= 6, `far away costs nothing, looked {looked}`)

-- A team's last player leaving takes the team with them, and the match goes on.
local function match(assignment)
	local m = Match.new()
	m:begin(assignment)
	return m
end
local m = match({ [1] = "Red", [2] = "Red", [3] = "Blue", [4] = "Green" })
check(#m:playerLeft(1) == 0 and m.beds.Red, "a teammate is still there")
local events = m:playerLeft(2)
check(#events == 1 and events[1].type == "TeamLeft" and events[1].team == "Red", "the team has left")
check(not m.beds.Red and m.phase == "Playing", "bed gone, match on")
events = m:playerLeft(3)
check(m.phase == "Ended" and m.winner == "Green", "last one standing wins")
m = match({ [1] = "Red", [2] = "Blue", [3] = "Green" })
m:playerDied(1)
m:playerLeft(1)
check(not m.beds.Red and m.phase == "Playing", "leaving while waiting to respawn")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
