--!strict
-- "Canopy Temple": wooden platforms round giant tree trunks, a stepped temple with passages through it and red
-- diamonds on top, mossy ruins for the diamonds, and a bare branch walkway from each base that ends level with
-- the temple roof. One side is described here and rotated into place.
local Build = require("./Build")
local Config = require("../Config")

type Cell = Build.Cell
type Box = Build.Box
type Base = Build.Base
type GeneratorSpot = Build.GeneratorSpot
type Decor = Build.Decor

local c, rotate, rotateBox, part = Build.c, Build.rotate, Build.rotateBox, Build.part

local PLANK, BARK, BARK_DARK = "9C6B40", "6B4A30", "4A3322"
local MOSS, MOSS_LIGHT, TURF = "4F7A38", "7BA64A", "527F3C"
local STONE, STONE_LIGHT, STONE_DARK, CARVED = "7F8A72", "A8B096", "56604F", "C3C7AA"
local LEAF, LEAF_DARK, LEAF_LIGHT, VINE = "3C8D3F", "276B35", "74B84A", "3F7A2E"
local GOLD, LAMP, GLOW, GLOW_PINK, WATER, FOAM = "E8B93C", "FFD27A", "5EF2C0", "F08BD8", "6FD3E0", "E4FBFF"
local SKIN, DARK, BLADE, TRIM = "C98E65", "2B241C", "CBD5E1", "EFE6C8"

local function box(
	x0: number,
	y0: number,
	z0: number,
	x1: number,
	y1: number,
	z1: number,
	color: string,
	m: string
): Box
	return { min = c(x0, y0, z0), max = c(x1, y1, z1), color = color, material = m }
end

-- Ground -------------------------------------------------------------------

local boxes: { Box } = {
	-- The temple island, the pillar in the hidden chamber, the chamber roof and the upper tier.
	box(-12, -2, -12, 12, 0, 12, TURF, "Grass"),
	box(0, 1, 0, 0, 2, 0, CARVED, "Sandstone"),
	box(-3, 3, -3, 3, 3, 3, STONE_DARK, "Slate"),
	box(-4, 4, -4, 4, 5, 4, STONE, "Cobblestone"),
	box(-4, 6, -4, 4, 6, 4, CARVED, "Sandstone"),
}
local quarter: { Box } = {
	-- Lower tier. The gap at x 3..4 is a passage into the chamber.
	box(-3, 1, 4, 2, 2, 7, STONE, "Cobblestone"),
	box(5, 1, 4, 7, 2, 7, STONE, "Cobblestone"),
	box(-3, 3, 4, 7, 3, 7, MOSS, "Cobblestone"),
	-- Stairs, one cell a step, from the grass to the roof.
	box(-2, 1, 9, 2, 1, 9, STONE_LIGHT, "Sandstone"),
	box(-2, 1, 8, 2, 2, 8, STONE_LIGHT, "Sandstone"),
	box(-2, 4, 6, 2, 4, 6, STONE_LIGHT, "Sandstone"),
	box(-2, 4, 5, 2, 5, 5, STONE_LIGHT, "Sandstone"),
	-- Base deck and its tree.
	box(-8, -1, 26, 8, 0, 45, PLANK, "WoodPlanks"),
	box(-2, 1, 41, 2, 14, 44, BARK, "Wood"),
	-- Branch: steps up beside the trunk, then a narrow walk out towards the temple.
	box(-7, 1, 40, -6, 1, 40, BARK, "Wood"),
	box(-7, 1, 39, -6, 2, 39, BARK, "Wood"),
	box(-7, 1, 38, -6, 3, 38, BARK, "Wood"),
	box(-7, 1, 37, -6, 4, 37, BARK, "Wood"),
	box(-7, 1, 36, -6, 5, 36, BARK, "Wood"),
	box(-7, 1, 35, -6, 6, 35, BARK, "Wood"),
	box(-7, 6, 17, -6, 6, 34, BARK, "Wood"),
	box(-7, 7, 25, -7, 7, 25, MOSS, "Grass"), -- the only cover up there
	-- Diamond ruin with broken pillars.
	box(16, -2, 16, 24, 0, 24, MOSS, "Grass"),
	box(23, 1, 23, 23, 3, 23, STONE, "Cobblestone"),
	box(17, 1, 23, 18, 1, 23, STONE, "Cobblestone"),
	box(23, 1, 17, 23, 2, 17, STONE, "Cobblestone"),
}

