--!strict
-- "Updraft": four bases around a tall tower. Wind vents at its foot launch players up to the red diamonds.
-- One quarter is described here and rotated into place, so every team gets an identical base.
local BlockWorld = require("../Rules/BlockWorld")
local Config = require("../Config")

type Cell = BlockWorld.Cell
export type Box = { min: Cell, max: Cell, color: string, material: string }
export type Base = { team: string, spawn: Cell, shop: Cell, bed: { Cell }, generator: Cell }
export type GeneratorSpot = { resource: string, cell: Cell }
-- A part that is only for looks (or, in LobbyWalls, only for keeping people in). "at" and "size" are in
-- cells and may be fractions; "yaw" is in degrees.
export type Decor = {
	at: Cell,
	size: Cell,
	color: string,
	material: string,
	yaw: number,
	transparency: number,
	ball: boolean,
}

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

-- Scenery ------------------------------------------------------------------
-- Scenery has no collision and is invisible to raycasts (see World), so it cannot change how a match plays.
-- Past the edge of an island it stays below the floor layer, so it never looks like somewhere to stand.

local DIRT, STONE, DEEP, SLATE = "8B6F4E", "6B7280", "4B5263", "374151"
local BARK, LEAF, LEAF_LIGHT, WOOD = "7A5230", "3F8F4F", "6FBF5A", "A9743F"
local WIND, CRYSTAL, TRIM, DARK = "BAE6FD", "67E8F9", "E2E8F0", "1F2937"

local decor: { Decor } = {}
local lobbyWalls: { Decor } = {}
local shopkeepers: { Decor } = {} -- the only scenery allowed inside a shop cell

type Look = { yaw: number?, transparency: number?, ball: boolean? }

local function part(
	list: { Decor },
	turns: number,
	at: Cell,
	size: Cell,
	color: string,
	materialName: string,
	look: Look?
)
	local extra: Look = look or {}
	table.insert(list, {
		at = rotate(at, turns),
		size = size,
		color = color,
		material = materialName,
		yaw = (extra.yaw or 0) - 90 * turns,
		transparency = extra.transparency or 0,
		ball = extra.ball or false,
	})
end

local function add(turns: number, at: Cell, size: Cell, color: string, materialName: string, look: Look?)
	part(decor, turns, at, size, color, materialName, look)
end

-- Three shrinking slabs of rock under an island, the lowest ones a little off centre.
local function underside(turns: number, x: number, z: number, width: number, depth: number)
	add(turns, c(x, -3.1, z), c(width - 1.6, 1.2, depth - 1.6), DIRT, "Slate")
	add(turns, c(x + 0.5, -4.4, z - 0.4), c(width - 4, 1.4, depth - 4), STONE, "Slate")
	add(turns, c(x - 0.3, -5.9, z + 0.3), c(width * 0.3, 1.6, depth * 0.3), DEEP, "Slate", { yaw = 20 })
end

-- One face of a floating island: a band of earth under the grass lip, and two loose boulders.
-- "out" is the direction the face looks, in quarter turns from +z.
local function cliff(turns: number, x: number, z: number, out: number, half: number, length: number, color: string)
	local side = rotate(c(0, 0, 1), out)
	local along = rotate(c(1, 0, 0), out)
	local function at(a: number, y: number, push: number): Cell
		local d = half + push
		return c(x + side.x * d + along.x * a, y, z + side.z * d + along.z * a)
	end
	local flat = if out % 2 == 0 then c(length + 0.24, 1.9, 0.24) else c(0.24, 1.9, length + 0.24)
	add(turns, at(0, -1.55, 0), flat, color, "Slate")
	add(turns, at(length * 0.22, -2.1, 0.1), c(1.6, 1.4, 1.6), STONE, "Slate", { yaw = 30 })
	add(turns, at(-length * 0.3, -1.4, 0.05), c(1, 1, 1), DEEP, "Slate", { yaw = 55 })
end

