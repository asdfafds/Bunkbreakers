--!strict
-- "Sunken Lagoon": four beach islands around four wrecked half ships and the rock spire that sank them.
-- Short bridges go from each dock to a wreck; sandbar stones are the longer way round that needs no blocks.
-- One quarter is described here and rotated into place, so every team gets an identical base.
local Build = require("./Build")
local Config = require("../Config")

type Cell = Build.Cell
type Box = Build.Box
type Base = Build.Base
type GeneratorSpot = Build.GeneratorSpot
type Decor = Build.Decor

local c, rotate, rotateBox, part = Build.c, Build.rotate, Build.rotateBox, Build.part

local SAND, WET_SAND, ROCK, ROCK_DARK, ROCK_LIGHT = "E8D29A", "BE9F68", "6E7B82", "46525C", "93A1A6"
local HULL, HULL_DARK, DECK, BARK, WOOD = "6B4226", "43291A", "B47F48", "8A6238", "A9743F"
local LEAF, LEAF_LIGHT, GRASS = "23864A", "4FBF55", "79B356"
local SAIL, ROPE, IRON, GOLD, LAMP = "EDE3C8", "C8A96E", "2B333D", "FACC15", "FFD57A"
local SKIN, TRIM, BLADE = "C98E63", "F1F5F9", "CBD5E1"
local SEA, SHALLOW, ABYSS, FOAM = "17A3C4", "5FE0D3", "07385C", "E8FBFF"
local CORAL = { "FF7A85", "FF9F43", "C77DFF" }

local SURFACE = -5.5 -- top of the sea, in cells; players die a little under it (KillBelow)
local SEA_TILE = 2048 / Config.CellSize -- the longest side a part can have
local SEA_RINGS = 2 -- tiles out from the middle one

local boxes: { Box } = {}
local bases: { Base } = {}
local generators: { GeneratorSpot } = { { resource = "red", cell = c(0, 5, 0) } }
local decor: { Decor } = {}
local shopkeepers: { Decor } = {} -- the only scenery allowed inside a shop cell

local function solid(x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, color: string, mat: string)
	table.insert(boxes, { min = c(x0, y0, z0), max = c(x1, y1, z1), color = color, material = mat })
end

-- Ground of one quarter, on the Red side (+z) ----------------------------

local quarter: { Box } = {}
local function ground(
	x0: number,
	x1: number,
	y0: number,
	y1: number,
	z0: number,
	z1: number,
	color: string,
	mat: string
)
	table.insert(quarter, { min = c(x0, y0, z0), max = c(x1, y1, z1), color = color, material = mat })
end

-- Base beach and its dock
ground(-9, 9, -2, 0, 34, 44, SAND, "Sand")
ground(-7, 7, -2, 0, 32, 33, SAND, "Sand")
ground(-7, 7, -2, 0, 45, 46, SAND, "Sand")
ground(-1, 1, 0, 0, 28, 31, DECK, "WoodPlanks")
ground(-9, -8, 1, 1, 34, 35, ROCK, "Slate") -- cover looking at the neighbours
ground(8, 9, 1, 1, 34, 34, ROCK, "Slate")

-- Sandbar stones: base to cove, then cove to the raised stern of the wreck
ground(12, 13, -2, 0, 32, 33, SAND, "Sand")
ground(16, 18, -2, 0, 30, 31, SAND, "Sand")
ground(16, 17, -2, 0, 18, 19, SAND, "Sand")
ground(12, 13, -2, 1, 17, 18, ROCK, "Slate")

-- Diamond cove, walled on its outer corner
ground(20, 28, -2, 0, 21, 27, SAND, "Sand")
ground(21, 27, -2, 0, 20, 20, SAND, "Sand")
ground(21, 27, -2, 0, 28, 28, SAND, "Sand")
ground(28, 28, 1, 2, 23, 26, ROCK, "Slate")
ground(23, 26, 1, 2, 28, 28, ROCK, "Slate")
ground(27, 27, 1, 3, 27, 27, ROCK_DARK, "Slate")

