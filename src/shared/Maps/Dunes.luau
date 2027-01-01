--!strict
-- "Buried Dunes": walled sandstone courtyards on mesas over a sea of sand. In the middle a stepped pyramid
-- with a chamber at floor level: four doorways, and a shaft in the roof for dropping in from the top.
-- Every step is two cells high, so the pyramid can be climbed by jumping.
-- One side is described here and rotated into place, so every team gets an identical base.
local Build = require("./Build")
local Config = require("../Config")

type Cell = Build.Cell
type Box = Build.Box
type Base = Build.Base
type GeneratorSpot = Build.GeneratorSpot
type Decor = Build.Decor

local c, rotate, rotateBox, part = Build.c, Build.rotate, Build.rotateBox, Build.part

local SAND, STONE, BLOCK, SHADE = "E6C283", "F6D8A2", "E2B87E", "B98752"
local DEEP, PALE, DARK = "936640", "FFEBC2", "3B2A1E"

local boxes: { Box } = {
	{ min = c(-12, -2, -12), max = c(12, 0, 12), color = SAND, material = "Sand" },
}
local bases: { Base } = {}
local generators: { GeneratorSpot } = { { resource = "red", cell = c(0, 1, 0) } }
local decor: { Decor } = {}
local shopkeepers: { Decor } = {} -- the only scenery allowed inside a shop cell

local function add(turns: number, at: Cell, size: Cell, color: string, materialName: string, look: Build.Extra?)
	part(decor, turns, at, size, color, materialName, look)
end

local function box(turns: number, min: Cell, max: Cell, color: string, materialName: string)
	table.insert(boxes, rotateBox({ min = min, max = max, color = color, material = materialName }, turns))
end

-- Solid ground, one side ---------------------------------------------------

local function ground(turns: number)
	-- Pyramid. Each quarter of a square ring is one strip, so four turns close it without overlapping.
	-- Bottom step and the chamber's upper wall, both cut by a doorway three cells wide.
	box(turns, c(-4, 1, 5), c(-2, 2, 8), STONE, "Sandstone")
	box(turns, c(2, 1, 5), c(8, 2, 8), STONE, "Sandstone")
	box(turns, c(-4, 3, 5), c(-2, 3, 6), BLOCK, "Sandstone")
	box(turns, c(2, 3, 5), c(6, 3, 6), BLOCK, "Sandstone")
	-- Roof of the chamber and the top step, around the shaft.
	box(turns, c(-1, 4, 2), c(6, 4, 6), BLOCK, "Sandstone")
	box(turns, c(-1, 5, 2), c(4, 6, 4), STONE, "Sandstone")
	-- One pillar inside each corner of the chamber
	box(turns, c(3, 1, 3), c(3, 3, 3), SHADE, "Sandstone")

	-- Half-buried walls in front of the doorway, and a broken column on the corner.
	box(turns, c(-6, 1, 11), c(-4, 2, 11), BLOCK, "Sandstone")
	box(turns, c(4, 1, 11), c(5, 1, 11), BLOCK, "Sandstone")
	box(turns, c(10, 1, 10), c(10, 4, 10), PALE, "Limestone")

	-- Base mesa
	box(turns, c(-10, -2, 24), c(10, 0, 42), SAND, "Sand")
	-- Courtyard walls: a gate in front (towards the pyramid) and one on the -x side (towards a diamond).
	box(turns, c(-9, 1, 26), c(-2, 3, 26), STONE, "Sandstone")
	box(turns, c(2, 1, 26), c(9, 3, 26), STONE, "Sandstone")
	box(turns, c(-1, 4, 26), c(1, 4, 26), BLOCK, "Sandstone")
	box(turns, c(-9, 1, 27), c(-9, 3, 27), STONE, "Sandstone")
	box(turns, c(-9, 1, 31), c(-9, 3, 42), STONE, "Sandstone")
	box(turns, c(-9, 4, 28), c(-9, 4, 30), BLOCK, "Sandstone")
	box(turns, c(9, 1, 27), c(9, 3, 42), STONE, "Sandstone")
	box(turns, c(-8, 1, 42), c(8, 3, 42), STONE, "Sandstone")

	-- Diamond mesa, the same seen from either of its two neighbours.
	box(turns, c(18, -2, 18), c(26, 0, 26), SAND, "Sand")
	box(turns, c(24, 1, 24), c(24, 4, 24), PALE, "Limestone")
	box(turns, c(19, 1, 25), c(20, 2, 25), BLOCK, "Sandstone")
	box(turns, c(25, 1, 19), c(25, 2, 20), BLOCK, "Sandstone")
