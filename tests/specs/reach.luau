-- You can only build where you could really reach: honest lagging players are never refused, and blocks cannot
-- be put through walls, floors or bed cover.
local process = require("@lune/process")
local Reach = require("../../src/shared/Rules/Reach")
local H = require("../harness")
local check, step, send, moveTo, Vector3, Grid = H.check, H.step, H.send, H.moveTo, H.Vector3, H.Grid

math.randomseed(7)
local function between(a, b)
	return a + (b - a) * math.random()
end
local RANGE = H.Config.Build.Reach / H.Config.CellSize

local function key(x, y, z)
	return `{x + 0},{y + 0},{z + 0}`
end
local function newWorld()
	local cells = {}
	local world = { cells = cells }
	function world.solid(x, y, z)
		return cells[key(x, y, z)] or 0
	end
	function world.fill(x1, y1, z1, x2, y2, z2, height)
		for x = x1, x2 do
			for y = y1, y2 do
				for z = z1, z2 do
					cells[key(x, y, z)] = height or 1
				end
			end
		end
	end
	return world
end

-- Islands, bridges, pillars, walls, roofs and a few beds.
local function randomWorld()
	local world = newWorld()
	world.fill(-6, 0, -6, 6, 0, 6)
	for _ = 1, 10 do -- holes
		local x, z = math.random(-6, 5), math.random(-6, 5)
		for i = x, x + 1 do
			for j = z, z + 1 do
				world.cells[key(i, 0, j)] = nil
			end
		end
	end
	world.fill(-14, 0, 0, -7, 0, 0)
	world.fill(0, 0, 7, 0, 0, 14)
	for _ = 1, 8 do -- pillars and walls
		local x, z = math.random(-7, 7), math.random(-7, 7)
		local long = math.random(0, 3)
		local alongX = math.random() < 0.5
		world.fill(x, 1, z, if alongX then x + long else x, math.random(1, 4), if alongX then z else z + long)
	end
	for _ = 1, 3 do -- roofs and overhangs
		local x, y, z = math.random(-7, 4), math.random(3, 5), math.random(-7, 4)
		world.fill(x, y, z, x + math.random(1, 4), y, z + math.random(1, 4))
	end
	for _ = 1, 3 do
		local x, z = math.random(-5, 5), math.random(-5, 4)
		world.fill(x, 1, z, x, 1, z + 1, 0.5)
	end
	return world
end

-- A small character: 2 studs wide, feet 3 studs below the root, head 2 above.
local function collides(world, x, y, z)
	for cx = math.round((x - 1) / 3), math.round((x + 1) / 3) do
		for cy = math.round((y - 3) / 3), math.round((y + 2) / 3) do
			for cz = math.round((z - 1) / 3), math.round((z + 1) / 3) do
				local height = world.solid(cx, cy, cz)
				if height > 0 then
					local low, high = cy * 3 - 1.5, cy * 3 - 1.5 + 3 * height
					if
						math.abs(x - cx * 3) < 2.499
						and math.abs(z - cz * 3) < 2.499
						and y - 3 < high - 0.001
						and y + 2 > low + 0.001
					then
						return true
					end
				end
			end
		end
	end
	return false
end

-- A path of walking, turning, stopping, jumping, falling, being knocked about and riding vents, at 60 a second.
local function walk(world, frames)
	local x, y, z
	repeat
		x, y, z = between(-18, 18), between(4.5, 14), between(-18, 18)
	until not collides(world, x, y, z)
	local vx, vy, vz, grounded = 0, 0, 0, false
	local speed, thrown = 16, 0
	local path = {}
	local dt = 1 / 60
	for frame = 1, frames do
		if thrown > 0 then
			thrown -= 1
		elseif math.random() < 0.04 then
			local angle, roll = between(0, 2 * math.pi), math.random()
			speed = if roll < 0.2 then 0 elseif roll < 0.85 then 16 else 20.8
			vx, vz = math.cos(angle) * speed, math.sin(angle) * speed
		end
		if grounded and math.random() < 0.03 then
			vy = 53
		end
		if math.random() < 0.004 then -- hit, or blasted
			local angle, push = between(0, 2 * math.pi), between(35, 75)
			vx, vz, vy = math.cos(angle) * push, math.sin(angle) * push, between(22, 50)
			thrown = 18
		elseif math.random() < 0.001 then
			vy = H.Config.VentSpeed
		end
		vy -= 196.2 * dt
		grounded = false
		for _, axis in { "x", "y", "z" } do
			local nx, ny, nz = x, y, z
			if axis == "x" then
				nx += vx * dt
			elseif axis == "y" then
				ny += vy * dt
			else
				nz += vz * dt
			end
			if not collides(world, nx, ny, nz) then
				x, y, z = nx, ny, nz
			elseif axis == "y" then
				grounded = vy < 0
				vy = 0
			end
		end
		if y < -20 then
			break
		end
		path[frame] = { x = x, y = y, z = z, vx = vx, vy = vy, vz = vz }
	end
	return path
