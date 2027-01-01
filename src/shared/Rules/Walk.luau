--!strict
-- Getting about on foot over the cell grid: where a character fits, which steps it can take, and the way round
-- walls and gaps. Pure: the world is only seen through `solid`, so it works on any map and can be tested.
export type Cell = { x: number, y: number, z: number }
export type Solid = (x: number, y: number, z: number) -> boolean

local JUMP = 1 -- cells a character can hop up
local DROP = 2 -- and safely step down

local SIDES = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local Walk = {}

local function id(x: number, y: number, z: number): number
	return (x + 256) + (z + 256) * 512 + (y + 256) * 262144
end

-- Something underfoot, and two free cells for the body.
function Walk.standable(solid: Solid, x: number, y: number, z: number): boolean
	return solid(x, y - 1, z) and not solid(x, y, z) and not solid(x, y + 1, z)
end

-- The height you'd be at after walking from (x, y, z) into the column next door, or nil if you can't.
function Walk.step(solid: Solid, x: number, y: number, z: number, nx: number, nz: number): number?
	if Walk.standable(solid, nx, y, nz) then
		return y
	end
	if Walk.standable(solid, nx, y + JUMP, nz) and not solid(x, y + 2, z) then
		return y + JUMP
	end
	if not solid(nx, y, nz) and not solid(nx, y + 1, nz) then
		for down = 1, DROP do
			if Walk.standable(solid, nx, y - down, nz) then
				return y - down
			end
		end
	end
	return nil
end

-- The standable cell closest to this one, looking this far round and a few cells up and down.
function Walk.nearest(solid: Solid, cell: Cell, radius: number): Cell?
	local best: Cell?, bestScore = nil, math.huge
	for dx = -radius, radius do
		for dz = -radius, radius do
			for dy = -radius, radius do
				local score = dx * dx + dz * dz + dy * dy * 1.5
				if score < bestScore and Walk.standable(solid, cell.x + dx, cell.y + dy, cell.z + dz) then
					best, bestScore = { x = cell.x + dx, y = cell.y + dy, z = cell.z + dz }, score
				end
			end
		end
	end
	return best
end

-- Every cell that can be walked to from `from`, nearest first, up to `limit` of them.
function Walk.flood(solid: Solid, from: Cell, limit: number): { Cell }
	local queue = { from }
	local seen = { [id(from.x, from.y, from.z)] = true }
	local head = 1
	while head <= #queue and #queue < limit do
		local at = queue[head]
		head += 1
		for _, side in SIDES do
			local x, z = at.x + side[1], at.z + side[2]
			local y = Walk.step(solid, at.x, at.y, at.z, x, z)
			if y and not seen[id(x, y, z)] then
				seen[id(x, y, z)] = true
				table.insert(queue, { x = x, y = y, z = z })
			end
		end
	end
	return queue
end

-- Can you walk straight there? x and z may be fractions (positions in cells). `width` is how far either side
-- of the line must be walkable too. Returns the height you arrive at.
function Walk.line(solid: Solid, from: Cell, toX: number, toZ: number, width: number): number?
	local dx, dz = toX - from.x, toZ - from.z
	local length = math.sqrt(dx * dx + dz * dz)
	if length < 1e-3 then
		return from.y
	end
	local steps = math.ceil(length / 0.2)
	local arrived: number? = nil
	for _, side in { 0, 1, -1 } do
		local ox, oz = -dz / length * width * side, dx / length * width * side
		local x, z = math.floor(from.x + ox + 0.5), math.floor(from.z + oz + 0.5)
		local y = from.y
		-- A side that starts in a wall or over a drop says nothing about the way ahead.
		if side ~= 0 and not Walk.standable(solid, x, y, z) then
			continue
		end
		for i = 1, steps do
			local t = i / steps
			local nx = math.floor(from.x + ox + dx * t + 0.5)
			local nz = math.floor(from.z + oz + dz * t + 0.5)
			while nx ~= x or nz ~= z do
				local tx = if nx ~= x then x + math.sign(nx - x) else x
				local tz = if nx ~= x then z else z + math.sign(nz - z)
				local ty = Walk.step(solid, x, y, z, tx, tz)
				if not ty then
					return nil
				end
				x, y, z = tx, ty, tz
			end
		end
		if side == 0 then
			arrived = y
		end
	end
	return arrived