local bases: { Base } = {}
local generators: { GeneratorSpot } = { { resource = "red", cell = c(0, 7, 0) } }
local vents: { Cell } = {}

for i, team in Config.Teams do
	local turns = i - 1
	for _, piece in quarter do
		table.insert(boxes, rotateBox(piece, turns))
	end
	table.insert(bases, {
		team = team.Id,
		spawn = rotate(c(0, 1, 33), turns),
		shop = rotate(c(4, 1, 34), turns),
		bed = { rotate(c(0, 1, 28), turns), rotate(c(0, 1, 29), turns) },
		generator = rotate(c(0, 1, 38), turns),
	})
	table.insert(generators, { resource = "diamond", cell = rotate(c(20, 1, 20), turns) })
	table.insert(vents, rotate(c(9, 1, 9), turns))
end

-- Scenery ------------------------------------------------------------------

local decor: { Decor } = {}
local shopkeepers: { Decor } = {}

local function add(turns: number, at: Cell, size: Cell, color: string, materialName: string, look: Build.Extra?)
	part(decor, turns, at, size, color, materialName, look)
end

local function leaves(turns: number, x: number, y: number, z: number, s: number, color: string)
	add(turns, c(x, y, z), c(s, s, s), color, "Grass", { ball = true })
end

local function cluster(turns: number, x: number, y: number, z: number, s: number)
	leaves(turns, x, y, z, s, LEAF)
	leaves(turns, x + s * 0.4, y + s * 0.15, z - s * 0.15, s * 0.68, LEAF_LIGHT)
end

-- A vine hanging from y "top", with two leaves.
local function vine(turns: number, x: number, top: number, z: number, length: number)
	add(turns, c(x, top - length / 2, z), c(0.1, length, 0.1), VINE, "Grass")
	add(turns, c(x, top - length, z), c(0.26, 0.26, 0.26), LEAF, "Grass", { ball = true })
end

local function lantern(turns: number, x: number, y: number, z: number, color: string)
	add(turns, c(x, y + 0.55, z), c(0.05, 0.6, 0.05), DARK, "Metal")
	add(turns, c(x, y + 0.24, z), c(0.5, 0.1, 0.5), BARK_DARK, "Wood")
	add(turns, c(x, y, z), c(0.34, 0.4, 0.34), color, "Neon")
end

local function mushroom(turns: number, x: number, y: number, z: number, s: number, color: string)
	add(turns, c(x, y + 0.3 * s, z), c(0.22 * s, 0.6 * s, 0.22 * s), TRIM, "SmoothPlastic")
	add(turns, c(x, y + 0.66 * s, z), c(0.8 * s, 0.22 * s, 0.8 * s), color, "Neon", { yaw = 45 })
end

local function glowPlant(turns: number, x: number, z: number, color: string)
	for _, offset in { { -0.2, 0.55 }, { 0.2, 0.85 } } do
		add(turns, c(x + offset[1], 0.5 + offset[2] / 2, z), c(0.07, offset[2], 0.07), VINE, "Grass")
		add(turns, c(x + offset[1], 0.55 + offset[2], z), c(0.2, 0.2, 0.2), color, "Neon", { ball = true })
	end
end

local function bush(turns: number, x: number, z: number, s: number)
	leaves(turns, x, 0.5 + s * 0.35, z, s, LEAF_DARK)
end

-- A stream pouring off the edge of an island: "out" points away from the face.
local function waterfall(turns: number, x: number, z: number, dx: number, dz: number, width: number)
	local flat = if dz ~= 0 then c(width, 9, 0.2) else c(0.2, 9, width)
	add(turns, c(x + dx * 0.15, -5.1, z + dz * 0.15), flat, WATER, "Glass", { transparency = 0.35 })
	local thin = if dz ~= 0 then c(width * 0.3, 7, 0.1) else c(0.1, 7, width * 0.3)
	add(turns, c(x + dx * 0.3, -4.2, z + dz * 0.3), thin, FOAM, "Neon", { transparency = 0.45 })
	add(
		turns,
		c(x + dx * 0.4, -9.4, z + dz * 0.4),
		c(width * 0.8, width * 0.8, width * 0.8),
		FOAM,
		"SmoothPlastic",
		{ ball = true, transparency = 0.55 }
	)