end

-- Scenery ------------------------------------------------------------------

local BARK, LEAF, LEAF_LIGHT, WOOD = "8A6238", "4E8A3C", "7FB04A", "A9743F"
local GOLD, FLAME, EMBER, GEM = "F5B82E", "FF9A2E", "FFD36B", "FF3B5C"
local CLAY, TEAL, IVORY, SKIN = "B5603A", "2E8C86", "F5EBD5", "B9825A"

-- Strata of a mesa, narrowing down to a stem that stands in the sand far below.
local function underside(turns: number, x: number, z: number, width: number, depth: number)
	add(turns, c(x, -3.2, z), c(width - 0.6, 1.4, depth - 0.6), BLOCK, "Sandstone")
	add(turns, c(x + 0.3, -4.5, z - 0.2), c(width - 2, 1.2, depth - 2), SHADE, "Slate")
	add(turns, c(x - 0.2, -7, z + 0.2), c(width * 0.66, 3.8, depth * 0.66), DEEP, "Sandstone", { yaw = 8 })
	add(turns, c(x, -12.4, z), c(width * 0.46, 7, depth * 0.46), SHADE, "Sandstone", { yaw = -10 })
	add(turns, c(x, -15.4, z), c(width * 0.8, 1.6, depth * 0.8), BLOCK, "Sand", { yaw = 25 })
end

-- A band of darker stone under the lip of a mesa, with rubble stuck in it.
local function cliff(turns: number, x: number, z: number, out: number, half: number, length: number)
	local side = rotate(c(0, 0, 1), out)
	local along = rotate(c(1, 0, 0), out)
	local function at(a: number, y: number, push: number): Cell
		local d = half + push
		return c(x + side.x * d + along.x * a, y, z + side.z * d + along.z * a)
	end
	local flat = if out % 2 == 0 then c(length + 0.2, 0.5, 0.2) else c(0.2, 0.5, length + 0.2)
	add(turns, at(0, -0.85, 0), flat, SHADE, "Sandstone")
	add(turns, at(-length * 0.3, -1.9, 0.05), c(0.8, 0.8, 0.8), DEEP, "Slate", { yaw = 55 })
end

-- A leaning trunk and two layers of fronds.
local function palm(turns: number, x: number, z: number, lean: number, height: number)
	for i = 0, 2 do
		local y = 0.5 + (i + 0.5) * height / 3
		local px = x + lean * (i / 3) ^ 2 * 1.5
		add(turns, c(px, y, z), c(0.42 - i * 0.05, height / 3 + 0.08, 0.42 - i * 0.05), BARK, "Wood", { yaw = i * 30 })
	end
	local top, tx = 0.5 + height, x + lean * 0.7
	for i = 0, 3 do
		local yaw = i * 90 + 15
		local dx, dz = math.cos(math.rad(yaw)), -math.sin(math.rad(yaw))
		add(turns, c(tx + dx * 0.8, top + 0.1, z + dz * 0.8), c(1.6, 0.12, 0.6), LEAF, "Grass", { yaw = yaw })
		add(turns, c(tx + dx * 1.8, top - 0.25, z + dz * 1.8), c(0.9, 0.1, 0.35), LEAF_LIGHT, "Grass", { yaw = yaw })
	end
	add(turns, c(tx, top + 0.25, z), c(0.9, 0.3, 0.9), LEAF_LIGHT, "Grass", { yaw = 40 })
end

local function pot(turns: number, x: number, z: number, size: number, color: string)
	add(turns, c(x, 0.5 + size * 0.5, z), c(size, size, size), CLAY, "Slate", { ball = true })
	add(turns, c(x, 0.5 + size, z), c(size * 0.45, size * 0.3, size * 0.45), CLAY, "Slate")
	add(turns, c(x, 0.5 + size * 0.5, z), c(size * 1.02, size * 0.12, size * 1.02), color, "SmoothPlastic")
end