-- Wrecked half ship: broken bow end low, stern high
ground(-5, 10, -2, -2, 10, 14, HULL_DARK, "Wood")
ground(-5, -1, -1, -1, 9, 15, HULL, "WoodPlanks")
ground(-6, -6, -1, -1, 10, 14, HULL, "WoodPlanks")
ground(-5, -1, 0, 0, 9, 15, DECK, "WoodPlanks")
ground(-6, -6, 0, 0, 10, 14, DECK, "WoodPlanks")
ground(0, 5, -1, 0, 9, 15, HULL, "WoodPlanks")
ground(0, 5, 1, 1, 9, 15, DECK, "WoodPlanks")
ground(6, 10, -1, 1, 9, 15, HULL, "WoodPlanks")
ground(11, 11, -1, 1, 10, 14, HULL, "WoodPlanks")
ground(6, 10, 2, 2, 9, 15, DECK, "WoodPlanks")
ground(11, 11, 2, 2, 10, 14, DECK, "WoodPlanks")
ground(10, 11, 3, 3, 10, 12, HULL, "WoodPlanks") -- quarterdeck lookout
ground(-4, -3, 1, 1, 15, 15, HULL_DARK, "Wood") -- bulwarks, with a gap to board through
ground(3, 5, 2, 2, 15, 15, HULL_DARK, "Wood")
ground(6, 9, 3, 3, 15, 15, HULL_DARK, "Wood")
ground(3, 3, 2, 8, 12, 12, BARK, "Wood") -- mast
ground(-3, -3, 1, 1, 11, 12, WOOD, "WoodPlanks") -- cargo to hide behind
ground(1, 2, 1, 1, 6, 8, WOOD, "WoodPlanks") -- plank towards the spire

-- Spire: steps up one side and a rock tooth on one corner
ground(1, 2, 2, 2, 3, 3, ROCK_LIGHT, "Slate")
ground(-1, 0, 2, 3, 3, 3, ROCK_LIGHT, "Slate")
ground(2, 2, 5, 6, 2, 2, ROCK_DARK, "Slate")
ground(4, 4, 2, 2, 4, 4, ROCK_DARK, "Slate")

solid(-4, 4, -2, 1, -4, 4, ROCK, "Slate")
solid(-2, 2, 2, 4, -2, 2, ROCK, "Slate")

for i, team in Config.Teams do
	local turns = i - 1
	for _, box in quarter do
		table.insert(boxes, rotateBox(box, turns))
	end
	table.insert(bases, {
		team = team.Id,
		spawn = rotate(c(0, 1, 41), turns),
		shop = rotate(c(5, 1, 42), turns),
		bed = { rotate(c(0, 1, 36), turns), rotate(c(0, 1, 37), turns) },
		generator = rotate(c(0, 1, 45), turns),
	})
	table.insert(generators, { resource = "diamond", cell = rotate(c(24, 1, 24), turns) })
end

-- Scenery ------------------------------------------------------------------
-- Scenery has no collision and is invisible to raycasts (see World). Whatever reaches past solid ground stays
-- either under the floor layer or above it, so it never looks like somewhere to stand.

local function add(turns: number, at: Cell, size: Cell, color: string, materialName: string, look: Build.Extra?)
	part(decor, turns, at, size, color, materialName, look)
end

-- Rock under a sand or rock top, going down into the sea, with foam where it meets the water.
local function footing(turns: number, x: number, z: number, width: number, depth: number, lift: number)
	add(turns, c(x, -4.4, z), c(width - 0.4, 3.8, depth - 0.4), ROCK, "Slate")
	local foam = c(width + 1.4, 0.05, depth + 1.4)
	add(turns, c(x, SURFACE + 0.07 + lift, z), foam, FOAM, "SmoothPlastic", { transparency = 0.55 })
end

-- The wider footing of an island: a sandy lip, a second rock and shallow water around it.
local function shore(turns: number, x: number, z: number, width: number, depth: number, lift: number)
	footing(turns, x, z, width, depth, lift)
	add(turns, c(x, -2.9, z), c(width - 0.2, 0.8, depth - 0.2), WET_SAND, "Sand")
	add(turns, c(x - 0.2, -5.9, z + 0.3), c(width * 0.9, 1.6, depth * 0.9), ROCK_DARK, "Slate", { yaw = 8 })
	local wide = c(width + 5, 0.04, depth + 5)
	add(turns, c(x, SURFACE + 0.02 + lift, z), wide, SHALLOW, "SmoothPlastic", { transparency = 0.6 })
end

