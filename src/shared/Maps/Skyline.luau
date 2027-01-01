--!strict
-- "Neon City": the roofs of a night-time city. Every island is the top of a tower: a base plaza for each team, a
-- crossing halfway to downtown, a diamond plaza between neighbours, and downtown around the red diamond spire.
-- One quarter is described here and rotated into place, so every team gets an identical base.
local Build = require("./Build")
local Config = require("../Config")

type Cell = Build.Cell
type Box = Build.Box
type Base = Build.Base
type GeneratorSpot = Build.GeneratorSpot
type Decor = Build.Decor

local c, rotate, rotateBox, part = Build.c, Build.rotate, Build.rotateBox, Build.part

local STREET, PAVING, ROOF = "4B5068", "6E7392", "585C80"
local BRICK, SLATE, STEEL, DARK, BLACK = "7A4E68", "3D4263", "8B93B5", "232742", "14162B"
local PINK, CYAN, VIOLET, YELLOW, LIME = "F472B6", "22D3EE", "A78BFA", "FDE68A", "A3E635"
local ORANGE, WHITE, RED, GLASS, SKIN = "FB923C", "E2E8F0", "F87171", "7DD3FC", "D9A47A"

local boxes: { Box } = {}
local decor: { Decor } = {}
local shopkeepers: { Decor } = {} -- the only scenery allowed inside a shop cell

local function solid(
	turns: number,
	x0: number,
	y0: number,
	z0: number,
	x1: number,
	y1: number,
	z1: number,
	color: string,
	material: string
)
	table.insert(
		boxes,
		rotateBox({ min = c(x0, y0, z0), max = c(x1, y1, z1), color = color, material = material }, turns)
	)
end

local function add(turns: number, at: Cell, size: Cell, color: string, material: string, extra: Build.Extra?)
	part(decor, turns, at, size, color, material, extra)
end

local function neon(turns: number, at: Cell, size: Cell, color: string)
	add(turns, at, size, color, "Neon")
end

-- A lit band around the walls of a rectangle, given by its centre and half sizes. It is one slab whose middle is
-- hidden inside the building, so keep its top below the roof.
local function band(
	turns: number,
	x: number,
	z: number,
	hx: number,
	hz: number,
	y: number,
	height: number,
	color: string
)
	neon(turns, c(x, y, z), c(hx * 2 + 0.12, height, hz * 2 + 0.12), color)
end

-- Paint on the ground.
local function paint(turns: number, x: number, z: number, width: number, depth: number, color: string)
	add(turns, c(x, 0.52, z), c(width, 0.04, depth), color, "SmoothPlastic")
end

-- The tower under a roof, with rows of lit windows.
local function tower(turns: number, x: number, z: number, hx: number, hz: number, rows: { string })
	add(turns, c(x, -14.5, z), c(hx * 2 - 1.2, 22, hz * 2 - 1.2), BLACK, "SmoothPlastic")
	for i, color in rows do
		band(turns, x, z, hx - 0.57, hz - 0.57, -2.6 - i * 3.3, 0.45, color)
	end
end

local function lamp(turns: number, x: number, z: number, color: string)
	add(turns, c(x, 2.4, z), c(0.18, 3.4, 0.18), STEEL, "Metal")
	add(turns, c(x, 4.2, z), c(0.7, 0.14, 0.7), DARK, "Metal")
	neon(turns, c(x, 3.98, z), c(0.5, 0.28, 0.5), color)
end

local function antenna(turns: number, x: number, y: number, z: number, height: number)
	add(turns, c(x, y + height / 2, z), c(0.14, height, 0.14), STEEL, "Metal")
	add(turns, c(x, y + height * 0.65, z), c(0.8, 0.08, 0.08), STEEL, "Metal")
	add(turns, c(x, y + height + 0.15, z), c(0.34, 0.34, 0.34), RED, "Neon", { ball = true })
end

