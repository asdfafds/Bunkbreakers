--!strict
-- Could a player really have built in this cell? Stops blocks going through walls, floors and bed cover.
-- Everything is in cells (fractions allowed). No Roblox objects, so the client preview can use it too.
--
-- The server's idea of where someone stands trails or leads what they see, so the rule is generous about
-- where they are: anywhere near the server position that can be got to in a straight or once-bent line. That
-- slack can round a corner or look over a low wall, but never passes through anything.
local Config = require("../Config")

export type Point = { x: number, y: number, z: number }
-- How much of a cell is solid, measured up from its floor: 0 empty, 1 a block, 0.5 a bed.
export type Solid = (x: number, y: number, z: number) -> number

local Reach = {}

local SIZE = Config.CellSize
local SLACK = Config.Build.LagSlack
local HEAD = 1.5 / SIZE
local MAX_SPEED = 150 / SIZE -- a little over a vent launch
local GRAVITY = Config.Gravity / SIZE
local STRIDE = 1.5 / SIZE

local function point(x: number, y: number, z: number): Point
	return { x = x, y = y, z = z }
end

-- True when nothing solid lies on the straight line. Solid stuff the line starts well inside is ignored.
function Reach.clear(from: Point, to: Point, solid: Solid): boolean
	local x, y, z = math.floor(from.x + 0.5), math.floor(from.y + 0.5), math.floor(from.z + 0.5)
	local dx, dy, dz = to.x - from.x, to.y - from.y, to.z - from.z
	local sx, sy, sz = math.sign(dx), math.sign(dy), math.sign(dz)
	-- How far along the line (0 to 1) the next cell boundary is on each axis, and the gap between boundaries.
	local nextX = if sx == 0 then math.huge else (x + sx * 0.5 - from.x) / dx
	local nextY = if sy == 0 then math.huge else (y + sy * 0.5 - from.y) / dy
	local nextZ = if sz == 0 then math.huge else (z + sz * 0.5 - from.z) / dz
	local gapX, gapY, gapZ = math.abs(1 / dx), math.abs(1 / dy), math.abs(1 / dz)
	local enter, first = 0, true
	-- A start on a face does not count as inside, or a point flush with a wall could look through it.
	local buried = math.abs(from.x - x) < 0.499 and math.abs(from.y - y) < 0.499 and math.abs(from.z - z) < 0.499
	while true do
		local leave = math.min(nextX, nextY, nextZ, 1)
		local height = solid(x, y, z)
		if height > 0 then
			local top = y - 0.5 + height
			local inside = first and buried and from.y < top
			if not inside and math.min(from.y + dy * enter, from.y + dy * leave) < top then
				return false
			end
		end
		if leave >= 1 then
			return true
		end
		enter, first = leave, false
		if nextX == leave then
			x += sx
			nextX += gapX
		elseif nextY == leave then
			y += sy
			nextY += gapY
		else
			z += sz
			nextZ += gapZ
		end
	end
end

-- Points to look for inside the target cell, middle first. Seeing any one is enough: the faces of the blocks
-- it could be attached to are the cell's own sides.
local SAMPLES: { Point } = {}
for _, x in { 0, -0.45, 0.45 } do
	for _, y in { 0, 0.45, -0.45 } do
		for _, z in { 0, -0.45, 0.45 } do
			table.insert(SAMPLES, point(x, y, z))
		end
	end
end

-- Places the player might be, as offsets from the server position, nearest guesses first.
local AROUND: { Point } = {}
do
	local side, diagonal = SLACK.Side / SIZE, SLACK.Side / SIZE * 0.707
	local sideways = {
		{ 0, 0 },
		{ side, 0 },
		{ -side, 0 },
		{ 0, side },
		{ 0, -side },
		{ diagonal, diagonal },
		{ diagonal, -diagonal },
		{ -diagonal, diagonal },
		{ -diagonal, -diagonal },
	}
	for _, rise in { 0, SLACK.Up / SIZE / 2, SLACK.Up / SIZE, -SLACK.Down / SIZE / 2, -SLACK.Down / SIZE } do
		for _, offset in sideways do
			if rise ~= 0 or offset[1] ~= 0 or offset[2] ~= 0 then
				table.insert(AROUND, point(offset[1], rise, offset[2]))
			end
		end
	end
end

local FACES: { Point } = {
	point(1, 0, 0),
	point(-1, 0, 0),
	point(0, 1, 0),
	point(0, -1, 0),
	point(0, 0, 1),
	point(0, 0, -1),
}

-- Is there anything beside the cell for a block to hang on?
function Reach.attached(cell: Point, solid: Solid): boolean
	for _, face in FACES do
		if solid(cell.x + face.x, cell.y + face.y, cell.z + face.z) > 0 then
			return true
		end
	end
	return false