local function rock(turns: number, x: number, y: number, z: number, scale: number, color: string, yaw: number)
	add(turns, c(x, y, z), c(scale, 0.6 * scale, scale * 0.8), color, "Slate", { yaw = yaw })
end

-- A leaning trunk in three pieces and five fronds. "y" is the ground it grows from.
local function palm(turns: number, x: number, y: number, z: number, height: number, leanX: number, leanZ: number)
	local step = height / 3
	for i = 0, 2 do
		local f = (i / 2) ^ 2
		local width = 0.55 - i * 0.09
		local at = c(x + leanX * f, y + step * (i + 0.5), z + leanZ * f)
		add(turns, at, c(width, step + 0.1, width), if i % 2 == 0 then BARK else WOOD, "Wood", { yaw = i * 25 })
	end
	local tx, ty, tz = x + leanX, y + height, z + leanZ
	for i = 0, 4 do
		local yaw = i * 72 + 18
		local r = math.rad(yaw)
		local at = c(tx + math.cos(r) * 1.3, ty + (i % 2) * 0.22, tz - math.sin(r) * 1.3)
		add(turns, at, c(2.8, 0.14, 0.85), if i % 2 == 0 then LEAF else LEAF_LIGHT, "Grass", { yaw = yaw })
	end
	add(turns, c(tx, ty - 0.25, tz), c(0.7, 0.7, 0.7), HULL, "SmoothPlastic", { ball = true })
end

local function lantern(turns: number, x: number, y: number, z: number, color: string)
	add(turns, c(x, y + 0.65, z), c(0.16, 1.3, 0.16), HULL_DARK, "Wood")
	add(turns, c(x, y + 1.5, z), c(0.36, 0.42, 0.36), color, "Neon")
end

local function crate(turns: number, x: number, y: number, z: number, size: number, yaw: number)
	add(turns, c(x, y, z), c(size, size, size), WOOD, "WoodPlanks", { yaw = yaw })
	add(turns, c(x, y, z), c(size + 0.04, size * 0.18, size + 0.04), HULL, "Wood", { yaw = yaw })
end

local function barrel(turns: number, x: number, y: number, z: number)
	add(turns, c(x, y + 0.55, z), c(0.7, 1.1, 0.7), WOOD, "Wood", { yaw = 45 })
	add(turns, c(x, y + 0.75, z), c(0.8, 0.12, 0.8), IRON, "Metal", { yaw = 45 })
end

-- An open treasure chest with coins and a gem.
local function chest(turns: number, x: number, y: number, z: number, yaw: number)
	add(turns, c(x, y + 0.35, z), c(1.2, 0.7, 0.8), HULL, "WoodPlanks", { yaw = yaw })
	add(turns, c(x, y + 0.76, z), c(1.05, 0.14, 0.66), GOLD, "Foil", { yaw = yaw })
	add(turns, c(x, y + 1.15, z + 0.5), c(1.2, 0.75, 0.16), HULL, "WoodPlanks", { yaw = yaw })
	add(turns, c(x - 0.25, y + 0.9, z), c(0.25, 0.25, 0.25), "34D399", "Neon", { ball = true })
end

local function coral(turns: number, x: number, z: number, color: string, scale: number)
	local y = SURFACE + 0.2
	add(turns, c(x, y + 0.5 * scale, z), c(0.35 * scale, 1.4 * scale, 0.35 * scale), color, "SmoothPlastic")
	add(turns, c(x, y + 0.45 * scale, z), c(1.2 * scale, 0.22 * scale, 0.22 * scale), color, "SmoothPlastic")
	add(turns, c(x + 0.55 * scale, y + 0.8 * scale, z), c(0.22 * scale, 0.7 * scale, 0.22 * scale), color, "Neon")
end