-- A roof water tank on stilts: looks only, so it stands where nobody needs to walk.
local function tank(turns: number, x: number, y: number, z: number)
	for _, dx in { -0.6, 0.6 } do
		add(turns, c(x + dx, y + 0.55, z), c(0.15, 1.1, 1.35), STEEL, "DiamondPlate")
	end
	add(turns, c(x, y + 2, z), c(1.8, 1.8, 1.8), "8A5A44", "WoodPlanks", { yaw = 45 })
	add(turns, c(x, y + 2.3, z), c(1.88, 0.14, 1.88), DARK, "Metal", { yaw = 45 })
	add(turns, c(x, y + 3.1, z), c(1.2, 0.4, 1.2), SLATE, "Metal", { yaw = 45 })
end

-- A striped awning on the wall that faces -z, centred on x.
local function awning(turns: number, x: number, y: number, wallZ: number, width: number, color: string)
	local count = math.floor(width + 0.5)
	for i = 1, count do
		local offset = (i - (count + 1) / 2) * width / count
		local tint = if i % 2 == 0 then WHITE else color
		add(turns, c(x + offset, y, wallZ - 0.4), c(width / count, 0.18, 0.8), tint, "Fabric")
	end
end

-- An air conditioning box and a vent pipe, small enough to walk through without looking odd.
local function rooftopClutter(turns: number, x: number, y: number, z: number)
	add(turns, c(x, y + 0.3, z), c(1.1, 0.6, 0.8), STEEL, "DiamondPlate")
	add(turns, c(x + 0.9, y + 0.45, z + 0.2), c(0.3, 0.9, 0.3), STEEL, "Metal")
end

-- Wheels, windows and lights for a solid vehicle covering cells x0..x1, z0..z0+1, two high.
local function vehicle(turns: number, x0: number, x1: number, z0: number, color: string)
	local mid, z, length = (x0 + x1) / 2, z0 + 0.5, x1 - x0 + 1
	-- Parts wider than the body show on both sides at once.
	for _, x in { x0 + 0.2, x1 - 0.2 } do
		add(turns, c(x, 0.92, z), c(0.8, 0.8, 2.2), BLACK, "SmoothPlastic")
	end
	add(turns, c(mid, 2, z), c(length - 0.7, 0.6, 2.08), GLASS, "Glass")
	neon(turns, c(mid, 1.5, z), c(length + 0.04, 0.1, 2.1), color)
	for _, side in { -1, 1 } do
		neon(turns, c(x1 + 0.52, 1.1, z + side * 0.6), c(0.06, 0.25, 0.35), YELLOW)
		neon(turns, c(x0 - 0.52, 1.1, z + side * 0.6), c(0.06, 0.25, 0.35), RED)
	end
	add(turns, c(x1 + 0.52, 2, z), c(0.05, 0.65, 1.6), GLASS, "Glass")
	add(turns, c(mid - 0.4, 2.62, z), c(1.2, 0.2, 1), STEEL, "Metal")
end

-- A sign made of shapes on a dark board, facing -z.
local function sign(turns: number, x: number, y: number, z: number, color: string, second: string)
	add(turns, c(x, y, z), c(2.6, 1.6, 0.16), BLACK, "SmoothPlastic")
	for _, dy in { -0.85, 0.85 } do
		neon(turns, c(x, y + dy, z), c(2.6, 0.1, 0.2), color)
	end
	neon(turns, c(x - 0.65, y, z - 0.1), c(0.8, 0.8, 0.12), second)
	add(turns, c(x - 0.65, y, z - 0.18), c(0.44, 0.44, 0.12), BLACK, "SmoothPlastic")
	for i, width in { 1, 0.7, 0.4 } do
		neon(turns, c(x + 0.55, y + 0.45 - (i - 1) * 0.45, z - 0.1), c(width, 0.18, 0.1), color)
	end
end

