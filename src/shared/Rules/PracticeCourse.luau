--!strict
-- Where practice things go: the bridging finish lines and the covers built over the practice bed.
local Config = require("../Config")
local ActiveMap = require("../Maps/Active")
local Island = require("./Island")
local Walk = require("./Walk")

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

-- What a character can't walk through in the map as built: the ground, and the invisible shop counters.
local function mapSolid(x: number, y: number, z: number): boolean
	for _, box in Map.Boxes do
		local min, max = box.min, box.max
		if x >= min.x and x <= max.x and y >= min.y and y <= max.y and z >= min.z and z <= max.z then
			return true
		end
	end
	for _, base in Map.Bases do
		local shop = base.shop
		if x == shop.x and z == shop.z and (y == shop.y or y == shop.y + 1) then
			return true
		end
	end
	return false
end

local middle: { Island.Box } = {}
local islands: { [string]: { Island.Box } } = {}
local function findIslands()
	table.clear(islands)
	middle = {}
	for _, spot in Map.Generators do
		if spot.resource == "red" then
			middle = Island.ground(Map.Boxes, spot.cell)
		end
	end
	for _, base in Map.Bases do
		islands[base.team] = Island.ground(Map.Boxes, base.spawn)
	end
end
findIslands()
ActiveMap.onChange(findIslands)

local function within(position: Vector3, box: Island.Box): boolean
	local x, z = position.X / SIZE, position.Z / SIZE
	return x >= box.min.x - 0.5 and x <= box.max.x + 0.5 and z >= box.min.z - 0.5 and z <= box.max.z + 0.5
end

-- Above or below this team's island, at any height.
function Course.over(position: Vector3, team: string): boolean
	for _, box in islands[team] do
		if within(position, box) then
			return true
		end
	end
	return false
end

-- Standing on the red diamond's island or on another team's base. The height is that of a character's root part.
function Course.arrived(position: Vector3, team: string): boolean
	local function landed(boxes: { Island.Box }): boolean
		for _, box in boxes do
			local feet = position.Y - 3 - (box.max.y + 0.5) * SIZE
			if within(position, box) and feet > -2 and feet < 2.5 then
				return true
			end
		end
		return false
	end
	if landed(middle) then
		return true
	end
	for other, boxes in islands do
		if other ~= team and landed(boxes) then
			return true
		end
	end
	return false
end

-- The way from a bed towards the middle of the map, along one axis, and the end of the bed facing it.
local function front(base: ActiveMap.Base): (number, number, Cell)
	local x, z = 0, 0
	for _, cell in base.bed do
		x += cell.x / #base.bed
		z += cell.z / #base.bed
	end
	local dx = (Map.Bounds.min.x + Map.Bounds.max.x) / 2 - x
	local dz = (Map.Bounds.min.z + Map.Bounds.max.z) / 2 - z
	local ax, az = 0, 0
	if math.abs(dx) > math.abs(dz) then
		ax = math.sign(dx)
	else
		az = if dz == 0 then -1 else math.sign(dz)
	end
	local near = base.bed[1]
	for _, cell in base.bed do
		if cell.x * ax + cell.z * az > near.x * ax + near.z * az then
			near = cell
		end
	end
	return ax, az, near
end

-- A cell this many cells from the bed towards the middle of the map. It may be anywhere, even in a wall or in
-- the air: use station for somewhere to put a character.
function Course.inFront(base: ActiveMap.Base, cells: number): Cell
	local x, z, near = front(base)
	return { x = near.x + x * cells, y = near.y, z = near.z + z * cells }
end

-- Somewhere to stand as near as possible to that cell: walkable from the base's spawn, and clear of the bed
-- and of any cover over it (up to three layers). Falls back to the spawn.
function Course.station(base: ActiveMap.Base, cells: number): Cell
	local ideal = Course.inFront(base, cells)
	local clear = math.min(cells, 4)
	local best, bestScore = base.spawn, math.huge
	for _, cell in Walk.flood(mapSolid, base.spawn, 2500) do
		local x, y, z = cell.x - ideal.x, cell.y - ideal.y, cell.z - ideal.z
		local score = x * x + z * z + y * y * 2
		if score < bestScore then
			local apart = math.huge
			for _, bed in base.bed do
				apart = math.min(apart, math.abs(cell.x - bed.x) + math.abs(cell.z - bed.z))
			end
			if apart >= clear then
				best, bestScore = cell, score
			end
		end
	end
	return best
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
