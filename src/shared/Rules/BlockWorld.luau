--!strict
-- Which cells are filled, and the rules for placing and breaking. Knows nothing about Parts.
export type Cell = { x: number, y: number, z: number }
export type Entry = { kind: string, team: string?, hp: number, maxHp: number, cells: { Cell }, breakable: boolean }
export type Bounds = { min: Cell, max: Cell }

local BlockWorld = {}
BlockWorld.__index = BlockWorld

export type BlockWorld = typeof(setmetatable(
	{} :: { bounds: Bounds, entries: { [string]: Entry }, reserved: { [string]: boolean } },
	BlockWorld
))

local FACES: { Cell } = {
	{ x = 1, y = 0, z = 0 },
	{ x = -1, y = 0, z = 0 },
	{ x = 0, y = 1, z = 0 },
	{ x = 0, y = -1, z = 0 },
	{ x = 0, y = 0, z = 1 },
	{ x = 0, y = 0, z = -1 },
}

function BlockWorld.key(cell: Cell): string
	-- "+ 0" turns -0, which math.round gives just below zero, into 0: otherwise it would name another cell.
	return `{cell.x + 0},{cell.y + 0},{cell.z + 0}`
end

function BlockWorld.isCell(cell: Cell): boolean
	for _, n in { cell.x, cell.y, cell.z } do
		if n ~= n or math.abs(n) > 1e6 or n % 1 ~= 0 then
			return false
		end
	end
	return true
end

function BlockWorld.new(bounds: Bounds): BlockWorld
	return setmetatable({ bounds = bounds, entries = {}, reserved = {} }, BlockWorld)
end

function BlockWorld.get(self: BlockWorld, cell: Cell): Entry?
	return self.entries[BlockWorld.key(cell)]
end

function BlockWorld.fillMap(self: BlockWorld, min: Cell, max: Cell)
	local entry: Entry = { kind = "map", team = nil, hp = 1, maxHp = 1, cells = {}, breakable = false }
	for x = min.x, max.x do
		for y = min.y, max.y do
			for z = min.z, max.z do
				self.entries[BlockWorld.key({ x = x, y = y, z = z })] = entry
			end
		end
	end
end

-- Reserved cells stay clear so nobody can wall in a spawn, shop, generator or vent.
function BlockWorld.reserve(self: BlockWorld, cell: Cell)
	self.reserved[BlockWorld.key(cell)] = true
end

function BlockWorld.canPlace(self: BlockWorld, cell: Cell): (boolean, string?)
	if not BlockWorld.isCell(cell) then
		return false, "bad cell"
	end
	local min, max = self.bounds.min, self.bounds.max
	if cell.x < min.x or cell.y < min.y or cell.z < min.z or cell.x > max.x or cell.y > max.y or cell.z > max.z then
		return false, "out of bounds"
	end
	if self:get(cell) then
		return false, "occupied"
	end
	if self.reserved[BlockWorld.key(cell)] then
		return false, "protected area"
	end
	for _, face in FACES do
		if self:get({ x = cell.x + face.x, y = cell.y + face.y, z = cell.z + face.z }) then
			return true, nil
		end
	end
	return false, "needs a neighbour"
end

function BlockWorld.set(self: BlockWorld, cells: { Cell }, kind: string, team: string?, hp: number): Entry
	local entry: Entry = { kind = kind, team = team, hp = hp, maxHp = hp, cells = cells, breakable = true }
	for _, cell in cells do
		self.entries[BlockWorld.key(cell)] = entry
	end
	return entry
end

function BlockWorld.remove(self: BlockWorld, entry: Entry)
	for _, cell in entry.cells do
		self.entries[BlockWorld.key(cell)] = nil
	end
end

-- True when a face pointing towards `from` (in cell units) is uncovered, so nothing can be broken through a wall.
function BlockWorld.isExposedTo(self: BlockWorld, cell: Cell, from: Cell): boolean
	for _, face in FACES do
		local towards = (from.x - cell.x) * face.x + (from.y - cell.y) * face.y + (from.z - cell.z) * face.z
		if towards > 0.5 and not self:get({ x = cell.x + face.x, y = cell.y + face.y, z = cell.z + face.z }) then
			return true
		end
	end
	return false
end

-- Returns "immune", "damaged" or "broken". A broken entry is already removed.
function BlockWorld.hit(self: BlockWorld, cell: Cell, power: number, byTeam: string): (string, Entry?)
	local entry = self:get(cell)
	if not entry or not entry.breakable or (entry.kind == "bed" and entry.team == byTeam) then
		return "immune", entry
	end
	entry.hp -= power
	if entry.hp > 0 then
		return "damaged", entry
	end
	self:remove(entry)
	return "broken", entry
end

return BlockWorld
