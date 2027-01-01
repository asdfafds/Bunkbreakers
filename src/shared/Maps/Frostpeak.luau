--!strict
-- "Frostpeak": lodge terraces on cliffs around a wide frozen lake, a stepped ice peak in its middle and pine
-- hollows at the corners. The straight way over the lake is quick and open to bows; going by the hollows is
-- longer and sheltered. The peak is climbed one ledge at a time, so no vents are needed.
local Build = require("./Build")
local Config = require("../Config")

type Cell = Build.Cell
type Box = Build.Box
type Base = Build.Base
type GeneratorSpot = Build.GeneratorSpot
type Decor = Build.Decor

local c, rotate, rotateBox, part = Build.c, Build.rotate, Build.rotateBox, Build.part

local SNOW, ROCK, DEEP, NIGHT = "EAF2FB", "66748F", "47546E", "2F3A52"
local ICE, ICE_BLUE, ICE_DEEP, FROST = "B5DEF2", "8CC4E6", "5E9BCB", "DDF3FF"
local LOG, BARK, PLANK, DARK = "8A5A3B", "5C3A28", "A97449", "1F2937"
local PINE, PINE_DARK, WARM, GOLD = "2F6B52", "23513F", "FFB45E", "FACC15"
local SKIN, BLADE, RED = "D9A47A", "CBD5E1", "F87171"

local function box(a: Cell, b: Cell, color: string, materialName: string): Box
	return { min = a, max = b, color = color, material = materialName }
end

-- Ground -------------------------------------------------------------------

local boxes: { Box } = {
	-- The lake: a wide field with its corners cut off.
	box(c(-16, -2, -16), c(16, 0, 16), ICE, "Ice"),
	-- The peak, four ledges two cells high.
	box(c(-8, 1, -8), c(8, 2, 8), ICE_BLUE, "Glacier"),
	box(c(-6, 3, -6), c(6, 4, 6), ICE, "Glacier"),
	box(c(-4, 5, -4), c(4, 6, 4), ICE_BLUE, "Glacier"),
	box(c(-2, 7, -2), c(2, 8, 2), FROST, "Glacier"),
}

-- One side, the one that faces the first team.
local quarter: { Box } = {
	-- Lake shore
	box(c(-13, -2, 17), c(13, 0, 19), ICE, "Ice"),
	-- A step in front of each ledge of the peak, staggered so the way up winds.
	box(c(1, 1, 9), c(3, 1, 9), SNOW, "Snow"),
	box(c(-3, 3, 7), c(-1, 3, 7), SNOW, "Snow"),
	box(c(1, 5, 5), c(3, 5, 5), SNOW, "Snow"),
	box(c(-2, 7, 3), c(0, 7, 3), SNOW, "Snow"),
	-- The only cover out on the ice: a tall floe and a low drift.
	box(c(-10, 1, 13), c(-9, 2, 13), ICE_DEEP, "Glacier"),
	box(c(9, 1, 14), c(11, 1, 14), SNOW, "Snow"),

	-- Lodge terrace, the low walls at its lip and the lodge front behind it.
	box(c(-8, -2, 27), c(8, 0, 41), SNOW, "Snow"),
	box(c(-8, 1, 27), c(-5, 1, 27), SNOW, "Snow"),
	box(c(5, 1, 27), c(8, 1, 27), SNOW, "Snow"),
	box(c(-7, 1, 41), c(7, 4, 41), LOG, "WoodPlanks"),

	-- Pine hollow with rock walls on its two outer edges.
	box(c(20, -2, 20), c(27, 0, 27), SNOW, "Snow"),
	box(c(27, 1, 22), c(27, 2, 27), ROCK, "Rock"),
	box(c(22, 1, 27), c(26, 2, 27), ROCK, "Rock"),
	box(c(27, 3, 25), c(27, 3, 27), DEEP, "Rock"),
	box(c(25, 3, 27), c(26, 3, 27), DEEP, "Rock"),
	box(c(20, 1, 20), c(21, 1, 20), ROCK, "Rock"),
}

local bases: { Base } = {}
local generators: { GeneratorSpot } = { { resource = "red", cell = c(0, 9, 0) } }