-- A trader with a bandana and an eye patch in the shop cell (5, 42), facing the spawn (towards -x).
local function shopkeeper(turns: number, color: string)
	local function body(at: Cell, size: Cell, tint: string, materialName: string, ball: boolean?)
		part(shopkeepers, turns, at, size, tint, materialName, { ball = ball })
	end
	local x, z = 5, 42
	for _, side in { -1, 1 } do
		body(c(x, 0.72, z + side * 0.17), c(0.3, 0.44, 0.28), IRON, "Fabric")
		body(c(x, 1.15, z + side * 0.17), c(0.28, 0.45, 0.26), HULL, "Fabric")
		body(c(x, 1.8, z + side * 0.4), c(0.22, 0.7, 0.16), SKIN, "SmoothPlastic")
	end
	body(c(x, 1.8, z), c(0.45, 0.85, 0.65), TRIM, "Fabric")
	body(c(x - 0.25, 1.8, z - 0.22), c(0.05, 0.85, 0.2), color, "Fabric")
	body(c(x - 0.25, 1.8, z + 0.22), c(0.05, 0.85, 0.2), color, "Fabric")
	body(c(x - 0.25, 1.42, z), c(0.07, 0.14, 0.66), GOLD, "Metal")
	body(c(x, 2.48, z), c(0.55, 0.55, 0.55), SKIN, "SmoothPlastic", true)
	body(c(x - 0.27, 2.53, z - 0.11), c(0.05, 0.12, 0.14), IRON, "SmoothPlastic")
	body(c(x - 0.27, 2.53, z + 0.11), c(0.04, 0.08, 0.08), IRON, "SmoothPlastic")
	body(c(x, 2.76, z), c(0.58, 0.18, 0.6), color, "Fabric")
	body(c(x + 0.36, 2.66, z + 0.12), c(0.22, 0.14, 0.14), color, "Fabric")
end

-- Driftwood stall with a thatched roof, counter and goods around the shop cell.
local function stall(turns: number, color: string)
	for _, x in { 4.15, 5.85 } do
		for _, z in { 41.15, 42.85 } do
			add(turns, c(x, 2.1, z), c(0.2, 3.2, 0.2), BARK, "Wood")
		end
	end
	add(turns, c(5, 3.85, 42), c(2.6, 0.25, 2.6), ROPE, "Grass")
	add(turns, c(5, 4.1, 42), c(1.8, 0.25, 2.0), ROPE, "Grass")
	add(turns, c(5, 4.33, 42), c(0.9, 0.22, 1.3), BARK, "Wood")
	for n = 0, 2 do
		add(turns, c(3.75, 3.6, 41.1 + n * 0.6), c(0.08, 0.4, 0.6), if n % 2 == 0 then color else TRIM, "Fabric")
	end
	add(turns, c(4.2, 0.95, 42), c(0.35, 0.9, 1.5), WOOD, "WoodPlanks")
	add(turns, c(4.2, 1.45, 42), c(0.55, 0.12, 1.75), HULL, "Wood")
	add(turns, c(4.2, 1.66, 41.3), c(0.3, 0.3, 0.3), "DC2626", "SmoothPlastic", { ball = true })
	add(turns, c(4.2, 1.7, 41.62), c(0.2, 0.36, 0.2), "A855F7", "Glass", { transparency = 0.2 })
	add(turns, c(4.2, 1.56, 42), c(0.34, 0.09, 0.07), GOLD, "Metal")
	add(turns, c(4.2, 1.56, 42.33), c(0.13, 0.05, 0.6), BLADE, "Metal")
	add(turns, c(3.8, 2.85, 42), c(0.08, 0.55, 0.9), WOOD, "WoodPlanks")
	add(turns, c(3.74, 2.85, 42), c(0.32, 0.32, 0.32), GOLD, "Neon", { ball = true })
	crate(turns, 6.5, 0.95, 42.2, 0.9, 15)
	crate(turns, 6.45, 1.68, 42.15, 0.55, 40)
	barrel(turns, 5.2, 0.5, 43.6)
end