end

-- A second opinion on what can be seen, written the slow and obvious way: every solid box against the line.
local function boxBlocks(ax, ay, az, dx, dy, dz, cx, cy, cz, height)
	local enter, leave = 0, 1
	for _, axis in
		{
			{ ax, dx, cx - 0.5, cx + 0.5 },
			{ ay, dy, cy - 0.5, cy - 0.5 + height },
			{ az, dz, cz - 0.5, cz + 0.5 },
		}
	do
		local from, along, low, high = axis[1], axis[2], axis[3] - 1e-7, axis[4] + 1e-7
		if along == 0 then
			if from < low or from > high then
				return false
			end
		else
			local t1, t2 = (low - from) / along, (high - from) / along
			enter, leave = math.max(enter, math.min(t1, t2)), math.min(leave, math.max(t1, t2))
		end
	end
	return enter <= leave
end
local function sees(world, ax, ay, az, bx, by, bz)
	local dx, dy, dz = bx - ax, by - ay, bz - az
	for x = math.floor(math.min(ax, bx)), math.ceil(math.max(ax, bx)) do
		for y = math.floor(math.min(ay, by)), math.ceil(math.max(ay, by)) do
			for z = math.floor(math.min(az, bz)), math.ceil(math.max(az, bz)) do
				local height = world.solid(x, y, z)
				if height > 0 and boxBlocks(ax, ay, az, dx, dy, dz, x, y, z, height) then
					return false
				end
			end
		end
	end
	return true
end
local GRID = { -0.46, -0.23, 0, 0.23, 0.46 }
local function oracle(world, at, cell)
	for _, eye in { 0, 1.5 } do
		for _, x in GRID do
			for _, y in GRID do
				for _, z in GRID do
					if sees(world, at.x / 3, (at.y + eye) / 3, at.z / 3, cell.x + x, cell.y + y, cell.z + z) then
						return true
					end
				end
			end
		end
	end
	return false
end

-- Somewhere an honest player at `at` could be asking to build right now.
local function honestTarget(world, at)
	for _ = 1, 30 do
		-- Mostly close by, as real building is.
		local spread = if math.random() < 0.6 then 3 else 7
		local cell = {
			x = math.round(at.x / 3) + math.random(-spread, spread),
			y = math.round(at.y / 3) + math.random(-spread, spread),
			z = math.round(at.z / 3) + math.random(-spread, spread),
		}
		local dx, dy, dz = cell.x * 3 - at.x, cell.y * 3 - at.y, cell.z * 3 - at.z
		local inside = math.abs(dx) < 2.2 and math.abs(dz) < 2.2 and dy > -4.2 and dy < 3.2
		if
			world.solid(cell.x, cell.y, cell.z) == 0
			and not inside
			and math.sqrt(dx * dx + dy * dy + dz * dz) <= H.Config.Build.Reach
			and Reach.attached(cell, world.solid)
			and oracle(world, at, cell)
		then
			return cell
		end
	end
	return nil
end

local function cellsOf(p)
	return { x = p.x / 3, y = p.y / 3, z = p.z / 3 }
end
local function ask(world, server, cell)
	local velocity = { x = server.vx / 3, y = server.vy / 3, z = server.vz / 3 }
	return Reach.canReach(cellsOf(server), velocity, cell, RANGE, world.solid)
end