end

local function underside(turns: number, x: number, z: number, width: number)
	add(turns, c(x, -3.3, z), c(width - 1.4, 1.6, width - 1.4), "6E5238", "Mud")
	add(turns, c(x + 0.4, -4.9, z - 0.3), c(width - 4, 1.8, width - 4), STONE_DARK, "Slate")
	add(turns, c(x - 0.3, -6.8, z + 0.4), c(width * 0.3, 2.2, width * 0.3), BARK_DARK, "Wood", { yaw = 25 })
end

-- The merchant, a forest trader facing the spawn (towards -x).
local function shopkeeper(turns: number, color: string)
	local x, z = 4, 34
	local function body(at: Cell, size: Cell, tint: string, materialName: string, ball: boolean?)
		part(shopkeepers, turns, at, size, tint, materialName, { ball = ball })
	end
	for _, side in { -1, 1 } do
		body(c(x, 0.95, z + side * 0.17), c(0.28, 0.9, 0.26), BARK_DARK, "Fabric")
		body(c(x, 1.75, z + side * 0.4), c(0.22, 0.75, 0.16), SKIN, "SmoothPlastic")
		body(c(x - 0.27, 2.46, z + side * 0.11), c(0.04, 0.08, 0.08), DARK, "SmoothPlastic")
	end
	body(c(x, 1.8, z), c(0.45, 0.85, 0.65), LEAF_DARK, "Fabric")
	body(c(x - 0.25, 1.9, z), c(0.06, 0.16, 0.68), color, "Fabric")
	body(c(x + 0.3, 1.85, z), c(0.25, 0.65, 0.5), PLANK, "Wood")
	body(c(x, 2.45, z), c(0.55, 0.55, 0.55), SKIN, "SmoothPlastic", true)
	body(c(x, 2.72, z), c(0.95, 0.07, 0.95), LEAF_LIGHT, "Grass")
	body(c(x, 2.87, z), c(0.48, 0.24, 0.48), LEAF, "Grass")
	body(c(x + 0.1, 3.14, z + 0.18), c(0.06, 0.34, 0.14), color, "Fabric")
end

-- Counter under a thatched leaf roof.
local function stall(turns: number, color: string)
	for _, x in { 3.15, 4.85 } do
		for _, z in { 33.15, 34.85 } do
			add(turns, c(x, 2.1, z), c(0.16, 3.2, 0.16), BARK_DARK, "Wood")
		end
	end
	add(turns, c(4, 3.8, 34), c(2.6, 0.2, 2.6), LEAF_DARK, "Grass")
	add(turns, c(4, 4.03, 34), c(1.8, 0.28, 1.9), LEAF, "Grass")
	add(turns, c(4, 4.29, 34), c(0.9, 0.26, 1.1), LEAF_LIGHT, "Grass")
	add(turns, c(2.72, 3.5, 34), c(0.06, 0.4, 2.4), color, "Fabric")
	add(turns, c(3.2, 0.95, 34), c(0.35, 0.9, 1.5), PLANK, "WoodPlanks")
	add(turns, c(3.2, 1.45, 34), c(0.55, 0.12, 1.75), BARK, "Wood")
	add(turns, c(3.2, 1.66, 33.35), c(0.3, 0.3, 0.3), "D9482B", "SmoothPlastic", { ball = true })
	add(turns, c(3.2, 1.7, 33.7), c(0.2, 0.36, 0.2), "A855F7", "Glass", { transparency = 0.2 })
	add(turns, c(3.2, 1.56, 34.2), c(0.13, 0.05, 0.6), BLADE, "Metal")
	add(turns, c(3.2, 1.56, 33.95), c(0.34, 0.09, 0.07), GOLD, "Metal")
	add(turns, c(3.2, 1.65, 34.68), c(0.3, 0.28, 0.3), color, "Fabric")
	lantern(turns, 2.9, 2.75, 34.85, LAMP)
	add(turns, c(5.4, 1, 34.1), c(0.9, 1, 0.9), PLANK, "WoodPlanks", { yaw = 15 })
	add(turns, c(5.4, 1.75, 34.1), c(0.55, 0.5, 0.55), PLANK, "WoodPlanks", { yaw = 40 })
	add(turns, c(5.3, 0.9, 33), c(0.65, 0.8, 0.65), BARK, "Wood", { yaw = 45 })