local function baseIsland(turns: number, color: string)
	shore(turns, 0, 39, 17, 14, 0)
	-- Grove floor and a team-coloured border along the back and the front.
	add(turns, c(-6.5, 0.52, 42.5), c(4, 0.04, 5), GRASS, "Grass")
	add(turns, c(7, 0.53, 39), c(3, 0.04, 4), GRASS, "Grass")
	add(turns, c(0, 0.54, 46.25), c(14.6, 0.04, 0.45), color, "SmoothPlastic")
	for _, x in { -4.6, 4.6 } do
		add(turns, c(x, 0.54, 32.1), c(5, 0.04, 0.45), color, "SmoothPlastic")
	end
	palm(turns, -7.6, 0.5, 43.4, 6, -1.2, 1)
	palm(turns, 7.6, 0.5, 44.2, 5.6, 1.3, 0.8)
	palm(turns, -8.2, 0.5, 38.6, 5, -1.6, -0.3)
	palm(turns, 8.4, 0.5, 37, 4.6, 1.5, -0.6)
	for _, spot in { c(-7, 0.8, 41), c(8.4, 0.8, 41) } do
		add(turns, spot, c(1.1, 0.8, 1.1), LEAF, "Grass", { ball = true })
	end

	-- Team flag behind the generator, on a tall mast with a yard and two pennants.
	add(turns, c(-2.6, 4.5, 46.1), c(0.3, 8, 0.3), BARK, "Wood")
	add(turns, c(2.6, 4.5, 46.1), c(0.3, 8, 0.3), BARK, "Wood")
	add(turns, c(0, 7.8, 46.1), c(5.6, 0.22, 0.22), BARK, "Wood")
	add(turns, c(0, 6.2, 46.1), c(4.6, 3, 0.1), color, "Fabric")
	add(turns, c(0, 6.2, 46.02), c(1.2, 1.2, 0.06), TRIM, "Fabric")
	add(turns, c(0, 6.2, 45.97), c(0.55, 0.55, 0.05), color, "Fabric")
	for _, x in { -2.6, 2.6 } do
		add(turns, c(x, 8.9, 46.1), c(0.5, 0.5, 0.5), color, "Neon", { ball = true })
	end

	-- Dock: posts, rope rails and lanterns in the team's colour.
	for _, x in { -1.25, 1.25 } do
		for _, z in { 28.1, 31 } do
			add(turns, c(x, -3, z), c(0.35, 5, 0.35), HULL_DARK, "Wood")
		end
		for _, z in { 28.1, 31.3 } do
			add(turns, c(x, 0.95, z), c(0.22, 0.9, 0.22), BARK, "Wood")
		end
		add(turns, c(x, 1.2, 29.7), c(0.08, 0.08, 3.2), ROPE, "Fabric")
	end
	lantern(turns, -1.3, 0.5, 28.15, color)
	lantern(turns, 1.3, 0.5, 28.15, color)
	for _, z in { 30.02 } do
		add(turns, c(0, 0.52, z), c(3, 0.03, 0.07), HULL_DARK, "Wood")
	end
	-- A rowing boat moored beside the dock.
	add(turns, c(3.6, -5.2, 29.3), c(1.8, 0.7, 3.4), HULL, "WoodPlanks", { yaw = 12 })
	add(turns, c(3.6, -4.82, 29.3), c(1.3, 0.12, 2.8), DECK, "WoodPlanks", { yaw = 12 })
	add(turns, c(2.2, -4.5, 29.9), c(3.4, 0.1, 0.16), BARK, "Wood", { yaw = -20 })

	rock(turns, -8.6, 1.9, 34.6, 1.3, ROCK_LIGHT, 30)
	rock(turns, 8.6, 1.75, 34, 0.9, ROCK_LIGHT, -25)
	crate(turns, -6.2, 0.95, 45.6, 0.8, 20)
	barrel(turns, -8.6, 0.5, 40.6)
	chest(turns, -3, 0.5, 46, 6)
	lantern(turns, -7, 0.5, 32.4, LAMP)
	lantern(turns, 7, 0.5, 32.4, LAMP)

	shopkeeper(turns, color)
	stall(turns, color)
end

local function sandbar(turns: number)
	footing(turns, 12.5, 32.5, 2, 2, 0.009)
	footing(turns, 17, 30.5, 3, 2, 0.012)
	footing(turns, 16.5, 18.5, 2, 2, 0.015)
	footing(turns, 12.5, 17.5, 2, 2, 0.018)
	lantern(turns, 18.3, 0.5, 31.3, LAMP)
	rock(turns, 13, 1.7, 17.9, 0.7, ROCK_DARK, 20)
end

