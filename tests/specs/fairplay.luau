-- The fair play watcher: honest players of many kinds stay under the limit, scripted ones pass it, it only
-- ever records, and no remote can be flooded into answering or erroring.
local process = require("@lune/process")
local H = require("../harness")
local Vector3, Config, check, step, send = H.Vector3, H.Config, H.check, H.step, H.send
local Rules = H.load(H.shared.Rules.FairPlay)

local REACH, LIMIT = Config.Combat.Reach, Rules.LIMIT
local COOLDOWN = Config.Combat.SwingCooldown

-- Simulated players --------------------------------------------------------------
-- What the server would see of one player over a long fight. Angles are in degrees.
type Style = {
	name: string,
	gap: () -> number, -- seconds between presses
	jitter: number, -- network delay, up to this many seconds
	stall: boolean?, -- now and then the connection hangs, then delivers everything at once
	aimError: () -> number, -- between the aim sent and the true direction
	distance: () -> number,
	flip: number, -- chance that a hit is on a second enemy behind them
	hitChance: number,
	still: boolean?, -- neither the camera nor the enemy moves
	odd: number?, -- chance of a request the server can't make sense of
}

local function normal(deviation: number): number
	return deviation * math.sqrt(-2 * math.log(1 - math.random())) * math.cos(2 * math.pi * math.random())
end
local function between(low: number, high: number): number
	return low + math.random() * (high - low)
end
local function holding(fps: number): () -> number
	-- The client presses again on the first frame after the cooldown.
	return function()
		local frame = 1 / (fps * between(0.85, 1.15))
		return math.ceil(COOLDOWN / frame) * frame
	end
end

-- Returns the highest recorded level and the parts of the score at that moment.
local function play(style: Style, seconds: number): (number, any)
	local t = Rules.new()
	local now, highest, worst = 100, 0, {}
	local nextCheck, heading = now, 0
	local stallAt = now + 20
	local arrival = now
	while now < 100 + seconds do
		now += style.gap()
		local at = now + between(0, style.jitter)
		if style.stall and now > stallAt then
			at = stallAt + 4
			if now > stallAt + 4 then
				stallAt += 25
			end
		end
		arrival = math.max(arrival, at) -- remotes arrive in order
		Rules.attack(t, arrival, "swing", COOLDOWN)
		if style.odd and math.random() < style.odd then
			Rules.refused(t, arrival)
		end
		if math.random() < style.hitChance then
			local flip = math.random() < style.flip
			if not style.still then
				heading += normal(25) + (if flip then 180 else 0)
			end
			local bearing = math.rad(heading)
			local aim = math.rad(heading + style.aimError())
			Rules.hit(t, arrival, {
				target = if flip then 2 else 1,
				distance = style.distance(),
				toX = math.cos(bearing),
				toZ = math.sin(bearing),
				aimX = math.cos(aim),
				aimZ = math.sin(aim),
			})
		end
		while nextCheck <= arrival do
			local level, parts = Rules.update(t, nextCheck, REACH)
			if level > highest then
				highest, worst = level, parts
			end
			nextCheck += 1
		end
	end
	return highest, worst
end

local function describe(parts: any): string
	local out = {}
	for name, points in parts do
		if points > 0 then
			table.insert(out, `{name}={math.floor(points * 10) / 10}`)
		end
	end
	return table.concat(out, " ")
end

local function spread(deviation: number): () -> number
	return function()
		return normal(deviation)
	end
end
local function anywhere(): number
	return between(3, REACH)
end

