--!strict
-- Where practice things go: the bridging finish lines and the covers built over the practice bed.
local Config = require("../Config")
local ActiveMap = require("../Maps/Active")

local Map = ActiveMap.Map

type Cell = { x: number, y: number, z: number }
export type Step = { cell: Cell, layer: number }

local SIZE = Config.CellSize
local Course = {}

-- Materials from the bed outwards, so the strongest sits closest to it.
Course.Covers = {
	clay = { "clay" },
	lumber = { "lumber", "clay" },
	brick = { "brick", "lumber", "clay" },
} :: { [string]: { string } }

local function islandAt(cell: Cell): ActiveMap.Box
	for _, box in Map.Boxes do
		if cell.x >= box.min.x and cell.x <= box.max.x and cell.z >= box.min.z and cell.z <= box.max.z then
			return box
		end
	end
	error("no island there")
end

local middle: ActiveMap.Box
local islands: { [string]: ActiveMap.Box } = {}
local function findIslands()
	middle = islandAt({ x = 0, y = 0, z = 0 })
	for _, base in Map.Bases do
		islands[base.team] = islandAt(base.spawn)
	end
end
findIslands()
ActiveMap.onChange(findIslands)

local function within(position: Vector3, box: ActiveMap.Box): boolean
	local x, z = position.X / SIZE, position.Z / SIZE
	return x >= box.min.x - 0.5 and x <= box.max.x + 0.5 and z >= box.min.z - 0.5 and z <= box.max.z + 0.5
end

-- Above or below this team's island, at any height.
function Course.over(position: Vector3, team: string): boolean
	return within(position, islands[team])
end

-- Standing on the middle island or on another team's base. The height is that of a character's root part.
function Course.arrived(position: Vector3, team: string): boolean
	local function landed(box: ActiveMap.Box): boolean
		local feet = position.Y - 3 - (box.max.y + 0.5) * SIZE
		return within(position, box) and feet > -2 and feet < 2.5
	end
	if landed(middle) then
		return true
	end
	for other, box in islands do
		if other ~= team and landed(box) then
			return true
		end
	end
	return false
end

-- A cell on the centre line of a base, this many cells from the bed towards the middle of the map.
function Course.inFront(base: ActiveMap.Base, cells: number): Cell
	local near, far = base.bed[1], base.bed[2]
	return { x = near.x - (far.x - near.x) * cells, y = near.y, z = near.z - (far.z - near.z) * cells }
end

-- Every cell of a cover over a bed, inner layer first and bottom up, so each block has something to rest on.
function Course.cover(bed: { Cell }, layers: number): { Step }
	local steps: { Step } = {}
	local low, high = bed[1], bed[2]
	for layer = 1, layers do
		for y = 0, layer do
			for x = math.min(low.x, high.x) - layer, math.max(low.x, high.x) + layer do
				for z = math.min(low.z, high.z) - layer, math.max(low.z, high.z) + layer do
					local distance = math.huge
					for _, cell in bed do
						distance = math.min(distance, math.abs(x - cell.x) + y + math.abs(z - cell.z))
					end
					if distance == layer then
						table.insert(steps, { cell = { x = x, y = low.y + y, z = z }, layer = layer })
					end
				end
			end
		end
	end
	return steps
end

return Course
