--!strict
-- "Emberforge": four forge platforms over a lava lake, around a hollow volcano that holds the red diamonds.
-- Into the crater: a tunnel on each side, a climb up the two-block ledges, or a geyser straight to the rim.
-- One side is described here and rotated into place, so every team gets an identical base.
local Build = require("./Build")
local Config = require("../Config")

type Cell = Build.Cell
type Box = Build.Box
type Base = Build.Base
type GeneratorSpot = Build.GeneratorSpot
type Decor = Build.Decor

local c, rotate, rotateBox, part = Build.c, Build.rotate, Build.rotateBox, Build.part

local FLOOR, FORGE, BASALT, CONE, CONE_HIGH = "5A525C", "665C62", "4E4A57", "564448", "634A4A"
local IRON, DARK, OBSIDIAN, STONE = "7C808C", "1C1917", "2A2233", "6E6468"
local LAVA, EMBER, HOT, GLOW = "8E3406", "F97316", "FDBA74", "FB923C"

-- Ground --------------------------------------------------------------------

local boxes: { Box } = {
	{ min = c(-9, -2, -9), max = c(9, 0, 9), color = FLOOR, material = "Slate" },
}
local quarter: { Box } = {
	-- Volcano floor, with the corners cut off
	{ min = c(-9, -2, 10), max = c(9, 0, 14), color = FLOOR, material = "Slate" },
	{ min = c(10, -2, 10), max = c(11, 0, 11), color = FLOOR, material = "Slate" },
	-- A stub of basalt inside the crater, cover around the red diamonds
	{ min = c(3, 1, 3), max = c(3, 2, 3), color = BASALT, material = "Basalt" },
	-- Forge platform
	{ min = c(-7, -2, 29), max = c(7, 0, 43), color = FORGE, material = "Slate" },
	-- Two anvil blocks as cover at the bridge end, two furnaces at the back
	{ min = c(-6, 1, 31), max = c(-5, 1, 31), color = IRON, material = "DiamondPlate" },
	{ min = c(5, 1, 31), max = c(6, 1, 31), color = IRON, material = "DiamondPlate" },
	{ min = c(-7, 1, 42), max = c(-5, 3, 43), color = STONE, material = "Cobblestone" },
	{ min = c(5, 1, 42), max = c(7, 3, 43), color = STONE, material = "Cobblestone" },
	-- Basalt cluster with a diamond generator, shared with the neighbouring side
	{ min = c(18, -2, 18), max = c(26, 0, 26), color = BASALT, material = "Basalt" },
	{ min = c(25, 1, 25), max = c(26, 4, 26), color = BASALT, material = "Basalt" },
	{ min = c(23, 1, 25), max = c(24, 2, 26), color = BASALT, material = "Basalt" },
	{ min = c(25, 1, 23), max = c(26, 2, 24), color = BASALT, material = "Basalt" },
	{ min = c(18, 1, 25), max = c(19, 2, 26), color = BASALT, material = "Basalt" },
	{ min = c(25, 1, 18), max = c(26, 2, 19), color = BASALT, material = "Basalt" },
}

-- One side of a ledge of the volcano, from the crater (5 cells out) to "outer", with its corner cut where
-- x + z passes "corner". Four of these make the ring. Each ledge leaves out the tunnel (below y 4) and the
-- geyser chimney beside it.
local function ledge(y0: number, y1: number, outer: number, corner: number, tunnel: boolean, color: string)
	local from: number?, depth = nil, 0
	for x = -5, outer + 1 do
		local far = if x > outer then 0 else math.min(outer, corner - x)
		if tunnel and math.abs(x) <= 1 then
			far = 0
		elseif x >= 3 and x <= 5 then
			far = math.min(far, 7)
		end
		if far < 6 then
			far = 0
		end
		if from and far ~= depth then
			table.insert(
				quarter,
				{ min = c(from, y0, 6), max = c(x - 1, y1, depth), color = color, material = "Basalt" }
			)
			from = nil
		end
		if not from and far > 0 then
			from, depth = x, far
		end
	end
