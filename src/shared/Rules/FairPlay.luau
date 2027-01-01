--!strict
-- How much a player's recent fighting looks like a script's. Pure scoring: the server feeds it what it saw.
-- It only ever records. Every sign is weak on its own (see MAX), because a false accusation is worse than a miss.

export type Hit = {
	target: number,
	distance: number, -- studs between the two bodies when the server resolved the hit
	toX: number, -- flat direction from attacker to target
	toZ: number,
	aimX: number, -- flat direction the client sent
	aimZ: number,
}

type Record = Hit & { at: number }

export type Vec = { X: number, Y: number, Z: number }

-- The latest yes/no answers to one question about a player's aim, and how many were yes.
type Ring = { values: { boolean }, next: number, yes: number }

export type Tracker = {
	-- These outlast a match: they hold only angles, and a habit takes many swings to show.
	steady: Ring,
	snap: Ring,
	lead: Ring,
	hidden: Ring,
	swingAt: number,
	swingX: number,
	swingZ: number,
	turned: number, -- degrees the aim moved between the last two swings, if they were close together
	rates: { [string]: { cooldown: number, buckets: { [number]: number } } },
	refusedAt: { [number]: number }, -- count per second
	swingTimes: { number },
	hits: { Record },
	level: number,
	levelAt: number,
	flagged: boolean,
}

local FairPlay = {}

FairPlay.LIMIT = 10
-- The most each sign can add. Only pressing far faster than the game allows can pass the limit alone,
-- apart from aim so exact, so often, that no hand does it.
FairPlay.MAX = {
	rate = 12,
	precision = 11,
	edge = 4,
	turn = 4,
	even = 6,
	refused = 8,
	steady = 11,
	snap = 6,
	lead = 11,
	hidden = 6,
}

-- Habits of aim no hand has. Each counts how often something is true: nothing below `min` samples, half its
-- points or less until there are `full`, and none unless the share is above `from`.
local HABITS = {
	-- Within 2 degrees of a target that is moving. A superb player manages about four in five.
	steady = { min = 60, full = 120, from = 0.93, to = 0.985 },
	-- Dead on straight after a big turn, where a hand is at its least accurate.
	snap = { min = 12, full = 30, from = 0.75, to = 0.95 },
	-- An arrow led exactly to where a moving target will be.
	lead = { min = 12, full = 30, from = 0.6, to = 0.85 },
	-- Dead on an enemy who is behind a wall.
	hidden = { min = 12, full = 30, from = 0.55, to = 0.85 },
}

local RATE_SECONDS = 30
local HIT_SECONDS = 60
local HIT_KEEP = 60
local SWING_KEEP = 13
local DECAY_SECONDS = 30 -- one point of the recorded level fades this often

local function ring(): Ring
	return { values = {}, next = 1, yes = 0 }
end

local function note(r: Ring, size: number, value: boolean)
	if r.values[r.next] then
		r.yes -= 1
	end
	if value then
		r.yes += 1
	end
	r.values[r.next] = value
	r.next = r.next % size + 1
end

function FairPlay.new(): Tracker
	return {
		steady = ring(),
		snap = ring(),
		lead = ring(),
		hidden = ring(),
		swingAt = -math.huge,
		swingX = 0,
		swingZ = 0,
		turned = 0,
		rates = {},
		refusedAt = {},
		swingTimes = {},
		hits = {},
		level = 0,
		levelAt = 0,
		flagged = false,
	}
end

local function total(buckets: { [number]: number }, now: number, seconds: number): number
	local sum, oldest = 0, math.floor(now) - seconds
	for second, count in buckets do
		if second <= oldest then
			buckets[second] = nil
		else
			sum += count
		end
	end
	return sum
end

local function bump(buckets: { [number]: number }, now: number)
	local second = math.floor(now)
	buckets[second] = (buckets[second] or 0) + 1
end

local function ramp(value: number, from: number, to: number): number
	return math.clamp((value - from) / (to - from), 0, 1)
end

local function angle(ax: number, az: number, bx: number, bz: number): number
	local lengths = math.sqrt((ax * ax + az * az) * (bx * bx + bz * bz))
	if not (lengths > 1e-6) then
		return 0
	end
	return math.deg(math.acos(math.clamp((ax * bx + az * bz) / lengths, -1, 1)))
end