for i, team in Config.Teams do
	local turns = i - 1
	for _, piece in quarter do
		table.insert(boxes, rotateBox(piece, turns))
	end
	table.insert(bases, {
		team = team.Id,
		spawn = rotate(c(0, 1, 36), turns),
		shop = rotate(c(5, 1, 37), turns),
		bed = { rotate(c(0, 1, 31), turns), rotate(c(0, 1, 32), turns) },
		generator = rotate(c(0, 1, 39), turns),
	})
	table.insert(generators, { resource = "diamond", cell = rotate(c(23, 1, 23), turns) })
end

-- Scenery ------------------------------------------------------------------
-- No collision, and past the edge of the ground it stays below the floor layer or well above it.

local decor: { Decor } = {}
local shopkeepers: { Decor } = {}

local function add(turns: number, at: Cell, size: Cell, color: string, materialName: string, look: Build.Extra?)
	part(decor, turns, at, size, color, materialName, look)
end

local function pine(turns: number, x: number, y: number, z: number, s: number)
	add(turns, c(x, y + 0.5 * s, z), c(0.35 * s, s, 0.35 * s), BARK, "Wood")
	add(turns, c(x, y + 1.2 * s, z), c(2 * s, 0.7 * s, 2 * s), PINE_DARK, "Grass", { yaw = 15 })
	add(turns, c(x, y + 2 * s, z), c(1.3 * s, 0.9 * s, 1.3 * s), PINE, "Grass", { yaw = 50 })
	add(turns, c(x, y + 2.65 * s, z), c(0.7 * s, 0.4 * s, 0.7 * s), SNOW, "Snow", { yaw = 45 })
end

-- A lantern on a post: warm light in a dark frame with a cap of snow.
local function lantern(turns: number, x: number, y: number, z: number)
	add(turns, c(x, y + 0.7, z), c(0.18, 1.4, 0.18), BARK, "Wood")
	add(turns, c(x, y + 1.62, z), c(0.34, 0.42, 0.34), WARM, "Neon")
	add(turns, c(x, y + 2.02, z), c(0.4, 0.12, 0.4), SNOW, "Snow")
end

-- A row of icicles hanging from y, along x or along z, of uneven length.
local function icicles(turns: number, x: number, y: number, z: number, alongX: boolean, count: number, gap: number)
	for n = 0, count - 1 do
		local d = (n - (count - 1) / 2) * gap
		local length = 0.35 + (n * 7 % 5) * 0.16
		local px, pz = if alongX then x + d else x, if alongX then z else z + d
		add(turns, c(px, y - length / 2, pz), c(0.14, length, 0.14), FROST, "Glass", { yaw = 45, transparency = 0.25 })
	end
end

-- Three shrinking slabs of rock under an island.
local function underside(turns: number, x: number, z: number, width: number, depth: number)
	add(turns, c(x, -3.3, z), c(width - 1.6, 1.6, depth - 1.6), ROCK, "Rock")
	add(turns, c(x + 0.5, -5.2, z - 0.4), c(width - 4, 2.2, depth - 4), DEEP, "Rock")
	add(turns, c(x - 0.4, -7.8, z + 0.3), c(width * 0.4, 3, depth * 0.4), NIGHT, "Rock", { yaw = 20 })
end

-- A frozen fall of water down a cliff face. "alongX" says which way the face runs.
local function waterfall(turns: number, x: number, z: number, alongX: boolean)
	for n = -1, 1 do
		local length = 8 - math.abs(n) * 1.7 + (n % 2) * 1.2
		local at = c(x + (if alongX then n * 0.55 else 0), -0.6 - length / 2, z + (if alongX then 0 else n * 0.55))
		local tint = if n % 2 == 0 then ICE else ICE_DEEP
		add(turns, at, c(0.5, length, 0.5), tint, "Ice", { yaw = 45, transparency = 0.15 })
	end
	add(turns, c(x, -0.75, z), c(if alongX then 3.4 else 0.7, 0.3, if alongX then 0.7 else 3.4), SNOW, "Snow")
end