local function tree(turns: number, x: number, z: number)
	add(turns, c(x, 1.4, z), c(0.4, 1.8, 0.4), BARK, "Wood")
	add(turns, c(x, 2.9, z), c(2, 2, 2), LEAF, "SmoothPlastic", { ball = true })
	add(turns, c(x + 0.3, 3.7, z - 0.2), c(1.3, 1.3, 1.3), LEAF_LIGHT, "SmoothPlastic", { ball = true })
end

local function rock(turns: number, x: number, z: number, scale: number)
	add(turns, c(x, 0.5 + 0.3 * scale, z), c(scale, 0.6 * scale, scale * 0.8), STONE, "Slate", { yaw = 35 })
end

-- A square outline lying flat or hanging in the air.
local function ring(turns: number, x: number, y: number, z: number, half: number, color: string, materialName: string)
	for _, side in { -1, 1 } do
		add(turns, c(x, y, z + side * half), c(half * 2 + 0.12, 0.12, 0.12), color, materialName)
		add(turns, c(x + side * half, y, z), c(0.12, 0.12, half * 2 - 0.12), color, materialName)
	end
end

local SKIN, BLADE, GOLD, LAMP = "D9A47A", "CBD5E1", "FACC15", "FDE68A"

local function crate(turns: number, x: number, y: number, z: number, size: number, yaw: number)
	add(turns, c(x, y, z), c(size, size, size), WOOD, "WoodPlanks", { yaw = yaw })
	add(turns, c(x, y, z), c(size + 0.04, size * 0.18, size + 0.04), BARK, "Wood", { yaw = yaw })
end

-- A merchant standing in the shop cell, facing the spawn (towards -x).
local function shopkeeper(turns: number, x: number, z: number, color: string)
	local function body(at: Cell, size: Cell, tint: string, materialName: string, ball: boolean?)
		part(shopkeepers, turns, at, size, tint, materialName, { ball = ball })
	end
	for _, side in { -1, 1 } do
		body(c(x, 0.95, z + side * 0.17), c(0.28, 0.9, 0.26), DARK, "Fabric")
		body(c(x, 1.75, z + side * 0.4), c(0.22, 0.75, 0.16), SKIN, "SmoothPlastic")
		body(c(x - 0.27, 2.46, z + side * 0.11), c(0.04, 0.08, 0.08), DARK, "SmoothPlastic")
	end
	body(c(x, 1.8, z), c(0.45, 0.85, 0.65), color, "Fabric")
	body(c(x - 0.25, 1.6, z), c(0.06, 0.75, 0.5), TRIM, "Fabric")
	body(c(x, 2.45, z), c(0.55, 0.55, 0.55), SKIN, "SmoothPlastic", true)
	body(c(x, 2.72, z), c(0.8, 0.08, 0.8), BARK, "Fabric")
	body(c(x, 2.87, z), c(0.45, 0.25, 0.45), color, "Fabric")
end