end

type Node = { x: number, y: number, z: number, cost: number, score: number, from: Node? }

local function push(heap: { Node }, node: Node)
	table.insert(heap, node)
	local i = #heap
	while i > 1 and heap[i // 2].score > node.score do
		heap[i] = heap[i // 2]
		i //= 2
	end
	heap[i] = node
end

local function pop(heap: { Node }): Node
	local top = heap[1]
	local last = table.remove(heap) :: Node
	local count = #heap
	if count > 0 then
		local i = 1
		while i * 2 <= count do
			local child = i * 2
			if child < count and heap[child + 1].score < heap[child].score then
				child += 1
			end
			if heap[child].score >= last.score then
				break
			end
			heap[i] = heap[child]
			i = child
		end
		heap[i] = last
	end
	return top
end

-- The cells to walk through (not counting `from`) to get next to `goal`. If it can't be reached within `limit`
-- cells looked at, leads to the closest place found; nil if that is no closer than staying put.
function Walk.path(solid: Solid, from: Cell, goal: Cell, limit: number): { Cell }?
	local function left(x: number, z: number): number
		return math.abs(goal.x - x) + math.abs(goal.z - z)
	end
	local start: Node = { x = from.x, y = from.y, z = from.z, cost = 0, score = left(from.x, from.z), from = nil }
	local heap = { start }
	local costs = { [id(from.x, from.y, from.z)] = 0 }
	local best, bestLeft = start, start.score + math.abs(goal.y - from.y)
	local looked = 0
	while #heap > 0 and looked < limit do
		local at = pop(heap)
		looked += 1
		local remaining = left(at.x, at.z) + math.abs(goal.y - at.y)
		if remaining < bestLeft then
			best, bestLeft = at, remaining
		end
		if left(at.x, at.z) <= 1 and math.abs(goal.y - at.y) <= 1 then
			best = at
			break
		end
		for _, side in SIDES do
			local x, z = at.x + side[1], at.z + side[2]
			local y = Walk.step(solid, at.x, at.y, at.z, x, z)
			if y then
				local key = id(x, y, z)
				local cost = at.cost + 1
				if cost < (costs[key] or math.huge) then
					costs[key] = cost
					push(heap, { x = x, y = y, z = z, cost = cost, score = cost + left(x, z), from = at })
				end
			end
		end
	end
	local path: { Cell } = {}
	local node: Node? = best
	while node and node.from do
		table.insert(path, 1, { x = node.x, y = node.y, z = node.z })
		node = node.from
	end
	return if #path > 0 then path else nil
end

-- A straight, level run of `length` standable cells at the height of `around`, as close to it as there is one.
-- Returns its first cell and the direction it runs in.
function Walk.strip(solid: Solid, around: Cell, length: number, radius: number): (Cell?, number, number)
	local best: Cell?, bestX, bestZ, bestScore = nil, 0, 0, math.huge
	for dx = -radius, radius do
		for dz = -radius, radius do
			for _, side in SIDES do
				local x, z = around.x + dx, around.z + dz
				-- Judged by its middle, so it sits around the spot rather than starting there.
				local mx = dx + side[1] * (length - 1) / 2
				local mz = dz + side[2] * (length - 1) / 2
				local score = mx * mx + mz * mz
				if score < bestScore then
					local clear = true
					for i = 0, length - 1 do
						if not Walk.standable(solid, x + side[1] * i, around.y, z + side[2] * i) then
							clear = false
							break
						end
					end
					if clear then
						best, bestX, bestZ, bestScore = { x = x, y = around.y, z = z }, side[1], side[2], score
					end
				end
			end
		end
	end
	return best, bestX, bestZ
end

return Walk