end

-- `root` is where the server has the middle of the body, `velocity` how fast it is going, in cells a second,
-- and `range` how far they may build, in cells.
function Reach.canReach(root: Point, velocity: Point, cell: Point, range: number, solid: Solid): boolean
	-- Many lines cross the same cells, so remember what is in them.
	local seen: { [number]: number } = {}
	local function cached(x: number, y: number, z: number): number
		local key = (x * 4096 + y) * 4096 + z
		local height = seen[key]
		if not height then
			height = solid(x, y, z)
			seen[key] = height
		end
		return height
	end

	local openSide: { boolean } = {}
	for i, face in FACES do
		openSide[i] = cached(cell.x + face.x, cell.y + face.y, cell.z + face.z) < 1
	end
	if not table.find(openSide, true) then
		return false
	end

	local vx, vy, vz = velocity.x, velocity.y, velocity.z
	local speed = math.sqrt(vx * vx + vy * vy + vz * vz)
	-- NaN and runaway speeds count as standing still or as the fastest thing in the game.
	if not (speed < math.huge) then
		vx, vy, vz, speed = 0, 0, 0, 0
	elseif speed > MAX_SPEED then
		local scale = MAX_SPEED / speed
		vx, vy, vz, speed = vx * scale, vy * scale, vz * scale, MAX_SPEED
	end

	-- Nowhere they could be is near enough, so don't go looking from all those places.
	local travel = speed * SLACK.Seconds + GRAVITY * SLACK.Seconds * SLACK.Seconds / 2
	local stray = travel + (SLACK.Side + SLACK.Up + SLACK.Down) / SIZE + HEAD
	local ox, oy, oz = cell.x - root.x, cell.y - root.y, cell.z - root.z
	if not (ox * ox + oy * oy + oz * oz <= (range + stray) * (range + stray)) then
		return false
	end
	local target = point(0, 0, 0)

	local function looksFrom(eye: Point): boolean
		local x, y, z = cell.x - eye.x, cell.y - eye.y, cell.z - eye.z
		if x * x + y * y + z * z > range * range then
			return false
		end
		-- A line from outside the cell has to come in through a side that faces the eye and is not built over.
		if
			not (
				(x < -0.5 and openSide[1])
				or (x > 0.5 and openSide[2])
				or (y < -0.5 and openSide[3])
				or (y > 0.5 and openSide[4])
				or (z < -0.5 and openSide[5])
				or (z > 0.5 and openSide[6])
				or (math.abs(x) <= 0.5 and math.abs(y) <= 0.5 and math.abs(z) <= 0.5)
			)
		then
			return false
		end
		for _, sample in SAMPLES do
			target.x, target.y, target.z = cell.x + sample.x, cell.y + sample.y, cell.z + sample.z
			if Reach.clear(eye, target, cached) then
				return true
			end
		end
		return false
	end

	local function looksFromBody(body: Point): boolean
		if looksFrom(body) then
			return true
		end
		local head = point(body.x, body.y + HEAD, body.z)
		return Reach.clear(body, head, cached) and looksFrom(head)
	end

	-- Straight there, or up and then across, or across and then up (a jump around a ledge).
	local function couldBeAt(at: Point): boolean
		if Reach.clear(root, at, cached) then
			return true
		end
		for _, corner in { point(root.x, at.y, root.z), point(at.x, root.y, at.z) } do
			if Reach.clear(root, corner, cached) and Reach.clear(corner, at, cached) then
				return true
			end
		end
		return false
	end

	if looksFromBody(root) then
		return true
	end

	-- Back and forward along the way they are going, as a straight line and, if rising or falling, as a jump.
	-- The faster they are, the more places along the way are tried.
	if speed > 0.5 then
		local steps = math.clamp(math.ceil(speed * SLACK.Seconds / STRIDE), 2, 16)
		for i = 1, steps do
			for _, t in { -SLACK.Seconds * i / steps, SLACK.Seconds * i / steps } do
				local x, y, z = root.x + vx * t, root.y + vy * t, root.z + vz * t
				local drop = if math.abs(vy) > 1 then GRAVITY * t * t / 2 else 0
				-- A fall may also have been cut short or sped up by something since.
				local low = if vy < -1 then y - drop - SLACK.Down / SIZE / 2 else y - drop
				for _, at in { point(x, y, z), point(x, y - drop, z), point(x, low, z) } do
					if couldBeAt(at) and looksFromBody(at) then
						return true
					end
				end
			end
		end
	end

	for _, offset in AROUND do
		local at = point(root.x + offset.x, root.y + offset.y, root.z + offset.z)
		if couldBeAt(at) and looksFrom(at) then
			return true
		end
	end
	return false
end

return Reach