local function brazier(turns: number, x: number, y: number, z: number, band: string)
	add(turns, c(x, y + 0.55, z), c(0.3, 1.1, 0.3), DARK, "Metal")
	add(turns, c(x, y + 1.2, z), c(0.8, 0.25, 0.8), band, "Metal")
	add(turns, c(x, y + 1.5, z), c(0.45, 0.45, 0.45), FLAME, "Neon", { yaw = 45, transparency = 0.1 })
	add(turns, c(x, y + 1.82, z), c(0.25, 0.35, 0.25), EMBER, "Neon")
end

-- A long-necked guardian bird of carved stone, looking towards the pyramid.
local function statue(turns: number, x: number, z: number, color: string)
	add(turns, c(x, 0.85, z), c(1.3, 0.7, 1.3), SHADE, "Sandstone")
	add(turns, c(x, 1.75, z), c(0.3, 1.1, 0.2), STONE, "Limestone")
	add(turns, c(x, 2.65, z + 0.05), c(0.75, 0.75, 0.75), PALE, "Limestone", { ball = true })
	add(turns, c(x, 2.7, z + 0.5), c(0.45, 0.3, 0.7), STONE, "Limestone")
	add(turns, c(x, 3.3, z - 0.28), c(0.22, 1, 0.22), PALE, "Limestone")
	add(turns, c(x, 3.9, z - 0.36), c(0.42, 0.38, 0.5), PALE, "Limestone")
	add(turns, c(x, 3.82, z - 0.85), c(0.12, 0.12, 0.55), GOLD, "Metal")
	add(turns, c(x, 4.2, z - 0.3), c(0.08, 0.3, 0.3), color, "SmoothPlastic")
	add(turns, c(x, 3.95, z - 0.4), c(0.46, 0.1, 0.1), color, "Neon")
end

-- A team banner hanging flat on a wall face. "face" is the axis the cloth is thin along.
local function banner(turns: number, x: number, z: number, face: "x" | "z", color: string)
	local function at(a: number, y: number): Cell
		return if face == "z" then c(x + a, y, z) else c(x, y, z + a)
	end
	local function size(width: number, height: number, depth: number): Cell
		return if face == "z" then c(width, height, depth) else c(depth, height, width)
	end
	add(turns, at(0, 3.25), size(1.5, 0.14, 0.14), WOOD, "Wood")
	add(turns, at(0, 2.3), size(1.2, 1.8, 0.06), color, "Fabric")
	add(turns, at(0, 2.5), size(0.45, 0.45, 0.1), GOLD, "Metal")
end

-- A merchant in a long robe and head wrap, facing the spawn (towards -x).
local function shopkeeper(turns: number, x: number, z: number, color: string)
	local function body(at: Cell, size: Cell, tint: string, materialName: string, ball: boolean?)
		part(shopkeepers, turns, at, size, tint, materialName, { ball = ball })
	end
	body(c(x, 0.75, z), c(0.62, 0.5, 0.82), IVORY, "Fabric")
	body(c(x, 1.45, z), c(0.52, 0.9, 0.72), IVORY, "Fabric")
	body(c(x, 1.95, z), c(0.46, 0.55, 0.66), color, "Fabric")
	for _, side in { -1, 1 } do
		body(c(x, 1.85, z + side * 0.4), c(0.22, 0.7, 0.16), IVORY, "Fabric")
		body(c(x - 0.27, 2.5, z + side * 0.11), c(0.04, 0.08, 0.08), DARK, "SmoothPlastic")
	end
	body(c(x, 2.48, z), c(0.55, 0.55, 0.55), SKIN, "SmoothPlastic", true)
	body(c(x - 0.2, 2.25, z), c(0.16, 0.24, 0.34), DARK, "Fabric")
	body(c(x + 0.04, 2.82, z), c(0.68, 0.28, 0.68), color, "Fabric")
	body(c(x - 0.32, 2.84, z), c(0.08, 0.14, 0.14), GOLD, "Neon")
end