end

local function base(turns: number, color: string)
	-- Deck: plank seams, team rim and a rope rail with gaps for bridging.
	for x = -4, 4, 4 do
		add(turns, c(x, 0.515, 35.5), c(0.08, 0.03, 19.8), BARK_DARK, "Wood")
	end
	add(turns, c(0, 0.525, 25.75), c(16.8, 0.04, 0.45), color, "SmoothPlastic")
	add(turns, c(0, 0.525, 45.25), c(16.8, 0.04, 0.45), color, "SmoothPlastic")
	for _, x in { -8.2, 8.2 } do
		add(turns, c(x, 0.525, 35.5), c(0.45, 0.04, 19.4), color, "SmoothPlastic")
		add(turns, c(x, 1.45, 37), c(0.08, 0.08, 16), "C9A66B", "Fabric")
		for z = 29, 45, 8 do
			add(turns, c(x, 1.05, z), c(0.24, 1.1, 0.24), BARK, "Wood")
		end
	end
	add(turns, c(0, 1.45, 45.3), c(16.4, 0.08, 0.08), "C9A66B", "Fabric")
	for x = -6, 6, 6 do
		add(turns, c(x, 1.05, 45.3), c(0.24, 1.1, 0.24), BARK, "Wood")
	end
	-- Corner posts with team lanterns at the bridge end.
	for _, x in { -7.9, 7.9 } do
		add(turns, c(x, 1.9, 26.1), c(0.35, 2.8, 0.35), BARK, "Wood")
		add(turns, c(x, 3.5, 26.1), c(0.55, 0.55, 0.55), color, "Neon")
		add(turns, c(x, 3.88, 26.1), c(0.75, 0.18, 0.75), BARK_DARK, "Wood")
	end
	-- Beams and brackets under the deck.
	for _, z in { 27, 33, 39, 44 } do
		add(turns, c(0, -1.75, z), c(16, 0.5, 0.7), BARK_DARK, "Wood")
	end
	for _, x in { -6, 6 } do
		add(turns, c(x, -2.25, 35.5), c(0.7, 0.5, 19), BARK, "Wood")
		add(turns, c(x * 0.7, -3.4, 41), c(1.2, 1.8, 1.4), BARK, "Wood", { yaw = 20 })
		add(turns, c(x * 0.45, -5, 42), c(1.4, 2, 1.8), BARK, "Wood", { yaw = 35 })
		vine(turns, x * 1.3, -1.6, 37, 6)
	end

	-- The great tree: it carries on down into the gloom, with roots, bark ridges and a crown.
	add(turns, c(0, -8, 42.5), c(4.6, 12, 3.8), BARK, "Wood")
	add(turns, c(0, -21, 42.5), c(5.4, 14, 4.6), BARK_DARK, "Wood")
	add(turns, c(0, -8, 42.5), c(3.6, 12, 3.6), BARK_DARK, "Wood", { yaw = 45 })
	for _, x in { -2.55, 2.55 } do
		for _, z in { 40.75, 44.4 } do
			add(turns, c(x, 6.5, z), c(0.8, 12, 0.8), BARK_DARK, "Wood", { yaw = 45 })
			add(turns, c(x * 1.2, 0.95, z), c(1.1, 0.9, 0.7), BARK, "Wood", { yaw = x * 12 })
		end
		add(turns, c(x, 8, 42.6), c(0.14, 11, 0.5), BARK_DARK, "Wood")
		mushroom(turns, x * 1.12, 3, 41.6, 0.8, GLOW)
		vine(turns, x * 1.1, 13, 40.6, 5)
		-- Boughs holding the crown.
		add(turns, c(x * 1.9, 13, 43), c(5, 0.9, 1), BARK, "Wood", { yaw = x * 5 })
		cluster(turns, x * 3, 14.2, 43, 4.2)
		lantern(turns, x * 2.4, 11.4, 42.6, LAMP)
	end
	cluster(turns, 0, 16.6, 43.5, 7)
	cluster(turns, -3.5, 18.2, 42, 4.5)
	cluster(turns, 3.8, 17.6, 45, 5)
	leaves(turns, 0, 20, 43, 4.5, LEAF_LIGHT)
	-- Team banner and a carved face mark on the trunk.
	add(turns, c(0, 8.6, 40.38), c(3, 0.18, 0.18), GOLD, "Metal")
	add(turns, c(0, 6.4, 40.42), c(2.4, 4.2, 0.08), color, "Fabric")
	add(turns, c(0, 6.8, 40.36), c(0.9, 0.9, 0.06), TRIM, "Fabric")
	add(turns, c(0, 4.55, 40.36), c(1.6, 0.25, 0.06), TRIM, "Fabric")
	add(turns, c(0, 10.4, 40.42), c(1.4, 1.4, 0.12), color, "Neon")
	for _, x in { -1.9, 1.9 } do
		add(turns, c(x, 4.6, 40.25), c(0.34, 0.45, 0.34), color, "Neon")
	end

	-- Branch walkway dressing: bark edges, a supporting limb, vines and lanterns below.
	for _, x in { -7.55, -5.45 } do
		add(turns, c(x, 6.25, 25.5), c(0.12, 0.4, 17.8), BARK_DARK, "Wood")
	end
	add(turns, c(-6.5, 6.52, 25.5), c(0.3, 0.04, 17.6), MOSS_LIGHT, "Grass")
	add(turns, c(-6.5, 5.2, 29), c(1.2, 0.7, 11), BARK_DARK, "Wood")
	add(turns, c(-6.5, 4.6, 34), c(1, 0.8, 2), BARK_DARK, "Wood")
	for k, z in { 18, 23, 31.5 } do
		vine(turns, if k % 2 == 0 then -7.6 else -5.4, 6, z, 1.6 + (k % 3) * 0.7)
	end
	lantern(turns, -6.5, 4.4, 19, LAMP)
	lantern(turns, -6.5, 3.9, 26, color)
	cluster(turns, -8.4, 5.4, 21, 1.6)
	cluster(turns, -8.6, 5.5, 31, 1.8)

	-- Planters and jungle round the back of the deck.
	for _, spot in { c(7, 0, 43.5), c(-4.6, 0, 44.2), c(7.2, 0, 39.5) } do
		bush(turns, spot.x, spot.z, 1.4)
	end
	glowPlant(turns, 6.6, 28.2, GLOW)
	glowPlant(turns, -4.4, 44, GLOW_PINK)
	mushroom(turns, 6.8, 0.5, 41.4, 1.1, GLOW_PINK)

	stall(turns, color)
	shopkeeper(turns, color)