-- The merchant, in a parka with a fur hood, facing the spawn (towards -x).
local function shopkeeper(turns: number, x: number, z: number, color: string)
	local function body(at: Cell, size: Cell, tint: string, materialName: string, ball: boolean?)
		part(shopkeepers, turns, at, size, tint, materialName, { ball = ball })
	end
	for _, side in { -1, 1 } do
		body(c(x, 0.95, z + side * 0.17), c(0.3, 0.9, 0.28), BARK, "Fabric")
		body(c(x, 1.8, z + side * 0.39), c(0.24, 0.75, 0.18), color, "Fabric")
		body(c(x, 1.38, z + side * 0.39), c(0.22, 0.14, 0.2), DARK, "Fabric")
		body(c(x - 0.27, 2.47, z + side * 0.1), c(0.04, 0.08, 0.08), DARK, "SmoothPlastic")
	end
	body(c(x, 1.8, z), c(0.5, 0.9, 0.62), color, "Fabric")
	body(c(x - 0.26, 1.8, z), c(0.04, 0.9, 0.08), SNOW, "Fabric")
	body(c(x, 1.42, z), c(0.56, 0.14, 0.68), SNOW, "Fabric")
	body(c(x + 0.08, 2.55, z), c(0.68, 0.68, 0.68), SNOW, "Fabric", true)
	body(c(x - 0.06, 2.44, z), c(0.5, 0.5, 0.5), SKIN, "SmoothPlastic", true)
	body(c(x + 0.08, 2.95, z), c(0.2, 0.2, 0.2), color, "Fabric", true)
end

-- A log kiosk with a snowy roof round the shop cell.
local function stall(turns: number, color: string)
	for _, x in { 4.15, 5.85 } do
		for _, z in { 36.15, 37.85 } do
			add(turns, c(x, 2.1, z), c(0.22, 3.2, 0.22), LOG, "Wood")
		end
	end
	add(turns, c(5, 3.8, 37), c(2.5, 0.2, 2.5), BARK, "WoodPlanks")
	add(turns, c(5, 4.02, 37), c(2.7, 0.28, 2.7), SNOW, "Snow")
	add(turns, c(5, 4.3, 37), c(1.6, 0.3, 2.3), SNOW, "Snow")
	add(turns, c(3.72, 3.5, 37), c(0.08, 0.45, 2.4), color, "Fabric")
	icicles(turns, 3.66, 3.9, 37, false, 3, 0.8)
	add(turns, c(4.2, 0.95, 37), c(0.35, 0.9, 1.5), LOG, "Wood")
	add(turns, c(4.2, 1.45, 37), c(0.55, 0.12, 1.75), PLANK, "WoodPlanks")
	add(turns, c(4.01, 0.95, 37), c(0.04, 0.35, 1.5), color, "SmoothPlastic")
	-- A mug of something hot, a potion, a sword and a bundle
	add(turns, c(4.2, 1.66, 36.35), c(0.22, 0.3, 0.22), RED, "SmoothPlastic")
	add(turns, c(4.2, 1.7, 36.7), c(0.2, 0.36, 0.2), "A855F7", "Glass", { transparency = 0.2 })
	add(turns, c(4.2, 1.56, 37), c(0.08, 0.08, 0.2), BARK, "Wood")
	add(turns, c(4.2, 1.56, 37.13), c(0.34, 0.09, 0.07), GOLD, "Metal")
	add(turns, c(4.2, 1.56, 37.45), c(0.13, 0.05, 0.6), BLADE, "Metal")
	add(turns, c(4.2, 1.62, 37.78), c(0.24, 0.22, 0.24), color, "Fabric", { yaw = 20 })
	add(turns, c(3.8, 2.95, 37), c(0.08, 0.5, 0.8), PLANK, "WoodPlanks")
	add(turns, c(3.73, 2.95, 37), c(0.3, 0.3, 0.3), GOLD, "Neon", { ball = true })
	-- Firewood and a barrel
	for n = 0, 2 do
		add(turns, c(6.5, 0.65 + n * 0.28, 36.6), c(0.9, 0.26, 0.28), if n == 1 then BARK else LOG, "Wood")
	end
	add(turns, c(6.5, 1.5, 36.6), c(0.95, 0.12, 0.4), SNOW, "Snow")
	add(turns, c(6.4, 1.05, 37.8), c(0.7, 1.1, 0.7), LOG, "Wood", { yaw = 45 })
	add(turns, c(6.4, 1.66, 37.8), c(0.6, 0.12, 0.6), SNOW, "Snow", { yaw = 45 })