-- Counter, goods, awning flaps, hanging sign, crates and a barrel around the shop cell.
local function stall(turns: number, color: string)
	for _, x in { 3.15, 4.85 } do
		for _, z in { 33.15, 34.85 } do
			add(turns, c(x, 2.1, z), c(0.18, 3.2, 0.18), WOOD, "Wood")
			add(turns, c(x, 0.62, z), c(0.32, 0.24, 0.32), STONE, "Slate")
		end
	end
	add(turns, c(4, 3.85, 34), c(2.4, 0.25, 2.4), color, "Fabric")
	add(turns, c(4, 4.1, 34), c(1.5, 0.25, 2.5), TRIM, "Fabric")
	add(turns, c(4, 4.33, 34), c(0.6, 0.22, 2.6), color, "Fabric")
	add(turns, c(4, 3.55, 32.8), c(2.4, 0.4, 0.08), color, "Fabric")
	add(turns, c(4, 3.55, 35.2), c(2.4, 0.4, 0.08), color, "Fabric")
	for i = 0, 3 do
		add(turns, c(2.8, 3.55, 33.1 + i * 0.6), c(0.08, 0.4, 0.6), if i % 2 == 0 then color else TRIM, "Fabric")
	end

	-- Counter
	add(turns, c(3.2, 0.95, 34), c(0.35, 0.9, 1.5), WOOD, "WoodPlanks")
	add(turns, c(3.2, 1.45, 34), c(0.55, 0.12, 1.75), BARK, "Wood")
	add(turns, c(3.01, 0.95, 34), c(0.04, 0.35, 1.5), color, "SmoothPlastic")
	-- Goods: an apple, a potion, a sword and a stack of clay
	add(turns, c(3.2, 1.66, 33.3), c(0.3, 0.3, 0.3), "DC2626", "SmoothPlastic", { ball = true })
	add(turns, c(3.2, 1.83, 33.3), c(0.04, 0.12, 0.04), BARK, "Wood")
	add(turns, c(3.2, 1.7, 33.62), c(0.2, 0.36, 0.2), "A855F7", "Glass", { transparency = 0.2 })
	add(turns, c(3.2, 1.93, 33.62), c(0.1, 0.1, 0.1), WOOD, "Wood")
	add(turns, c(3.2, 1.56, 33.87), c(0.08, 0.08, 0.2), BARK, "Wood")
	add(turns, c(3.2, 1.56, 34), c(0.34, 0.09, 0.07), GOLD, "Metal")
	add(turns, c(3.2, 1.56, 34.33), c(0.13, 0.05, 0.6), BLADE, "Metal")
	add(turns, c(3.2, 1.6, 34.75), c(0.22, 0.18, 0.22), color, "Fabric")
	add(turns, c(3.2, 1.79, 34.75), c(0.22, 0.18, 0.22), TRIM, "Fabric", { yaw = 20 })

	-- Hanging sign with a coin
	for _, z in { 33.7, 34.3 } do
		add(turns, c(2.8, 3.25, z), c(0.04, 0.3, 0.04), DARK, "Metal")
	end
	add(turns, c(2.8, 2.85, 34), c(0.08, 0.55, 0.9), WOOD, "WoodPlanks")
	add(turns, c(2.74, 2.85, 34), c(0.32, 0.32, 0.32), GOLD, "Neon", { ball = true })

	crate(turns, 5.45, 0.95, 34.2, 0.9, 15)
	crate(turns, 5.45, 1.68, 34.15, 0.55, 40)
	crate(turns, 5.5, 0.85, 33.3, 0.7, -10)
	add(turns, c(4.1, 1.05, 35.5), c(0.7, 1.1, 0.7), WOOD, "Wood", { yaw = 45 })
	for _, y in { 0.75, 1.35 } do
		add(turns, c(4.1, y, 35.5), c(0.76, 0.1, 0.76), DARK, "Metal", { yaw = 45 })
	end
end

-- A doorway, window frames, buttresses and lanterns for one face of the tower.
local function towerFace(turns: number)
	add(turns, c(0, 1.7, 3.54), c(1.4, 2.4, 0.08), DARK, "WoodPlanks")
	add(turns, c(0, 1.7, 3.59), c(0.08, 2.4, 0.04), BARK, "Wood")
	for _, x in { -0.85, 0.85 } do
		add(turns, c(x, 1.7, 3.6), c(0.3, 2.4, 0.25), STONE, "Slate")
	end
	add(turns, c(0, 2.98, 3.66), c(2.1, 0.4, 0.3), STONE, "Slate")
	add(turns, c(0, 3.3, 3.66), c(0.5, 0.35, 0.34), WIND, "Neon")
	for _, y in { 1.8, 4.4, 7 } do
		for _, x in { -1.8, 1.8 } do
			add(turns, c(x, y, 3.53), c(0.6, 1.1, 0.08), DARK, "SmoothPlastic")
			add(turns, c(x, y - 0.62, 3.6), c(0.85, 0.14, 0.22), TRIM, "SmoothPlastic")
			add(turns, c(x, y + 0.62, 3.57), c(0.8, 0.14, 0.15), STONE, "Slate")
		end
	end
	for _, x in { -2.9, 2.9 } do
		add(turns, c(x, 1.1, 3.72), c(0.6, 1.2, 0.45), STONE, "Slate")
		add(turns, c(x, 1.85, 3.62), c(0.6, 0.3, 0.25), DEEP, "Slate")
	end
	for _, at in { c(-2.7, 4.5, 3.53), c(2.5, 6.6, 3.53), c(-0.9, 7.4, 3.53), c(1, 3.9, 3.53) } do
		add(turns, at, c(0.7, 0.35, 0.1), DEEP, "Slate")
	end
	add(turns, c(3.95, 6.7, 3.95), c(0.35, 0.45, 0.35), LAMP, "Neon")
	add(turns, c(3.95, 7, 3.95), c(0.55, 0.14, 0.55), DARK, "Metal")
	add(turns, c(3.95, 6.4, 3.95), c(0.45, 0.14, 0.45), DARK, "Metal")