local function cove(turns: number)
	shore(turns, 24, 24, 8, 8, 0.021)
	-- Ragged tops on the walls
	for n, z in { 23.4, 25.6 } do
		rock(turns, 28, 2.7 + (n % 2) * 0.2, z, 1.1, ROCK_LIGHT, n * 33)
		rock(turns, z, 2.7 + (n % 2) * 0.2, 28, 1.1, ROCK_LIGHT, n * 47)
	end
	rock(turns, 27, 3.8, 27, 1.2, ROCK, 40)
	palm(turns, 27, 4, 27, 4, 1.4, 1.4)
	palm(turns, 27.4, 0.5, 20.9, 4.4, 1.6, -0.9)
	chest(turns, 26.4, 0.5, 26.2, 45)
	barrel(turns, 27, 0.5, 23.2)
	crate(turns, 23.2, 0.95, 27, 0.9, 25)
	lantern(turns, 20.6, 0.5, 21.2, LAMP)
	lantern(turns, 27.2, 0.5, 25, LAMP)
	add(turns, c(24, 0.52, 24), c(2.4, 0.04, 2.4), ROCK_LIGHT, "Cobblestone")
	for _, s in { -1.5, 1.5 } do
		add(turns, c(24 + s, 0.9, 24 + s), c(0.3, 0.9, 0.3), "67E8F9", "Glass", { yaw = 45, transparency = 0.2 })
	end
end