local HONEST: { Style } = {
	{
		name = "PC holding the button",
		gap = holding(60),
		jitter = 0.03,
		aimError = spread(8),
		distance = anywhere,
		flip = 0.1,
		hitChance = 0.5,
	},
	{
		name = "PC at 240 fps",
		gap = holding(240),
		jitter = 0.01,
		aimError = spread(5),
		distance = anywhere,
		flip = 0.1,
		hitChance = 0.6,
	},
	{
		name = "PC clicking by hand",
		gap = function()
			return math.max(COOLDOWN, 0.5 + normal(0.08))
		end,
		jitter = 0.03,
		aimError = spread(6),
		distance = anywhere,
		flip = 0.1,
		hitChance = 0.5,
	},
	{
		name = "phone tapping",
		gap = function()
			return math.max(COOLDOWN, 0.7 + normal(0.15))
		end,
		jitter = 0.08,
		aimError = spread(20),
		distance = function()
			return between(3, 12)
		end,
		flip = 0.15,
		hitChance = 0.4,
	},
	{
		name = "old phone at 15 fps",
		gap = holding(15),
		jitter = 0.1,
		aimError = spread(25),
		distance = anywhere,
		flip = 0.2,
		hitChance = 0.4,
	},
	{
		name = "gamepad",
		gap = holding(60),
		jitter = 0.05,
		aimError = spread(12),
		distance = anywhere,
		flip = 0.1,
		hitChance = 0.45,
	},
	{
		name = "high ping with stalls",
		gap = holding(60),
		jitter = 0.4,
		stall = true,
		aimError = spread(10),
		distance = anywhere,
		flip = 0.1,
		hitChance = 0.4,
		odd = 0.01,
	},
	{
		name = "very good player",
		gap = holding(144),
		jitter = 0.02,
		aimError = spread(2.5),
		distance = function()
			-- Keeps enemies at arm's length on purpose.
			return if math.random() < 0.4 then between(REACH - 0.8, REACH) else between(6, REACH - 0.8)
		end,
		flip = 0.3,
		hitChance = 0.8,
	},
	{
		name = "outstanding player",
		gap = holding(240),
		jitter = 0.01,
		aimError = spread(1.5),
		distance = function()
			return if math.random() < 0.5 then between(REACH - 1, REACH) else between(5, REACH - 1)
		end,
		flip = 0.35,
		hitChance = 0.85,
	},
	{
		name = "surrounded",
		gap = holding(60),
		jitter = 0.03,
		aimError = spread(6),
		distance = anywhere,
		flip = 0.9,
		hitChance = 0.8,
	},
	{
		name = "camera left still",
		gap = holding(60),
		jitter = 0.02,
		aimError = function()
			return 0.2
		end,
		distance = anywhere,
		flip = 0,
		hitChance = 0.2,
		still = true,
	},
}

local function perfect(): number
	return normal(0.1)
end
local function edgeOfReach(): number
	return between(REACH - 0.3, REACH)
end
local function exact(): number
	return COOLDOWN + 0.001
end

local CHEATS: { Style } = {
	{
		name = "auto-clicker at 15 a second",
		gap = function()
			return 1 / 15
		end,
		jitter = 0.03,
		aimError = spread(8),
		distance = anywhere,
		flip = 0.1,
		hitChance = 0.1,
	},
	{
		name = "aim bot",
		gap = holding(60),
		jitter = 0.03,
		aimError = perfect,
		distance = anywhere,
		flip = 0.1,
		hitChance = 0.7,
	},
	{
		name = "aim bot at full reach",
		gap = exact,
		jitter = 0.02,
		aimError = perfect,
		distance = edgeOfReach,
		flip = 0.1,
		hitChance = 0.7,
	},
	{
		name = "kill aura",
		gap = exact,
		jitter = 0.02,
		aimError = perfect,
		distance = edgeOfReach,
		flip = 0.9,
		hitChance = 0.9,
	},
	{
		name = "metronome clicker with full reach",
		gap = function()
			return 0.62
		end,
		jitter = 0.002,
		aimError = spread(6),
		distance = edgeOfReach,
		flip = 0.1,
		hitChance = 0.8,
	},
	{
		name = "malformed requests from a full reach script",
		gap = holding(60),
		jitter = 0.03,
		aimError = spread(6),
		distance = edgeOfReach,
		flip = 0.1,
		hitChance = 0.7,
		odd = 0.3,
	},
}

local report = {}
for seed = 1, 8 do
	math.randomseed(seed)
	for _, style in HONEST do
		local level, parts = play(style, 600)
		check(level < LIMIT, `honest "{style.name}" scored {level} (seed {seed}): {describe(parts)}`)
		report[style.name] = math.max(report[style.name] or 0, level)
	end
	for _, style in CHEATS do
		local level, parts = play(style, 180)
		check(level >= LIMIT, `cheat "{style.name}" only scored {level} (seed {seed}): {describe(parts)}`)
	end
end
for _, style in HONEST do
	print(string.format("  honest %-24s highest %.1f", style.name, report[style.name]))
end

-- The record fades, and a new episode is only announced once it has properly fallen.
do
	local t = Rules.new()
	for i = 1, 600 do
		Rules.attack(t, 100 + i / 20, "swing", COOLDOWN)
	end
	local level, _, newly = Rules.update(t, 130, REACH)
	check(level >= LIMIT and newly, "flood flagged")
	check(not select(3, Rules.update(t, 131, REACH)), "flagged once")
	local later = Rules.update(t, 161, REACH)
	check(later < level and later > level - 2, `fades slowly: {level} to {later}`)
	check(Rules.update(t, 1000, REACH) == 0, "fades away")