end

local function ruin(turns: number, color: string)
	underside(turns, 20, 20, 9)
	waterfall(turns, 24.5, 19, 1, 0, 1.6)
	add(turns, c(23, 0.52, 19), c(3, 0.04, 1.6), WATER, "Glass")
	-- Caps and moss on the broken pillars, and the arch that once joined them.
	add(turns, c(23, 3.65, 23), c(1.4, 0.3, 1.4), CARVED, "Sandstone")
	add(turns, c(23, 3.9, 23), c(0.9, 0.2, 0.9), MOSS_LIGHT, "Grass", { yaw = 20 })
	add(turns, c(23, 2.62, 17), c(1.15, 0.24, 1.15), MOSS_LIGHT, "Grass", { yaw = 12 })
	add(turns, c(17.5, 1.6, 23), c(2.1, 0.2, 1.15), MOSS_LIGHT, "Grass")
	for _, y in { 1.2, 2.6 } do
		add(turns, c(23, y, 22.45), c(0.5, 0.5, 0.08), GLOW, "Neon")
	end
	add(turns, c(21.9, 4.1, 23), c(1.6, 0.45, 0.8), STONE, "Cobblestone")
	add(turns, c(20.8, 4.35, 23), c(1, 0.4, 0.7), STONE_DARK, "Cobblestone", { yaw = 8 })
	vine(turns, 21.4, 3.9, 22.8, 2.2)
	vine(turns, 22.2, 3.9, 23.3, 1.4)
	-- Fallen stones, a carved head and plants.
	add(turns, c(16.7, 0.85, 17.2), c(1.3, 0.7, 0.8), STONE_LIGHT, "Sandstone", { yaw = 30 })
	add(turns, c(23.4, 1.1, 20.4), c(0.8, 1.2, 1), STONE_DARK, "Slate", { yaw = -12 })
	add(turns, c(22.98, 1.35, 20.15), c(0.08, 0.18, 0.2), GLOW, "Neon", { yaw = -12 })
	add(turns, c(22.98, 1.35, 20.65), c(0.08, 0.18, 0.2), GLOW, "Neon", { yaw = -12 })
	add(turns, c(18.6, 0.52, 20), c(0.8, 0.04, 2), STONE_LIGHT, "Sandstone")
	add(turns, c(20, 0.52, 17.8), c(2, 0.04, 0.8), STONE_LIGHT, "Sandstone")
	mushroom(turns, 16.6, 0.5, 21.4, 1.2, GLOW)
	mushroom(turns, 17.1, 0.5, 20.6, 0.7, GLOW)
	glowPlant(turns, 21.5, 16.4, GLOW_PINK)
	bush(turns, 16.5, 23.6, 1.2)
	bush(turns, 22.1, 23.7, 1.4)
	-- A lamp post that says whose side the ruin is nearest.
	add(turns, c(16.3, 1.9, 24), c(0.25, 2.8, 0.25), BARK, "Wood")
	add(turns, c(16.3, 3.5, 24), c(0.45, 0.45, 0.45), color, "Neon")
	vine(turns, 24.6, -0.6, 22, 4)
