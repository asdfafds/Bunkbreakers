--!strict
-- "Star Station": four docking modules around a segmented ring walkway, with a reactor on its own deck in the
-- middle and asteroid outposts off the corners. One quarter is described here and rotated into place.
--
-- Gravity is 0.65. That keeps a wind vent's climb (about 49 studs) level with other maps' 50 and well short of
-- the building limit, lets a Gust kit used at the top of that climb stop short of the lobby, and makes the
-- 3-cell breaks in the ring a jump (about 12 studs of reach). Every gap meant for blocks is 9 cells or more.
local Build = require("./Build")
local Config = require("../Config")

type Cell = Build.Cell
type Box = Build.Box
type Base = Build.Base
type GeneratorSpot = Build.GeneratorSpot
type Decor = Build.Decor

local c, rotate, rotateBox, part = Build.c, Build.rotate, Build.rotateBox, Build.part

local HULL, PLATE, FRAME, DARK = "B6C0D1", "8E99AE", "4A5368", "252B3A"
local ROCK, ROCK_DARK, ROCK_DEEP = "9A8B80", "6E625C", "4A423F"
local GLOW, WHITE, PANEL, GOLD, AMBER = "67E8F9", "E5EAF3", "1E3A8A", "FACC15", "F59E0B"
local CORE, VISOR = "FB7185", "7DD3FC"

local boxes: { Box } = {
	{ min = c(-7, -2, -7), max = c(7, 0, 7), color = PLATE, material = "DiamondPlate" },
	{ min = c(-2, 1, -2), max = c(2, 6, 2), color = FRAME, material = "Metal" },
}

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

local quarter: { Box } = {
	-- Docking module, with the two airlock bulkheads at its back
	box(-7, -2, 33, 7, 0, 47, HULL, "Metal"),
	box(-7, 1, 47, -3, 3, 47, FRAME, "Metal"),
	box(3, 1, 47, 7, 3, 47, FRAME, "Metal"),
	-- Ring: the dock in front of the base, the two arms, and one corner
	box(-6, -1, 19, 6, 0, 23, PLATE, "DiamondPlate"),
	box(10, -1, 19, 18, 0, 23, PLATE, "DiamondPlate"),
	box(-18, -1, 19, -10, 0, 23, PLATE, "DiamondPlate"),
	box(19, -1, 19, 23, 0, 23, HULL, "Metal"),
	-- Cover: cargo on the corner and arms, blast shields on the reactor deck
	box(22, 1, 22, 23, 2, 23, FRAME, "Metal"),
	box(13, 1, 22, 14, 2, 23, FRAME, "Metal"),
	box(-14, 1, 22, -13, 2, 23, FRAME, "Metal"),
	box(4, 1, 7, 6, 2, 7, FRAME, "Metal"),
	box(-6, 1, 7, -4, 2, 7, FRAME, "Metal"),
	-- Asteroid outpost with its rounded corners, and a boulder to hide behind
	box(29, -2, 30, 37, 0, 36, ROCK, "Slate"),
	box(30, -2, 29, 36, 0, 37, ROCK, "Slate"),
	box(35, 1, 35, 36, 2, 36, ROCK_DARK, "Slate"),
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
		spawn = rotate(c(0, 1, 42), turns),
		shop = rotate(c(5, 1, 43), turns),
		bed = { rotate(c(0, 1, 37), turns), rotate(c(0, 1, 38), turns) },
		generator = rotate(c(0, 1, 46), turns),
	})
	table.insert(generators, { resource = "diamond", cell = rotate(c(33, 1, 33), turns) })
	table.insert(vents, rotate(c(0, 1, 4), turns))
end

-- Scenery ------------------------------------------------------------------
-- Scenery has no collision. Past the edge of a platform it stays below the floor layer.

local decor: { Decor } = {}
local shopkeepers: { Decor } = {}

local function add(turns: number, at: Cell, size: Cell, color: string, materialName: string, look: Build.Extra?)
	part(decor, turns, at, size, color, materialName, look)
end

-- Flat paint on the floor.
local function paint(turns: number, x: number, z: number, w: number, d: number, color: string, m: string?)
	add(turns, c(x, 0.52, z), c(w, 0.04, d), color, m or "SmoothPlastic")
end