end

-- The server feature -------------------------------------------------------------
local ServerStorage = H.services.ServerStorage
H.Round.setMode("solos")
local a, b = H.join(1), H.join(2)
step(Config.Match.CountdownSeconds + 1 + Config.Combat.SpawnProtection)
local function level(player): number
	local folder = ServerStorage.FindFirstChild(ServerStorage, "FairPlay")
	return folder.GetAttribute(folder, `p{player.UserId}`) or 0
end
local function place(distance: number)
	H.moveTo(a, Vector3.new(0, 60, 0))
	H.moveTo(b, Vector3.new(0, 60, distance))
	b.Character.Humanoid.Health = 100
end

-- Ordinary swings that land are recorded and score nothing
for i = 1, 30 do
	place(5 + i % 6)
	send(a, "Swing", Vector3.new(math.sin(i) * 0.2, -0.3, 1).Unit, "sword")
	check(b.Character.Humanoid.Health < 100, "the swing landed")
	step(COOLDOWN + 0.05)
end
step(1.2)
check(level(a) == 0, `ordinary fighting scored {level(a)}`)

step(60) -- so the honest hits have left the window

-- Exact aim at the limit of reach, on an aim that keeps moving
for i = 1, 30 do
	local bearing = math.rad(i * 23)
	local direction = Vector3.new(math.sin(bearing), 0, math.cos(bearing))
	H.moveTo(a, Vector3.new(0, 60, 0))
	H.moveTo(b, Vector3.new(0, 60, 0) + direction * (REACH - 0.1))
	b.Character.Humanoid.Health = 100
	send(a, "Swing", direction, "sword")
	step(COOLDOWN + 0.05)
end
step(1.2)
check(level(a) >= LIMIT, `exact aim at full reach scored {level(a)}`)
check(level(b) == 0, "the victim is not blamed")
-- Nothing is done to them
check(H.Roster.get(a) and H.Round.activeTeam(a) and a.Parent, "the player plays on")
check(a.GetAttribute(a, "FairPlayScore") == nil, "nothing is put where clients could read it")
H.leave(a)
check(level(a) == 0, "forgotten when they leave")

-- Floods: nothing may error, and nothing may be answered or relayed once per message
local c = H.join(4)
local huge = {}
for i = 1, 100000 do
	huge[i] = { i }
end
local CLIENT = {
	"Swing",
	"Place",
	"Break",
	"Buy",
	"UseAbility",
	"SelectKit",
	"Equip",
	"Shoot",
	"UseItem",
	"GiveRed",
	"VoteMode",
	"VoteMap",
	"SetPractice",
	"PickBedColor",
	"GhostMove",
	"GhostPing",
	"GhostSpook",
	"Ready",
}
local junk = { huge, 0 / 0, math.huge, string.rep("x", 100000), Vector3.new(0 / 0, math.huge, 0), true }
local function flood(label: string)
	for _, remote in CLIENT do
		local before = #H.sent
		for _ = 1, 100 do
			send(c, remote)
			for _, value in junk do
				send(c, remote, value, value)
			end
		end
		-- Buy away from a shop, and the rest of these, say nothing at all to junk.
		check(#H.sent - before <= 20, `{label}: a flood of {remote} sent {#H.sent - before} messages`)
	end
end
flood("spectating")
flood("as a fighter")
H.load(H.server.Features.GhostLife).force(b)
c = b
flood("as a ghost")
local Targets = H.load(H.server.Targets)
for _, target in Targets.all() do
	local before = #H.sent
	for _ = 1, 500 do
		send(b, "GhostPing", target.id)
		send(b, "GhostSpook", target.id)
	end
	check(#H.sent - before <= 40, `ghost requests sent {#H.sent - before} messages`)
end
-- And back in the lobby, where the votes are open
for _, player in H.services.Players.GetPlayers(H.services.Players) do
	if player ~= b then
		H.leave(player)
	end
end
step(Config.Match.EndedSeconds + 2)
check(H.Round.phase() ~= "Playing", "back in the lobby")
flood("in the lobby")

step(2)
check(#H.warnings == 0, "warnings:\n" .. table.concat(H.warnings, "\n", 1, math.min(#H.warnings, 5)))
process.exit(0)