end

ledge(1, 2, 11, 18, true, CONE)
ledge(3, 3, 9, 15, true, CONE_HIGH)
ledge(4, 4, 9, 15, false, CONE_HIGH)
ledge(5, 6, 7, 12, false, CONE)

local bases: { Base } = {}
local generators: { GeneratorSpot } = { { resource = "red", cell = c(0, 1, 0) } }
local vents: { Cell } = {}

for i, team in Config.Teams do
	local turns = i - 1
	for _, box in quarter do
		table.insert(boxes, rotateBox(box, turns))
	end
	table.insert(bases, {
		team = team.Id,
		spawn = rotate(c(0, 1, 38), turns),
		shop = rotate(c(4, 1, 39), turns),
		bed = { rotate(c(0, 1, 33), turns), rotate(c(0, 1, 34), turns) },
		generator = rotate(c(0, 1, 42), turns),
	})
	table.insert(generators, { resource = "diamond", cell = rotate(c(22, 1, 22), turns) })
	table.insert(vents, rotate(c(4, 1, 9), turns))
end

-- Scenery ------------------------------------------------------------------
-- Nothing outside the ground may cross floor height (y -0.45 to 0.5), where it would look like a path.

local decor: { Decor } = {}
local shopkeepers: { Decor } = {}

local function add(turns: number, at: Cell, size: Cell, color: string, materialName: string, look: Build.Extra?)
	part(decor, turns, at, size, color, materialName, look)
end

-- A flat glowing crack on top of the floor.
local function crack(turns: number, x: number, z: number, length: number, yaw: number)
	add(turns, c(x, 0.52, z), c(0.14, 0.04, length), EMBER, "Neon", { yaw = yaw })
	add(turns, c(x + 0.25, 0.52, z + length * 0.3), c(0.08, 0.035, length * 0.45), LAVA, "Neon", { yaw = yaw + 50 })
end

-- Links alternate between lying flat and standing, sagging in the middle. Runs along x.
local function chain(turns: number, x0: number, x1: number, y: number, z: number, sag: number, links: number)
	for i = 0, links - 1 do
		local t = (i + 0.5) / links
		local drop = sag * 4 * t * (1 - t)
		local size = if i % 2 == 0
			then c((x1 - x0) / links * 1.15, 0.12, 0.3)
			else c((x1 - x0) / links * 1.15, 0.3, 0.12)
		add(turns, c(x0 + (x1 - x0) * t, y - drop, z), size, IRON, "Metal")
	end
end

local function hangingChain(turns: number, x: number, top: number, z: number, links: number)
	for i = 0, links - 1 do
		local size = if i % 2 == 0 then c(0.3, 0.55, 0.12) else c(0.12, 0.55, 0.3)
		add(turns, c(x, top - 0.25 - i * 0.45, z), size, IRON, "Metal")
	end
end

-- A brazier on a post, its foot at height y.
local function brazier(turns: number, x: number, y: number, z: number, flame: string)
	add(turns, c(x, y + 0.6, z), c(0.22, 1.2, 0.22), DARK, "Metal")
	add(turns, c(x, y + 1.25, z), c(0.65, 0.2, 0.65), DARK, "Metal")
	add(turns, c(x, y + 1.5, z), c(0.4, 0.35, 0.4), flame, "Neon", { yaw = 45 })
	add(turns, c(x, y + 1.78, z), c(0.2, 0.3, 0.2), HOT, "Neon", { yaw = 20 })
end