end

-- The front of the lodge: door, lit windows, timber frame and a snowy gable above it.
local function lodge(turns: number, color: string)
	local face = 40.46
	add(turns, c(0, 1.75, face), c(1.6, 2.5, 0.08), BARK, "WoodPlanks")
	add(turns, c(0.5, 1.7, face - 0.07), c(0.14, 0.14, 0.08), GOLD, "Metal")
	for _, x in { -1, 1 } do
		add(turns, c(x, 1.75, face - 0.05), c(0.25, 2.5, 0.18), DARK, "Wood")
	end
	add(turns, c(0, 3.15, face - 0.05), c(2.25, 0.3, 0.18), DARK, "Wood")
	add(turns, c(0, 3.65, face - 0.05), c(0.7, 0.5, 0.1), color, "Neon")
	for _, x in { -5, -2.8, 2.8, 5 } do
		add(turns, c(x, 2.3, face), c(1.1, 1.1, 0.08), WARM, "Neon")
		add(turns, c(x, 2.3, face - 0.06), c(1.1, 0.1, 0.04), BARK, "Wood")
		add(turns, c(x, 1.66, face - 0.12), c(1.4, 0.16, 0.34), PLANK, "Wood")
		add(turns, c(x, 1.8, face - 0.12), c(1.3, 0.14, 0.3), SNOW, "Snow")
	end
	for _, x in { -7.2, -3.9, 3.9, 7.2 } do
		add(turns, c(x, 2.5, face - 0.08), c(0.3, 4, 0.24), DARK, "Wood")
	end
	add(turns, c(0, 4.4, face - 0.1), c(15.2, 0.35, 0.3), DARK, "Wood")
	-- Eaves, then a stepped gable
	add(turns, c(0, 4.75, 40.6), c(16, 0.35, 2), BARK, "WoodPlanks")
	add(turns, c(0, 5.1, 40.6), c(16.2, 0.4, 2.1), SNOW, "Snow")
	icicles(turns, 0, 4.57, 39.66, true, 10, 1.55)
	for n, width in { 11, 7.5, 4 } do
		local y = 5.3 + (n - 1) * 0.9
		add(turns, c(0, y + 0.3, 40.9), c(width, 0.6, 0.8), LOG, "WoodPlanks")
		add(turns, c(0, y + 0.75, 40.8), c(width + 0.6, 0.3, 1.4), SNOW, "Snow")
	end
	add(turns, c(0, 6.6, 40.42), c(0.9, 0.9, 0.08), WARM, "Neon", { yaw = 0 })
	-- Chimney and a flag in the team colour
	add(turns, c(5, 6.3, 41), c(1, 2.4, 1), ROCK, "Cobblestone")
	add(turns, c(5, 7.6, 41), c(1.25, 0.25, 1.25), SNOW, "Snow")
	add(turns, c(-6.5, 7, 41), c(0.2, 3.8, 0.2), LOG, "Wood")
	add(turns, c(-5.55, 8.3, 41), c(1.7, 1.1, 0.1), color, "Fabric")
	for _, x in { -6, 6 } do
		add(turns, c(x, 3, face - 0.14), c(0.85, 1.9, 0.08), color, "Fabric")
		add(turns, c(x, 4.02, face - 0.16), c(1.05, 0.14, 0.14), GOLD, "Metal")
	end
end

