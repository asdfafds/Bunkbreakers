--!strict
-- Picks a separate standing cell for every teammate around their base spawn. Pure: the caller says what fills a cell.
export type Cell = { x: number, y: number, z: number }

local SpawnSpots = {}

local RADIUS = 6 -- cells from the spawn, sideways
local RISE = 2 -- cells above or below the spawn
local HEADROOM = 3
-- The middle and then the corners of the 3x3 that nobody can build in.
local FIRST = { { 0, 0 }, { -1, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 } }
local SIDES = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local function key(cell: Cell): string
	return `{cell.x},{cell.y},{cell.z}`
end

-- `at` returns what fills a cell (anything with a `kind`) or nil. `avoid` lists cells whose whole column is kept
-- free (shop, vents); `beds` are kept a cell clear as well, whether or not the bed is still there.
-- Always returns `count` cells. They are all different unless there really are not enough places to stand.
function SpawnSpots.find(
	spawn: Cell,
	count: number,
	at: (Cell) -> { kind: string }?,
	avoid: { Cell },
	beds: { Cell }
): { Cell }
	local function standable(cell: Cell): boolean
		for _, other in avoid do
			if cell.x == other.x and cell.z == other.z then
				return false
			end
		end
		for _, bed in beds do
			if math.abs(cell.x - bed.x) <= 1 and math.abs(cell.z - bed.z) <= 1 then
				return false
			end
		end
		local floor = at({ x = cell.x, y = cell.y - 1, z = cell.z })
		if not floor or floor.kind == "bed" then
			return false
		end
		for y = cell.y, cell.y + HEADROOM - 1 do
			if at({ x = cell.x, y = y, z = cell.z }) then
				return false
			end
		end
		return true
	end

	local all: { Cell } = {}
	local found: { [string]: Cell } = {}
	for x = spawn.x - RADIUS, spawn.x + RADIUS do
		for z = spawn.z - RADIUS, spawn.z + RADIUS do
			for y = spawn.y - RISE, spawn.y + RISE do
				local cell = { x = x, y = y, z = z }
				if standable(cell) then
					table.insert(all, cell)
					found[key(cell)] = cell
				end
			end
		end
	end

	-- Which of them can be walked to from the spawn, so nobody starts on the far side of a wall or a gap.
	local reached: { [Cell]: boolean } = {}
	local queue: { Cell } = {}
	local start = found[key(spawn)]
	if start then
		reached[start] = true
		table.insert(queue, start)
	end
	local head = 1
	while head <= #queue do
		local from = queue[head]
		head += 1
		for _, side in SIDES do
			for dy = -1, 1 do
				local to = found[key({ x = from.x + side[1], y = from.y + dy, z = from.z + side[2] })]
				if to and not reached[to] then
					reached[to] = true
					table.insert(queue, to)
				end
			end
		end
	end

	-- Best first: connected, the usual five, on the map's own ground (player blocks can be blown away), near.
	local function rank(cell: Cell): number
		local dx, dy, dz = cell.x - spawn.x, cell.y - spawn.y, cell.z - spawn.z
		local usual = #FIRST + 1
		for i, offset in FIRST do
			if dy == 0 and dx == offset[1] and dz == offset[2] then
				usual = i
			end
		end
		local floor = at({ x = cell.x, y = cell.y - 1, z = cell.z })
		local built = if floor and floor.kind == "map" then 0 else 1
		local near = math.max(math.abs(dx), math.abs(dz)) * 1000 + dx * dx + dz * dz + math.abs(dy) * 10
		return (if reached[cell] then 0 else 1e7) + usual * 1e5 + built * 2e4 + near
	end
	local ranks: { [Cell]: number } = {}
	for _, cell in all do
		ranks[cell] = rank(cell)
	end
	table.sort(all, function(a, b)
		if ranks[a] ~= ranks[b] then
			return ranks[a] < ranks[b]
		elseif a.x ~= b.x then
			return a.x < b.x
		elseif a.z ~= b.z then
			return a.z < b.z
		end
		return a.y < b.y
	end)

	local chosen: { Cell } = {}
	local taken: { [Cell]: boolean } = {}
	-- First leave a gap between people (not side by side), then settle for any free cell; walled-off ones last.
	for _, pass in { { true, 2 }, { true, 1 }, { false, 2 }, { false, 1 } } :: { { any } } do
		for _, cell in all do
			if #chosen >= count then
				return chosen
			end
			if not taken[cell] and (reached[cell] == true) == pass[1] then
				local clear = true
				for _, other in chosen do
					if (cell.x - other.x) ^ 2 + (cell.z - other.z) ^ 2 < pass[2] then
						clear = false
					end
				end
				if clear then
					taken[cell] = true
					table.insert(chosen, cell)
				end
			end
		end
	end

	-- Buried or out of places: share what there is, or use the spawn itself, which nobody can build on.
	local places = #chosen
	for i = places + 1, count do
		chosen[i] = if places > 0 then chosen[(i - 1) % places + 1] else spawn
	end
	return chosen
end

return SpawnSpots