-- The side wall of a platform below its lip: a panel band, a light strip and ribs. "out" is in quarter turns.
local function skirt(turns: number, x: number, z: number, w: number, d: number, light: string)
	for out = 0, 3 do
		local side, along = rotate(c(0, 0, 1), out), rotate(c(1, 0, 0), out)
		local half = (if out % 2 == 0 then d else w) / 2
		local length = if out % 2 == 0 then w else d
		local function face(
			a: number,
			y: number,
			push: number,
			l: number,
			h: number,
			t: number,
			color: string,
			m: string
		)
			local at = c(x + side.x * (half + push) + along.x * a, y, z + side.z * (half + push) + along.z * a)
			local size = if out % 2 == 0 then c(l, h, t) else c(t, h, l)
			add(turns, at, size, color, m)
		end
		face(0, -1.3, 0.08, length + 0.3, 0.9, 0.16, FRAME, "Metal")
		face(0, -0.72, 0.1, length + 0.3, 0.14, 0.12, light, "Neon")
		face(0, -1.75, 0.1, 0.6, 1.7, 0.2, DARK, "Metal")
	end
end

-- Machinery hung under a platform, ending in a glowing thruster.
local function underside(turns: number, x: number, z: number, w: number, d: number)
	add(turns, c(x, -3, z), c(w - 2, 1, d - 2), DARK, "Metal")
	add(turns, c(x, -4.1, z), c(w * 0.5, 1.2, d * 0.5), FRAME, "Metal", { yaw = 45 })
	add(turns, c(x, -5.4, z), c(1.6, 1.6, 1.6), DARK, "Metal")
	add(turns, c(x, -6.5, z), c(2.2, 0.6, 2.2), FRAME, "Metal", { yaw = 45 })
	add(turns, c(x, -7.1, z), c(1.3, 1.3, 1.3), GLOW, "Neon", { ball = true })
end

-- A lattice of struts under a narrow run of walkway.
local function truss(turns: number, x0: number, x1: number, z: number)
	local mid, length = (x0 + x1) / 2, x1 - x0
	add(turns, c(mid, -3.4, z), c(length - 0.6, 0.25, 0.25), FRAME, "Metal")
	for x = x0 + 1, x1 - 1, 3.5 do
		add(turns, c(x, -2.45, z), c(0.2, 1.9, 0.2), DARK, "Metal")
	end
end

-- A mast with cross bars and a beacon, standing on top of something solid.
local function antenna(turns: number, x: number, y: number, z: number, height: number, color: string)
	add(turns, c(x, y + height / 2, z), c(0.14, height, 0.14), WHITE, "Metal")
	for i, f in { 0.6 } do
		add(turns, c(x, y + height * f, z), c(1.1 - i * 0.25, 0.08, 0.08), FRAME, "Metal")
	end
	add(turns, c(x, y + height + 0.15, z), c(0.35, 0.35, 0.35), color, "Neon", { ball = true })
end

-- A solar wing on a boom below the floor, reaching out to one side of a module.
local function wing(turns: number, sign: number, z: number)
	add(turns, c(sign * 9.3, -2.4, z), c(4.4, 0.3, 0.3), WHITE, "Metal")
	for k = 0, 1 do
		local x = sign * (12 + k * 3.8)
		add(turns, c(x, -2.4, z), c(3.5, 0.12, 7), PANEL, "Glass")
		add(turns, c(x, -2.31, z), c(0.08, 0.05, 7), VISOR, "Neon")
		add(turns, c(x, -2.31, z), c(3.5, 0.05, 0.1), WHITE, "Metal")
	end
	add(turns, c(sign * 17.9, -2.4, z), c(0.35, 0.35, 0.35), AMBER, "Neon", { ball = true })
end

local function crater(turns: number, x: number, z: number, size: number, yaw: number)
	paint(turns, x, z, size, size, ROCK_DEEP, "Slate")
	add(turns, c(x, 0.54, z), c(size * 0.55, 0.04, size * 0.55), DARK, "Slate", { yaw = yaw })
	for k = 0, 1 do
		local a = math.rad(yaw + k * 180 + 45)
		local r = size * 0.62
		add(
			turns,
			c(x + math.cos(a) * r, 0.62, z + math.sin(a) * r),
			c(0.5, 0.25, 0.5),
			ROCK_DARK,
			"Slate",
			{ yaw = -yaw }
		)
	end