for i, team in Config.Teams do
	local turns = i - 1
	local color = team.Color

	-- Terrace: a cliff of banded rock, with team paint round the top.
	for _, x in { -8.3, 8.3 } do
		add(turns, c(x, -1.6, 34), c(0.4, 1.9, 15.2), ROCK, "Rock")
		add(turns, c(x * 0.985, -4, 34.5), c(1.2, 3, 12), DEEP, "Rock")
		add(turns, c(x, -0.7, 34), c(0.6, 0.3, 15.4), SNOW, "Snow")
		icicles(turns, x * 1.035, -0.85, 29.5, false, 3, 0.9)
		add(turns, c(x * 0.95, 0.52, 34), c(0.5, 0.04, 14), color, "SmoothPlastic")
	end
	for _, z in { 26.7, 41.3 } do
		add(turns, c(0, -1.6, z), c(17, 1.9, 0.4), ROCK, "Rock")
		add(turns, c(0, -0.7, z), c(17.4, 0.3, 0.6), SNOW, "Snow")
	end
	icicles(turns, -4.5, -0.85, 26.42, true, 4, 1.1)
	icicles(turns, 4.5, -0.85, 26.42, true, 4, 1.1)
	underside(turns, 0, 34, 17, 15)
	add(turns, c(-3, -10.5, 36), c(4, 4, 4), NIGHT, "Rock", { yaw = 35 })
	waterfall(turns, -8.75, 37, false)
	add(turns, c(0, 0.52, 27), c(9, 0.04, 0.6), color, "SmoothPlastic")
	-- Flagstones from the door towards the lake
	for n, z in { 29, 34, 38 } do
		add(
			turns,
			c(if n % 2 == 0 then 0.2 else -0.2, 0.52, z),
			c(1.1, 0.04, 0.9),
			BLADE,
			"Cobblestone",
			{ yaw = n * 9 }
		)
	end

	lodge(turns, color)
	stall(turns, color)
	shopkeeper(turns, 5, 37, color)
	for _, x in { -4.4, 4.4 } do
		lantern(turns, x, 0.5, 28)
		add(turns, c(x, 2.55, 28), c(0.22, 0.16, 0.22), color, "Neon")
	end
	lantern(turns, -2.4, 0.5, 39.8)
	lantern(turns, 2.4, 0.5, 39.8)
	pine(turns, -7, 0.5, 36.5, 1.15)
	pine(turns, 7.4, 0.5, 39.8, 1)
	for _, at in { c(-7.3, 0.75, 30), c(7.4, 0.7, 31.5), c(-5.5, 0.65, 40) } do
		add(turns, at, c(1.2, 0.5, 1.6), SNOW, "Snow", { yaw = 25 })
	end

	-- Pine hollow
	underside(turns, 23.5, 23.5, 8, 8)
	for _, z in { 19.7, 27.3 } do
		add(turns, c(23.5, -1.6, z), c(8, 1.9, 0.4), ROCK, "Rock")
		add(turns, c(z, -1.6, 23.5), c(0.4, 1.9, 8), ROCK, "Rock")
	end
	icicles(turns, 23.5, -0.8, 19.42, true, 4, 1.4)
	icicles(turns, 19.42, -0.8, 23.5, false, 4, 1.4)
	waterfall(turns, 27.75, 22, false)
	pine(turns, 27, 2.5, 22.6, 0.9)
	pine(turns, 27, 3.5, 26.6, 1.5)
	pine(turns, 26.2, 0.5, 25.8, 1.2)
	pine(turns, 26.2, 0.5, 20.6, 0.9)
	lantern(turns, 25.2, 0.5, 25.2)
	-- Snow lying on the hollow walls
	add(turns, c(27, 2.58, 23), c(1.1, 0.16, 2.6), SNOW, "Snow")
	add(turns, c(23, 2.58, 27), c(2.6, 0.16, 1.1), SNOW, "Snow")
	for _, at in { c(21.4, 0.62, 25), c(25, 0.62, 21.4) } do
		add(turns, at, c(1, 0.3, 1), ICE_BLUE, "Glacier", { yaw = 30 })
	end

	-- Lake: rock and ice below, a rim of snow, cracks, and a way marked towards the peak.
	for n, x in { -9, 0, 9 } do
		local length = 1.4 + (n * 3 % 4) * 0.5
		add(turns, c(x, -0.7, 19.75), c(8.4, 0.3, 0.6), SNOW, "Snow")
		add(turns, c(x, -1.5, 19.6), c(8.6, 1.6, 0.3), ICE_DEEP, "Glacier")
		add(turns, c(x + 1, -2.3 - length / 2, 19.3), c(0.7, length, 0.7), ICE, "Ice", { yaw = 45 })
	end
	icicles(turns, 0, -0.85, 20.1, true, 9, 2.7)
	add(turns, c(14.8, -1.5, 16.6), c(3.6, 1.9, 0.3), ICE_DEEP, "Glacier")
	add(turns, c(16.6, -1.5, 14.8), c(0.3, 1.9, 3.6), ICE_DEEP, "Glacier")
	add(turns, c(0, -3.3, 11), c(27, 1.6, 14), ROCK, "Rock")
	add(turns, c(-1, -5.4, 8), c(20, 2.6, 9), DEEP, "Rock")
	add(turns, c(3, -9, 5), c(8, 4.6, 7), NIGHT, "Rock", { yaw = 25 })
	for _, crack in
		{
			{ -6, 14.5, 4, 30 },
			{ 6, 12, 3.5, -20 },
			{ 12, 9.5, 3, 65 },
			{ -13, 11, 2.6, -60 },
		}
	do
		add(turns, c(crack[1], 0.51, crack[2]), c(crack[3], 0.02, 0.08), FROST, "SmoothPlastic", { yaw = crack[4] })
	end
	for n, at in { c(-14.5, 0.52, 14), c(5, 0.52, 18.5), c(14.6, 0.52, 3), c(-7, 0.52, 10.5) } do
		add(turns, at, c(2.4 - n * 0.2, 0.04, 1.6), SNOW, "Snow", { yaw = n * 37 })
	end
	add(turns, c(0, 0.52, 18.6), c(3, 0.04, 0.6), color, "SmoothPlastic")
	for _, x in { -2.2, 2.2 } do
		lantern(turns, x, 0.5, 18.8)
		add(turns, c(x, 0.52, 14), c(0.3, 0.04, 0.9), color, "SmoothPlastic")
	end

	-- Dressing on the floe and drift
	add(turns, c(-9.5, 2.62, 13), c(2.1, 0.24, 1.1), SNOW, "Snow")
	add(turns, c(-9, 3.1, 13), c(0.5, 0.9, 0.5), FROST, "Glass", { yaw = 45, transparency = 0.25 })
	add(turns, c(10, 1.58, 14), c(2.4, 0.16, 0.8), SNOW, "Snow", { yaw = 4 })

	-- Peak: snow on each ledge, icicles off its lip, frozen falls down the faces and a marker by each step.
	for n, half in { 8, 6, 4, 2 } do
		local top = n * 2 + 0.52
		add(turns, c(-0.5, top, half - 0.2), c(half * 2 - 1, 0.04, 0.9), SNOW, "Snow")
		icicles(turns, -half / 2 - 1, top - 0.1, half + 0.62, true, math.max(2, half // 2), 0.6)
		local side = if n % 2 == 1 then -1 else 1
		for j = 0, 0 do
			local x = side * (half * 0.55 + j * 0.55)
			add(
				turns,
				c(x, top - 1.1 - j * 0.15, half + 0.56),
				c(0.45, 1.9 - j * 0.3, 0.12),
				FROST,
				"Ice",
				{ transparency = 0.2 }
			)
		end
	end
	for n, at in { c(3.7, 0.52, 9.4), c(-3.7, 2.52, 7.4), c(3.7, 4.52, 5.4), c(-2.6, 6.52, 3.4) } do
		add(turns, c(at.x, at.y + 0.25, at.z), c(0.2, 0.5, 0.2), WARM, "Neon", { yaw = n * 45 })
		add(turns, c(at.x, at.y + 0.56, at.z), c(0.3, 0.12, 0.3), DARK, "Metal")
	end
	-- Crown: a tall crystal at each corner of the summit and smaller shards on the ledges below.
	add(turns, c(2.15, 10.5, 2.15), c(0.7, 4, 0.7), ICE, "Glass", { yaw = 45, transparency = 0.15 })
	add(turns, c(2.15, 13, 2.15), c(0.45, 1.2, 0.45), FROST, "Neon", { yaw = 45 })
	add(turns, c(2.15, 14, 2.15), c(0.22, 0.8, 0.22), RED, "Neon", { yaw = 45 })
	add(turns, c(1.7, 9.4, 2.4), c(0.4, 1.8, 0.4), ICE_BLUE, "Glass", { yaw = 20, transparency = 0.2 })
	for _, spot in { c(3.5, 6.5, 3.5), c(7.5, 2.5, 7.5) } do
		add(turns, c(spot.x, spot.y + 1.2, spot.z), c(0.55, 2.4, 0.55), ICE, "Glass", { yaw = 45, transparency = 0.2 })
		add(turns, c(spot.x - 0.5, spot.y + 0.6, spot.z), c(0.35, 1.2, 0.35), FROST, "Ice", { yaw = 20 })
		add(turns, c(spot.x, spot.y + 2.55, spot.z), c(0.25, 0.35, 0.25), FROST, "Neon", { yaw = 45 })
	end
	-- A halo of light over the summit
	add(turns, c(0, 15.5, 3.2), c(6.55, 0.15, 0.15), FROST, "Neon")

	-- Far mountains. Nothing crosses the floor layer out here, so each is split by a band of mist.
	for _, peak in { { -20, 94, 30, 18 }, { 58, 86, 26, 13 } } do
		local x, z, width, height = peak[1], peak[2], peak[3], peak[4]
		add(turns, c(x, -13, z), c(width * 1.15, 25, width * 0.7), DEEP, "Rock", { yaw = x % 30 })
		add(
			turns,
			c(x, 0.6 + height * 0.2, z),
			c(width * 0.85, height * 0.4, width * 0.55),
			ROCK,
			"Rock",
			{ yaw = x % 40 }
		)
		add(
			turns,
			c(x + 1, height * 0.55, z),
			c(width * 0.55, height * 0.35, width * 0.4),
			SNOW,
			"Snow",
			{ yaw = x % 50 }
		)
		add(
			turns,
			c(x + 1.5, height * 0.84, z),
			c(width * 0.28, height * 0.25, width * 0.22),
			SNOW,
			"Snow",
			{ yaw = 45 }
		)
	end
	for _, at in { c(-30, -18, 40), c(36, -20, 46) } do
		add(turns, at, c(9, 9, 9), ROCK, "Rock", { yaw = at.x % 45 })
		pine(turns, at.x, at.y + 4.5, at.z, 2.4)
	end

	-- Northern lights: thin ribbons far off and high up, rippling along.
	for n = 0, 6 do
		local x = -42 + n * 14
		local wave = math.sin(n * 0.9 + 0.4)
		local y, z = 34 + wave * 3, 100 + math.cos(n * 0.7) * 6
		local yaw = math.cos(n * 0.7 + 1.2) * 20
		add(turns, c(x, y, z), c(14.6, 0.35, 0.2), "5EF2B0", "Neon", { yaw = yaw, transparency = 0.25 })
		add(turns, c(x, y + 2.4, z + 1), c(14.6, 4, 0.1), "4ADE9C", "Neon", { yaw = yaw, transparency = 0.85 })
		if n % 2 == 1 then
			add(turns, c(x + 2, y + 8, z + 5), c(14, 0.25, 0.2), "A78BFA", "Neon", { yaw = -yaw, transparency = 0.35 })
		end
	end
end

local map: Build.Map = {
	Id = "Frostpeak",
	Name = "Frostpeak",
	Blurb = "Cross the frozen lake, climb the ice",
	Bounds = { min = c(-44, -6, -44), max = c(44, 22, 44) },
	KillBelow = -14,
	Middle = c(0, 13, 0),
	Look = {
		ClockTime = 16.6,
		Brightness = 2.2,
		Ambient = "6C7896",
		OutdoorAmbient = "8E9CBC",
		FogColor = "B9CBE6",
		Haze = 1.4,
		Density = 0.26,
		Stars = 1200,
	},
	Boxes = boxes,
	Bases = bases,
	Generators = generators,
	Vents = {},
	Decor = decor,
	Shopkeepers = shopkeepers,
}
return map
