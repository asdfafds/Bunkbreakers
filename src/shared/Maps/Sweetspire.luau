--!strict
-- "Sweetspire": frosted biscuit bases close around a three-layer cake. Ledges spiral up its outside to the red
-- diamonds, and the diamonds sit on doughnuts with a hole in the middle. One quarter is described and rotated.
local Build = require("./Build")
local Config = require("../Config")

type Cell = Build.Cell
type Box = Build.Box
type Base = Build.Base
type GeneratorSpot = Build.GeneratorSpot
type Decor = Build.Decor

local c, rotate, rotateBox, part = Build.c, Build.rotate, Build.rotateBox, Build.part

-- Frosting on the bases is cream, not pink, so that every team colour (red above all) stands out.
local CREAM, BISCUIT, BROWNED = "E6D3AE", "D9A05B", "B9773F"
local CHOC, BERRY, VANILLA, WAFER = "8A5236", "F7A6C4", "FFE29A", "F2C572"
local MINT, LILAC, SKY, LEMON = "97D9BC", "C9B6F5", "A9DCF5", "FDE68A"
local PINK, ROSE, WHITE, DARK = "F58CC0", "E0529C", "FFFFFF", "4A2E2A"
local CANDY = { PINK, MINT, LEMON, LILAC, SKY }

local boxes: { Box } = {}

local function box(list: { Box }, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, color: string)
	local material = if color == BISCUIT or color == WAFER then "Sandstone" else "SmoothPlastic"
	table.insert(list, { min = c(x0, y0, z0), max = c(x1, y1, z1), color = color, material = material })
end

-- The cake stand: a rounded plate, then three layers.
for _, shape in { { 10, 6 }, { 8, 8 }, { 6, 10 } } do
	box(boxes, -shape[1], shape[1], -2, -1, -shape[2], shape[2], BISCUIT)
	box(boxes, -shape[1], shape[1], 0, 0, -shape[2], shape[2], MINT)
end
box(boxes, -7, 7, 1, 3, -7, 7, CHOC)
box(boxes, -5, 5, 4, 6, -5, 5, BERRY)
box(boxes, -3, 3, 7, 9, -3, 3, VANILLA)

local quarter: { Box } = {}

-- A flat piece of ground: biscuit underneath, icing on top.
local function ground(x0: number, x1: number, z0: number, z1: number, icing: string)
	box(quarter, x0, x1, -2, -1, z0, z1, BISCUIT)
	box(quarter, x0, x1, 0, 0, z0, z1, icing)
end

-- Base: a square biscuit with its corners nibbled off.
ground(-4, 4, 21, 33, CREAM)
ground(-6, -5, 23, 31, CREAM)
ground(5, 6, 23, 31, CREAM)

-- Doughnut round (16, 16), with a 3 by 3 hole.
ground(13, 19, 12, 12, PINK)
ground(12, 20, 13, 14, PINK)
ground(12, 14, 15, 17, PINK)
ground(18, 20, 15, 17, PINK)
ground(12, 20, 18, 19, PINK)
ground(13, 19, 20, 20, PINK)

-- The climb. Each side has one flight on each layer, each a face further round the cake, one cell per step.
box(quarter, -2, -2, 1, 1, 8, 9, WAFER)
box(quarter, -1, -1, 1, 2, 8, 9, WAFER)
box(quarter, 0, 1, 1, 3, 8, 9, WAFER)
box(quarter, 6, 6, 4, 4, 2, 2, WAFER)
box(quarter, 6, 6, 4, 5, 1, 1, WAFER)
box(quarter, 6, 6, 4, 6, -1, 0, WAFER)
box(quarter, 2, 2, 7, 7, -4, -4, WAFER)
box(quarter, 1, 1, 7, 8, -4, -4, WAFER)
box(quarter, -1, 0, 7, 9, -4, -4, WAFER)
-- Sugar cubes on the corners: cover from arrows on the way up, and on top.
box(quarter, 7, 7, 4, 5, 7, 7, WHITE)
box(quarter, 5, 5, 7, 8, 5, 5, WHITE)
box(quarter, 3, 3, 10, 10, 3, 3, WHITE)

