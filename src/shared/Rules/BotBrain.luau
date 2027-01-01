--!strict
-- What a practice bot wants to do next. Pure: the world is only seen through the input, so it can be tested.
local Config = require("../Config")

export type Vec = { X: number, Y: number, Z: number }
export type Level = "easy" | "normal" | "hard"
export type Role = "fighter" | "defender"
export type Enemy = { id: number, position: Vec, hidden: boolean? } -- hidden: near, but behind something

export type Memory = {
	targetId: number?,
	noticedAt: number,
	nextSwingAt: number,
	strafeSign: number,
	strafeUntil: number,
}

export type Input = {
	now: number,
	position: Vec,
	role: Role,
	level: Level,
	home: Vec?,
	enemies: { Enemy }, -- the ones it knows about
	staggered: boolean, -- still flying from a hit
	canWalk: (x: number, z: number) -> boolean, -- is there ground that way?
	obstacle: (x: number, z: number) -> boolean, -- is something low in the way?
	-- The direction to take when walking straight at the goal won't work; nothing when it will.
	route: ((goal: Vec) -> (number?, number?))?,
	random: () -> number,
}

export type Output = {
	move: Vec, -- flat unit vector, or zero
	face: Vec?, -- flat unit vector
	jump: boolean,
	attack: { id: number, hits: boolean }?,
}

local Brain = {}

function Brain.new(): Memory
	return { targetId = nil, noticedAt = 0, nextSwingAt = 0, strafeSign = 1, strafeUntil = 0 }
end

local function flat(from: Vec, to: Vec): (number, number, number)
	local x, z = to.X - from.X, to.Z - from.Z
	local length = math.sqrt(x * x + z * z)
	if length < 1e-3 then
		return 0, 0, 0
	end
	return x / length, z / length, length
end

local function pick(memory: Memory, input: Input): Enemy?
	local tuning = Config.Bots
	local best: Enemy?, bestScore = nil, math.huge
	for _, enemy in input.enemies do
		local _, _, distance = flat(input.position, enemy.position)
		local guarding = true
		if input.role == "defender" and input.home then
			local _, _, fromHome = flat(input.home, enemy.position)
			guarding = fromHome <= tuning.GuardRange
		end
		-- Stick with the current target unless someone is clearly closer.
		local score = if enemy.id == memory.targetId then distance - 4 else distance
		if guarding and distance <= tuning.Sight and score < bestScore then
			best, bestScore = enemy, score
		end
	end
	return best
end

-- The wanted direction, turned as little as needed to stay on solid ground.
local function steer(input: Input, x: number, z: number): (number, number)
	if x == 0 and z == 0 then
		return 0, 0
	end
	for _, degrees in { 0, 45, -45, 90, -90 } do
		local turn = math.rad(degrees)
		local tx = x * math.cos(turn) - z * math.sin(turn)
		local tz = x * math.sin(turn) + z * math.cos(turn)
		if input.canWalk(tx, tz) then
			return tx, tz
		end
	end
	return 0, 0
end

local function finish(input: Input, x: number, z: number, out: Output): Output
	x, z = steer(input, x, z)
	out.move = { X = x, Y = 0, Z = z }
	out.jump = (x ~= 0 or z ~= 0) and input.obstacle(x, z)
	return out
end

-- Heads for a goal in direction (x, z), or round whatever is in the way. A routed step has already been
-- checked to be safe, and probing further ahead would only mistake the corner it turns for an edge.
local function travel(input: Input, goal: Vec, x: number, z: number, out: Output): Output
	if input.route then
		local rx, rz = input.route(goal)
		if rx and rz then
			out.move = { X = rx, Y = 0, Z = rz }
			out.jump = (rx ~= 0 or rz ~= 0) and input.obstacle(rx, rz)
			return out
		end
	end
	return finish(input, x, z, out)
end

function Brain.think(memory: Memory, input: Input): Output
	local tuning = Config.Bots
	local level = (tuning.Levels :: { [string]: typeof(tuning.Levels.normal) })[input.level]
	local out: Output = { move = { X = 0, Y = 0, Z = 0 }, face = nil, jump = false, attack = nil }

	local target = pick(memory, input)
	if not target then
		memory.targetId = nil
	elseif memory.targetId ~= target.id then
		memory.targetId = target.id
		memory.noticedAt = input.now
	end
	if input.staggered then
		return out
	end

	local homeX, homeZ, fromHome = 0, 0, 0
	if input.home then
		homeX, homeZ, fromHome = flat(input.position, input.home)
	end
	if not target then
		if fromHome > 2 then
			out.face = { X = homeX, Y = 0, Z = homeZ }
			return travel(input, input.home :: Vec, homeX, homeZ, out)
		end
		return out
	end

	local x, z, distance = flat(input.position, target.position)
	if distance > 0 then
		out.face = { X = x, Y = 0, Z = z }
	end
	if input.now - memory.noticedAt < level.Reaction then
		return out
	end

	local dy = target.position.Y - input.position.Y
	if math.sqrt(distance * distance + dy * dy) <= Config.Combat.Reach - 1 and input.now >= memory.nextSwingAt then
		memory.nextSwingAt = input.now + level.SwingEvery
		out.attack = { id = target.id, hits = input.random() < level.Accuracy }
	end

	if input.role == "defender" and fromHome > tuning.Leash then
		return travel(input, input.home :: Vec, homeX, homeZ, out)
	end
	if distance > tuning.FarRange or target.hidden then
		return travel(input, target.position, x, z, out)
	end
	if input.now >= memory.strafeUntil then
		memory.strafeSign = if input.random() < 0.5 then -1 else 1
		memory.strafeUntil = input.now + 0.5 + input.random()
	end
	local sideX, sideZ = -z * memory.strafeSign, x * memory.strafeSign
	local back = if distance < tuning.NearRange then 1 else 0
	local wantX, wantZ = sideX * level.Strafe - x * back, sideZ * level.Strafe - z * back
	local length = math.sqrt(wantX * wantX + wantZ * wantZ)
	if length > 1e-3 then
		wantX, wantZ = wantX / length, wantZ / length
	end
	finish(input, wantX, wantZ, out)
	if back == 0 and (out.move.X ~= 0 or out.move.Z ~= 0) then
		-- Circling is slower than charging.
		out.move = { X = out.move.X * level.Strafe, Y = 0, Z = out.move.Z * level.Strafe }
	end
	return out
end

return Brain