-- Basalt columns hanging under an island, a few with molten ends.
local function underside(turns: number, x: number, z: number, width: number, depth: number)
	add(turns, c(x, -3, z), c(width - 1, 1, depth - 1), OBSIDIAN, "Basalt")
	add(turns, c(x, -4, z), c(width * 0.65, 1.2, depth * 0.65), BASALT, "Basalt")
	local spots = {
		{ -0.36, -0.34, 3.4 },
		{ 0.34, -0.38, 2.2 },
		{ 0.38, 0.32, 4.2 },
		{ -0.32, 0.36, 2.6 },
		{ 0.02, -0.05, 6 },
	}
	for i, spot in spots do
		local at = c(x + spot[1] * width, -3 - spot[3] / 2, z + spot[2] * depth)
		local thick = 1.3 + (i % 3) * 0.45
		add(turns, at, c(thick, spot[3], thick), if i % 2 == 0 then BASALT else CONE, "Basalt", { yaw = i * 17 })
		if i >= 5 then
			add(turns, c(at.x, -3.15 - spot[3], at.z), c(thick * 0.6, 0.35, thick * 0.6), EMBER, "Neon")
		end
	end
end

-- A molten seam down one face of an island. "out" is the way the face looks, in quarter turns from +z.
local function seam(turns: number, x: number, z: number, out: number, half: number, along: number)
	local side = rotate(c(0, 0, 1), out)
	local across = rotate(c(1, 0, 0), out)
	local function at(a: number, y: number): Cell
		local d = half + 0.53
		return c(x + side.x * d + across.x * a, y, z + side.z * d + across.z * a)
	end
	local thin = function(width: number, height: number): Cell
		return if out % 2 == 0 then c(width, height, 0.05) else c(0.05, height, width)
	end
	add(turns, at(along, -1.05), thin(0.14, 1.1), EMBER, "Neon")
	add(turns, at(along + 0.35, -1.65), thin(0.8, 0.12), LAVA, "Neon")
end

-- A smith with a leather apron and a hammer, standing in the shop cell and facing the spawn (-x).
local function shopkeeper(turns: number, x: number, z: number, color: string)
	local SKIN, LEATHER, BEARD = "C98F65", "7A4A2B", "3F2A1D"
	local function body(at: Cell, size: Cell, tint: string, materialName: string, ball: boolean?)
		part(shopkeepers, turns, at, size, tint, materialName, { ball = ball })
	end
	for _, side in { -1, 1 } do
		body(c(x, 0.95, z + side * 0.17), c(0.3, 0.9, 0.28), DARK, "Fabric")
		body(c(x, 1.8, z + side * 0.43), c(0.24, 0.75, 0.2), SKIN, "SmoothPlastic")
		body(c(x - 0.27, 2.47, z + side * 0.11), c(0.04, 0.08, 0.08), DARK, "SmoothPlastic")
	end
	body(c(x, 1.82, z), c(0.48, 0.85, 0.68), color, "Fabric")
	body(c(x - 0.27, 1.6, z), c(0.06, 0.95, 0.55), LEATHER, "Fabric")
	body(c(x, 2.45, z), c(0.55, 0.55, 0.55), SKIN, "SmoothPlastic", true)
	body(c(x - 0.2, 2.24, z), c(0.2, 0.26, 0.4), BEARD, "Fabric")
	body(c(x, 2.74, z), c(0.58, 0.18, 0.58), DARK, "Metal")
	body(c(x - 0.3, 2.68, z), c(0.06, 0.1, 0.45), GLOW, "Neon")
	body(c(x - 0.15, 1.55, z + 0.35), c(0.08, 0.9, 0.08), LEATHER, "Wood")
	body(c(x - 0.15, 1.1, z + 0.35), c(0.22, 0.22, 0.38), IRON, "Metal")
end

