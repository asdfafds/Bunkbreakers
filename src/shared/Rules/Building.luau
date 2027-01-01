--!strict
-- Which cell a held click should build in, and whether a block can be seen. No Roblox objects, so it can be tested.
type Cell = { x: number, y: number, z: number }
type Filled = (Cell) -> boolean

local Building = {}

local reservedByMap: { [any]: { [string]: boolean } } = setmetatable({}, { __mode = "k" }) :: any

local function key(x: number, y: number, z: number): string
	return `{x},{y},{z}`
end

-- The cells World keeps clear around spawns, shops, generators and vents. Keep in step with World.buildMap.
local function reservedCells(map: any): { [string]: boolean }
	local reserved: { [string]: boolean } = {}
	local function column(cell: Cell, radius: number, height: number)
		for x = -radius, radius do
			for z = -radius, radius do
				for y = 0, height - 1 do
					reserved[key(cell.x + x, cell.y + y, cell.z + z)] = true
				end
			end
		end
	end
	for _, spot in map.Generators do
		column(spot.cell, 0, 3)
	end
	for _, base in map.Bases do
		column(base.spawn, 1, 3)
		column(base.generator, 0, 3)
		column(base.shop, 0, 3)
	end
	for _, cell in map.Vents do
		column(cell, 0, 10)
	end
	return reserved
end

-- False where the server would refuse any block: out of bounds or a protected column.
function Building.allowed(map: any, cell: Cell): boolean
	local min, max = map.Bounds.min, map.Bounds.max
	if cell.x < min.x or cell.y < min.y or cell.z < min.z or cell.x > max.x or cell.y > max.y or cell.z > max.z then
		return false
	end
	-- Keyed by the Bases list, which is replaced along with everything else when the map changes.
	local reserved = reservedByMap[map.Bases]
	if not reserved then
		reserved = reservedCells(map)
		reservedByMap[map.Bases] = reserved
	end
	return not reserved[key(cell.x, cell.y, cell.z)]
end

-- The main direction of travel, as one step along x or z.
function Building.cardinal(x: number, z: number): Cell
	return if math.abs(x) > math.abs(z) then { x = math.sign(x), y = 0, z = 0 } else { x = 0, y = 0, z = math.sign(z) }
end

-- The cells a straight walk passes through, in order. x, z, dx and dz are in cell units. Each cell shares a face
-- with the one before, so a diagonal walk comes out as a staircase that can actually be built.
function Building.path(x: number, z: number, dx: number, dz: number, count: number): { Cell }
	local cx, cz = math.round(x) + 0, math.round(z) + 0
	local stepX, stepZ = math.sign(dx), math.sign(dz)
	-- How far along the walk the next x and z boundaries are.
	local nextX = if stepX ~= 0 then (cx + stepX / 2 - x) / dx else math.huge
	local nextZ = if stepZ ~= 0 then (cz + stepZ / 2 - z) / dz else math.huge
	local cells = { { x = cx, y = 0, z = cz } }
	while #cells < count and (stepX ~= 0 or stepZ ~= 0) do
		if nextX < nextZ then
			cx += stepX
			nextX += 1 / math.abs(dx)
		else
			cz += stepZ
			nextZ += 1 / math.abs(dz)
		end
		table.insert(cells, { x = cx, y = 0, z = cz })
	end
	return cells
end

-- The next gap in a bridge at level y, for someone at (x, z) in cell units heading (dx, dz): the first empty cell
-- with a filled one before it, from just behind the feet to three cells past them.
function Building.bridge(x: number, y: number, z: number, dx: number, dz: number, filled: Filled): Cell?
	local length = math.sqrt(dx * dx + dz * dz)
	if not (length > 1e-3) then
		return nil
	end
	dx, dz = dx / length, dz / length
	local fx, fz = math.round(x) + 0, math.round(z) + 0
	local previous, ahead = false, nil :: number?
	for _, cell in Building.path(x - dx, z - dz, dx, dz, 9) do
		cell.y = y
		local here = filled(cell)
		if previous and not here then
			return cell
		end
		previous = here
		if ahead then
			ahead += 1
			if ahead >= 3 then
				break
			end
		elseif cell.x == fx and cell.z == fz then
			ahead = 0
		end
	end
	-- Drifted off the side: anything filled next to the cell under the feet will hold a block there.
	local feet = { x = fx, y = y, z = fz }
	if not filled(feet) then
		for _, side in { { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } } do
			if filled({ x = fx + side[1], y = y, z = fz + side[2] }) then
				return feet
			end
		end
	end
	return nil
end

-- Would a block here be in the way of someone walking from (x, z) towards (dx, dz)?
function Building.inWay(cell: Cell, x: number, z: number, dx: number, dz: number): boolean
	local length = math.sqrt(dx * dx + dz * dz)
	if not (length > 1e-3) then
		return false
	end
	for _, step in Building.path(x, z, dx / length, dz / length, 5) do
		if step.x == cell.x and step.z == cell.z then
			return true
		end
	end
	return false
end

local FACES: { Cell } = {
	{ x = 1, y = 0, z = 0 },
	{ x = -1, y = 0, z = 0 },
	{ x = 0, y = 1, z = 0 },
	{ x = 0, y = -1, z = 0 },
	{ x = 0, y = 0, z = 1 },
	{ x = 0, y = 0, z = -1 },
}

-- Mirrors BlockWorld.isExposedTo, so the client doesn't send hits the server would ignore.
function Building.exposed(cell: Cell, from: Cell, filled: Filled): boolean
	for _, face in FACES do
		local towards = (from.x - cell.x) * face.x + (from.y - cell.y) * face.y + (from.z - cell.z) * face.z
		if towards > 0.5 and not filled({ x = cell.x + face.x, y = cell.y + face.y, z = cell.z + face.z }) then
			return true
		end
	end
	return false
end

-- The cell level of the surface at this height. Also right for the half-height top of a bed.
function Building.floorLevel(surfaceY: number, size: number): number
	return math.floor((surfaceY - size / 2) / size + 0.75)
end

return Building