-- A vendor in a hood with a glowing visor, standing in the shop cell and facing the spawn (towards -x).
local function shopkeeper(turns: number, x: number, z: number, color: string)
	local function body(at: Cell, size: Cell, tint: string, material: string, ball: boolean?)
		part(shopkeepers, turns, at, size, tint, material, { ball = ball })
	end
	for _, side in { -1, 1 } do
		body(c(x, 0.95, z + side * 0.17), c(0.28, 0.9, 0.26), BLACK, "Fabric")
		body(c(x - 0.06, 0.58, z + side * 0.17), c(0.4, 0.14, 0.28), color, "SmoothPlastic")
		body(c(x, 1.75, z + side * 0.4), c(0.22, 0.75, 0.16), DARK, "Fabric")
		body(c(x, 1.3, z + side * 0.4), c(0.18, 0.16, 0.14), SKIN, "SmoothPlastic")
	end
	body(c(x, 1.8, z), c(0.45, 0.85, 0.65), SLATE, "Fabric")
	body(c(x - 0.24, 1.8, z), c(0.04, 0.85, 0.12), color, "Neon")
	body(c(x, 2.45, z), c(0.55, 0.55, 0.55), SKIN, "SmoothPlastic", true)
	body(c(x + 0.08, 2.58, z), c(0.56, 0.56, 0.64), color, "Fabric")
	body(c(x - 0.26, 2.5, z), c(0.06, 0.14, 0.46), CYAN, "Neon")
end

-- Noodle-cart style stall around the shop cell.
local function stall(turns: number, color: string)
	for _, x in { 5.15, 6.85 } do
		for _, z in { 53.15, 54.85 } do
			add(turns, c(x, 2.1, z), c(0.14, 3.2, 0.14), STEEL, "Metal")
		end
	end
	add(turns, c(6, 3.82, 54), c(2.4, 0.22, 2.4), DARK, "Metal")
	neon(turns, c(4.8, 3.82, 54), c(0.06, 0.14, 2.4), color)
	neon(turns, c(7.2, 3.82, 54), c(0.06, 0.14, 2.4), color)
	neon(turns, c(6, 3.82, 52.8), c(2.4, 0.14, 0.06), CYAN)
	neon(turns, c(6, 3.82, 55.2), c(2.4, 0.14, 0.06), CYAN)
	for i = -1, 1 do
		neon(turns, c(4.95, 3.45, 54 + i * 0.7), c(0.3, 0.4, 0.3), if i == 0 then YELLOW else ORANGE)
	end
	add(turns, c(5.2, 0.95, 54), c(0.35, 0.9, 1.6), SLATE, "Metal")
	add(turns, c(5.2, 1.45, 54), c(0.55, 0.12, 1.8), STEEL, "DiamondPlate")
	neon(turns, c(5.01, 0.95, 54), c(0.04, 0.14, 1.6), color)
	for i, tint in { PINK, LIME, CYAN, ORANGE } do
		add(turns, c(5.2, 1.7, 53.4 + (i - 1) * 0.4), c(0.2, 0.36, 0.2), tint, "Glass", { transparency = 0.15 })
	end
	-- Vending machine and crates behind the counter
	add(turns, c(7.6, 1.6, 54.4), c(0.8, 2.2, 1.1), color, "Metal")
	neon(turns, c(7.18, 1.9, 54.4), c(0.04, 1.2, 0.8), WHITE)
	neon(turns, c(7.18, 0.95, 54.4), c(0.04, 0.2, 0.8), CYAN)
	add(turns, c(7.6, 0.9, 53.2), c(0.8, 0.8, 0.8), "8A5A44", "WoodPlanks", { yaw = 20 })
end

-- Downtown ------------------------------------------------------------------
solid(0, -22, -3, -22, 22, 0, 22, STREET, "Asphalt")
solid(0, -10, 1, -10, 10, 3, 10, PAVING, "Concrete") -- the spire's podium
solid(0, -5, 4, -5, 5, 7, 5, SLATE, "Concrete") -- and its terrace

local bases: { Base } = {}
local generators: { GeneratorSpot } = { { resource = "red", cell = c(0, 8, 0) } }
local vents: { Cell } = {}

tower(0, 0, 0, 22.5, 22.5, { CYAN, YELLOW, PINK, YELLOW, VIOLET })
band(0, 0, 0, 22.5, 22.5, -0.95, 0.18, CYAN)

-- The top of the spire: a mast with two glowing hoops, far above anyone's head.
add(0, c(0, 21, 0), c(0.7, 10, 0.7), STEEL, "Metal")
neon(0, c(0, 16.4, 0), c(1.8, 0.8, 1.8), RED)
neon(0, c(0, 19, 0), c(1.4, 0.3, 1.4), WHITE)
antenna(0, 0, 26, 0, 3)