end

underside(0, 0, 0, 17, 17)

for i, team in Config.Teams do
	local turns = i - 1
	local color = team.Color

	-- Base island
	underside(turns, 0, 31, 13, 15)
	cliff(turns, 0, 31, 0, 7.5, 13, DIRT)
	cliff(turns, 0, 31, 1, 6.5, 15, DIRT)
	cliff(turns, 0, 31, 2, 7.5, 13, DIRT)
	cliff(turns, 0, 31, 3, 6.5, 15, DIRT)
	add(turns, c(0, 0.52, 23.75), c(13, 0.04, 0.5), color, "SmoothPlastic")
	add(turns, c(0, 0.52, 38.25), c(13, 0.04, 0.5), color, "SmoothPlastic")
	add(turns, c(-6.25, 0.52, 31), c(0.5, 0.04, 14), color, "SmoothPlastic")
	add(turns, c(6.25, 0.52, 31), c(0.5, 0.04, 14), color, "SmoothPlastic")
	for _, x in { -5.8, 5.8 } do
		-- Tall banners at the back, short lamps beside the bridge end.
		add(turns, c(x, 3, 37.9), c(0.22, 5, 0.22), WOOD, "Wood")
		add(turns, c(x, 4.4, 37.7), c(1.3, 1.9, 0.1), color, "Fabric")
		add(turns, c(x, 1.1, 24.2), c(0.25, 1.2, 0.25), WOOD, "Wood")
		add(turns, c(x, 1.95, 24.2), c(0.5, 0.5, 0.5), color, "Neon")
	end
	for _, x in { -3, -2, 2, 3 } do
		add(turns, c(x, 0.9, 38.3), c(0.2, 0.8, 0.2), WOOD, "Wood")
	end
	for _, x in { -2.5, 2.5 } do
		add(turns, c(x, 1.15, 38.3), c(1.4, 0.15, 0.12), WOOD, "Wood")
	end
	tree(turns, -4.8, 36.2)
	tree(turns, 5, 36.8)
	rock(turns, -5.4, 27, 1.2)
	rock(turns, -4.6, 26.4, 0.7)
	rock(turns, 5.5, 29, 0.9)

	stall(turns, color)
	shopkeeper(turns, 4, 34, color)

	-- Diamond island
	underside(turns, 18, 18, 7, 7)
	for out = 0, 3 do
		cliff(turns, 18, 18, out, 3.5, 7, SLATE)
	end
	for _, spot in { c(20.5, 0, 20.5), c(20.6, 0, 15.6), c(15.6, 0, 20.6) } do
		add(turns, c(spot.x, 1.3, spot.z), c(0.45, 1.7, 0.45), CRYSTAL, "Glass", { yaw = 45, transparency = 0.2 })
		add(turns, c(spot.x, 0.75, spot.z), c(0.8, 0.5, 0.8), DEEP, "Slate", { yaw = 20 })
	end

	-- Middle island: a path to this team's side, a tree and rocks between the sides.
	cliff(turns, 0, 0, 0, 8.5, 17, DIRT)
	add(turns, c(0, 0.52, 7.75), c(1.2, 0.04, 1.5), color, "SmoothPlastic")
	tree(turns, 7.2, 7.2)
	rock(turns, -6.6, 7.6, 1.1)
	rock(turns, -7.6, 6.8, 0.7)

	-- Vent: a frame on the ground and rings showing the way up.
	ring(turns, 0, 0.56, 6, 0.85, TRIM, "SmoothPlastic")
	for _, y in { 2.6, 4.8, 7 } do
		ring(turns, 0, y, 6, 0.8, WIND, "Neon")
	end
	for _, x in { -0.95, 0.95 } do
		for _, z in { 5.05, 6.95 } do
			add(turns, c(x, 1.4, z), c(0.22, 1.8, 0.22), DEEP, "Slate")
			add(turns, c(x, 2.4, z), c(0.34, 0.22, 0.34), WIND, "Neon", { yaw = 45 })
			add(turns, c(x * 0.82, 0.66, 6 + (z - 6) * 0.82), c(0.36, 0.32, 0.36), STONE, "Slate", { yaw = 45 })
		end
	end

	towerFace(turns)
	-- Rings set into the roof of the tower, one side each
	add(turns, c(0, 8.52, 2.5), c(5.12, 0.12, 0.12), TRIM, "SmoothPlastic")
	add(turns, c(0, 8.52, 1.5), c(3.12, 0.12, 0.12), WIND, "Neon")
	-- Trim, crown and flag on the same face and corner
	add(turns, c(3.5, 4.5, 3.5), c(0.7, 8.1, 0.7), DEEP, "Slate")
	add(turns, c(0, 3, 3.56), c(6.4, 0.35, 0.14), TRIM, "SmoothPlastic")
	add(turns, c(0, 5.8, 3.56), c(6.4, 0.35, 0.14), TRIM, "SmoothPlastic")
	add(turns, c(0, 8.3, 3.62), c(6.6, 0.35, 0.3), TRIM, "SmoothPlastic")
	add(turns, c(0, 5.75, 3.53), c(0.3, 4.6, 0.08), WIND, "Neon")
	for _, x in { -2.6, -1.4, 1.4, 2.6 } do
		add(turns, c(x, 8.85, 3.3), c(0.6, 0.7, 0.4), STONE, "Slate")
	end
	add(turns, c(3.5, 9.3, 3.5), c(0.3, 1.6, 0.3), WOOD, "Wood")
	add(turns, c(3.5, 9.8, 2.95), c(0.1, 0.6, 0.9), color, "Fabric")

	-- Lobby: this team's side of the platform faces its base.
	part(lobbyWalls, turns, c(0, 40, 7.4), c(14.6, 3, 0.2), TRIM, "Glass", { transparency = 0.8 })
	add(turns, c(0, 41.55, 7.4), c(14.6, 0.2, 0.3), WOOD, "Wood")
	add(turns, c(7.4, 40, 7.4), c(0.4, 3.2, 0.4), WOOD, "Wood")
	add(turns, c(0, 38.52, 6.6), c(5, 0.04, 0.6), color, "SmoothPlastic")
	add(turns, c(0, 38.52, 2), c(4.12, 0.04, 0.12), STONE, "SmoothPlastic")
	add(turns, c(6.2, 39, 6.2), c(1.2, 1, 1.2), WOOD, "WoodPlanks")
	add(turns, c(6.2, 40.2, 6.2), c(1.6, 1.6, 1.6), LEAF, "SmoothPlastic", { ball = true })
	add(turns, c(0, 37.1, 5.5), c(11, 0.8, 1.4), STONE, "Slate")
end
add(0, c(0, 38.53, 0), c(1.4, 0.04, 1.4), WIND, "Neon", { yaw = 45 })
add(0, c(0, 36.9, 0), c(10, 1.2, 10), DEEP, "Slate")
add(0, c(0, 35.5, 0), c(4, 1.6, 4), SLATE, "Slate", { yaw = 45 })

return {
	Name = "Updraft",
	Bounds = { min = c(-44, -6, -44), max = c(44, 22, 44) },
	KillBelow = -14, -- cells
	Boxes = boxes,
	Bases = bases,
	Generators = generators,
	Vents = vents,
	Decor = decor,
	Shopkeepers = shopkeepers,
	LobbyWalls = lobbyWalls, -- solid, so nobody walks off the lobby
	-- Where players wait between matches. High enough that nobody can build up to it.
	Lobby = { min = c(-7, 38, -7), max = c(7, 38, 7), color = "CBD5E1", material = "SmoothPlastic" } :: Box,
}