end

local function temple(turns: number, color: string)
	-- Team path and banner on this side.
	for z = 10, 12 do
		add(turns, c(0, 0.52, z), c(2.6, 0.04, 0.8), STONE_LIGHT, "Sandstone")
	end
	add(turns, c(0, 0.545, 9.8), c(2.2, 0.03, 0.3), color, "SmoothPlastic")
	for _, x in { -5.7, 6.1 } do
		add(turns, c(x, 2.5, 7.56), c(0.9, 1.1, 0.06), color, "Fabric")
		add(turns, c(x, 3.12, 7.62), c(1.2, 0.14, 0.14), GOLD, "Metal")
	end
	-- Stone trim: a cornice on each tier and carved blocks.
	for _, x in { -5.1, 5.1 } do
		add(turns, c(x, 3.4, 7.55), c(4.9, 0.25, 0.3), CARVED, "Sandstone")
		add(turns, c(x * 0.69, 6.4, 4.55), c(2, 0.25, 0.3), CARVED, "Sandstone")
		add(turns, c(x * 0.69, 4.9, 4.54), c(0.8, 0.8, 0.1), STONE_DARK, "Slate")
		add(turns, c(x * 0.69, 4.9, 4.61), c(0.4, 0.4, 0.06), GLOW, "Neon")
	end
	add(turns, c(-4.2, 1.6, 7.55), c(2.2, 0.18, 0.1), STONE_DARK, "Slate")
	add(turns, c(-4.2, 2.1, 7.55), c(0.5, 0.5, 0.08), GOLD, "Metal")
	-- Passage mouth: posts, lintel and a glowing keystone.
	for _, x in { 2.62, 4.55 } do
		add(turns, c(x, 1.5, 7.62), c(0.24, 2, 0.3), CARVED, "Sandstone")
	end
	add(turns, c(3.6, 2.66, 7.64), c(2.5, 0.34, 0.36), CARVED, "Sandstone")
	add(turns, c(3.6, 2.66, 7.86), c(0.3, 0.22, 0.08), GLOW, "Neon")
	-- Inside: wall lamps, mushrooms and a glyph on the chamber pillar.
	add(turns, c(2.57, 1.9, 5.5), c(0.08, 0.35, 0.35), LAMP, "Neon")
	add(turns, c(-1.5, 2.45, 3), c(0.4, 0.08, 0.4), GLOW, "Neon")
	mushroom(turns, -3.1, 0.5, 3.1, 0.9, GLOW)
	mushroom(turns, -2.5, 0.5, 3.25, 0.55, GLOW_PINK)
	add(turns, c(0, 1.5, 0.54), c(0.4, 0.9, 0.06), GLOW, "Neon")
	-- Stair side stones.
	for _, x in { -2.42, 2.42 } do
		for _, k in { 1, 3, 5 } do
			add(turns, c(x, k + 0.66, 10 - k), c(0.24, 0.32, 1), STONE_DARK, "Slate")
		end
	end
	-- Guardian braziers at the foot of the stairs.
	add(turns, c(-3.4, 0.9, 9), c(0.9, 0.8, 0.9), STONE_DARK, "Slate")
	add(turns, c(-3.4, 1.65, 9), c(0.6, 0.7, 0.6), CARVED, "Sandstone")
	add(turns, c(-3.4, 2.1, 9), c(0.85, 0.2, 0.85), STONE, "Slate")
	add(turns, c(-3.4, 2.42, 9), c(0.4, 0.4, 0.4), LAMP, "Neon", { ball = true })
	-- Roof shrine: a pillar at one corner per side carrying a gilded canopy over the red diamonds.
	add(turns, c(3.8, 6.75, 3.8), c(1, 0.5, 1), STONE_DARK, "Slate")
	add(turns, c(3.8, 9, 3.8), c(0.6, 4, 0.6), CARVED, "Sandstone")
	add(turns, c(3.8, 11.15, 3.8), c(1, 0.3, 1), STONE, "Slate")
	add(turns, c(3.8, 8.2, 3.8), c(0.72, 0.2, 0.72), GOLD, "Metal")
	add(turns, c(0, 11.5, 3.8), c(8.6, 0.45, 0.7), STONE, "Cobblestone")
	add(turns, c(0, 12, 3), c(7, 0.55, 0.9), MOSS, "Cobblestone")
	add(turns, c(0, 12.55, 2.1), c(5, 0.55, 0.9), STONE_LIGHT, "Sandstone")
	add(turns, c(0, 13.1, 1.3), c(3.4, 0.55, 0.8), GOLD, "Metal")
	add(turns, c(0, 11.5, 4.18), c(1.1, 0.8, 0.12), color, "Neon")
	add(turns, c(2.2, 11.5, 4.18), c(0.5, 0.3, 0.1), GLOW, "Neon")
	add(turns, c(-2.2, 11.5, 4.18), c(0.5, 0.3, 0.1), GLOW, "Neon")
	vine(turns, -2.6, 11.25, 4.1, 2.4)
	vine(turns, 2.9, 11.25, 4.2, 1.5)
	lantern(turns, 0, 10.4, 3.8, LAMP)
	cluster(turns, 3.9, 12, 3.9, 1.8)
	-- Moss, vines and growth on the tiers.
	for _, spot in { c(6.2, 3.52, 5.4), c(-5.6, 3.52, 6), c(-1.5, 6.52, -3.2) } do
		add(turns, spot, c(1.6, 0.05, 1.2), MOSS_LIGHT, "Grass", { yaw = 25 })
	end
	vine(turns, -6.8, 3.4, 7.7, 2.4)
	vine(turns, 5.2, 3.4, 7.7, 1.6)
	vine(turns, -3, 6.4, 4.7, 2.4)

	-- Ground round the temple: ruined kerbs, plants, pools and waterfalls.
	for _, x in { -10.5, -7 } do
		add(turns, c(x, 0.85, 11.4), c(1.4, 0.7, 0.6), STONE, "Cobblestone", { yaw = x * 3 })
		add(turns, c(x, 1.27, 11.4), c(1.1, 0.14, 0.5), MOSS_LIGHT, "Grass", { yaw = x * 3 })
	end
	add(turns, c(6, 0.52, 10.5), c(3, 0.04, 2.8), WATER, "Glass")
	add(turns, c(6.4, 0.55, 10.2), c(0.7, 0.04, 0.7), LEAF_LIGHT, "Grass", { yaw = 45 })
	waterfall(turns, 6, 12.5, 0, 1, 3)
	for _, x in { 4.4, 7.6 } do
		add(turns, c(x, 0.75, 11), c(0.5, 0.5, 1.6), STONE_DARK, "Slate", { yaw = x * 4 })
	end
	glowPlant(turns, -7, 9, GLOW)
	glowPlant(turns, 11.3, 7, GLOW_PINK)
	mushroom(turns, -11, 0.5, 8, 1.5, GLOW_PINK)
	mushroom(turns, -10.2, 0.5, 8.7, 0.8, GLOW_PINK)
	bush(turns, -11.3, 11.2, 1.8)
	bush(turns, 11.4, -3.6, 1.3)
	vine(turns, -8, -0.6, 12.6, 5)
	vine(turns, 10, -0.6, 12.6, 6)

	-- Vent: a ring of carved stones and drifting motes above.
	for _, side in { -1, 1 } do
		add(turns, c(9 + side * 0.85, 0.68, 9), c(0.35, 0.36, 2), CARVED, "Sandstone")
		add(turns, c(9, 0.68, 9 + side * 0.85), c(1.35, 0.36, 0.35), CARVED, "Sandstone")
		for _, other in { -1, 1 } do
			add(turns, c(9 + side * 0.85, 1.05, 9 + other * 0.85), c(0.25, 0.4, 0.25), GLOW, "Neon", { yaw = 45 })
		end
	end
