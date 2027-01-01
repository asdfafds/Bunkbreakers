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

export type Tracker = {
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
FairPlay.MAX = { rate = 12, precision = 11, edge = 4, turn = 4, even = 6, refused = 8 }

local RATE_SECONDS = 30
local HIT_SECONDS = 60
local HIT_KEEP = 60
local SWING_KEEP = 13
local DECAY_SECONDS = 30 -- one point of the recorded level fades this often

function FairPlay.new(): Tracker
	return {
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

function FairPlay.hit(t: Tracker, now: number, hit: Hit)
	local record = table.clone(hit) :: any
	record.at = now
	table.insert(t.hits, record)
	if #t.hits > HIT_KEEP then
		table.remove(t.hits, 1)
	end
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
	}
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