-- A tent awning over a rug, with wares and a lantern around the shop cell.
local function stall(turns: number, color: string)
	add(turns, c(5, 0.52, 37), c(2.8, 0.04, 2.8), color, "Fabric")
	for _, x in { 3.7, 6.3 } do
		for _, z in { 35.7, 38.3 } do
			add(turns, c(x, 2.3, z), c(0.18, 3.6, 0.18), WOOD, "Wood")
		end
	end
	for i = 0, 2 do
		local stripe = if i == 1 then IVORY else color
		add(turns, c(4.07 + i * 0.93, 4.2, 37), c(0.93, 0.16, 3), stripe, "Fabric")
	end
	add(turns, c(5, 4.5, 37), c(1.6, 0.45, 1.6), color, "Fabric")
	add(turns, c(5, 4.9, 37), c(0.3, 0.3, 0.3), GOLD, "Metal", { ball = true })
	-- Counter and goods
	add(turns, c(3.9, 0.95, 37), c(0.4, 0.9, 1.7), WOOD, "WoodPlanks")
	add(turns, c(3.9, 1.46, 37), c(0.6, 0.12, 1.9), BARK, "Wood")
	add(turns, c(3.9, 1.72, 36.4), c(0.4, 0.4, 0.4), CLAY, "Slate", { ball = true })
	add(turns, c(3.9, 1.57, 37.35), c(0.14, 0.08, 0.7), "D8DDE3", "Metal")
	add(turns, c(3.9, 2.95, 35.9), c(0.3, 0.36, 0.3), EMBER, "Neon")
	add(turns, c(6.7, 0.8, 37.2), c(0.55, 0.55, 2), TEAL, "Fabric", { yaw = 8 })
	pot(turns, 6.8, 35.6, 0.9, TEAL)
end

-- Merlons along a courtyard wall, from one cell to another.
local function merlons(turns: number, x0: number, z0: number, x1: number, z1: number)
	local length = math.max(math.abs(x1 - x0), math.abs(z1 - z0))
	for i = 0, length, 3 do
		local x = x0 + (x1 - x0) * i / length
		local z = z0 + (z1 - z0) * i / length
		add(turns, c(x, 3.8, z), c(0.8, 0.6, 0.8), BLOCK, "Sandstone")
	end
end

local function courtyard(turns: number, color: string)
	merlons(turns, -7, 26, -4, 26)
	merlons(turns, 4, 26, 7, 26)
	merlons(turns, -9, 33, -9, 39)
	merlons(turns, 9, 29, 9, 38)
	merlons(turns, -6, 42, 6, 42)
	-- Courses of darker stone on the faces seen from outside
	for _, x in { -5.5, 5.5 } do
		add(turns, c(x, 1.5, 25.48), c(8, 0.14, 0.06), SHADE, "Sandstone")
		add(turns, c(x, 3.44, 25.46), c(8, 0.16, 0.12), color, "SmoothPlastic")
	end
	add(turns, c(0, 1.5, 42.52), c(19, 0.14, 0.06), SHADE, "Sandstone")
	add(turns, c(0, 3.44, 42.54), c(19, 0.16, 0.12), color, "SmoothPlastic")
	add(turns, c(9.52, 1.5, 34.5), c(0.06, 0.14, 16), SHADE, "Sandstone")
	add(turns, c(9.54, 3.44, 34.5), c(0.12, 0.16, 16), color, "SmoothPlastic")
	add(turns, c(-9.54, 3.44, 36.5), c(0.12, 0.16, 12), color, "SmoothPlastic")
	-- Corner towers
	for _, x in { -9, 9 } do
		for _, z in { 26, 42 } do
			add(turns, c(x, 2.2, z), c(1.3, 3.4, 1.3), BLOCK, "Sandstone")
			add(turns, c(x, 4.1, z), c(1.6, 0.4, 1.6), PALE, "Limestone")
			add(turns, c(x, 4.6, z), c(0.8, 0.6, 0.8), color, "SmoothPlastic", { yaw = 45 })
		end
	end
	-- Front gate: posts, a carved lintel and a glowing stone in the team colour
	for _, x in { -1.75, 1.75 } do
		add(turns, c(x, 2.3, 25.4), c(0.5, 3.6, 0.3), PALE, "Limestone")
	end
	add(turns, c(0, 4.65, 26), c(4.2, 0.3, 1.3), PALE, "Limestone")
	add(turns, c(0, 5.05, 26), c(1.2, 0.5, 0.6), color, "Neon")
	add(turns, c(0, 4.05, 25.45), c(2.2, 0.35, 0.06), color, "SmoothPlastic")
	-- Side gate
	for _, z in { 27.75, 30.25 } do
		add(turns, c(-9.6, 2.3, z), c(0.3, 3.6, 0.5), PALE, "Limestone")
	end
	add(turns, c(-9, 4.65, 29), c(1.3, 0.3, 3.4), PALE, "Limestone")
	add(turns, c(-9.55, 4.05, 29), c(0.06, 0.35, 2.2), color, "SmoothPlastic")

	banner(turns, -5.5, 25.42, "z", color)
	banner(turns, 5.5, 25.42, "z", color)
	banner(turns, 0, 41.42, "z", color)
	banner(turns, 9.58, 34, "x", color)

	-- Paving: a team-coloured walk from the gate, and worn slabs
	for _, x in { -1.4, 1.4 } do
		add(turns, c(x, 0.52, 34), c(0.25, 0.04, 14), color, "SmoothPlastic")
	end
	for _, slab in { { -5.5, 29.5 }, { 6, 32 }, { -5, 37 } } do
		add(turns, c(slab[1], 0.515, slab[2]), c(2.4, 0.03, 1.8), STONE, "Sandstone", { yaw = slab[1] * 4 })
	end
	add(turns, c(0, 0.52, 39), c(2.2, 0.04, 2.2), color, "SmoothPlastic", { yaw = 45 })

	palm(turns, -6.6, 39.6, 1.2, 5.5)
	palm(turns, 7.2, 40.4, -1.3, 4.6)
	pot(turns, -7.6, 37.4, 1, TEAL)
	pot(turns, 7.7, 28, 0.9, color)
	brazier(turns, -3, 0.5, 40.6, color)
	brazier(turns, 7.5, 0.5, 31, color)

	statue(turns, -3.3, 24.7, color)
	statue(turns, 3.3, 24.7, color)

	-- Sand drifting against the walls
	for _, drift in { { -6.5, 25.2, 3 }, { 7, 25.2, 2.4 }, { 8.2, 37, 1.4 } } do
		add(turns, c(drift[1], 0.66, drift[2]), c(drift[3], 0.32, 0.8), SAND, "Sand", { yaw = 4 })
	end

	stall(turns, color)
	shopkeeper(turns, 5, 37, color)

	underside(turns, 0, 33, 21, 19)
	cliff(turns, 0, 33, 0, 9.5, 21)
	cliff(turns, 0, 33, 1, 10.5, 19)
	cliff(turns, 0, 33, 2, 9.5, 21)
	cliff(turns, 0, 33, 3, 10.5, 19)