end

-- Far background: giant trees past the edge of the map and a sea of leaves far below.
local function background(turns: number)
	for _, spot in { { 52, 52, 7 }, { -18, 63, 5 } } do
		local x, z, w = spot[1], spot[2], spot[3]
		-- In two lengths: nothing past an island may cross floor height.
		for _, length in { { -17.6, 34 }, { 11.52, 22 } } do
			add(turns, c(x, length[1], z), c(w, length[2], w), BARK_DARK, "Wood", { yaw = 20 })
			add(turns, c(x, length[1], z), c(w * 0.9, length[2], w * 0.9), BARK, "Wood", { yaw = 65 })
		end
		cluster(turns, x, 25, z, w * 2.4)
		cluster(turns, x - w, 17, z - 2, w * 1.3)
		add(turns, c(x - w * 0.8, 15.5, z - 2), c(w * 1.8, 1.2, 1.6), BARK, "Wood", { yaw = 15 })
		vine(turns, x - w * 1.2, 15, z - 2, 14)
	end
	-- A tall waterfall off the far tree.
	add(turns, c(46, -18.5, 46), c(3, 36, 0.4), WATER, "Glass", { yaw = -45, transparency = 0.4 })
	add(turns, c(45.8, -18.5, 45.8), c(1, 36, 0.2), FOAM, "Neon", { yaw = -45, transparency = 0.5 })
	for _, spot in { { 14, 30 }, { -30, 34 }, { 36, 12 }, { -12, 52 } } do
		leaves(turns, spot[1], -30, spot[2], 14, if spot[1] % 4 == 0 then LEAF else LEAF_DARK)
	end
