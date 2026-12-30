--!strict
-- Where a thrown Teleport Pearl may put its owner. Works on block cells only.

type Cell = { x: number, y: number, z: number }

local Pearl = {}

local MAX_DROP = 4 -- cells the owner may be set down below the point of impact

-- Straight neighbours first, so a diagonal step is only used when nothing closer works.
local COLUMNS = { { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }

-- `open` is the cell on the air side of the surface that was struck, `struck` the cell behind that surface.
-- `solid` says whether a cell is filled; `fits` whether a player can stand with their feet at the bottom of it.
-- A spot is never picked through a wall: every step from `open` goes through empty cells.
function Pearl.landing(open: Cell, struck: Cell, solid: (Cell) -> boolean, fits: (Cell) -> boolean): Cell?
	local function at(x: number, y: number, z: number): Cell
		return { x = x, y = y, z = z }
	end
	-- Clipping the side of a ledge puts you on top of it.
	if struck.y == open.y and not solid(at(open.x, open.y + 1, open.z)) then
		local top = at(struck.x, struck.y + 1, struck.z)
		if solid(struck) and fits(top) then
			return top
		end
	end
	for _, column in COLUMNS do
		local dx, dz = column[1], column[2]
		if
			dx ~= 0
			and dz ~= 0
			and solid(at(open.x + dx, open.y, open.z))
			and solid(at(open.x, open.y, open.z + dz))
		then
			continue
		end
		for drop = 0, MAX_DROP do
			local cell = at(open.x + dx, open.y - drop, open.z + dz)
			if solid(cell) then
				break
			end
			if solid(at(cell.x, cell.y - 1, cell.z)) and fits(cell) then
				return cell
			end
		end
	end
	return nil
end

return Pearl