for i, team in Config.Teams do
	local turns = i - 1
	local color = team.Color
	table.insert(bases, {
		team = team.Id,
		spawn = rotate(c(0, 1, 53), turns),
		shop = rotate(c(6, 1, 54), turns),
		bed = { rotate(c(0, 1, 48), turns), rotate(c(0, 1, 49), turns) },
		generator = rotate(c(0, 1, 59), turns),
	})
	table.insert(generators, { resource = "diamond", cell = rotate(c(34, 1, 34), turns) })
	table.insert(vents, rotate(c(0, 4, 8), turns))

	-- Spire: stairs from the street, stairs round the terrace, a pylon and a low wall ----------------------
	solid(turns, 3, 1, 12, 6, 1, 12, STEEL, "DiamondPlate")
	solid(turns, 3, 1, 11, 6, 2, 11, STEEL, "DiamondPlate")
	solid(turns, -4, 4, 6, -4, 4, 7, STEEL, "DiamondPlate")
	solid(turns, -3, 4, 6, -3, 5, 7, STEEL, "DiamondPlate")
	solid(turns, -2, 4, 6, -2, 6, 7, STEEL, "DiamondPlate")
	solid(turns, 5, 8, 5, 5, 13, 5, DARK, "Metal")
	solid(turns, 2, 8, 5, 3, 8, 5, STEEL, "Metal")

	neon(turns, c(5, 11, 5.55), c(0.2, 5, 0.06), CYAN)
	neon(turns, c(5.55, 11, 5), c(0.06, 5, 0.2), CYAN)
	neon(turns, c(5, 13.75, 5), c(0.7, 0.4, 0.7), PINK)
	antenna(turns, 5, 13.95, 5, 2.4)
	-- Hoops of the crown, and the struts that carry them
	neon(turns, c(0, 14.2, 5), c(10.3, 0.3, 0.3), PINK)
	neon(turns, c(0, 17.5, 3.2), c(6.7, 0.25, 0.25), VIOLET)
	neon(turns, c(0, 21, 1.8), c(3.85, 0.2, 0.2), CYAN)
	add(turns, c(4.1, 15.9, 4.1), c(0.25, 3.5, 0.25), STEEL, "Metal")
	add(turns, c(2.5, 19.3, 2.5), c(0.22, 3.6, 0.22), STEEL, "Metal")
	-- Walls of the spire and podium
	for _, x in { -3.6, -1.2, 1.2, 3.6 } do
		neon(turns, c(x, 5.5, 5.53), c(0.7, 3, 0.05), if math.abs(x) > 2 then CYAN else YELLOW)
	end
	neon(turns, c(0, 7.35, 5.56), c(11.1, 0.2, 0.08), PINK)
	neon(turns, c(0, 3.38, 10.55), c(21.1, 0.16, 0.08), CYAN)
	for _, x in { -8.2, -5.2, -1.6, 8.4 } do
		neon(turns, c(x, 1.9, 10.53), c(2, 1.3, 0.05), YELLOW)
		add(turns, c(x, 1.9, 10.57), c(0.1, 1.3, 0.04), DARK, "Metal")
	end
	awning(turns, -6.6, 3.05, 11.9, 5.4, color)
	paint(turns, 0, 5, 1.2, 0.8, color)
	-- Vent: a frame on the roof and rings showing the way up
	paint(turns, 0, 8, 1.6, 1.6, CYAN)
	for _, x in { -0.9, 0.9 } do
		for _, z in { 7.1, 8.9 } do
			neon(turns, c(x, 4, z), c(0.2, 1, 0.2), CYAN)
		end
	end
	for _, y in { 5.6, 9 } do
		for _, side in { -1, 1 } do
			neon(turns, c(0, y, 8 + side * 0.8), c(1.72, 0.1, 0.1), CYAN)
			neon(turns, c(side * 0.8, y, 8), c(0.1, 0.1, 1.5), CYAN)
		end
	end

	-- Downtown corner block: roof at three up, stairs on the side that faces the spire, a tank room on top ------
	solid(turns, 14, 1, 14, 19, 4, 19, BRICK, "Brick")
	solid(turns, 19, 1, 12, 19, 1, 13, STEEL, "DiamondPlate")
	solid(turns, 18, 1, 12, 18, 2, 13, STEEL, "DiamondPlate")
	solid(turns, 17, 1, 12, 17, 3, 13, STEEL, "DiamondPlate")
	solid(turns, 18, 5, 18, 19, 6, 19, SLATE, "Metal")
	for _, y in { 2, 3.6 } do
		neon(turns, c(16.5, y, 19.53), c(5.2, 0.5, 0.05), if y > 3 then PINK else YELLOW)
		neon(turns, c(19.53, y, 16.5), c(0.05, 0.5, 5.2), if y > 3 then PINK else YELLOW)
		neon(turns, c(13.47, y, 16.5), c(0.05, 0.5, 5.2), CYAN)
		neon(turns, c(14.9, y, 13.47), c(2.4, 0.5, 0.05), CYAN)
	end
	band(turns, 16.5, 16.5, 3, 3, 4.36, 0.2, VIOLET)
	awning(turns, 14.9, 2.85, 13.45, 2.4, LIME)
	sign(turns, 16.5, 5.6, 14, PINK, YELLOW)
	for _, x in { 15.4, 17.6 } do
		add(turns, c(x, 4.65, 14.1), c(0.12, 0.3, 0.12), STEEL, "Metal")
	end
	tank(turns, 18.5, 6.5, 18.5)
	rooftopClutter(turns, 15, 4.5, 18.6)
	antenna(turns, 14.1, 4.5, 14.1, 2.2)

	-- Street: a parked van as cover, lamps, lane lines and crossings
	solid(turns, -12, 1, 16, -9, 2, 17, "5B6CB0", "Metal")
	vehicle(turns, -12, -9, 16, CYAN)
	for _, x in { -15, -9, 9, 15 } do
		paint(turns, x, 14.5, 2.4, 0.3, YELLOW)
	end
	for n = -2, 2 do
		paint(turns, n * 1.5, 20.4, 0.7, 2.8, WHITE)
	end
	paint(turns, 0, 22.2, 9, 0.35, color)
	paint(turns, 0, 16, 0.35, 4, color)
	lamp(turns, 6, 21.8, YELLOW)
	lamp(turns, -6, 21.8, YELLOW)
	lamp(turns, 21.8, 12, PINK)
	lamp(turns, -21.8, 12, CYAN)
	add(turns, c(-18, 0.9, 12.4), c(0.7, 0.8, 0.7), "3F6B57", "Metal")
	add(turns, c(-18, 1.35, 12.4), c(0.8, 0.12, 0.8), DARK, "Metal")

	-- Crossing: a small roof halfway to downtown, with a billboard wall for cover ------------------------------
	solid(turns, -4, -1, 30, 4, 0, 34, STREET, "Asphalt")
	solid(turns, -4, 1, 32, -2, 2, 32, SLATE, "Metal")
	sign(turns, -3, 1.7, 31.4, CYAN, PINK)
	neon(turns, c(-3, 2.55, 32), c(3.1, 0.12, 1.1), color)
	for n = 0, 2 do
		paint(turns, 1.2, 30.6 + n * 1.6, 3.4, 0.55, WHITE)
	end
	lamp(turns, 4, 34, color)
	tower(turns, 0, 32, 4.5, 2.5, { PINK, CYAN, YELLOW })
	band(turns, 0, 32, 4.5, 2.5, -0.95, 0.18, color)

	-- Diamond plaza: a two-step corner building and planters ----------------------------------------------------
	solid(turns, 26, -3, 26, 42, 0, 42, PAVING, "Concrete")
	solid(turns, 37, 1, 37, 42, 3, 42, ROOF, "Concrete")
	solid(turns, 35, 1, 39, 35, 1, 42, STEEL, "DiamondPlate")
	solid(turns, 36, 1, 39, 36, 2, 42, STEEL, "DiamondPlate")
	solid(turns, 30, 1, 37, 31, 1, 37, "4D7C63", "Grass")
	solid(turns, 37, 1, 30, 37, 1, 31, "4D7C63", "Grass")
	solid(turns, 30, 1, 30, 30, 2, 30, SLATE, "Metal")
	for _, at in { c(30.5, 1.75, 37), c(37, 1.75, 30.5) } do
		for _, d in { -0.5, 0.5 } do
			local spot = if at.z == 37 then c(at.x + d, at.y, at.z) else c(at.x, at.y, at.z + d)
			add(turns, spot, c(0.75, 0.75, 0.75), "34A275", "Grass", { ball = true })
		end
	end
	neon(turns, c(30, 2.6, 30), c(0.7, 0.14, 0.7), YELLOW)
	neon(turns, c(39.5, 2.1, 36.47), c(4.4, 0.8, 0.05), YELLOW)
	neon(turns, c(36.47, 2.6, 37.9), c(0.05, 0.6, 1.6), CYAN)
	neon(turns, c(39.5, 2.2, 42.53), c(5.4, 0.5, 0.05), PINK)
	neon(turns, c(42.53, 2.2, 39.5), c(0.05, 0.5, 5.4), PINK)
	band(turns, 39.5, 39.5, 3, 3, 3.36, 0.18, CYAN)
	awning(turns, 39.5, 3.05, 36.45, 4.2, ORANGE)
	tank(turns, 40.8, 3.5, 40.8)
	rooftopClutter(turns, 38, 3.5, 41)
	antenna(turns, 41.6, 3.5, 37.4, 3)
	paint(turns, 34, 31.6, 4.4, 0.3, CYAN)
	paint(turns, 34, 36.4, 4.4, 0.3, CYAN)
	paint(turns, 31.6, 34, 0.3, 4.5, CYAN)
	paint(turns, 36.4, 34, 0.3, 4.5, CYAN)
	lamp(turns, 26.2, 41.8, CYAN)
	tower(turns, 34, 34, 8.5, 8.5, { YELLOW, VIOLET, CYAN, YELLOW })
	band(turns, 34, 34, 8.5, 8.5, -0.95, 0.18, VIOLET)

	-- Base plaza -------------------------------------------------------------------------------------------------
	solid(turns, -10, -3, 42, 10, 0, 62, PAVING, "Concrete")
	solid(turns, -10, 1, 42, -6, 1, 42, SLATE, "Concrete") -- front walls, open in the middle
	solid(turns, 6, 1, 42, 10, 1, 42, SLATE, "Concrete")
	solid(turns, -10, 1, 57, -7, 3, 62, ROOF, "Concrete") -- lookout with its stairs
	solid(turns, -10, 1, 55, -8, 1, 55, STEEL, "DiamondPlate")
	solid(turns, -10, 1, 56, -8, 2, 56, STEEL, "DiamondPlate")
	solid(turns, 8, 1, 59, 10, 2, 62, BRICK, "Brick")

	tower(turns, 0, 52, 10.5, 10.5, { color, YELLOW, color, YELLOW })
	band(turns, 0, 52, 10.5, 10.5, -0.95, 0.3, color)
	paint(turns, 0, 42.5, 9, 0.5, color)
	paint(turns, 0, 62.2, 12, 0.4, color)
	paint(turns, -10.2, 49, 0.4, 11, color)
	paint(turns, 10.2, 52, 0.4, 13, color)
	-- Landing pad under the spawn and the silver
	paint(turns, 0, 55.4, 4.6, 0.25, color)
	paint(turns, -2.3, 53.5, 0.25, 3.5, color)
	paint(turns, 2.3, 53.5, 0.25, 3.5, color)
	for _, x in { -6, 6 } do
		lamp(turns, x, 43.4, color)
	end
	for _, x in { -5.4, 5.4 } do
		-- Tall light banners at the back
		add(turns, c(x, 3.2, 62.1), c(0.22, 5.4, 0.22), STEEL, "Metal")
		add(turns, c(x, 4.4, 61.95), c(1.4, 2.4, 0.1), color, "Fabric")
		neon(turns, c(x, 5.7, 61.95), c(1.6, 0.14, 0.14), color)
		neon(turns, c(x, 3.1, 61.95), c(1.6, 0.14, 0.14), color)
		neon(turns, c(x, 4.4, 61.86), c(0.6, 0.6, 0.06), WHITE)
	end
	for _, x in { -3.5, -1.5, 1.5, 3.5 } do
		add(turns, c(x, 0.95, 62.3), c(0.12, 0.9, 0.12), STEEL, "Metal")
	end
	for _, x in { -2.5, 2.5 } do
		add(turns, c(x, 1.45, 62.3), c(2.3, 0.12, 0.14), STEEL, "Metal")
	end
	-- Lookout dressing
	neon(turns, c(-8.5, 2.6, 56.47), c(3, 0.6, 0.05), YELLOW)
	neon(turns, c(-6.47, 2.4, 59.5), c(0.05, 0.6, 5), CYAN)
	neon(turns, c(-6.47, 1.3, 59.5), c(0.05, 0.4, 5), color)
	band(turns, -8.5, 59.5, 2, 3, 3.36, 0.18, color)
	tank(turns, -9.2, 3.5, 61)
	antenna(turns, -7, 3.5, 62, 3.5)
	-- Low block on the other corner
	neon(turns, c(9, 1.8, 58.47), c(2.2, 0.6, 0.05), YELLOW)
	neon(turns, c(7.47, 1.8, 60.5), c(0.05, 0.6, 3.2), PINK)
	band(turns, 9, 60.5, 1.5, 2, 2.36, 0.18, color)
	rooftopClutter(turns, 8.6, 2.5, 61.4)
	sign(turns, 9, 3.7, 62, color, CYAN)
	for _, x in { 8.2, 9.8 } do
		add(turns, c(x, 2.65, 62), c(0.12, 0.4, 0.12), STEEL, "Metal")
	end

	stall(turns, color)
	shopkeeper(turns, 6, 54, color)

	-- The city far below: towers past the edge, and glowing avenues at street level ------------------------------
	local far = {
		{ -52, 66, 11, 44, PINK },
		{ -20, 90, 12, 34, YELLOW },
		{ 3, 80, 13, 26, VIOLET },
		{ 26, 96, 12, 54, CYAN },
		{ 48, 66, 13, 46, PINK },
		{ 76, 88, 14, 70, CYAN },
		{ -74, 104, 14, 64, YELLOW },
		{ -8, 124, 18, 76, PINK },
		{ -34, 46, 9, 20, ORANGE },
	}
	for _, spec in far do
		local x, z, width, tint = spec[1] :: number, spec[2] :: number, spec[3] :: number, spec[5] :: string
		-- "height" is how far the tower rises above the avenues at y -58.
		local top = -58 + (spec[4] :: number)
		-- Nothing may cross floor height, so the tallest towers are split by a thin gap there.
		local low = math.min(top, -0.6)
		add(turns, c(x, (low - 58) / 2, z), c(width, low + 58, width), DARK, "SmoothPlastic")
		if top > 1.6 then
			add(turns, c(x, (top + 0.6) / 2, z), c(width, top - 0.6, width), DARK, "SmoothPlastic")
			antenna(turns, x, top, z, 7)
		end
		if math.abs(top) > 1 then
			neon(turns, c(x, top - 0.2, z), c(width + 0.3, 0.5, width + 0.3), tint)
		end
		neon(turns, c(x, (low - 58) / 2 + 4, z), c(width + 0.2, 0.9, width + 0.2), YELLOW)
	end
	for n, z in { 18, 50, 100 } do
		neon(turns, c(0, -58 + n * 0.1, z), c(z * 2, 0.4, 1.4), if n == 2 then PINK else ORANGE)
	end
	neon(turns, c(18, -57.6, 70), c(1, 0.4, 140), CYAN)
	neon(turns, c(-42, -57.5, 70), c(1, 0.4, 140), VIOLET)
end

add(0, c(0, -59.5, 0), c(300, 1, 300), "171A33", "SmoothPlastic")

local map: Build.Map = {
	Id = "Skyline",
	Name = "Neon City",
	Blurb = "Rooftops high above a glowing city",
	Bounds = { min = c(-64, -8, -64), max = c(64, 24, 64) },
	KillBelow = -14,
	Middle = c(0, 11, 0),
	Look = {
		ClockTime = 0,
		Brightness = 2,
		Ambient = "8F93C4",
		OutdoorAmbient = "8A8FC0",
		FogColor = "3B2A66",
		Haze = 1.5,
		Density = 0.22,
		Stars = 1500,
	},
	Boxes = boxes,
	Bases = bases,
	Generators = generators,
	Vents = vents,
	Decor = decor,
	Shopkeepers = shopkeepers,
}
return map