end

for i, team in Config.Teams do
	local turns, color = i - 1, team.Color
	base(turns, color)
	ruin(turns, color)
	temple(turns, color)
	background(turns)
end

underside(0, 0, 0, 25)
add(0, c(0, -10, 0), c(5, 6, 5), BARK_DARK, "Wood", { yaw = 45 })
add(0, c(0, -38, 0), c(160, 1, 160), "1F4527", "Grass")
-- The crown of the shrine, seen from every base.
add(0, c(0, 13.7, 0), c(2.2, 0.6, 2.2), GOLD, "Metal")
add(0, c(0, 14.8, 0), c(1.6, 1.6, 1.6), GLOW, "Neon", { ball = true })
add(0, c(0, 16, 0), c(0.3, 1.2, 0.3), GOLD, "Metal")

local map: Build.Map = {
	Id = "Canopy",
	Name = "Canopy Temple",
	Blurb = "Treetop villages and a jungle temple",
	Bounds = { min = c(-48, -6, -48), max = c(48, 24, 48) },
	KillBelow = -14,
	Middle = c(0, 10, 0),
	Look = {
		ClockTime = 14.2,
		Brightness = 2.2,
		Ambient = "5F7452",
		OutdoorAmbient = "93A87A",
		FogColor = "BFD6A2",
		Haze = 1.8,
		Density = 0.3,
	},
	Boxes = boxes,
	Bases = bases,
	Generators = generators,
	Vents = vents,
	Decor = decor,
	Shopkeepers = shopkeepers,
}
return map