-- Sail strips of uneven length hanging from a yard, so the cloth looks torn.
local function tornSail(turns: number, x: number, y: number, z: number, lengths: { number })
	add(turns, c(x, y, z), c(0.25, 0.25, #lengths * 0.9 + 0.6), BARK, "Wood")
	for n, length in lengths do
		local at = z - (#lengths - 1) * 0.45 + (n - 1) * 0.9
		add(turns, c(x, y - length / 2, at), c(0.1, length, 0.86), SAIL, "Fabric")
		if n % 2 == 1 then
			add(turns, c(x, y - length - 0.25, at + 0.2), c(0.08, 0.5, 0.3), SAIL, "Fabric")
		end
	end
end

local function wreck(turns: number, color: string)
	-- Planking: dark strakes under the waterline side and above the floor layer, ribs and portholes.
	for _, z in { 8.45, 15.55 } do
		local inner = if z < 12 then 8.75 else 15.25
		add(turns, c(2.5, -1.1, z), c(17, 0.2, 0.1), HULL_DARK, "Wood")
		add(turns, c(2.5, -0.7, z), c(17, 0.12, 0.1), GOLD, "Wood")
		add(turns, c(8, 0.75, z), c(5, 0.2, 0.1), HULL_DARK, "Wood")
		add(turns, c(8, 1.3, z), c(5, 0.55, 0.12), color, "Fabric")
		for _, x in { -3, 2, 7 } do
			add(turns, c(x, -1.55, inner + (z - inner) * 1.2), c(0.25, 1.9, 0.16), HULL_DARK, "Wood")
		end
		for _, x in { 0, 5 } do
			add(turns, c(x, -1.45, z), c(0.6, 0.4, 0.14), LAMP, "Neon")
		end
	end
	add(turns, c(2.5, -3.4, 12), c(15, 2, 4), HULL_DARK, "WoodPlanks")
	add(turns, c(2.5, SURFACE + 0.08, 12), c(20, 0.05, 9), FOAM, "SmoothPlastic", { transparency = 0.6 })

	-- Broken end: splintered beams and planks of different lengths, all below the floor or above the deck.
	for n, z in { 9.6, 12, 14.4 } do
		local long = c(1.2 + n * 0.3, 0.35, 0.4)
		add(turns, c(-6.4, -1.2 - (n % 2) * 0.3, z), long, HULL, "Wood", { yaw = n * 11 - 22 })
		add(
			turns,
			c(-6.2, 0.8 + (n % 3) * 0.3, z),
			c(0.25, 0.6 + (n % 3) * 0.5, 0.3),
			HULL_DARK,
			"Wood",
			{ yaw = n * 23 }
		)
	end
	-- Loose deck boards
	for n, x in { -4.2, 1.4, 8.2 } do
		local top = if x < -0.5 then 0.52 elseif x < 5.5 then 1.52 else 2.52
		add(turns, c(x, top, 10.3 + (n % 3) * 1.6), c(1.6, 0.04, 0.3), HULL_DARK, "Wood", { yaw = n * 11 - 30 })
	end

	-- Stern: cabin windows, a wheel and lanterns
	for _, z in { 10.6, 12, 13.4 } do
		add(turns, c(11.54, 1.55, z), c(0.1, 0.9, 0.9), LAMP, "Neon")
	end
	add(turns, c(11.65, 2.4, 12), c(0.3, 0.3, 5), GOLD, "Wood")
	add(turns, c(9.2, 3.1, 11), c(0.2, 1.2, 0.2), HULL_DARK, "Wood")
	for _, yaw in { 0, 1 } do
		add(
			turns,
			c(9.2, 3.8, 11),
			c(0.14, if yaw == 0 then 1.3 else 0.14, if yaw == 0 then 0.14 else 1.3),
			WOOD,
			"Wood"
		)
	end
	add(turns, c(9.2, 3.8, 11), c(0.16, 0.7, 0.7), HULL, "Wood")
	lantern(turns, 11.3, 3.5, 10.2, LAMP)
	lantern(turns, 11.3, 2.5, 14.4, LAMP)

	-- Mast dressing: hoops, crow's nest, top mast, torn sails and rigging
	for _, y in { 2.3, 7 } do
		add(turns, c(3, y, 12), c(1.12, 0.2, 1.12), IRON, "Metal")
	end
	add(turns, c(3, 8.65, 12), c(2.2, 0.3, 2.2), HULL, "WoodPlanks", { yaw = 45 })
	add(turns, c(3, 10.6, 12), c(0.35, 3.6, 0.35), BARK, "Wood")
	add(turns, c(3.9, 11.8, 12), c(1.5, 0.8, 0.08), color, "Fabric")
	tornSail(turns, 3.65, 7.6, 12, { 2.8, 1.6, 3.1, 2 })
	tornSail(turns, 3.45, 11, 12, { 1, 1.6, 0.8 })
	add(turns, c(0.4, 5.1, 12), c(0.1, 8, 0.1), ROPE, "Fabric")

	-- The broken mast leaning from the stern against the spire.
	for n = 0, 6 do
		local at = c(9.4 - n * 1.06, 3.4 + n * 0.91, 9 - n)
		add(turns, at, c(1.5, 0.75, 0.55), if n % 3 == 2 then IRON else BARK, "Wood", { yaw = 137 })
	end
	add(turns, c(6.2, 4.6, 6), c(0.08, 1.8, 1.4), SAIL, "Fabric", { yaw = 47 })
	add(turns, c(5.1, 5.8, 5), c(0.08, 1.2, 1), SAIL, "Fabric", { yaw = 47 })

	-- Cargo: bands on the solid stack, barrels against the rails
	add(turns, c(-3, 1, 11), c(1.04, 0.16, 1.04), HULL, "Wood")
	add(turns, c(-3, 1, 12), c(1.04, 0.16, 1.04), HULL, "Wood")
	crate(turns, -3, 1.82, 11.2, 0.6, 30)
	barrel(turns, -5.2, 0.5, 13.8)
	barrel(turns, 7, 2.5, 9.4)
	lantern(turns, -4.6, 0.5, 9.3, LAMP)

	-- Plank: cross slats and rope
	for _, z in { 6.4, 7.6 } do
		add(turns, c(1.5, 1.52, z), c(2, 0.04, 0.14), HULL_DARK, "Wood")
	end
end

local function spire(turns: number, color: string)
	-- Rock ledges and weed around the faces, and the tooth over the corner reaching up into a crown.
	add(turns, c(0, -3.4, 4), c(8, 2, 1.6), ROCK_DARK, "Slate")
	add(turns, c(-1.5, -4.9, 4.8), c(4, 1.6, 1.6), ROCK, "Slate", { yaw = 15 })
	add(turns, c(0, SURFACE + 0.09, 0), c(13, 0.05, 13), FOAM, "SmoothPlastic", { transparency = 0.75 })
	rock(turns, -3.2, -0.9, 4.5, 1.2, ROCK_DARK, 25)
	rock(turns, 3.4, -1.4, 4.5, 0.9, ROCK_LIGHT, -30)
	add(turns, c(-3.4, 1.62, 3.4), c(1.2, 0.2, 1.2), LEAF, "Grass", { yaw = 20 })
	add(turns, c(-3.7, 1.2, 4.53), c(0.3, 1.3, 0.08), LEAF, "Grass")
	add(turns, c(3.2, 1.15, 4.53), c(0.25, 1.2, 0.08), LEAF_LIGHT, "Grass")
	add(turns, c(1.4, 3.3, 2.55), c(0.8, 0.5, 0.12), ROCK_DARK, "Slate")
	add(turns, c(-1.6, 4.1, 2.55), c(0.6, 0.35, 0.12), ROCK_LIGHT, "Slate")
	add(turns, c(2.1, 7.1, 2.1), c(0.8, 1.4, 0.8), ROCK_DARK, "Slate", { yaw = 30 })
	add(turns, c(2.25, 8.4, 2.25), c(0.5, 1.3, 0.5), ROCK, "Slate", { yaw = 55 })
	add(turns, c(2.35, 9.5, 2.35), c(0.45, 0.9, 0.45), "F87171", "Neon", { yaw = 45 })
	-- Red glow under the red diamonds and a beacon floating high over them.
	add(turns, c(0, 4.52, 1.55), c(2.4, 0.04, 0.2), "F87171", "Neon")
	add(turns, c(0, 4.53, 2.3), c(1, 0.04, 0.4), color, "SmoothPlastic")
	add(turns, c(0.45, 11.2, 0.45), c(0.55, 1.5, 0.55), "F87171", "Neon", { yaw = 45 })
	add(turns, c(0, 10.3, 1.3), c(2.6, 0.12, 0.12), GOLD, "Neon")
end

-- Only looks: little islets, sunken masts and coral far out in the sea.
local function faraway(turns: number)
	footing(turns, 42, 46, 8, 7, 0.027)
	add(turns, c(42, -5.1, 46), c(8, 1, 7), SAND, "Sand")
	palm(turns, 41, -4.6, 46, 3.5, -1.6, 0.6)
	rock(turns, 43, -4.2, 44, 2, ROCK, 25)
	-- A low rock arch. It stays under the floor layer.
	add(turns, c(50, -3.9, 20), c(3, 5, 3), ROCK, "Slate", { yaw = 20 })
	add(turns, c(50, -4.2, 12), c(2.5, 4.4, 2.5), ROCK_DARK, "Slate", { yaw = -15 })
	add(turns, c(50, -1.5, 16), c(3, 1.4, 12), ROCK, "Slate")

	for n, spot in { c(12, 0, 39), c(-12, 0, 30), c(31, 0, 20), c(-8, 0, 25) } do
		coral(turns, spot.x, spot.z, CORAL[n % 3 + 1], 1 + (n % 3) * 0.25)
		rock(turns, spot.x + 1.1, SURFACE + 0.2, spot.z + 0.6, 1.4, ROCK_DARK, n * 29)
	end
	-- Glints on the water
	for n, spot in { c(7, 0, 23), c(34, 0, 34), c(-5, 0, 52), c(40, 0, 2) } do
		local glint = c(3 + n % 3, 0.04, 0.18)
		local turned: Build.Extra = { transparency = 0.35, yaw = (n % 2) * 14 - 7 }
		add(turns, c(spot.x, SURFACE + 0.12, spot.z), glint, FOAM, "SmoothPlastic", turned)
	end
end

-- The sea: clear turquoise on top of a dark floor, so it reads as deep. Tiles as big as a part can be, side by
-- side, reach far enough into the haze that no edge shows from any height.
for x = -SEA_RINGS, SEA_RINGS do
	for z = -SEA_RINGS, SEA_RINGS do
		local surface = c(x * SEA_TILE, SURFACE - 0.15, z * SEA_TILE)
		add(0, surface, c(SEA_TILE, 0.3, SEA_TILE), SEA, "SmoothPlastic", { transparency = 0.3 })
		add(0, c(x * SEA_TILE, -9.5, z * SEA_TILE), c(SEA_TILE, 0.5, SEA_TILE), ABYSS, "SmoothPlastic")
	end
end

for i, team in Config.Teams do
	local turns = i - 1
	baseIsland(turns, team.Color)
	sandbar(turns)
	cove(turns)
	wreck(turns, team.Color)
	spire(turns, team.Color)
	faraway(turns)
end

local map: Build.Map = {
	Id = "Lagoon",
	Name = "Sunken Lagoon",
	Blurb = "Pirate islands around a shipwreck",
	Bounds = { min = c(-48, -4, -48), max = c(48, 22, 48) },
	KillBelow = -7,
	Middle = c(0, 12, 0),
	Look = {
		ClockTime = 13.2,
		Brightness = 2.6,
		Ambient = "8A97A3",
		OutdoorAmbient = "A8C6D8",
		FogColor = "BDE8F7",
		Haze = 2,
		Density = 0.33,
		Stars = 0,
	},
	Boxes = boxes,
	Bases = bases,
	Generators = generators,
	Vents = {},
	Decor = decor,
	Shopkeepers = shopkeepers,
}
return map