local bases: { Base } = {}
local generators: { GeneratorSpot } = { { resource = "red", cell = c(0, 10, 0) } }

for i, team in Config.Teams do
	local turns = i - 1
	for _, piece in quarter do
		table.insert(boxes, rotateBox(piece, turns))
	end
	table.insert(bases, {
		team = team.Id,
		spawn = rotate(c(0, 1, 29), turns),
		shop = rotate(c(5, 1, 29), turns),
		bed = { rotate(c(0, 1, 25), turns), rotate(c(0, 1, 26), turns) },
		generator = rotate(c(0, 1, 32), turns),
	})
	table.insert(generators, { resource = "diamond", cell = rotate(c(19, 1, 19), turns) })
end

-- Scenery ------------------------------------------------------------------
-- Looks only. Anything past the edge of an island stays below the floor layer.

local decor: { Decor } = {}
local shopkeepers: { Decor } = {}

local function add(turns: number, at: Cell, size: Cell, color: string, material: string?, look: Build.Extra?)
	part(decor, turns, at, size, color, material or "SmoothPlastic", look)
end

local function ball(turns: number, x: number, y: number, z: number, size: number, color: string, material: string?)
	add(turns, c(x, y, z), c(size, size, size), color, material, { ball = true })
end

-- Little rods of colour lying on a flat top.
local function sprinkles(turns: number, y: number, spots: { { number } })
	for i, spot in spots do
		add(turns, c(spot[1], y, spot[2]), c(0.34, 0.04, 0.09), CANDY[i % #CANDY + 1], nil, { yaw = i * 47 })
	end
end

-- Drips of icing hanging from a top edge. The face looks towards +z of the quarter; "edge" is where it is.
local function drips(turns: number, top: number, edge: number, from: number, to: number, color: string)
	local lengths = { 0.9, 0.45, 1.3, 0.6, 1, 0.35 }
	local i = 0
	for x = from, to, 2.1 do
		i += 1
		local length = lengths[(i - 1) % #lengths + 1]
		add(turns, c(x, top - length / 2, edge + 0.05), c(0.55, length, 0.1), color)
		ball(turns, x, top - length, edge - 0.12, 0.55, color)
	end
	add(turns, c((from + to) / 2, top - 0.14, edge + 0.04), c(to - from + 0.6, 0.28, 0.08), color)
end

-- A lollipop: stick, a round-ish flat head built from three slabs, and a swirl.
local function lollipop(turns: number, x: number, z: number, height: number, width: number, color: string, yaw: number)
	local y = 0.5 + height
	add(turns, c(x, 0.5 + height / 2, z), c(0.18, height, 0.18), WHITE)
	local function slab(w: number, h: number, t: number, tint: string)
		add(turns, c(x, y, z), c(w * width, h * width, t), tint, nil, { yaw = yaw })
	end
	slab(1, 0.6, 0.3, color)
	slab(0.6, 1, 0.32, color)
	slab(0.82, 0.82, 0.34, color)
	slab(0.54, 0.54, 0.38, WHITE)
	slab(0.28, 0.28, 0.42, color)
	add(turns, c(x, y - width * 0.62, z), c(0.5, 0.18, 0.42), LEMON, "Fabric", { yaw = yaw })
end

-- A candy cane bending over towards -x (turned by "yaw").
local function cane(turns: number, x: number, z: number, height: number, color: string, yaw: number)
	local r = math.rad(yaw)
	local ax, az = -math.cos(r), math.sin(r)
	for i = 0, math.floor(height / 0.8) - 1 do
		local tint = if i % 2 == 0 then WHITE else color
		add(turns, c(x, 0.9 + i * 0.8, z), c(0.34, 0.8, 0.34), tint, nil, { yaw = yaw })
	end
	local top = 0.5 + height
	for i, hook in { { 0.12, 0.14 }, { 0.42, 0.3 }, { 0.75, 0.14 }, { 0.87, -0.2 } } do
		local at = c(x + ax * hook[1], top + hook[2], z + az * hook[1])
		add(turns, at, c(0.36, 0.36, 0.36), if i % 2 == 0 then WHITE else color, nil, { yaw = yaw })
	end
end

local function gumdrop(turns: number, x: number, floor: number, z: number, size: number, color: string)
	add(turns, c(x, floor + size * 0.2, z), c(size, size * 0.4, size), color, nil, { yaw = 45 })
	ball(turns, x, floor + size * 0.4, z, size * 0.95, color)
	ball(turns, x + size * 0.2, floor + size * 0.75, z - size * 0.15, size * 0.14, WHITE)
end

-- A wafer fence running along x or z.
local function fence(turns: number, x0: number, z0: number, x1: number, z1: number)
	local length = math.abs(x1 - x0) + math.abs(z1 - z0)
	local count = math.max(1, math.round(length / 1.8))
	for i = 0, count do
		local t = i / count
		local x, z = x0 + (x1 - x0) * t, z0 + (z1 - z0) * t
		add(turns, c(x, 0.98, z), c(0.24, 0.96, 0.24), WAFER, "Sandstone")
		ball(turns, x, 1.55, z, 0.3, CREAM)
	end
	for _, y in { 0.85, 1.2 } do
		local size = c(math.abs(x1 - x0) + 0.1, 0.14, math.abs(z1 - z0) + 0.1)
		add(turns, c((x0 + x1) / 2, y, (z0 + z1) / 2), size, BROWNED, "Sandstone")
	end
end

-- Stepped crumbs under an island, getting darker downwards.
local function underside(turns: number, x: number, z: number, width: number, depth: number)
	add(turns, c(x, -3.1, z), c(width - 1.8, 1.2, depth - 1.8), BROWNED, "Sandstone")
	add(turns, c(x + 0.4, -4.4, z - 0.3), c(width - 4.2, 1.4, depth - 4.2), CHOC)
	add(turns, c(x - 0.3, -5.8, z + 0.3), c(width * 0.28, 1.4, depth * 0.28), DARK, nil, { yaw = 25 })
	ball(turns, x, -7.2, z, math.min(width, depth) * 0.14, PINK)
end

-- The confectioner, facing the spawn (towards -x).
local function shopkeeper(turns: number, x: number, z: number, color: string)
	local function body(at: Cell, size: Cell, tint: string, material: string?, round: boolean?)
		part(shopkeepers, turns, at, size, tint, material or "SmoothPlastic", { ball = round })
	end
	for _, side in { -1, 1 } do
		body(c(x, 0.9, z + side * 0.17), c(0.28, 0.8, 0.26), CHOC, "Fabric")
		body(c(x, 1.7, z + side * 0.4), c(0.22, 0.75, 0.16), "E9B98F")
		body(c(x - 0.27, 2.42, z + side * 0.11), c(0.04, 0.09, 0.09), DARK)
		body(c(x - 0.25, 2.28, z + side * 0.18), c(0.04, 0.08, 0.1), PINK)
	end
	body(c(x, 1.72, z), c(0.45, 0.85, 0.65), color, "Fabric")
	body(c(x - 0.25, 1.5, z), c(0.06, 0.75, 0.5), WHITE, "Fabric")
	body(c(x, 2.38, z), c(0.55, 0.55, 0.55), "E9B98F", nil, true)
	body(c(x, 2.7, z), c(0.46, 0.2, 0.46), WHITE, "Fabric")
	body(c(x, 2.97, z), c(0.56, 0.56, 0.56), WHITE, "Fabric", true)
	body(c(x - 0.29, 2.7, z), c(0.04, 0.1, 0.1), color)
end

-- A sweet stall round the shop cell, in the team's colour.
local function stall(turns: number, color: string)
	local x, z = 5, 29
	for _, dx in { -0.8, 0.8 } do
		for _, dz in { -0.8, 0.8 } do
			for i = 0, 2 do
				add(turns, c(x + dx, 1 + i, z + dz), c(0.18, 1, 0.18), if i % 2 == 0 then WHITE else color)
			end
		end
	end
	for i = -2, 2 do
		local tint = if i % 2 == 0 then color else WHITE
		add(turns, c(x, 3.85, z + i * 0.4), c(2, 0.22, 0.4), tint, "Fabric")
		ball(turns, x - 1, 3.72, z + i * 0.4, 0.4, tint)
	end
	ball(turns, x, 4.25, z, 0.7, "DC2626")
	add(turns, c(x, 4.68, z), c(0.06, 0.3, 0.06), "3F8F4F")
	add(turns, c(x - 0.8, 0.95, z), c(0.34, 0.9, 1.4), WAFER, "Sandstone")
	add(turns, c(x - 0.8, 1.45, z), c(0.55, 0.12, 1.65), CREAM)
	add(turns, c(x - 0.99, 0.95, z), c(0.04, 0.35, 1.4), color)
	for i, tint in { MINT, LEMON, LILAC, PINK } do
		ball(turns, x - 0.8, 1.66, z - 0.85 + i * 0.34, 0.3, tint, "Glass")
	end
end

for i, team in Config.Teams do
	local turns = i - 1
	local color = team.Color

	-- Base: a team-coloured icing border, flags and lamps, so the owner is plain from anywhere.
	underside(turns, 0, 27, 13, 13)
	for _, edge in
		{
			{ 0, 21.05, 8.9, 0.5 },
			{ 0, 33.25, 8.9, 0.5 },
			{ -6.25, 27, 0.5, 9 },
			{ 6.25, 27, 0.5, 9 },
			{ -5.5, 23, 2, 0.5 },
			{ 5.5, 23, 2, 0.5 },
			{ -5.5, 31, 2, 0.5 },
			{ 5.5, 31, 2, 0.5 },
		}
	do
		add(turns, c(edge[1], 0.52, edge[2]), c(edge[3], 0.04, edge[4]), color)
	end
	-- Drips in the team colour below every face of the base
	for face = 0, 3 do
		local side = rotate(c(0, 0, 1), face)
		for n, offset in { -3.6, 0, 3.6 } do
			local along = rotate(c(1, 0, 0), face)
			local x = side.x * 6.55 + along.x * offset
			local z = 27 + side.z * 6.55 + along.z * offset
			local length = if n % 2 == 0 then 1.5 else 0.8
			local flat = if face % 2 == 0 then c(0.9, length, 0.12) else c(0.12, length, 0.9)
			add(turns, c(x, -0.5 - length / 2, z), flat, color)
		end
	end
	for _, x in { -3.8, 3.8 } do
		add(turns, c(x, 3.3, 33.35), c(0.2, 5.6, 0.2), WHITE)
		add(turns, c(x, 4.9, 33.15), c(1.5, 2, 0.1), color, "Fabric")
		add(turns, c(x, 4.9, 33.08), c(0.6, 0.6, 0.05), WHITE, "Fabric")
		ball(turns, x, 6.3, 33.35, 0.6, color, "Neon")
		add(turns, c(x, 1.1, 21.3), c(0.2, 1.2, 0.2), WHITE)
		ball(turns, x, 1.95, 21.3, 0.55, color, "Neon")
	end
	fence(turns, -3, 33.3, -1, 33.3)
	fence(turns, 1, 33.3, 3, 33.3)
	fence(turns, -6.3, 26, -6.3, 30)
	cane(turns, -5.2, 31, 3.2, color, 180)
	cane(turns, 5.2, 24, 2.6, color, 0)
	lollipop(turns, -4, 31.8, 2.6, 1.5, color, 20)
	gumdrop(turns, -5.6, 0.5, 24, 0.9, color)
	gumdrop(turns, -4.7, 0.5, 23, 0.6, MINT)
	gumdrop(turns, 3.6, 0.5, 32.2, 0.8, LEMON)
	sprinkles(turns, 0.52, {
		{ -4.4, 27 },
		{ -2.2, 30.6 },
		{ 2.3, 30.9 },
		{ 1.8, 22 },
		{ 3.9, 23.4 },
	})
	stall(turns, color)
	shopkeeper(turns, 5, 29, color)

	-- Doughnut: a chocolate lining round the hole, drips on the rim, sprinkles and a sweet on top.
	underside(turns, 16, 16, 9, 9)
	for _, side in { -1.56, 1.56 } do
		add(turns, c(16, 0.52, 16 + side), c(3.24, 0.04, 0.12), CHOC)
		add(turns, c(16 + side, 0.52, 16), c(0.12, 0.04, 3), CHOC)
	end
	for n, offset in { -1.8, 1.8 } do
		local length = if n % 2 == 0 then 1.3 else 0.7
		local y = -0.5 - length / 2
		add(turns, c(16 + offset, y, 20.56), c(0.8, length, 0.12), ROSE)
		add(turns, c(16 + offset, y, 11.44), c(0.8, length, 0.12), ROSE)
		add(turns, c(20.56, y, 16 + offset), c(0.12, length, 0.8), ROSE)
		add(turns, c(11.44, y, 16 + offset), c(0.12, length, 0.8), ROSE)
	end
	sprinkles(turns, 0.52, {
		{ 13, 14.2 },
		{ 16.3, 13.2 },
		{ 19.4, 16.4 },
		{ 12.8, 18.6 },
		{ 17.4, 18.2 },
		{ 16.8, 19.8 },
	})
	lollipop(turns, 12.9, 19.3, 2, 1.1, LILAC, 45)
	gumdrop(turns, 19.3, 0.5, 13.4, 0.8, SKY)

	-- The plate under the cake: drips, a path to this side, canes and sweets between the flights.
	drips(turns, -0.5, 10.5, -5.6, 5.8, CREAM)
	for n = 0, 2 do
		add(turns, c(-3.8, 0.52, 8.2 + n * 0.9), c(0.8, 0.04, 0.6), if n % 2 == 0 then color else WHITE)
	end
	cane(turns, 4.6, 9.4, 2.4, ROSE, 0)
	cane(turns, -5.6, 9.4, 2.4, "2FB58A", 180)
	gumdrop(turns, 8, 0.5, 8, 0.8, LEMON)
	gumdrop(turns, 9.2, 0.5, 4.6, 0.7, PINK)
	sprinkles(turns, 0.52, { { 3, 9.3 }, { 5.8, 8.6 }, { -7.4, 8.4 }, { 9.1, 4.3 }, { 9.4, -3.1 }, { 2.2, 10.1 } })

	-- Cake layers: icing over the top edge, a filling stripe, and cherries.
	drips(turns, 3.5, 7.5, -7.2, 7.2, CREAM)
	drips(turns, 6.5, 5.5, -5.2, 5.2, WHITE)
	drips(turns, 9.5, 3.5, -3.2, 3.2, PINK)
	for _, layer in { { 1.8, 7.5, VANILLA }, { 4.8, 5.5, CREAM }, { 7.8, 3.5, BERRY } } do
		local y, half, tint = layer[1] :: number, layer[2] :: number, layer[3] :: string
		add(turns, c(0, y, half + 0.02), c(half * 2 + 0.08, 0.35, 0.04), tint)
		for x = -half + 1, half - 1, 3 do
			ball(turns, x, y - 0.6, half - 0.08, 0.34, ROSE)
		end
	end
	for _, spot in { { -6.6, 6.6, 3.5 }, { -4.6, 4.6, 6.5 } } do
		ball(turns, spot[1], spot[3] + 0.35, spot[2], 0.7, "DC2626")
		add(turns, c(spot[1], spot[3] + 0.82, spot[2]), c(0.06, 0.3, 0.06), "3F8F4F")
	end
	sprinkles(turns, 3.52, { { -3, 6.2 }, { 2.4, 6.6 }, { 4.6, 6 }, { -5, 6.9 }, { 6.9, -5.4 }, { 3.5, 7 } })
	sprinkles(turns, 6.52, { { -2.4, 4.2 }, { 1.7, 4.6 }, { 3.6, 3.9 }, { -3.6, 4.8 } })
	sprinkles(turns, 9.52, { { -1.8, 2.2 }, { 1.2, 2.6 }, { 2.3, 1.4 }, { -2.6, 0.8 } })
	-- A white lip on every step, to make the way up easy to read.
	for _, step in
		{
			{ -2, 1.52, 9.42, 0.9, 0.14 },
			{ -1, 2.52, 9.42, 0.9, 0.14 },
			{ 0.5, 3.52, 9.42, 1.9, 0.14 },
			{ 6.42, 4.52, 2, 0.14, 0.9 },
			{ 6.42, 5.52, 1, 0.14, 0.9 },
			{ 6.42, 6.52, -0.5, 0.14, 1.9 },
			{ 2, 7.52, -4.42, 0.9, 0.14 },
			{ 1, 8.52, -4.42, 0.9, 0.14 },
			{ -0.5, 9.52, -4.42, 1.9, 0.14 },
		}
	do
		add(turns, c(step[1], step[2], step[3]), c(step[4], 0.04, step[5]), WHITE)
	end

	-- Birthday candles on the sugar cubes: the landmark everyone can see.
	for n = 0, 5 do
		add(turns, c(3, 10.75 + n * 0.5, 3), c(0.4, 0.5, 0.4), if n % 2 == 0 then color else WHITE)
	end
	add(turns, c(3, 13.75, 3), c(0.08, 0.35, 0.08), DARK)
	ball(turns, 3, 14.2, 3, 0.7, "FFB347", "Neon")
	ball(turns, 3, 14.55, 3, 0.35, LEMON, "Neon")

	-- Far away: a giant lollipop, a giant cane and candy-floss clouds.
	add(turns, c(30, -8.6, 46), c(0.9, 16, 0.9), WHITE)
	add(turns, c(30, 4.2, 46), c(0.9, 7.2, 0.9), WHITE)
	for n, ring in { { 9, 5.4 }, { 5.4, 9 }, { 7.6, 7.6 } } do
		add(turns, c(30, 11, 46), c(ring[1], ring[2], 1 + n * 0.1), PINK, nil, { yaw = 35 })
	end
	add(turns, c(30, 11, 46), c(4.6, 4.6, 1.6), WHITE, nil, { yaw = 35 })
	add(turns, c(30, 11, 46), c(2.2, 2.2, 1.9), ROSE, nil, { yaw = 35 })
	for n = 0, 9 do
		add(
			turns,
			c(-24, -13.7 + n * 2.4 + (if n > 5 then 1.1 else 0), 50),
			c(1.6, 2.4, 1.6),
			if n % 2 == 0 then WHITE else MINT
		)
	end
	for n, spot in { { -23.4, 11.6 }, { -21.8, 12.6 }, { -20, 12 }, { -19.4, 10.2 } } do
		add(turns, c(spot[1], spot[2], 50), c(1.7, 1.7, 1.7), if n % 2 == 0 then WHITE else MINT)
	end
	for n, cloud in { { -40, -12, 40 }, { 10, -16, 52 }, { 26, -15, 27 }, { -12, -17, 17 } } do
		local tint = if n % 2 == 0 then "FFD3E8" else "F4ECFF"
		ball(turns, cloud[1], cloud[2], cloud[3], 7, tint)
		ball(turns, cloud[1] + 4, cloud[2] - 0.8, cloud[3] + 1, 5, tint)
		ball(turns, cloud[1] - 3.8, cloud[2] - 1.2, cloud[3] - 1, 4.2, tint)
	end
end

local map: Build.Map = {
	Id = "Sweetspire",
	Name = "Sweetspire",
	Blurb = "Candy islands around a cake tower",
	Bounds = { min = c(-40, -6, -40), max = c(40, 22, 40) },
	KillBelow = -14,
	Middle = c(0, 14, 0),
	Look = {
		ClockTime = 14,
		Brightness = 2.2,
		Ambient = "7A6A8C",
		OutdoorAmbient = "B7A6C4",
		FogColor = "F9D5EA",
		Haze = 1.6,
		Density = 0.28,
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