-- REACH_WORLDS=600 runs a much longer soak.
local WORLDS = tonumber(process.env.REACH_WORLDS) or 20
local honest, refused = 0, {}
-- The server running ahead of the player (only a knockback does that) is counted apart: after a sharp change
-- of direction its speed says nothing about where they still see themselves.
local ahead, aheadRefused = 0, 0
for _ = 1, WORLDS do
	local world = randomWorld()
	for _ = 1, 4 do
		local path = walk(world, 600)
		for _ = 1, 25 do
			if #path < 30 then
				break
			end
			local now = math.random(13, #path - 13)
			-- Usually the server is behind the player by up to 200 ms; a knockback puts it ahead.
			local delay = math.random(0, 12) * (if math.random() < 0.8 then 1 else -1)
			local client, server = path[now], path[now - delay]
			local cell = honestTarget(world, client)
			if cell then
				local leading = delay < 0
				if leading then
					ahead += 1
				else
					honest += 1
				end
				if not ask(world, server, cell) then
					if leading then
						aheadRefused += 1
						continue
					end
					table.insert(
						refused,
						string.format(
							"delay %d client %.1f,%.1f,%.1f server %.1f,%.1f,%.1f v %.0f,%.0f,%.0f cell %d,%d,%d",
							delay,
							client.x,
							client.y,
							client.z,
							server.x,
							server.y,
							server.z,
							server.vx,
							server.vy,
							server.vz,
							cell.x,
							cell.y,
							cell.z
						)
					)
				end
			end
		end
	end
end
print(`honest requests: {honest}, refused: {#refused}`)
print(`server ahead: {ahead}, refused: {aheadRefused}`)
check(honest > WORLDS * 50, "enough honest cases")
check(aheadRefused <= ahead / 500, "server-ahead refusals are rare")
check(#refused == 0, table.concat(refused, "\n", 1, math.min(#refused, 12)))

-- Named honest cases, standing on a bridge along +x whose last block is at x = 0.
local bridge = newWorld()
bridge.fill(-6, 0, 0, 0, 0, 0)
local function can(world, x, y, z, cx, cy, cz, velocity)
	return Reach.canReach(
		{ x = x, y = y, z = z },
		velocity or { x = 0, y = 0, z = 0 },
		{ x = cx, y = cy, z = cz },
		RANGE,
		world.solid
	)
end
for _, x in { -1.5, -0.9, -0.4, 0, 0.3, 0.6 } do
	check(can(bridge, x, 1.5, 0, 1, 0, 0), `bridging forwards from {x}`)
	check(can(bridge, x, 1.5, 0, 1, 0, 0, { x = 7, y = 0, z = 0 }), `bridging on the move from {x}`)
	check(can(bridge, x, 1.5, 0, 1, 0, 0, { x = -7, y = 0, z = 0 }), `bridging backwards from {x}`)
end
check(can(bridge, 0, 3.9, 0, 0, 1, 0), "tower under a jump")
check(can(bridge, 0, 1.5, 0, -1, 1, 0), "right against your body")
check(can(bridge, 0, 1.5, 0, 0, -1, 0), "under the block you stand on, seen by leaning out")
local cover = newWorld()
cover.fill(-6, 0, -6, 6, 0, 6)
check(can(cover, 0, 1.5, 0, 2, 1, 0, { x = -12, y = 7, z = 0 }), "cover while being knocked back")

-- Cheating, at random: the far side of a big wall, under a big floor, inside a sealed room, and too far away.
local cheats, allowed = 0, {}
local function cheat(world, at, velocity, cell, label)
	cheats += 1
	if Reach.canReach(at, velocity, cell, RANGE, world.solid) then
		table.insert(allowed, `{label} from {at.x},{at.y},{at.z} to {cell.x},{cell.y},{cell.z}`)
	end
end
local function wild()
	return { x = between(-40, 40), y = between(-40, 40), z = between(-40, 40) }
end

local wall = newWorld()
wall.fill(2, -30, -15, 2, 30, 15) -- taller than anyone can be flying
local floor = newWorld()
floor.fill(-15, 0, -15, 15, 0, 15)
local bunker = newWorld() -- a bed under a full box of cover, with air left inside it
bunker.fill(-12, 0, -12, 12, 0, 12)
bunker.fill(-3, 1, -3, 3, 4, 3)
for x = -2, 2 do
	for y = 1, 3 do
		for z = -2, 2 do
			bunker.cells[key(x, y, z)] = nil
		end
	end
end
bunker.fill(0, 1, 0, 0, 1, 1, 0.5)
local thin = newWorld() -- a flush one-cell wall, no gaps: nothing goes through even right up against it
thin.fill(-15, -30, 1, 15, 30, 1)

for _ = 1, WORLDS * 5 do
	cheat(
		wall,
		{ x = between(-3, 1), y = between(-2, 6), z = between(-3, 3) },
		wild(),
		{ x = 3, y = math.random(-1, 6), z = math.random(-3, 3) },
		"wall"
	)
	cheat(
		floor,
		{ x = between(-3, 3), y = between(1, 4), z = between(-3, 3) },
		wild(),
		{ x = math.random(-3, 3), y = -1, z = math.random(-3, 3) },
		"floor"
	)
	local side = if math.random() < 0.5 then -1 else 1
	local outside = if math.random() < 0.5
		then { x = side * between(3.9, 7), y = between(1.5, 5), z = between(-4, 4) }
		else { x = between(-3, 3), y = between(5.5, 7), z = between(-3, 3) }
	local inside = { x = math.random(-2, 2), y = math.random(1, 3), z = math.random(-2, 2) }
	if bunker.solid(inside.x, inside.y, inside.z) == 0 then
		cheat(bunker, outside, wild(), inside, "bunker")
	end
	cheat(
		thin,
		{ x = between(-4, 4), y = between(0, 5), z = between(-1, 0.3) },
		wild(),
		{ x = math.random(-4, 4), y = math.random(0, 5), z = 2 },
		"thin wall"
	)
	local far = { x = between(-1, 1), y = 1.5, z = between(-1, 1) }
	cheat(floor, far, { x = 0, y = 0, z = 0 }, { x = math.random(10, 14), y = 1, z = 0 }, "too far")
end
-- Dead centre in a cell, where the slack lands exactly on the face of the next one.
for _, x in { 3, 4, 5 } do
	for _, y in { 1, 2, 3 } do
		cheat(bunker, { x = x + 2, y = 1.5, z = 0 }, { x = 0, y = 0, z = 0 }, { x = x - 3, y = y, z = 0 }, "flush")
	end
end
for x = -3, 3 do
	cheat(thin, { x = x, y = 1.5, z = 0 }, { x = 0, y = 0, z = 0 }, { x = x, y = 1, z = 2 }, "flush thin wall")
	cheat(thin, { x = x, y = 1.5, z = -0.5 }, { x = 0, y = 0, z = 7 }, { x = x, y = 1, z = 2 }, "walking into a wall")
	cheat(floor, { x = x, y = -2, z = 0 }, { x = 0, y = 20, z = 0 }, { x = x, y = 1, z = 0 }, "up through a floor")
end
local nan = 0 / 0
cheat(wall, { x = 0, y = 1.5, z = 0 }, { x = nan, y = nan, z = nan }, { x = 3, y = 1, z = 0 }, "NaN speed")
cheat(wall, { x = 0, y = 1.5, z = 0 }, { x = math.huge, y = 0, z = 0 }, { x = 3, y = 1, z = 0 }, "infinite speed")
check(not Reach.attached({ x = 0, y = 5, z = 0 }, floor.solid), "floating cell is not attached")
print(`cheating requests: {cheats}, allowed: {#allowed}`)
check(#allowed == 0, table.concat(allowed, "\n", 1, math.min(#allowed, 12)))

-- The same through the real remote.
local World = H.load(H.server.World)
H.Round.setMode("solos")
local a = H.join(1)
H.join(2)
step(H.Config.Match.CountdownSeconds + 1)
local state = H.Roster.get(a)
state.inventory.blocks.clay = 64
local team = H.Round.teamOf(a)
local function request(cell)
	step(0.2)
	local before = state.inventory.blocks.clay
	send(a, "Place", H.vec(cell), "clay")
	local placed = World.at(cell) ~= nil
	check(state.inventory.blocks.clay == before - (if placed then 1 else 0), "charged only for what was built")
	return placed
end
for x = -4, 4 do
	for y = 1, 6 do
		check(World.place({ x = x, y = y, z = 30 }, "clay", team), "wall built by the game")
	end
end
moveTo(a, Grid.toWorld({ x = 0, y = 0, z = 28 }) + Vector3.new(0, 4.5, 0))
check(not request({ x = 0, y = 1, z = 31 }), "not through a wall")
check(not request({ x = 2, y = 3, z = 31 }), "not through a wall, higher up")
check(request({ x = 3, y = 1, z = 29 }), "against the near side of the wall")
for z = 29, 25, -1 do
	for x = -4, 4 do
		check(World.place({ x = x, y = 4, z = z }, "clay", team), "deck built by the game")
	end
end
moveTo(a, Grid.toWorld({ x = 0, y = 4, z = 27 }) + Vector3.new(0, 4.5, 0))
check(not request({ x = 0, y = 3, z = 27 }), "not through the floor under your feet")
moveTo(a, Grid.toWorld({ x = 0, y = 0, z = 33 }) + Vector3.new(0, 4.5, 0))
check(request({ x = 0, y = 1, z = 31 }), "and from the far side")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