-- A smith's counter and hood around the shop cell.
local function stall(turns: number, color: string)
	for _, x in { 3.15, 4.85 } do
		for _, z in { 38.15, 39.85 } do
			add(turns, c(x, 2.1, z), c(0.18, 3.2, 0.18), DARK, "Metal")
		end
	end
	add(turns, c(4, 3.85, 39), c(2.4, 0.22, 2.4), DARK, "CorrodedMetal")
	add(turns, c(4, 4.07, 39), c(1.6, 0.22, 1.6), color, "Fabric")
	add(turns, c(4, 4.6, 39), c(0.5, 0.9, 0.5), DARK, "CorrodedMetal")
	for _, z in { 37.8, 40.2 } do
		add(turns, c(4, 3.55, z), c(2.4, 0.4, 0.08), color, "Fabric")
	end
	add(turns, c(2.8, 3.55, 39), c(0.08, 0.4, 2.4), color, "Fabric")
	add(turns, c(3.2, 0.95, 39), c(0.35, 0.9, 1.5), STONE, "Cobblestone")
	add(turns, c(3.2, 1.45, 39), c(0.55, 0.12, 1.75), IRON, "Metal")
	-- Goods: a sword, a potion, an apple and a hot ingot
	add(turns, c(3.2, 1.56, 38.75), c(0.13, 0.05, 0.7), "CBD5E1", "Metal")
	add(turns, c(3.2, 1.56, 38.42), c(0.36, 0.09, 0.07), "FACC15", "Metal")
	add(turns, c(3.2, 1.72, 39.3), c(0.2, 0.36, 0.2), "A855F7", "Glass", { transparency = 0.2 })
	add(turns, c(3.2, 1.66, 39.65), c(0.28, 0.28, 0.28), "DC2626", "SmoothPlastic", { ball = true })
	add(turns, c(3.2, 1.6, 39), c(0.18, 0.16, 0.38), HOT, "Neon")
	-- Ingot crates and a water trough
	add(turns, c(5.5, 0.9, 39.2), c(0.8, 0.8, 0.8), "8B5E34", "WoodPlanks", { yaw = 18 })
	add(turns, c(5.45, 1.45, 39.2), c(0.5, 0.3, 0.3), "94A3B8", "Metal", { yaw = 40 })
	add(turns, c(5.6, 0.75, 37.9), c(0.7, 0.5, 1.1), "6B4423", "Wood")
	add(turns, c(5.6, 1.02, 37.9), c(0.52, 0.06, 0.92), "38BDF8", "Glass", { transparency = 0.2 })
end

-- Lava lake ------------------------------------------------------------------
add(0, c(0, -11.6, 0), c(300, 0.4, 300), LAVA, "Neon")