end

local function diamondMesa(turns: number)
	underside(turns, 22, 22, 9, 9)
	for out = 0, 3 do
		cliff(turns, 22, 22, out, 4.5, 9)
	end
	-- The broken obelisk: base, carved bands, a jagged stump and its fallen tip.
	add(turns, c(24, 0.8, 24), c(1.7, 0.6, 1.7), SHADE, "Sandstone")
	add(turns, c(24, 2, 24), c(1.08, 0.18, 1.08), GOLD, "Metal")
	add(turns, c(24, 3.4, 24), c(1.08, 0.18, 1.08), GOLD, "Metal")
	add(turns, c(23.8, 4.85, 24.15), c(0.55, 0.7, 0.6), PALE, "Limestone", { yaw = 20 })
	add(turns, c(24.25, 4.65, 23.8), c(0.4, 0.3, 0.4), PALE, "Limestone", { yaw = 50 })
	add(turns, c(23.48, 2.7, 24), c(0.04, 0.7, 0.3), "5EEAD4", "Neon")
	add(turns, c(24, 2.7, 23.48), c(0.3, 0.7, 0.04), "5EEAD4", "Neon")
	add(turns, c(21.6, 0.8, 25.9), c(1.8, 0.6, 0.7), PALE, "Limestone", { yaw = 14 })
	add(turns, c(25.9, 0.75, 21.8), c(0.7, 0.5, 1.2), PALE, "Limestone", { yaw = 25 })
	palm(turns, 18.8, 18.8, -0.6, 4.2)
	brazier(turns, 25.5, 0.5, 18.5, GOLD)
	brazier(turns, 18.5, 0.5, 25.6, GOLD)
	add(turns, c(22, 0.515, 22), c(5, 0.03, 5), STONE, "Sandstone", { yaw = 45 })
end