-- A request to attack. `key` names what has its own cooldown: "swing" or a bow.
function FairPlay.attack(t: Tracker, now: number, key: string, cooldown: number)
	local rate = t.rates[key]
	if not rate then
		rate = { cooldown = cooldown, buckets = {} }
		t.rates[key] = rate
	end
	bump(rate.buckets, now)
	if key == "swing" then
		table.insert(t.swingTimes, now)
		if #t.swingTimes > SWING_KEEP then
			table.remove(t.swingTimes, 1)
		end
	end
end

-- A request the game's own client can't produce: wrong types, not a number, impossibly far.
function FairPlay.refused(t: Tracker, now: number)
	bump(t.refusedAt, now)
end

-- A melee swing the game accepted, before anything it hit. Returns how far the aim moved since the last one.
function FairPlay.swung(t: Tracker, now: number, aimX: number, aimZ: number): number
	local moved = angle(aimX, aimZ, t.swingX, t.swingZ)
	t.turned = if now - t.swingAt <= 1 then moved else 0
	t.swingAt, t.swingX, t.swingZ = now, aimX, aimZ
	return moved
end

-- A swing near the direction of an enemy behind a wall, `off` degrees from dead on.
function FairPlay.behindWall(t: Tracker, off: number)
	note(t.hidden, HABITS.hidden.full, off <= 1)
end

-- An arrow that needed leading, `off` degrees from the exact answer (see leadError).
function FairPlay.shot(t: Tracker, off: number)
	note(t.lead, HABITS.lead.full, off <= 0.7)
end

-- The direction that would put an arrow on a target keeping this velocity.
local function intercept(from: Vec, speed: number, gravity: number, to: Vec, vx: number, vz: number)
	local px, py, pz = to.X - from.X, to.Y - from.Y, to.Z - from.Z
	local time = math.sqrt(px * px + py * py + pz * pz) / speed
	local x, y, z = px, py, pz
	for _ = 1, 4 do
		x, y, z = px + vx * time, py + gravity * time * time / 2, pz + vz * time
		time = math.sqrt(x * x + y * y + z * z) / speed
	end
	return x, y, z
end

local function between(ax: number, ay: number, az: number, bx: number, by: number, bz: number): number
	local lengths = math.sqrt((ax * ax + ay * ay + az * az) * (bx * bx + by * by + bz * bz))
	if not (lengths > 1e-6) then
		return 180
	end
	return math.deg(math.acos(math.clamp((ax * bx + ay * by + az * bz) / lengths, -1, 1)))
end

-- How far a shot was from the perfect lead on this target, in degrees. Nil when it says nothing: the target
-- is near or slow, needs almost no lead, or the shot was not meant for it. Jumps and falls are ignored.
function FairPlay.leadError(from: Vec, aim: Vec, speed: number, gravity: number, to: Vec, velocity: Vec): number?
	local px, pz = to.X - from.X, to.Z - from.Z
	local vx, vz = velocity.X, velocity.Z
	if not (px * px + pz * pz >= 30 * 30 and vx * vx + vz * vz >= 6 * 6 and math.abs(velocity.Y) < 4) then
		return nil
	end
	local x, y, z = intercept(from, speed, gravity, to, vx, vz)
	local stillX, stillY, stillZ = intercept(from, speed, gravity, to, 0, 0)
	if between(x, y, z, stillX, stillY, stillZ) < 2 then
		return nil
	end
	local off = between(aim.X, aim.Y, aim.Z, x, y, z)
	return if off <= 6 then off else nil
end

