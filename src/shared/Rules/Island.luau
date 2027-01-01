--!strict
-- Where a team's island is, worked out from the map data, and which side of the bed a point is on.
-- Positions are in cells but need not be whole numbers (see Grid.toCellSpace).
local Island = {}

type Point = { x: number, y: number, z: number }
export type Box = { min: Point, max: Point }
export type Side = "front" | "back" | "left" | "right"

export type Island = {
	areas: { Box },
	bed: { x: number, z: number },
	forward: { x: number, z: number }, -- unit, from the bed towards the middle of the map
}

local function holds(box: Box, cell: Point): boolean
	return cell.x >= box.min.x and cell.x <= box.max.x and cell.z >= box.min.z and cell.z <= box.max.z
end

local function touches(a: Box, b: Box): boolean
	return a.min.x <= b.max.x + 1
		and b.min.x <= a.max.x + 1
		and a.min.y <= b.max.y + 1
		and b.min.y <= a.max.y + 1
		and a.min.z <= b.max.z + 1
		and b.min.z <= a.max.z + 1
end

-- Touching along a side or overlapping, on the ground plane. Meeting only at a corner doesn't count: nobody
-- can walk through one.
local function beside(a: Box, b: Box): boolean
	local x = math.min(a.max.x, b.max.x) - math.max(a.min.x, b.min.x)
	local z = math.min(a.max.z, b.max.z) - math.max(a.min.z, b.min.z)
	return (x >= -1 and z >= 0) or (x >= 0 and z >= -1)
end

local function isFloor(box: Box): boolean
	return box.min.y <= 0 and box.max.y >= 0
end

local function flood(queue: { Box }, taken: { [Box]: boolean }, boxes: { any }, joins: (Box, Box) -> boolean)
	local next = 1
	while next <= #queue do
		for _, box: Box in boxes do
			if not taken[box] and joins(queue[next], box) then
				taken[box] = true
				table.insert(queue, box)
			end
		end
		next += 1
	end
end

-- The map boxes making up the stretch of ground that holds this column: everything joined on the floor layer,
-- plus whatever stands on or hangs under it. Higher walkways that reach other islands are cut off at its edge.
-- A column with nothing on the floor layer gives the platform (and what touches it) floating there.
function Island.ground(boxes: { any }, cell: Point): { Box }
	local taken: { [Box]: boolean } = {}
	local floor: { Box } = {}
	for _, box: Box in boxes do
		if isFloor(box) and holds(box, cell) then
			taken[box] = true
			table.insert(floor, box)
		end
	end
	if #floor == 0 then
		for _, box: Box in boxes do
			if holds(box, cell) and box.max.y < cell.y then
				taken[box] = true
				table.insert(floor, box)
			end
		end
		flood(floor, taken, boxes, function(a, b)
			return not isFloor(b) and touches(a, b)
		end)
		return floor
	end
	flood(floor, taken, boxes, function(a, b)
		return isFloor(b) and beside(a, b)
	end)

	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, box in floor do
		minX, maxX = math.min(minX, box.min.x), math.max(maxX, box.max.x)
		minZ, maxZ = math.min(minZ, box.min.z), math.max(maxZ, box.max.z)
	end
	local all = table.clone(floor)
	flood(all, taken, boxes, function(a, b)
		return not isFloor(b) and touches(a, b)
	end)
	local result = floor
	for i = #floor + 1, #all do
		local box = all[i]
		local low = { x = math.max(box.min.x, minX), y = box.min.y, z = math.max(box.min.z, minZ) }
		local high = { x = math.min(box.max.x, maxX :: number), y = box.max.y, z = math.min(box.max.z, maxZ :: number) }
		if low.x <= high.x and low.z <= high.z then
			table.insert(result, { min = low, max = high })
		end
	end
	return result
end

function Island.new(boxes: { any }, bedCells: { Point }, bounds: Box, margin: number, headroom: number): Island
	local queue = Island.ground(boxes, bedCells[1])

	local areas: { Box } = {}
	for _, box in queue do
		table.insert(areas, {
			min = { x = box.min.x - 0.5 - margin, y = box.min.y - 0.5, z = box.min.z - 0.5 - margin },
			max = { x = box.max.x + 0.5 + margin, y = box.max.y + 0.5 + headroom, z = box.max.z + 0.5 + margin },
		})
	end

	local x, z = 0, 0
	for _, cell in bedCells do
		x += cell.x / #bedCells
		z += cell.z / #bedCells
	end
	local dx, dz = (bounds.min.x + bounds.max.x) / 2 - x, (bounds.min.z + bounds.max.z) / 2 - z
	local length = math.sqrt(dx * dx + dz * dz)
	return {
		areas = areas,
		bed = { x = x, z = z },
		forward = if length > 0 then { x = dx / length, z = dz / length } else { x = 0, z = -1 },
	}
end

function Island.contains(island: Island, point: Point): boolean
	for _, area in island.areas do
		local min, max = area.min, area.max
		if
			point.x >= min.x
			and point.x <= max.x
			and point.y >= min.y
			and point.y <= max.y
			and point.z >= min.z
			and point.z <= max.z
		then
			return true
		end
	end
	return false
end

-- Seen from the bed, facing the middle of the map.
function Island.side(island: Island, point: Point): Side
	local f = island.forward
	local x, z = point.x - island.bed.x, point.z - island.bed.z
	local ahead = x * f.x + z * f.z
	local right = x * -f.z + z * f.x
	if math.abs(ahead) >= math.abs(right) then
		return if ahead >= 0 then "front" else "back"
	end
	return if right > 0 then "right" else "left"
end

-- The flat world direction of a side, as x and z.
function Island.direction(island: Island, side: Side): (number, number)
	local f = island.forward
	if side == "front" then
		return f.x, f.z
	elseif side == "back" then
		return -f.x, -f.z
	elseif side == "right" then
		return -f.z, f.x
	end
	return f.z, -f.x
end

return Island