end

local function cargo(turns: number, x: number, z: number, stripe: string)
	for _, y in { 0.62, 2.38 } do
		add(turns, c(x, y, z), c(2.1, 0.22, 2.1), DARK, "Metal")
	end
	add(turns, c(x, 1.5, z), c(2.08, 0.35, 1.6), stripe, "Neon")
	add(turns, c(x, 1.5, z), c(1.6, 0.35, 2.08), stripe, "Neon")
end

-- A trader in a space suit standing in the shop cell, facing the spawn (towards -x).
local function shopkeeper(turns: number, x: number, z: number, color: string)
	local function body(at: Cell, size: Cell, tint: string, m: string, ball: boolean?, clear: number?)
		part(shopkeepers, turns, at, size, tint, m, { ball = ball, transparency = clear })
	end
	for _, side in { -1, 1 } do
		body(c(x, 0.62, z + side * 0.17), c(0.4, 0.24, 0.3), DARK, "Metal")
		body(c(x, 1.1, z + side * 0.17), c(0.3, 0.75, 0.28), WHITE, "Fabric")
		body(c(x, 1.8, z + side * 0.43), c(0.25, 0.75, 0.2), WHITE, "Fabric")
		body(c(x, 1.38, z + side * 0.43), c(0.26, 0.18, 0.22), color, "SmoothPlastic")
	end
	body(c(x, 1.88, z), c(0.5, 0.85, 0.66), WHITE, "Fabric")
	body(c(x - 0.27, 1.95, z), c(0.06, 0.4, 0.42), color, "SmoothPlastic")
	body(c(x - 0.31, 1.98, z), c(0.03, 0.1, 0.1), GLOW, "Neon")
	body(c(x + 0.37, 1.9, z), c(0.25, 0.8, 0.52), FRAME, "Metal")
	body(c(x, 2.68, z), c(0.5, 0.5, 0.5), "D9A47A", "SmoothPlastic", true)
	body(c(x, 2.72, z), c(0.8, 0.8, 0.8), VISOR, "Glass", true, 0.65)
	body(c(x, 2.3, z), c(0.55, 0.1, 0.55), color, "Metal")
	body(c(x + 0.25, 3.15, z + 0.2), c(0.05, 0.35, 0.05), DARK, "Metal")
	body(c(x + 0.25, 3.38, z + 0.2), c(0.14, 0.14, 0.14), color, "Neon", true)
end

-- The vending kiosk around the shop cell.
local function kiosk(turns: number, color: string)
	for _, z in { 41.7, 44.3 } do
		add(turns, c(6.1, 2.1, z), c(0.2, 3.2, 0.2), FRAME, "Metal")
		add(turns, c(6.1, 3.8, z), c(0.35, 0.2, 0.35), color, "Neon")
	end
	add(turns, c(5.2, 3.95, 43), c(2.4, 0.18, 2.9), WHITE, "Metal")
	add(turns, c(4.05, 3.82, 43), c(0.12, 0.1, 2.9), color, "Neon")
	add(turns, c(6.35, 1.9, 43), c(0.15, 2.6, 2.6), DARK, "Metal")
	for _, y in { 1.9 } do
		add(turns, c(6.22, y, 43), c(0.1, 0.08, 2.3), GLOW, "Neon")
		for k = 0, 2 do
			add(turns, c(6.14, y + 0.25, 42.2 + k * 0.8), c(0.2, 0.35, 0.3), if k == 1 then color else PLATE, "Metal")
		end
	end
	add(turns, c(4.2, 0.98, 43), c(0.35, 0.95, 1.6), FRAME, "Metal")
	add(turns, c(4.2, 1.5, 43), c(0.55, 0.12, 1.85), WHITE, "Metal")
	add(turns, c(4.01, 1, 43), c(0.04, 0.18, 1.4), color, "Neon")
	add(turns, c(4.2, 1.73, 42.45), c(0.2, 0.34, 0.2), "A855F7", "Glass", { transparency = 0.2 })
	add(turns, c(4.2, 1.71, 42.9), c(0.3, 0.3, 0.3), CORE, "Neon", { ball = true })
	add(turns, c(4.2, 1.62, 43.55), c(0.18, 0.12, 0.6), PLATE, "Metal")
	-- Holographic price sign
	add(turns, c(4.02, 3.35, 43), c(0.05, 0.55, 1.3), color, "Neon", { transparency = 0.4 })
	add(turns, c(3.98, 3.35, 43), c(0.05, 0.3, 0.3), GOLD, "Neon", { yaw = 45 })