function FairPlay.hit(t: Tracker, now: number, hit: Hit)
	local off = angle(hit.aimX, hit.aimZ, hit.toX, hit.toZ)
	local last = t.hits[#t.hits]
	-- Only a moving target and a moving aim say anything about the hand behind it.
	if
		last
		and hit.distance >= 4
		and angle(hit.aimX, hit.aimZ, last.aimX, last.aimZ) >= 3
		and angle(hit.toX, hit.toZ, last.toX, last.toZ) >= 3
	then
		note(t.steady, HABITS.steady.full, off <= 2)
	end
	if hit.distance >= 4 and t.turned >= 40 then
		note(t.snap, HABITS.snap.full, off <= 1.2)
	end
	local record = table.clone(hit) :: any
	record.at = now
	table.insert(t.hits, record)
	if #t.hits > HIT_KEEP then
		table.remove(t.hits, 1)
	end
end

-- Far more attacks than the cooldown allows. Our client can't do this; a lag spike delivering a queue
-- of them at once gets nowhere near twice as many over half a minute.
local function rateSign(t: Tracker, now: number): number
	local worst = 0
	for _, rate in t.rates do
		local share = total(rate.buckets, now, RATE_SECONDS) * rate.cooldown / RATE_SECONDS
		worst = math.max(worst, share)
	end
	return FairPlay.MAX.rate * ramp(worst, 1.4, 2)
end

-- Holding the button repeats at the cooldown, evenly, so only a steady pace well slower than that counts.
local function evenSign(t: Tracker): number
	local times = t.swingTimes
	if #times < SWING_KEEP then
		return 0
	end
	local sum, squares, count = 0, 0, #times - 1
	for i = 2, #times do
		local gap = times[i] - times[i - 1]
		if gap < 0.56 or gap > 2 then
			return 0
		end
		sum += gap
		squares += gap * gap
	end
	local mean = sum / count
	local spread = math.sqrt(math.max(0, squares / count - mean * mean))
	return if spread < 0.012 then FairPlay.MAX.even else 0
end

local function hitSigns(t: Tracker, now: number, reach: number): (number, number, number)
	while t.hits[1] and t.hits[1].at <= now - HIT_SECONDS do
		table.remove(t.hits, 1)
	end
	local edge, exact, aimed, flips = 0, 0, 0, 0
	local last: Record? = nil
	for _, hit in t.hits do
		if hit.distance >= reach - 0.3 then
			edge += 1
		end
		-- A camera left still repeats one error, so only hits where the aim had moved are judged.
		if hit.distance >= 4 and last and angle(hit.aimX, hit.aimZ, last.aimX, last.aimZ) >= 3 then
			aimed += 1
			if angle(hit.aimX, hit.aimZ, hit.toX, hit.toZ) <= 0.6 then
				exact += 1
			end
		end
		if
			last
			and hit.target ~= last.target
			and hit.at - last.at <= 0.5
			and angle(hit.toX, hit.toZ, last.toX, last.toZ) >= 135
		then
			flips += 1
		end
		last = hit
	end
	local count = #t.hits
	local edgeSign = if count >= 12 then FairPlay.MAX.edge * ramp(edge / count, 0.35, 0.65) else 0
	local precision = 0
	if aimed >= 12 then
		precision = FairPlay.MAX.precision * ramp(exact / aimed, 0.6, 0.9)
		if aimed < 16 then
			precision = math.min(precision, 7)
		end
	end
	return edgeSign, precision, FairPlay.MAX.turn * ramp(flips, 4, 10)
end

local function habit(r: Ring, name: "steady" | "snap" | "lead" | "hidden"): number
	local rule, count = HABITS[name], #r.values
	if count < rule.min then
		return 0
	end
	local weight = 0.5 + 0.5 * ramp(count, rule.min, rule.full)
	return (FairPlay.MAX :: any)[name] * weight * ramp(r.yes / count, rule.from, rule.to)
end

-- The current score and what it is made of.
function FairPlay.score(t: Tracker, now: number, reach: number): (number, { [string]: number })
	local edge, precision, turn = hitSigns(t, now, reach)
	local parts = {
		rate = rateSign(t, now),
		precision = precision,
		edge = edge,
		turn = turn,
		even = evenSign(t),
		refused = math.clamp(total(t.refusedAt, now, HIT_SECONDS) - 3, 0, FairPlay.MAX.refused),
		steady = habit(t.steady, "steady"),
		snap = habit(t.snap, "snap"),
		lead = habit(t.lead, "lead"),
		hidden = habit(t.hidden, "hidden"),
	}
	-- Both are the same tight aim seen two ways, so it only counts once.
	parts.steady = math.max(0, parts.steady - precision)
	local sum = 0
	for _, points in parts do
		sum += points
	end
	return sum, parts
end

-- The recorded level: jumps to a higher score at once and fades slowly. The last result is true the
-- first time it reaches the limit, and again only after it has fallen to half.
function FairPlay.update(t: Tracker, now: number, reach: number): (number, { [string]: number }, boolean)
	local score, parts = FairPlay.score(t, now, reach)
	t.level = math.max(score, t.level - (now - t.levelAt) / DECAY_SECONDS)
	t.levelAt = now
	local newly = false
	if t.level >= FairPlay.LIMIT then
		newly = not t.flagged
		t.flagged = true
	elseif t.level < FairPlay.LIMIT / 2 then
		t.flagged = false
	end
	return t.level, parts, newly
end

return FairPlay