for i, team in Config.Teams do
	local turns = i - 1
	local color = team.Color

	-- Cooling crust and hotter pools on the lake
	local crust = {
		{ 3, 20, 7, 5 },
		{ -13, 33, 9, 7 },
		{ 16, 39, 6, 10 },
		{ -26, 56, 14, 9 },
		{ 9, 62, 11, 12 },
		{ 34, 33, 8, 8 },

		{ 29, 70, 16, 10 },

		{ 1, 88, 18, 12 },
	}
	for n, plate in crust do
		add(
			turns,
			c(plate[1], -11.3, plate[2]),
			c(plate[3], 0.3 + n * 0.012, plate[4]),
			if n % 2 == 0 then "2B1D1D" else "3B2422",
			"Basalt",
			{ yaw = n * 37 % 90 }
		)
	end
	for n, pool in { { -5, 45, 5 }, { 24, 12, 3 }, { -30, 24, 4 } } do
		add(
			turns,
			c(pool[1], -11.25 + n * 0.01, pool[2]),
			c(pool[3], 0.2, pool[3] * 0.6),
			EMBER,
			"Neon",
			{ yaw = n * 25 }
		)
		add(turns, c(pool[1], -10.6, pool[2]), c(0.7, 0.7, 0.7), GLOW, "Neon", { ball = true })
	end
	-- Lone columns standing in the lake
	for n, post in { { 14, 27, 5 }, { 33, 9, 6.5 }, { -34, 45, 8 } } do
		for k = 0, 1 do
			local height = post[3] - k * 1.2
			add(
				turns,
				c(post[1] + k * 1.3, -11.4 + height / 2, post[2] + (k % 2) * 1.2),
				c(1.5, height, 1.5),
				BASALT,
				"Basalt",
				{ yaw = n * 20 + k * 9 }
			)
		end
	end

	-- A distant volcano: tiers that step round the floor-height band, with a glowing mouth and smoke
	local vx, vz = -36, 108
	local tiers = { { -8.7, 5.4, 40 }, { -3.225, 5.55, 31 }, { 3.55, 6, 22 }, { 9.55, 6, 14 }, { 14.55, 4, 9 } }
	for n, tier in tiers do
		add(
			turns,
			c(vx, tier[1], vz),
			c(tier[3], tier[2], tier[3]),
			if n % 2 == 0 then "33222A" else "3D262B",
			"Slate",
			{
				yaw = n * 13,
			}
		)
	end
	add(turns, c(vx, 16.7, vz), c(6, 0.5, 6), EMBER, "Neon", { yaw = 20 })
	add(turns, c(vx + 3, 9.55, vz - 8.2), c(1, 6, 0.6), LAVA, "Neon")
	for n, puff in { { 0, 21, 0, 6 }, { 5, 28, 0, 9 } } do
		add(
			turns,
			c(vx + puff[1], puff[2], vz + puff[3]),
			c(puff[4], puff[4], puff[4]),
			"4A2E33",
			"SmoothPlastic",
			{ ball = true, transparency = 0.25 + n * 0.12 }
		)
	end

	-- Forge platform --------------------------------------------------------
	underside(turns, 0, 36, 15, 15)
	seam(turns, 0, 36, 0, 7, -3.5)
	seam(turns, 0, 36, 1, 7, 1.5)

	seam(turns, 0, 36, 3, 7, -2)

	-- Team colour round the edge with a pale inner line, so it reads against the orange below
	for _, edge in { { 0, 29, 15, 0.55 }, { 0, 43, 15, 0.55 } } do
		add(turns, c(edge[1], 0.53, edge[2]), c(edge[3], 0.06, edge[4]), color, "Neon")
	end
	for _, x in { -7.22, 7.22 } do
		add(turns, c(x, 0.53, 36), c(0.55, 0.06, 13.9), color, "Neon")
	end
	for _, x in { -6.8, 6.8 } do
		add(turns, c(x, 0.52, 36), c(0.18, 0.04, 13), "F1F5F9", "SmoothPlastic")
	end
	for _, z in { 29.45, 42.55 } do
		add(turns, c(0, 0.52, z), c(9, 0.04, 0.18), "F1F5F9", "SmoothPlastic")
	end
	add(turns, c(0, 0.52, 36), c(3.4, 0.04, 0.3), color, "SmoothPlastic")

	for _, x in { -7.1, 7.1 } do
		-- Tall war banners on the sides, braziers in team colour at the bridge end
		add(turns, c(x, 3.3, 41), c(0.22, 5.6, 0.22), IRON, "Metal")
		add(turns, c(x, 6.2, 40.1), c(0.14, 0.14, 2), IRON, "Metal")
		add(turns, c(x, 4.8, 40.1), c(0.1, 2.7, 1.6), color, "Fabric")
		add(turns, c(x, 4.8, 40.1), c(0.14, 0.7, 0.7), "F1F5F9", "SmoothPlastic", { yaw = 45 })
		add(turns, c(x, 3.3, 40.1), c(0.16, 0.2, 1.7), "F1F5F9", "SmoothPlastic")
		brazier(turns, x * 0.97, 0.5, 29.3, color)
		-- Chain rail along the side
		for _, z in { 33, 37 } do
			add(turns, c(x, 1.1, z), c(0.25, 1.2, 0.25), DARK, "Metal")
		end
	end
	for _, x in { -7.1, 7.1 } do
		local spans = { { 33, 37 }, { 37, 41 } }
		for _, span in spans do
			for k = 0, 2 do
				local t = (k + 0.5) / 3
				add(
					turns,
					c(x, 1.6 - 1.4 * t * (1 - t), span[1] + (span[2] - span[1]) * t),
					if k % 2 == 0 then c(0.12, 0.26, 1.45) else c(0.26, 0.12, 1.45),
					IRON,
					"Metal"
				)
			end
		end
	end

	-- Furnaces: a glowing mouth, iron bands, a chimney with smoke and a team pennant
	for _, x in { -6, 6 } do
		add(turns, c(x, 1.45, 41.45), c(1.5, 1.3, 0.08), DARK, "Metal")
		add(turns, c(x, 1.3, 41.39), c(1.1, 0.9, 0.06), EMBER, "Neon")
		add(turns, c(x, 1.1, 41.34), c(0.7, 0.35, 0.05), HOT, "Neon")
		for _, dx in { -0.25, 0.25 } do
			add(turns, c(x + dx, 1.3, 41.3), c(0.08, 0.95, 0.05), DARK, "Metal")
		end
		add(turns, c(x, 2.45, 41.42), c(3.04, 0.22, 0.14), IRON, "Metal")
		add(turns, c(x, 3.62, 42.5), c(3.2, 0.24, 2), DARK, "CorrodedMetal")
		add(turns, c(x, 4.6, 42.8), c(1.3, 1.8, 1.1), CONE, "Brick")
		add(turns, c(x, 5.6, 42.8), c(1.6, 0.25, 1.35), DARK, "Metal")
		add(turns, c(x, 5.76, 42.8), c(0.9, 0.08, 0.7), LAVA, "Neon")
		add(turns, c(x, 6.6, 42.9), c(1.1, 1.1, 1.1), "57474B", "SmoothPlastic", { ball = true, transparency = 0.45 })

		add(turns, c(x, 3.05, 41.42), c(0.9, 0.9, 0.06), color, "Fabric", { yaw = 0 })
	end

	-- Back wall between the furnaces: a rail, a tool rack and a great hammer
	for _, x in { -4, 4 } do
		add(turns, c(x, 1.05, 43.3), c(0.2, 1.1, 0.2), DARK, "Metal")
	end
	for _, x in { -3, 3 } do
		add(turns, c(x, 1.55, 43.3), c(2.4, 0.14, 0.14), IRON, "Metal")
		add(turns, c(x, 1.15, 43.3), c(0.1, 0.9, 0.08), "8B5E34", "Wood")
		add(turns, c(x, 1.6, 43.3), c(0.55, 0.3, 0.2), IRON, "Metal")
	end

	-- Anvil horns and feet on the two cover blocks
	for _, x in { -5.5, 5.5 } do
		local out = if x < 0 then -1 else 1
		add(turns, c(x, 1.58, 31), c(2.3, 0.16, 1.2), DARK, "Metal")
		add(turns, c(x + out * 1.35, 1.55, 31), c(0.5, 0.14, 0.6), DARK, "Metal")
		add(turns, c(x, 0.62, 31), c(2.2, 0.22, 1.2), DARK, "Metal")
		add(turns, c(x - out * 0.3, 1.72, 31), c(0.7, 0.12, 0.3), HOT, "Neon", { yaw = 20 })
	end

	crack(turns, -5, 35.5, 2.6, 25)
	crack(turns, 5.2, 34, 2.2, -35)
	crack(turns, -2.6, 41, 1.6, 70)

	stall(turns, color)
	shopkeeper(turns, 4, 39, color)

	-- Diamond cluster ------------------------------------------------------
	underside(turns, 22, 22, 9, 9)
	seam(turns, 22, 22, 2, 4, -1.6)
	seam(turns, 22, 22, 3, 4, 1.2)
	-- Column caps and crystals on the tall pillars
	for n, cap in
		{
			{ 25.5, 4.6, 25.5, 2 },
			{ 23.5, 2.6, 25.5, 1.6 },
			{ 25.5, 2.6, 23.5, 1.6 },
			{ 18.5, 2.6, 25.5, 1.6 },
			{ 25.5, 2.6, 18.5, 1.6 },
		}
	do
		add(turns, c(cap[1], cap[2], cap[3]), c(cap[4], 0.2, cap[4]), "6B6577", "Slate", { yaw = n * 7 - 20 })
	end
	add(turns, c(25.6, 5.4, 25.6), c(0.55, 1.5, 0.55), "67E8F9", "Neon", { yaw = 45 })
	add(turns, c(25, 5, 26), c(0.35, 0.8, 0.35), "67E8F9", "Glass", { yaw = 20, transparency = 0.15 })
	for _, spot in { c(18.5, 0, 25.5), c(25.5, 0, 18.5) } do
		add(turns, c(spot.x, 3.1, spot.z), c(0.35, 0.8, 0.35), "67E8F9", "Glass", { yaw = 45, transparency = 0.15 })
	end
	brazier(turns, 18.4, 0.5, 18.4, GLOW)
	crack(turns, 20, 23.5, 2.4, 40)
	crack(turns, 23.8, 20, 2, -60)

	-- Volcano ----------------------------------------------------------------
	seam(turns, 0, 0, 0, 14, -6)
	seam(turns, 0, 0, 0, 14, 5)
	add(turns, c(0, -3, 11), c(17, 1.1, 5), OBSIDIAN, "Basalt")
	underside(turns, -5, 9, 10, 9)

	-- Tunnel: iron frame and ember lamp over the outer mouth, supports inside, chains in the roof
	for _, x in { -1.68, 1.68 } do
		add(turns, c(x, 1.6, 11.6), c(0.35, 2.2, 0.25), IRON, "CorrodedMetal")
		add(turns, c(x, 3.1, 11.6), c(0.3, 0.7, 0.3), GLOW, "Neon")
		add(turns, c(x, 3.55, 11.6), c(0.45, 0.18, 0.45), DARK, "Metal")
	end
	add(turns, c(0, 3.75, 9.62), c(3.4, 0.45, 0.25), IRON, "CorrodedMetal")
	add(turns, c(0, 4.3, 9.62), c(1.1, 0.5, 0.2), DARK, "Metal")
	add(turns, c(0, 4.3, 9.74), c(0.55, 0.28, 0.08), EMBER, "Neon", { yaw = 0 })
	for _, x in { -1.42, 1.42 } do
		add(turns, c(x, 2, 7.5), c(0.15, 3, 0.35), "6B4423", "Wood")
		add(turns, c(x * 0.97, 2.6, 8.6), c(0.12, 0.3, 0.3), HOT, "Neon")
	end
	add(turns, c(0, 3.4, 7.5), c(3, 0.18, 0.35), "6B4423", "Wood")
	add(turns, c(0, 0.52, 10.5), c(1.6, 0.04, 6), "3F3338", "Cobblestone")
	for _, x in { -0.95, 0.95 } do
		add(turns, c(x, 0.53, 10.5), c(0.12, 0.05, 6), color, "SmoothPlastic")
	end

	-- Crater inside: molten veins on the floor and wall, and chains from the rim
	crack(turns, -2.4, 3.6, 2.6, 30)
	add(turns, c(0, 0.52, 1.7), c(3.4, 0.04, 0.14), "F87171", "Neon")
	add(turns, c(-3.4, 2.8, 5.47), c(0.14, 4.4, 0.05), EMBER, "Neon")
	add(turns, c(-3, 2.2, 5.47), c(0.8, 0.14, 0.05), EMBER, "Neon")
	add(turns, c(3.7, 3.6, 5.47), c(0.12, 3, 0.05), LAVA, "Neon")
	add(turns, c(4.2, 2.2, 5.47), c(1, 0.12, 0.05), LAVA, "Neon")
	hangingChain(turns, -2, 6.4, 5.3, 6)
	hangingChain(turns, 2.4, 6.4, 5.3, 4)

	-- Outer face: glowing cracks down the ledges
	for _, spot in
		{ c(-3.6, 1.5, 11.53), c(6.6, 1.5, 11.53), c(-4.6, 3.5, 9.53), c(2.1, 5.2, 7.53), c(-2.8, 5.6, 7.53) }
	do
		add(turns, spot, c(0.14, 1.9, 0.05), EMBER, "Neon")
		add(turns, c(spot.x + 0.4, spot.y - 0.2, spot.z), c(0.9, 0.12, 0.05), LAVA, "Neon")
		add(turns, c(spot.x + 0.82, spot.y - 0.6, spot.z), c(0.12, 0.9, 0.05), LAVA, "Neon")
	end

	-- Jagged rim: low teeth, then a tall obsidian horn on each corner with a chain slung between them
	for n, x in { -4, -1.6, 1.4, 4.2 } do
		local height = 0.5 + (n % 3) * 0.3
		add(turns, c(x, 6.5 + height / 2, 6 + (n % 2) * 0.6), c(1, height, 0.8), OBSIDIAN, "Basalt", { yaw = n * 23 })
	end
	add(turns, c(6, 8, 6), c(1.7, 3, 1.7), OBSIDIAN, "Basalt", { yaw = 45 })
	add(turns, c(6.15, 10.4, 6.15), c(1.2, 2.4, 1.2), OBSIDIAN, "Basalt", { yaw = 20 })
	add(turns, c(6.35, 12.4, 6.35), c(0.75, 2, 0.75), OBSIDIAN, "Basalt", { yaw = 45 })
	add(turns, c(6.45, 13.7, 6.45), c(0.4, 0.8, 0.4), GLOW, "Neon", { yaw = 45 })
	add(turns, c(5.35, 9, 5.35), c(0.2, 2.4, 0.2), EMBER, "Neon", { yaw = 45 })
	chain(turns, -5.6, 5.6, 11.6, 6.2, 2.2, 11)

	-- Ember heart and smoke high over the crater
	add(turns, c(1.4, 15, 1.4), c(2.6, 2.6, 2.6), "5B3A40", "SmoothPlastic", { ball = true, transparency = 0.35 })
	add(turns, c(-0.4, 18, 2), c(3.4, 3.4, 3.4), "4A2E33", "SmoothPlastic", { ball = true, transparency = 0.5 })
	add(turns, c(2.4, 21.5, 0), c(4.4, 4.4, 4.4), "3D262B", "SmoothPlastic", { ball = true, transparency = 0.65 })
	for n, spark in { c(2.6, 9.5, 1), c(-1.5, 12, 2.8), c(3.2, 14, -2) } do
		add(turns, spark, c(0.2, 0.2, 0.2), if n == 2 then HOT else EMBER, "Neon", { yaw = 45 })
	end

	-- Geyser: a scorched ring at the foot of the chimney and rings of heat up it
	for _, dz in { -0.85, 0.85 } do
		add(turns, c(4, 0.54, 9 + dz), c(1.82, 0.06, 0.12), HOT, "Neon")
		add(turns, c(4 + dz, 0.54, 9), c(0.12, 0.06, 1.58), HOT, "Neon")
	end
	for _, y in { 3, 6 } do
		for _, d in { -0.8, 0.8 } do
			add(turns, c(4, y, 9 + d), c(1.72, 0.1, 0.1), GLOW, "Neon")
			add(turns, c(4 + d, y, 9), c(0.1, 0.1, 1.5), GLOW, "Neon")
		end
	end
	for _, x in { 2.8, 5.2 } do
		add(turns, c(x, 0.85, 10.3), c(0.55, 0.7, 0.55), "57474B", "Basalt", { yaw = 30 })
		add(turns, c(x, 1.3, 10.3), c(0.3, 0.25, 0.3), EMBER, "Neon", { yaw = 45 })
	end

	brazier(turns, -6, 0.5, 13.6, GLOW)
	brazier(turns, 7, 0.5, 13.6, GLOW)
	crack(turns, -7.5, 12.8, 2.4, 65)
	crack(turns, 9.6, 10.4, 2, 45)
end

local map: Build.Map = {
	Id = "Emberforge",
	Name = "Emberforge",
	Blurb = "Volcano forges over a lava lake",
	Bounds = { min = c(-48, -6, -48), max = c(48, 22, 48) },
	KillBelow = -11,
	Middle = c(0, 12, 0),
	Look = {
		ClockTime = 17.6,
		Brightness = 2,
		Ambient = "7A5C62",
		OutdoorAmbient = "96707A",
		FogColor = "4A1418",
		Haze = 1.8,
		Density = 0.3,
		Stars = 800,
	},
	Boxes = boxes,
	Bases = bases,
	Generators = generators,
	Vents = vents,
	Decor = decor,
	Shopkeepers = shopkeepers,
}
return map