end

-- One face of the reactor: a glowing window, coolant pipes and two collars.
local function reactorFace(turns: number)
	add(turns, c(0, 3.5, 2.54), c(1.8, 4.4, 0.08), DARK, "Metal")
	add(turns, c(0, 3.5, 2.6), c(1.2, 3.8, 0.06), CORE, "Neon")
	for _, y in { 2.6, 4.4 } do
		add(turns, c(0, y, 2.66), c(1.3, 0.14, 0.08), FRAME, "Metal")
	end
	for _, x in { -1.05, 1.05 } do
		add(turns, c(x, 3.5, 2.68), c(0.24, 4.4, 0.3), WHITE, "Metal")
	end
	for _, x in { -1.75, 1.75 } do
		add(turns, c(x, 3.5, 2.68), c(0.35, 6, 0.3), PLATE, "Metal")
		for _, y in { 3.5 } do
			add(turns, c(x, y, 2.74), c(0.55, 0.25, 0.4), DARK, "Metal")
		end
	end
	for _, y in { 1.05, 6.1 } do
		add(turns, c(0, y, 2.66), c(5.4, 0.5, 0.3), WHITE, "Metal")
		add(turns, c(0, y, 2.83), c(5.1, 0.12, 0.05), GLOW, "Neon")
	end
	add(turns, c(0, 6.52, 2.25), c(5, 0.04, 0.5), GOLD, "SmoothPlastic")
	add(turns, c(0, 6.52, 1.6), c(3.1, 0.04, 0.12), CORE, "Neon")
	antenna(turns, 2.3, 6.5, 2.3, 3, CORE)
	-- A holding ring hung around the core, above head height
	add(turns, c(0, 4.6, 3.2), c(6.5, 0.25, 0.25), FRAME, "Metal")
	add(turns, c(0, 4.6, 3.34), c(5, 0.08, 0.05), GLOW, "Neon")
	for _, x in { -3.2, 3.2 } do
		add(turns, c(x, 4.6, 3.2), c(0.45, 0.45, 0.45), GLOW, "Neon", { ball = true })
	end
end

local function rockChunk(turns: number, x: number, y: number, z: number, size: number, yaw: number, color: string)
	add(turns, c(x, y, z), c(size, size * 0.7, size * 0.85), color, "Slate", { yaw = yaw })
end

underside(0, 0, 0, 14, 14)