-- One face of the pyramid and its quarter of the middle island.
local function pyramid(turns: number, color: string)
	-- Lips on the steps, broken at the doorway on the lowest one
	for _, x in { -5, 5 } do
		add(turns, c(x, 2.56, 8.35), c(6.9, 0.12, 0.4), PALE, "Limestone")
		add(turns, c(x, 1.5, 8.52), c(6.8, 0.12, 0.06), SHADE, "Sandstone")
	end
	add(turns, c(-0.2, 4.56, 6.35), c(13, 0.12, 0.4), PALE, "Limestone")
	add(turns, c(-0.2, 6.56, 4.35), c(9, 0.12, 0.4), PALE, "Limestone")
	add(turns, c(0, 5.5, 4.52), c(8.6, 0.12, 0.06), SHADE, "Sandstone")

	-- Doorway: columns, a lintel with a red stone, and its light
	for _, x in { -1.75, 1.75 } do
		add(turns, c(x, 2, 8.75), c(0.45, 3, 0.45), PALE, "Limestone")
		add(turns, c(x, 3.65, 8.75), c(0.75, 0.3, 0.75), GOLD, "Metal")
	end
	add(turns, c(0, 4.05, 8.75), c(4.6, 0.5, 0.6), BLOCK, "Sandstone")
	add(turns, c(0, 4.05, 9.1), c(0.55, 0.55, 0.12), GEM, "Neon")
	add(turns, c(0, 4.5, 6.55), c(3, 0.3, 0.14), GOLD, "Neon")
	brazier(turns, 2.9, 0.5, 9.4, color)
	brazier(turns, -2.9, 0.5, 9.4, color)

	-- Inside: torches on the walls, a floor mosaic and a lit rim round the shaft
	for _, x in { -2.6, 2.6 } do
		add(turns, c(x, 1.9, 4.42), c(0.18, 0.6, 0.18), DARK, "Metal")
		add(turns, c(x, 2.35, 4.36), c(0.28, 0.36, 0.28), FLAME, "Neon", { yaw = 45 })
	end
	add(turns, c(0, 3.3, 4.47), c(8, 0.14, 0.05), GOLD, "Neon")
	add(turns, c(0, 0.52, 2.7), c(5.2, 0.04, 0.2), GOLD, "SmoothPlastic")
	add(turns, c(0, 0.52, 6.5), c(1.4, 0.04, 4), color, "SmoothPlastic")
	add(turns, c(0, 3.46, 1.45), c(2.9, 0.06, 0.1), GEM, "Neon")

	-- Top: a pylon on the corner holding a flame, and a prong reaching for the floating capstone
	add(turns, c(3.6, 7.6, 3.6), c(0.8, 2.2, 0.8), PALE, "Limestone")
	add(turns, c(3.6, 8.85, 3.6), c(1.05, 0.3, 1.05), GOLD, "Metal")
	add(turns, c(3.6, 9.3, 3.6), c(0.5, 0.6, 0.5), FLAME, "Neon", { yaw = 45 })
	add(turns, c(1.9, 6.75, 0), c(0.25, 0.5, 0.25), GEM, "Neon", { yaw = 45 })

	-- Capping the broken column, and dressing the half-buried walls
	add(turns, c(10, 0.75, 10), c(1.6, 0.5, 1.6), SHADE, "Sandstone")
	add(turns, c(10, 2.6, 10), c(1.1, 0.16, 1.1), GOLD, "Metal")
	add(turns, c(10, 4.62, 10), c(1.3, 0.24, 1.3), SHADE, "Sandstone", { yaw = 12 })
	add(turns, c(9.85, 4.9, 10.1), c(0.6, 0.35, 0.6), PALE, "Limestone", { yaw = 35 })
	add(turns, c(-5.6, 2.62, 11), c(0.9, 0.24, 0.8), PALE, "Limestone", { yaw = 8 })
	add(turns, c(-5, 1.2, 11.52), c(2.8, 0.12, 0.06), SHADE, "Sandstone")
	add(turns, c(4.3, 1.6, 11), c(0.6, 0.2, 0.7), PALE, "Limestone", { yaw = 25 })
	add(turns, c(-7, 0.68, 11.3), c(1.4, 0.36, 1), SAND, "Sand", { yaw = 20 })
	add(turns, c(6.6, 0.65, 11.2), c(1.6, 0.3, 0.9), SAND, "Sand", { yaw = -15 })
	add(turns, c(11.4, 0.85, 7), c(0.8, 0.7, 1.6), PALE, "Limestone", { yaw = 18 })
	palm(turns, -10.6, 10.6, 1, 5)
	pot(turns, 11.2, 11.3, 0.8, TEAL)

	cliff(turns, 0, 0, 0, 12.5, 25)
	add(turns, c(0, 0.52, 11), c(1.4, 0.04, 2.6), color, "SmoothPlastic")
