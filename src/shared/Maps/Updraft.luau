--!strict
-- "Updraft": four bases around a tall tower. Wind vents at its foot launch players up to the red diamonds.
-- One quarter is described here and rotated into place, so every team gets an identical base.
local BlockWorld = require("../Rules/BlockWorld")
local Config = require("../Config")

type Cell = BlockWorld.Cell
export type Box = { min: Cell, max: Cell, color: string, material: string }
export type Base = { team: string, spawn: Cell, shop: Cell, bed: { Cell }, generator: Cell }
export type GeneratorSpot = { resource: string, cell: Cell }

local function c(x: number, y: number, z: number): Cell
	return { x = x, y = y, z = z }
end

local function rotate(cell: Cell, turns: number): Cell
	local x, z = cell.x, cell.z
	for _ = 1, turns do
		x, z = -z, x
	end
	-- "+ 0" turns -0 into 0 so that cell keys match
	return c(x + 0, cell.y, z + 0)
end

local function rotateBox(box: Box, turns: number): Box
	local a, b = rotate(box.min, turns), rotate(box.max, turns)
	return {
		min = c(math.min(a.x, b.x), a.y, math.min(a.z, b.z)),
		max = c(math.max(a.x, b.x), b.y, math.max(a.z, b.z)),
		color = box.color,
		material = box.material,
	}
end

local GRASS, ROCK = "5E9C54", "7C8798"

local boxes: { Box } = {
	{ min = c(-8, -2, -8), max = c(8, 0, 8), color = GRASS, material = "Grass" },
	{ min = c(-3, 1, -3), max = c(3, 8, 3), color = ROCK, material = "Rock" },
}
local quarter: { Box } = {
	{ min = c(-6, -2, 24), max = c(6, 0, 38), color = GRASS, material = "Grass" },
	{ min = c(15, -2, 15), max = c(21, 0, 21), color = ROCK, material = "Rock" },
}

local bases: { Base } = {}
local generators: { GeneratorSpot } = { { resource = "red", cell = c(0, 9, 0) } }
local vents: { Cell } = {}

for i, team in Config.Teams do
	local turns = i - 1
	for _, box in quarter do
		table.insert(boxes, rotateBox(box, turns))
	end
	table.insert(bases, {
		team = team.Id,
		spawn = rotate(c(0, 1, 33), turns),
		shop = rotate(c(4, 1, 34), turns),
		bed = { rotate(c(0, 1, 28), turns), rotate(c(0, 1, 29), turns) },
		generator = rotate(c(0, 1, 37), turns),
	})
	table.insert(generators, { resource = "diamond", cell = rotate(c(18, 1, 18), turns) })
	table.insert(vents, rotate(c(0, 1, 6), turns))
end

return {
	Name = "Updraft",
	Bounds = { min = c(-44, -6, -44), max = c(44, 22, 44) },
	KillBelow = -14, -- cells
	Boxes = boxes,
	Bases = bases,
	Generators = generators,
	Vents = vents,
	-- Where players wait between matches. High enough that nobody can build up to it.
	Lobby = { min = c(-7, 38, -7), max = c(7, 38, 7), color = "CBD5E1", material = "SmoothPlastic" } :: Box,
}