for i, team in Config.Teams do
	local turns = i - 1
	local color = team.Color

	-- Docking module ---------------------------------------------------------
	skirt(turns, 0, 40, 15, 15, color)
	underside(turns, 0, 40, 15, 15)
	for _, sign in { -1, 1 } do
		wing(turns, sign, 40)
		paint(turns, sign * 7.25, 40, 0.5, 15, color, "Neon")
		-- Floor plating and seams
		paint(turns, sign * 4.5, 36.5, 3.4, 4.6, PLATE, "DiamondPlate")
		-- Docking lamps at the bridge end
		add(turns, c(sign * 6.6, 1, 33.6), c(0.3, 1, 0.3), FRAME, "Metal")
		add(turns, c(sign * 6.6, 1.7, 33.6), c(0.45, 0.45, 0.45), color, "Neon", { ball = true })
		-- Low consoles along the sides
		add(turns, c(sign * 6.7, 0.95, 37.5), c(0.6, 0.9, 1.8), FRAME, "Metal")
		add(turns, c(sign * 6.55, 1.45, 37.5), c(0.55, 0.1, 1.6), GLOW, "Neon", { transparency = 0.3 })

		-- Airlock bulkheads
		add(turns, c(sign * 5, 2.3, 46.44), c(1.6, 1.6, 0.1), DARK, "Metal")
		add(turns, c(sign * 5, 2.3, 46.4), c(1.1, 1.1, 0.1), VISOR, "Neon", { yaw = 0, transparency = 0.2 })
		add(turns, c(sign * 5, 1.05, 46.45), c(3.4, 0.18, 0.08), GOLD, "SmoothPlastic")
		add(turns, c(sign * 5, 3.56, 47), c(5.2, 0.14, 1.2), color, "Neon")
		add(turns, c(sign * 3.2, 2.2, 46.55), c(0.35, 3.4, 0.35), WHITE, "Metal")
		antenna(turns, sign * 6.4, 3.6, 47, 3.6, color)
		add(turns, c(sign * 3.2, 4.4, 47), c(0.3, 1.8, 0.3), WHITE, "Metal")
		add(turns, c(sign * 5, 2, 47.6), c(4.6, 2.6, 0.12), HULL, "Metal")
	end
	-- Airlock arch over the silver generator
	add(turns, c(0, 5.2, 47), c(6.8, 0.6, 0.8), WHITE, "Metal")
	add(turns, c(0, 4.82, 46.7), c(5.6, 0.16, 0.16), color, "Neon")
	add(turns, c(0, 5.95, 47), c(2.6, 0.9, 0.3), DARK, "Metal")
	add(turns, c(0, 5.95, 46.82), c(2.1, 0.55, 0.08), color, "Neon")
	paint(turns, 0, 33.25, 14, 0.5, color, "Neon")
	paint(turns, 0, 34.1, 4, 0.25, GOLD)
	paint(turns, 0, 42, 2.6, 2.6, color)
	kiosk(turns, color)
	shopkeeper(turns, 5, 43, color)
	-- Cargo pods stacked opposite the kiosk
	add(turns, c(-5.3, 1, 44), c(1.1, 1, 1.1), PLATE, "Metal", { yaw = 15 })
	add(turns, c(-5.3, 1, 44), c(1.16, 0.2, 1.16), color, "SmoothPlastic", { yaw = 15 })
	add(turns, c(-5.4, 1.85, 44.1), c(0.7, 0.7, 0.7), WHITE, "Metal", { yaw = 40 })
	add(turns, c(-4.2, 0.95, 45.2), c(0.9, 0.9, 0.9), FRAME, "Metal", { yaw = -20 })
	add(turns, c(-4.2, 1.48, 45.2), c(0.6, 0.14, 0.6), GLOW, "Neon", { yaw = -20 })

	-- Ring -------------------------------------------------------------------
	for _, piece in { { 0, 13 }, { 14, 9 }, { -14, 9 } } do
		local x, w = piece[1], piece[2]
		paint(turns, x, 21, w - 1, 0.18, GLOW, "Neon")
		for _, z in { 19, 23 } do
			paint(turns, x, z, w - 0.2, 0.3, FRAME)
		end
		add(turns, c(x, -1.05, 18.42), c(w, 0.5, 0.14), FRAME, "Metal")
		add(turns, c(x, -1.05, 23.58), c(w, 0.5, 0.14), FRAME, "Metal")
		add(turns, c(x, -0.72, 23.6), c(w - 0.6, 0.12, 0.12), GLOW, "Neon")
		truss(turns, x - w / 2, x + w / 2, 21)
	end
	-- Hazard stripes at every break in the ring
	for _, x in { -18, -10, -6, 6, 10, 18 } do
		local edge = x + (if x == -18 or x == -6 or x == 10 then -0.2 else 0.2)
		if x ~= -18 and x ~= 18 then
			paint(turns, edge, 21, 0.55, 4.4, GOLD)
			add(turns, c(edge, -1.5, 21), c(0.3, 0.5, 4.6), GOLD, "Neon")
		end
	end
	paint(turns, 0, 23.25, 12.4, 0.5, color, "Neon")
	paint(turns, 0, 19.6, 3, 0.4, color)
	-- Corner hub: deck markings, a lamp post and a dish underneath
	skirt(turns, 21, 21, 5, 5, GLOW)
	underside(turns, 21, 21, 6, 6)
	paint(turns, 20.5, 20.5, 2.6, 2.6, FRAME)
	add(turns, c(20.5, 0.54, 20.5), c(1.5, 0.04, 1.5), GLOW, "Neon", { yaw = 45 })
	cargo(turns, 22.5, 22.5, AMBER)
	cargo(turns, 13.5, 22.5, GLOW)
	cargo(turns, -13.5, 22.5, GLOW)
	antenna(turns, 22.5, 2.5, 22.5, 3.5, AMBER)
	add(turns, c(22.5, 2.75, 22.5), c(1.1, 0.5, 1.1), PLATE, "Metal", { yaw = 25 })

	-- Reactor deck ------------------------------------------------------------
	skirt(turns, 0, 0, 15, 15, CORE)
	paint(turns, 0, 7.25, 3, 0.5, color, "Neon")
	paint(turns, 4.2, 4.2, 4.6, 4.6, HULL, "Metal")
	paint(turns, 0, 6, 0.3, 1.6, color)
	for _, x in { -2.2, 2.2 } do
		paint(turns, x, 5, 0.12, 4.6, GOLD)
	end
	add(turns, c(6.7, 1.2, 6.7), c(0.7, 1.4, 0.7), FRAME, "Metal", { yaw = 45 })
	add(turns, c(6.7, 2.2, 6.7), c(0.6, 0.6, 0.6), GLOW, "Neon", { ball = true })
	for _, x in { -5, 5 } do
		add(turns, c(x, 2.56, 7), c(3, 0.12, 0.8), GOLD, "SmoothPlastic")
		add(turns, c(x, 1.5, 7.54), c(2.4, 0.2, 0.06), GLOW, "Neon")
		add(turns, c(x, 1.5, 6.46), c(2.4, 0.2, 0.06), GLOW, "Neon")
	end
	reactorFace(turns)
	-- Vent: a launch cradle and rings showing the way up.
	for _, y in { 0.56, 3.5, 6.8 } do
		local half = if y < 1 then 0.95 else 0.85
		local m = if y < 1 then "SmoothPlastic" else "Neon"
		for _, side in { -1, 1 } do
			add(turns, c(0, y, 4 + side * half), c(half * 2 + 0.12, 0.1, 0.1), GLOW, m)
			add(turns, c(side * half, y, 4), c(0.1, 0.1, half * 2 - 0.12), GLOW, m)
		end
	end
	for _, x in { -1.05, 1.05 } do
		for _, z in { 3.05, 4.95 } do
			add(turns, c(x, 1.1, z), c(0.2, 1.2, 0.2), WHITE, "Metal")
			add(turns, c(x, 1.8, z), c(0.3, 0.2, 0.3), GLOW, "Neon", { yaw = 45 })
		end
	end

	-- Asteroid outpost ---------------------------------------------------------
	add(turns, c(33, -3.2, 33), c(7.4, 1.4, 6.6), ROCK_DARK, "Slate", { yaw = 15 })
	add(turns, c(33.4, -4.5, 32.6), c(5.2, 1.6, 5.6), ROCK_DARK, "Slate", { yaw = 40 })
	add(turns, c(32.7, -5.9, 33.3), c(3.4, 1.8, 3.2), ROCK_DEEP, "Slate", { yaw = 65 })
	add(turns, c(33, -7.3, 33), c(1.6, 1.8, 1.6), ROCK_DEEP, "Slate", { yaw = 30 })
	for _, edge in { { 33, 29, 7, 0 }, { 33, 37, 7, 0 }, { 29, 33, 0, 7 }, { 37, 33, 0, 7 } } do
		local x, z = edge[1], edge[2]
		local ox, oz = math.sign(x - 33) * 0.45, math.sign(z - 33) * 0.45
		for _, k in { -1, 1 } do
			local px = x + ox + (if edge[3] > 0 then k * 1.8 else 0)
			local pz = z + oz + (if edge[4] > 0 then k * 1.8 else 0)
			add(
				turns,
				c(px, -1.8 - 0.2 * k, pz),
				c(3, 2.1, 2.6),
				if k < 0 then ROCK else ROCK_DARK,
				"Slate",
				{ yaw = 20 + k * 25 }
			)
		end
	end
	crater(turns, 31, 31.2, 1.6, 20)
	crater(turns, 31.2, 35.3, 1.4, 10)
	add(turns, c(35.5, 2.7, 35.5), c(1.3, 0.6, 1.2), ROCK_DARK, "Slate", { yaw = 30 })
	add(turns, c(35.1, 3.1, 35.8), c(0.7, 0.6, 0.7), ROCK, "Slate", { yaw = 60 })
	-- Survey beacon on the boulder and crystals at the corners
	antenna(turns, 36, 2.5, 36, 3, GLOW)
	for _, spot in { { 36.2, 30.3 }, { 30.3, 36.2 }, { 30, 30 } } do
		add(turns, c(spot[1], 1.2, spot[2]), c(0.35, 1.5, 0.35), GLOW, "Glass", { yaw = 45, transparency = 0.2 })
		add(turns, c(spot[1], 0.66, spot[2]), c(0.8, 0.32, 0.8), ROCK_DEEP, "Slate", { yaw = 15 })
	end

	-- Loose rocks drifting below and beyond
	rockChunk(turns, 13, -10, 31, 2.6, 25, ROCK_DARK)
	rockChunk(turns, 44, -6, 20, 2, 10, ROCK_DARK)
	rockChunk(turns, 46, -9, 46, 4.5, 40, ROCK_DARK)
	rockChunk(turns, 21, -18, 45, 5, 75, ROCK_DARK)

	-- Far off: a small cratered moon beyond each side
	local moon = c(120, 36, 70)
	add(turns, moon, c(18, 18, 18), "C9CDD8", "Slate", { ball = true })
	for _, spot in { { -8, 1, -3, 4 }, { -6, 5, -4, 3 }, { -5, -5, -6, 3.4 }, { -3, 2, -8.4, 2.4 } } do
		add(
			turns,
			c(moon.x + spot[1], moon.y + spot[2], moon.z + spot[3]),
			c(spot[4], spot[4], spot[4]),
			"949AAB",
			"Slate",
			{ ball = true }
		)
	end
	-- A scattering of near stars, so the sky is never empty
	for k = 1, 7 do
		local a = math.rad(k * 12.7)
		local r = 150 + (k * 37) % 50
		local s = 0.5 + (k % 3) * 0.25
		add(
			turns,
			c(math.cos(a) * r, 4 + (k * 53) % 70 - (k % 2) * 40, math.sin(a) * r),
			c(s, s, s),
			if k % 4 == 0 then "BFDBFE" else "FFFFFF",
			"Neon",
			{ ball = true }
		)
	end

	-- The ringed planet far below the station: continents and ring, a quarter at a time
	for _, spot in { { 20, -68, 34, 26 }, { 38, -88, 12, 22 }, { 8, -62, 14, 18 }, { 30, -112, 30, 20 } } do
		add(
			turns,
			c(spot[1], spot[2], spot[3]),
			c(spot[4], spot[4], spot[4]),
			if spot[4] > 21 then "8B5CF6" else "A78BFA",
			"SmoothPlastic",
			{ ball = true }
		)
	end
	for k = 0, 7 do
		local a = math.rad(k * 11.25 + 5.625)
		local function band(r: number, y: number, depth: number, color_: string, clear: number)
			local length = r * math.rad(11.25) + 0.4
			add(
				turns,
				c(math.cos(a) * r, y, math.sin(a) * r),
				c(length, 0.4, depth),
				color_,
				"SmoothPlastic",
				{ yaw = -math.deg(a) - 90, transparency = clear }
			)
		end
		band(70, -100, 9, "F9C784", 0.15)
		band(84, -100.3, 11, "E8A0BF", 0.3)
	end
end

-- The planet itself and its thin air.
add(0, c(0, -100, 0), c(96, 96, 96), "6D4AB8", "SmoothPlastic", { ball = true })
add(0, c(0, -100, 0), c(108, 108, 108), "A5B4FC", "SmoothPlastic", { ball = true, transparency = 0.88 })

local map: Build.Map = {
	Id = "Orbit",
	Name = "Star Station",
	Blurb = "A space station with light gravity",
	Bounds = { min = c(-50, -8, -50), max = c(50, 24, 50) },
	KillBelow = -16,
	Middle = c(0, 14, 0),
	Gravity = 0.65,
	Look = {
		ClockTime = 0,
		Brightness = 2.2,
		Ambient = "9AA3C2",
		OutdoorAmbient = "A6B0D0",
		FogColor = "0B0F1E",
		Haze = 0,
		Density = 0,
		Stars = 5000,
	},
	Boxes = boxes,
	Bases = bases,
	Generators = generators,
	Vents = vents,
	Decor = decor,
	Shopkeepers = shopkeepers,
}
return map
