--!strict
-- Converts between studs and block cells. Cell (0, 0, 0) is centred on the world origin.
local Config = require("./Config")

type Cell = { x: number, y: number, z: number }

local SIZE = Config.CellSize
local Grid = {}

function Grid.toWorld(cell: Cell): Vector3
	return Vector3.new(cell.x, cell.y, cell.z) * SIZE
end

function Grid.toCell(position: Vector3): Cell
	return {
		-- "+ 0" turns -0 into 0, so cells compare and print the same either way.
		x = math.round(position.X / SIZE) + 0,
		y = math.round(position.Y / SIZE) + 0,
		z = math.round(position.Z / SIZE) + 0,
	}
end

-- Position in cell units without rounding, for facing checks.
function Grid.toCellSpace(position: Vector3): Cell
	return { x = position.X / SIZE, y = position.Y / SIZE, z = position.Z / SIZE }
end

-- Where a character stands when their feet are at the bottom of this cell.
function Grid.standing(cell: Cell): Vector3
	return Grid.toWorld(cell) + Vector3.new(0, SIZE / 2 + 1.5, 0)
end

return Grid