end

-- Far below and far away: a sand sea, round dunes, old pyramids half sunk, and the low sun.
local function horizon(turns: number)
	for i, dune in { { -70, 75, 60, 6 }, { -20, 105, 84, 10 }, { 35, 90, 54, 5 }, { 80, 120, 96, 12 } } do
		local x, z, size, height = dune[1], dune[2], dune[3], dune[4]
		local color = if i % 2 == 0 then SAND else "D9AF6C"
		add(turns, c(x, -15.5 + height - size / 2, z), c(size, size, size), color, "Sand", { ball = true })
	end
	for i, size in { 34, 25, 16, 7 } do
		add(turns, c(95, -17 + i * 3, 62), c(size, 3, size), BLOCK, "Sandstone", { yaw = 18 })
	end
	-- Lone broken pillars rising out of the sand between the mesas
	add(turns, c(16, -12.5, 36), c(2, 7, 2), STONE, "Sandstone", { yaw = 15 })
	add(turns, c(16, -8.6, 36), c(2.6, 0.8, 2.6), PALE, "Limestone", { yaw = 15 })
	add(turns, c(33, -14, 30), c(2, 4, 2), STONE, "Sandstone", { yaw = 40 })
	add(turns, c(14, -15.2, 17), c(7, 1, 1.8), PALE, "Limestone", { yaw = -30 })
	add(turns, c(90, -16, 90), c(180, 1, 180), "C9975A", "Sand")
end

for i, team in Config.Teams do
	local turns = i - 1
	local color = team.Color
	ground(turns)
	table.insert(bases, {
		team = team.Id,
		spawn = rotate(c(0, 1, 36), turns),
		shop = rotate(c(5, 1, 37), turns),
		bed = { rotate(c(0, 1, 31), turns), rotate(c(0, 1, 32), turns) },
		generator = rotate(c(0, 1, 39), turns),
	})
	table.insert(generators, { resource = "diamond", cell = rotate(c(22, 1, 22), turns) })
	courtyard(turns, color)
	diamondMesa(turns)
	pyramid(turns, color)
	horizon(turns)
end

underside(0, 0, 0, 25, 25)

-- The floating capstone over the shaft: the landmark seen from every courtyard.
add(0, c(0, 10.2, 0), c(1.2, 0.5, 1.2), GOLD, "Metal", { yaw = 45 })
add(0, c(0, 10.75, 0), c(2.4, 0.6, 2.4), GOLD, "Metal")
add(0, c(0, 11.4, 0), c(3.6, 0.7, 3.6), PALE, "Limestone")
add(0, c(0, 11.95, 0), c(2.6, 0.4, 2.6), GOLD, "Metal")
add(0, c(0, 12.5, 0), c(1.8, 0.7, 1.8), PALE, "Limestone")
add(0, c(0, 13.2, 0), c(1, 0.7, 1), GOLD, "Metal")
add(0, c(0, 14.1, 0), c(0.9, 0.9, 0.9), GEM, "Neon", { yaw = 45 })
add(0, c(0, 9.3, 0), c(0.6, 0.9, 0.6), GEM, "Neon", { yaw = 45 })
add(0, c(0, 16, 0), c(0.2, 2.6, 0.2), EMBER, "Neon", { transparency = 0.4 })

local map: Build.Map = {
	Id = "Dunes",
	Name = "Buried Dunes",
	Blurb = "Desert ruins around a pyramid",
	Bounds = { min = c(-46, -6, -46), max = c(46, 22, 46) },
	KillBelow = -14,
	Middle = c(0, 14, 0),
	Look = {
		ClockTime = 17.1,
		Brightness = 2.4,
		Ambient = "8C6E52",
		OutdoorAmbient = "A88462",
		FogColor = "F0BE84",
		Haze = 1.6,
		Density = 0.28,
	},
	Boxes = boxes,
	Bases = bases,
	Generators = generators,
	Vents = {},
	Decor = decor,
	Shopkeepers = shopkeepers,
}
return map
