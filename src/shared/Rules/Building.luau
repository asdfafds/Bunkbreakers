--!strict
-- Which cell a held click should build in, and whether a block can be seen. No Roblox objects, so it can be tested.
type Cell = { x: number, y: number, z: number }
type Filled = (Cell) -> boolean

local Building = {}

-- The main direction of travel, as one step along x or z.
function Building.cardinal(x: number, z: number): Cell
	return if math.abs(x) > math.abs(z) then { x = math.sign(x), y = 0, z = 0 } else { x = 0, y = 0, z = math.sign(z) }
end

-- The next gap in a straight bridge: the first empty cell at floor level with a filled one behind it, starting
-- under the feet (someone standing on the very edge is already over the gap). Also returns how far ahead it is.
function Building.bridge(floor: Cell, ahead: Cell, filled: Filled): (Cell?, number)
	local function at(step: number): Cell
		return { x = floor.x + ahead.x * step, y = floor.y, z = floor.z + ahead.z * step }
	end
	local previous = filled(at(-1))
	for step = 0, 3 do
		local here = filled(at(step))
		if previous and not here then
			return at(step), step
		end
		previous = here
	end
	return nil, 0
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
