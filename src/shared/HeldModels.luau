--!strict
-- The shapes of held things, built from plain parts. Positions are from the grip in the hand:
-- -Z points forward, +Y up the arm. Sizes are in studs, turns in degrees.
-- A wedge is full at the bottom and back and slopes down to its front edge. A cylinder lies along X.
local Config = require("./Config")

export type Piece = {
	size: { number },
	at: { number },
	turn: { number }?,
	color: string,
	material: string?,
	shape: ("Ball" | "Wedge" | "Cylinder")?,
	fade: number?, -- transparency
}

local Models: { [string]: { Piece } } = {}

local WOOD, DARKWOOD, LEATHER, STEEL, IRON = "9A6635", "4B3020", "6B3F26", "A8B0BC", "5B6270"
local SILVER, BRIGHT, CORD = "D7DBE2", "F8FAFC", "D6C7A1"
local DIAMOND, ICE, TEAL = Config.Resources.diamond.Color, "CFFAFE", "155E75"
local RED, CRIMSON, BLACK, GOLD = Config.Resources.red.Color, "991B1B", "1F1A24", "E0A526"

local list: { Piece } = {}

local function add(size: { number }, at: { number }, color: string, material: string?, turn: { number }?): Piece
	local piece: Piece = { size = size, at = at, color = color, material = material, turn = turn }
	table.insert(list, piece)
	return piece
end

local function ball(d: number, at: { number }, color: string, material: string?): Piece
	local piece = add({ d, d, d }, at, color, material)
	piece.shape = "Ball"
	return piece
end

local function wedge(size: { number }, at: { number }, color: string, material: string?, turn: { number }?)
	add(size, at, color, material, turn).shape = "Wedge"
end

-- A disc or rod. `axis` is the way it points.
local function rod(length: number, d: number, at: { number }, axis: "X" | "Y" | "Z", color: string, material: string?)
	local turn = if axis == "Y" then { 0, 0, 90 } elseif axis == "Z" then { 0, 90, 0 } else nil
	add({ length, d, d }, at, color, material, turn).shape = "Cylinder"
end

-- A bar from one point to another in the upright plane: points are { y, z }.
local function bar(from: { number }, to: { number }, wide: number, thick: number, color: string, material: string?)
	local dy, dz = to[1] - from[1], to[2] - from[2]
	add(
		{ wide, math.sqrt(dy * dy + dz * dz) + thick * 0.4, thick },
		{ 0, (from[1] + to[1]) / 2, (from[2] + to[2]) / 2 },
		color,
		material,
		{ math.deg(math.atan2(dz, dy)), 0, 0 }
	)
end

-- A bar in the flat plane: points are { x, z }, at height y.
local function flatBar(y: number, from: { number }, to: { number }, thick: number, color: string, material: string?)
	local dx, dz = to[1] - from[1], to[2] - from[2]
	add(
		{ math.sqrt(dx * dx + dz * dz) + thick * 0.4, thick, thick },
		{ (from[1] + to[1]) / 2, y, (from[2] + to[2]) / 2 },
		color,
		material,
		{ 0, math.deg(math.atan2(-dz, dx)), 0 }
	)
end

-- A point towards -Z: two wedges meeting on the middle line, starting at `z`.
local function tip(
	z: number,
	width: number,
	length: number,
	thick: number,
	color: string,
	material: string?,
	y: number?
)
	local mid, half = y or 0, width / 2
	wedge({ thick, half, length }, { 0, mid + half / 2, z - length / 2 }, color, material)
	wedge({ thick, half, length }, { 0, mid - half / 2, z - length / 2 }, color, material, { 0, 0, 180 })
end

-- A slab of blade from `near` to `far` (both along -Z, so far < near).
local function slab(
	near: number,
	far: number,
	width: number,
	thick: number,
	color: string,
	material: string?,
	y: number?
)
	add({ thick, width, near - far }, { 0, y or 0, (near + far) / 2 }, color, material)
end

-- Handle with bands wound around it, centred on the hand.
local function wrap(core: string, band: string, material: string, bands: number)
	rod(0.82, 0.2, { 0, 0, 0 }, "Z", core, "Fabric")
	for i = 1, bands do
		rod(0.07, 0.25, { 0, 0, -0.36 + 0.72 * (i - 1) / (bands - 1) }, "Z", band, material)
	end
end

local function build(id: string, shape: () -> ())
	list = {}
	shape()
	Models[id] = list
end

-- Swords ----------------------------------------------------------------

build("sword1", function() -- a carved practice plank with a lashed crossbar
	wrap(DARKWOOD, CORD, "Fabric", 5)
	ball(0.3, { 0, 0, 0.52 }, WOOD, "Wood")
	add({ 0.22, 0.85, 0.18 }, { 0, 0, -0.5 }, DARKWOOD, "Wood")
	add({ 0.26, 0.22, 0.22 }, { 0, 0, -0.5 }, CORD, "Fabric")
	add({ 0.27, 0.06, 0.26 }, { 0, 0, -0.5 }, CORD, "Fabric", { 45, 0, 0 })
	slab(-0.55, -2.35, 0.36, 0.14, WOOD, "Wood")
	slab(-0.65, -2.2, 0.05, 0.16, DARKWOOD, "Wood", 0.08)
	slab(-1.2, -1.9, 0.04, 0.16, DARKWOOD, "Wood", -0.09)
	ball(0.09, { 0.05, -0.02, -0.95 }, DARKWOOD, "Wood")
	tip(-2.35, 0.36, 0.3, 0.14, WOOD, "Wood")
end)

build("sword2", function() -- knapped stone: uneven, notched and lashed on
	wrap(DARKWOOD, LEATHER, "Fabric", 6)
	add({ 0.3, 0.3, 0.26 }, { 0, 0, 0.53 }, "6B6E75", "Slate", { 45, 0, 0 })
	add({ 0.26, 0.55, 0.24 }, { 0, 0.25, -0.5 }, "6B6E75", "Slate", { 12, 0, 0 })
	add({ 0.26, 0.55, 0.24 }, { 0, -0.25, -0.5 }, "77797F", "Slate", { -20, 0, 0 })
	add({ 0.3, 0.14, 0.34 }, { 0, 0, -0.52 }, LEATHER, "Fabric")
	add({ 0.31, 0.05, 0.4 }, { 0, 0, -0.55 }, CORD, "Fabric", { 40, 0, 0 })
	slab(-0.6, -1.25, 0.5, 0.18, "8D9096", "Slate", 0.02)
	slab(-1.2, -1.85, 0.62, 0.16, "9A9DA3", "Slate", -0.03)
	slab(-1.8, -2.45, 0.48, 0.17, "85888F", "Slate", 0.04)
	-- chips knocked out of and left standing on the edges
	wedge({ 0.15, 0.16, 0.42 }, { 0, 0.33, -1.02 }, "A6A9AF", "Slate")
	wedge({ 0.14, 0.14, 0.34 }, { 0, -0.4, -1.55 }, "A6A9AF", "Slate", { 0, 0, 180 })
	wedge({ 0.15, 0.13, 0.3 }, { 0, 0.32, -2.05 }, "77797F", "Slate", { 180, 0, 0 })
	add({ 0.19, 0.14, 0.14 }, { 0, 0.08, -1.45 }, "74767D", "Slate", { 45, 0, 0 })
	tip(-2.45, 0.48, 0.5, 0.17, "9A9DA3", "Slate", 0.04)
end)

build("sword3", function() -- polished knightly blade with a fuller and drooping quillons
	wrap(BLACK, SILVER, "Metal", 5)
	rod(0.24, 0.42, { 0, 0, 0.53 }, "X", SILVER, "Metal")
	rod(0.28, 0.18, { 0, 0, 0.53 }, "X", "3B82F6", "SmoothPlastic")
	add({ 0.28, 0.34, 0.28 }, { 0, 0, -0.51 }, SILVER, "Metal")
	for _, side in { 1, -1 } do
		bar({ side * 0.1, -0.52 }, { side * 0.46, -0.52 }, 0.18, 0.16, SILVER, "Metal")
		bar({ side * 0.44, -0.52 }, { side * 0.66, -0.74 }, 0.16, 0.14, SILVER, "Metal")
		ball(0.2, { 0, side * 0.69, -0.78 }, BRIGHT, "Metal")
		slab(-0.64, -2.75, 0.09, 0.07, BRIGHT, "Metal", side * 0.19)
		slab(-0.64, -2.75, 0.13, 0.13, SILVER, "Metal", side * 0.09)
	end
	slab(-0.64, -2.75, 0.06, 0.08, IRON, "Metal")
	slab(-0.62, -0.95, 0.4, 0.17, STEEL, "Metal")
	tip(-2.75, 0.47, 0.62, 0.11, SILVER, "Metal")
end)

build("sword4", function() -- cut diamond: a leaf-shaped crystal blade in a winged setting
	wrap(TEAL, SILVER, "Metal", 4)
	add({ 0.24, 0.3, 0.3 }, { 0, 0, 0.55 }, DIAMOND, "Glass", { 45, 0, 0 })
	add({ 0.3, 0.14, 0.14 }, { 0, 0, 0.55 }, ICE, "Neon", { 45, 0, 0 })
	add({ 0.3, 0.42, 0.26 }, { 0, 0, -0.52 }, TEAL, "Metal")
	add({ 0.34, 0.2, 0.2 }, { 0, 0, -0.52 }, ICE, "Neon", { 45, 0, 0 })
	for _, side in { 1, -1 } do
		bar({ side * 0.16, -0.5 }, { side * 0.6, -0.82 }, 0.18, 0.18, TEAL, "Metal")
		add({ 0.2, 0.2, 0.2 }, { 0, side * 0.67, -0.9 }, DIAMOND, "Glass", { 45, 0, 0 })
		-- facets: narrow at the root, swelling towards the point
		bar({ side * 0.17, -0.66 }, { side * 0.2, -1.5 }, 0.09, 0.14, DIAMOND, "Glass")
		bar({ side * 0.2, -1.45 }, { side * 0.36, -2.35 }, 0.09, 0.14, DIAMOND, "Glass")
		bar({ side * 0.36, -2.3 }, { side * 0.3, -2.7 }, 0.09, 0.14, ICE, "Glass")
	end
	slab(-0.65, -2.2, 0.3, 0.1, DIAMOND, "Glass")
	slab(-1.8, -2.65, 0.56, 0.09, DIAMOND, "Glass")
	slab(-0.75, -2.55, 0.07, 0.13, ICE, "Neon")
	tip(-2.65, 0.66, 0.75, 0.11, DIAMOND, "Glass")
end)

build("sword5", function() -- red diamond: long flame blade, swept wings and a glowing heart
	wrap(BLACK, GOLD, "Metal", 5)
	ball(0.3, { 0, 0, 0.58 }, RED, "Neon")
	for _, side in { 1, -1 } do
		bar({ side * 0.08, 0.45 }, { side * 0.22, 0.62 }, 0.12, 0.08, GOLD, "Metal")
		-- wings sweep forward along the blade, with a second spur curling back
		bar({ side * 0.14, -0.5 }, { side * 0.55, -0.6 }, 0.2, 0.2, BLACK, "Metal")
		bar({ side * 0.52, -0.6 }, { side * 0.8, -1.0 }, 0.17, 0.16, GOLD, "Metal")
		bar({ side * 0.78, -0.96 }, { side * 0.72, -1.4 }, 0.12, 0.09, GOLD, "Metal")
		bar({ side * 0.5, -0.58 }, { side * 0.66, -0.26 }, 0.12, 0.1, BLACK, "Metal")
		ball(0.14, { 0, side * 0.67, -0.23 }, RED, "Neon")
		slab(-0.66, -2.9, 0.12, 0.11, CRIMSON, "Metal", side * 0.19)
		slab(-0.66, -2.9, 0.05, 0.06, RED, "Neon", side * 0.27)
		-- barbs
		wedge({ 0.1, 0.24, 0.42 }, { 0, side * 0.36, -1.25 }, CRIMSON, "Metal", { 180, 0, if side > 0 then 180 else 0 })
		wedge({ 0.1, 0.2, 0.36 }, { 0, side * 0.34, -2.35 }, CRIMSON, "Metal", { 180, 0, if side > 0 then 180 else 0 })
	end
	add({ 0.34, 0.46, 0.34 }, { 0, 0, -0.52 }, BLACK, "Metal")
	add({ 0.4, 0.26, 0.26 }, { 0, 0, -0.52 }, RED, "Neon", { 45, 0, 0 })
	add({ 0.37, 0.4, 0.08 }, { 0, 0, -0.34 }, GOLD, "Metal")
	slab(-0.66, -2.9, 0.28, 0.09, BLACK, "Metal")
	slab(-0.8, -2.8, 0.08, 0.12, RED, "Neon")
	tip(-2.9, 0.52, 0.85, 0.1, CRIMSON, "Metal")
	tip(-2.8, 0.14, 0.7, 0.12, RED, "Neon")
end)

-- Hammer ----------------------------------------------------------------

build("hammer", function()
	rod(2.5, 0.22, { 0, 0, -0.75 }, "Z", WOOD, "Wood")
	wrap(LEATHER, DARKWOOD, "Fabric", 5)
	rod(0.14, 0.34, { 0, 0, 0.54 }, "Z", IRON, "Metal")
	rod(0.12, 0.3, { 0, 0, -1.42 }, "Z", IRON, "Metal")
	add({ 0.72, 0.9, 0.7 }, { 0, 0, -1.95 }, "6B7280", "Metal")
	for _, side in { 1, -1 } do
		add({ 0.64, 0.22, 0.62 }, { 0, side * 0.55, -1.95 }, IRON, "Metal")
		add({ 0.86, 0.24, 0.84 }, { 0, side * 0.76, -1.95 }, "8A919E", "Metal")
		add({ 0.8, 0.1, 0.78 }, { 0, side * 0.28, -1.95 }, BLACK, "Metal")
		ball(0.14, { side * 0.37, 0.14, -1.78 }, SILVER, "Metal")
		ball(0.14, { side * 0.37, -0.14, -2.12 }, SILVER, "Metal")
	end
	add({ 0.76, 0.12, 0.74 }, { 0, 0, -1.95 }, GOLD, "Metal")
	wedge({ 0.2, 0.18, 0.3 }, { 0, 0.09, -2.45 }, IRON, "Metal")
	wedge({ 0.2, 0.18, 0.3 }, { 0, -0.09, -2.45 }, IRON, "Metal", { 0, 0, 180 })
end)

-- Bows ------------------------------------------------------------------

-- The arrow that sits on a bow, from the string at `back` to its head.
local function arrow(y: number, back: number, front: number, head: string, material: string)
	rod(back - front, 0.08, { 0, y, (back + front) / 2 }, "Z", CORD, "Wood")
	tip(front, 0.26, 0.32, 0.06, head, material, y)
	for _, side in { 1, -1 } do
		wedge({ 0.04, 0.14, 0.34 }, { 0, y + side * 0.1, back - 0.22 }, "F87171", "Fabric", {
			180,
			0,
			if side > 0 then 180 else 0,
		})
	end
end

-- Both limbs from one list of { y, z } points for the upper one.
local function limbs(points: { { number } }, widths: { number }, color: string, material: string)
	for i = 1, #points - 1 do
		for _, side in { 1, -1 } do
			local from, to = points[i], points[i + 1]
			bar({ side * from[1], from[2] }, { side * to[1], to[2] }, widths[i], widths[i], color, material)
		end
	end
end

build("bow", function() -- a plain curved wooden bow
	limbs(
		{ { 0.3, -0.15 }, { 0.65, -0.1 }, { 0.98, 0.06 }, { 1.28, 0.3 }, { 1.5, 0.58 } },
		{ 0.22, 0.19, 0.16, 0.13 },
		WOOD,
		"Wood"
	)
	add({ 0.26, 0.64, 0.24 }, { 0, 0, -0.15 }, LEATHER, "Fabric")
	for _, side in { 1, -1 } do
		add({ 0.29, 0.07, 0.27 }, { 0, side * 0.3, -0.15 }, CORD, "Fabric")
		ball(0.16, { 0, side * 1.5, 0.58 }, DARKWOOD, "Wood")
		bar({ side * 1.5, 0.6 }, { 0.12, 0.95 }, 0.05, 0.05, BRIGHT)
	end
	arrow(0.12, 0.95, -0.95, STEEL, "Metal")
end)

build("redBow", function() -- taller, double-curved, gold-banded and set with red diamonds
	local curve = { { 0.34, -0.22 }, { 0.72, -0.2 }, { 1.08, 0 }, { 1.4, 0.3 }, { 1.68, 0.46 }, { 1.95, 0.3 } }
	limbs(curve, { 0.26, 0.22, 0.19, 0.15, 0.11 }, CRIMSON, "Metal")
	add({ 0.3, 0.7, 0.28 }, { 0, 0, -0.22 }, BLACK, "Metal")
	ball(0.24, { 0, 0, -0.36 }, RED, "Neon")
	for _, side in { 1, -1 } do
		add({ 0.34, 0.1, 0.32 }, { 0, side * 0.38, -0.22 }, GOLD, "Metal")
		add({ 0.24, 0.09, 0.24 }, { 0, side * 1.08, 0 }, GOLD, "Metal", { side * 35, 0, 0 })
		-- blades along the belly of each limb
		bar({ side * 0.5, -0.36 }, { side * 1.0, -0.42 }, 0.08, 0.1, GOLD, "Metal")
		bar({ side * 1.0, -0.42 }, { side * 1.22, -0.14 }, 0.08, 0.07, GOLD, "Metal")
		ball(0.2, { 0, side * 1.98, 0.28 }, RED, "Neon")
		bar({ side * 1.95, 0.32 }, { 0.12, 1.05 }, 0.05, 0.05, "FCA5A5", "Neon")
	end
	arrow(0.12, 1.05, -1.05, RED, "Neon")
end)

build("crossbow", function() -- stock, trigger, steel prod and a loaded bolt
	add({ 0.3, 0.3, 1.7 }, { 0, 0.02, -0.65 }, WOOD, "Wood")
	add({ 0.28, 0.46, 0.5 }, { 0, -0.1, 0.42 }, DARKWOOD, "Wood", { 12, 0, 0 })
	add({ 0.3, 0.52, 0.1 }, { 0, -0.14, 0.7 }, IRON, "Metal", { 12, 0, 0 })
	add({ 0.18, 0.06, 1.55 }, { 0, 0.2, -0.7 }, IRON, "Metal")
	add({ 0.34, 0.36, 0.14 }, { 0, 0.02, -1.45 }, IRON, "Metal")
	add({ 0.08, 0.28, 0.07 }, { 0, -0.27, -0.18 }, BLACK, "Metal", { 18, 0, 0 })
	add({ 0.08, 0.05, 0.42 }, { 0, -0.42, -0.24 }, IRON, "Metal")
	add({ 0.08, 0.3, 0.05 }, { 0, -0.29, -0.45 }, IRON, "Metal")
	for _, side in { 1, -1 } do
		flatBar(0.06, { 0, -1.55 }, { side * 0.5, -1.52 }, 0.18, STEEL, "Metal")
		flatBar(0.06, { side * 0.48, -1.52 }, { side * 0.92, -1.36 }, 0.14, STEEL, "Metal")
		flatBar(0.06, { side * 0.9, -1.36 }, { side * 1.22, -1.08 }, 0.11, STEEL, "Metal")
		ball(0.15, { side * 1.22, 0.06, -1.08 }, IRON, "Metal")
		flatBar(0.2, { side * 1.22, -1.08 }, { 0, -0.55 }, 0.05, BRIGHT)
		-- the spanning stirrup at the front
		flatBar(-0.02, { side * 0.22, -1.5 }, { side * 0.16, -1.86 }, 0.07, IRON, "Metal")
	end
	flatBar(-0.02, { -0.16, -1.86 }, { 0.16, -1.86 }, 0.07, IRON, "Metal")
	arrow(0.27, -0.55, -1.75, STEEL, "Metal")
end)

-- Tools -----------------------------------------------------------------

local function toolHandle(wood: string)
	rod(2.3, 0.22, { 0, 0, -0.7 }, "Z", wood, "Wood")
	wrap(LEATHER, CORD, "Fabric", 4)
	rod(0.1, 0.3, { 0, 0, 0.48 }, "Z", IRON, "Metal")
end

build("shovel", function() -- a D grip and a broad pointed scoop
	rod(2.1, 0.2, { 0, 0, -0.75 }, "Z", WOOD, "Wood")
	wrap(LEATHER, CORD, "Fabric", 3)
	for _, side in { 1, -1 } do
		bar({ 0, 0.36 }, { side * 0.28, 0.62 }, 0.12, 0.12, WOOD, "Wood")
	end
	add({ 0.14, 0.64, 0.13 }, { 0, 0, 0.66 }, DARKWOOD, "Wood")
	rod(0.36, 0.3, { 0, 0, -1.82 }, "Z", IRON, "Metal")
	add({ 0.12, 0.82, 0.62 }, { 0, 0, -2.3 }, STEEL, "Metal")
	add({ 0.18, 0.82, 0.1 }, { 0, 0, -1.99 }, IRON, "Metal")
	add({ 0.17, 0.1, 0.55 }, { 0, 0, -2.25 }, IRON, "Metal")
	for _, side in { 1, -1 } do
		add({ 0.19, 0.07, 0.62 }, { 0, side * 0.4, -2.3 }, SILVER, "Metal")
	end
	tip(-2.61, 0.82, 0.42, 0.12, STEEL, "Metal")
end)

build("axe", function() -- a bearded single blade with a square poll behind
	toolHandle(WOOD)
	add({ 0.3, 0.44, 0.44 }, { 0, 0, -1.65 }, IRON, "Metal")
	add({ 0.34, 0.08, 0.48 }, { 0, 0.12, -1.65 }, BLACK, "Metal")
	add({ 0.26, 0.24, 0.32 }, { 0, 0.34, -1.65 }, "6B7280", "Metal")
	add({ 0.16, 0.36, 0.34 }, { 0, -0.38, -1.66 }, STEEL, "Metal")
	add({ 0.13, 0.28, 0.58 }, { 0, -0.66, -1.66 }, STEEL, "Metal")
	add({ 0.09, 0.14, 0.82 }, { 0, -0.86, -1.64 }, SILVER, "Metal")
	-- the beard hanging back towards the hand, and the toe
	wedge({ 0.12, 0.3, 0.34 }, { 0, -0.64, -1.24 }, STEEL, "Metal", { 180, 0, 0 })
	wedge({ 0.12, 0.3, 0.22 }, { 0, -0.64, -2.06 }, STEEL, "Metal", { 0, 0, 180 })
	ball(0.12, { 0, 0.02, -1.9 }, SILVER, "Metal")
	rod(0.14, 0.26, { 0, 0, -1.93 }, "Z", IRON, "Metal")
end)

-- A two-ended head curving back towards the hand.
local function pickHead(head: string, edge: string, material: string)
	for _, side in { 1, -1 } do
		bar({ 0, -1.9 }, { side * 0.45, -1.84 }, 0.24, 0.24, head, material)
		bar({ side * 0.43, -1.84 }, { side * 0.82, -1.66 }, 0.19, 0.19, head, material)
		bar({ side * 0.8, -1.66 }, { side * 1.08, -1.4 }, 0.13, 0.13, head, material)
		bar({ side * 1.06, -1.42 }, { side * 1.24, -1.12 }, 0.08, 0.08, edge, material)
	end
end

build("pickaxe", function()
	toolHandle(WOOD)
	pickHead(STEEL, SILVER, "Metal")
	add({ 0.32, 0.36, 0.38 }, { 0, 0, -1.87 }, IRON, "Metal")
	ball(0.14, { 0.16, 0, -1.87 }, SILVER, "Metal")
	ball(0.14, { -0.16, 0, -1.87 }, SILVER, "Metal")
end)

build("diamondPickaxe", function() -- crystal head with a spine of shards and a glowing core
	toolHandle(DARKWOOD)
	pickHead(DIAMOND, ICE, "Glass")
	add({ 0.34, 0.44, 0.42 }, { 0, 0, -1.87 }, TEAL, "Metal")
	add({ 0.4, 0.22, 0.22 }, { 0, 0, -1.87 }, ICE, "Neon", { 45, 0, 0 })
	for _, side in { 1, -1 } do
		add({ 0.12, 0.22, 0.22 }, { 0, side * 0.4, -2.0 }, ICE, "Neon", { 45, 0, 0 })
		add({ 0.1, 0.16, 0.16 }, { 0, side * 0.75, -1.83 }, ICE, "Neon", { 45, 0, 0 })
	end
	tip(-2.08, 0.3, 0.36, 0.16, DIAMOND, "Glass")
end)

-- Special items ---------------------------------------------------------

build("apple", function()
	ball(0.72, { 0, 0, -0.5 }, "DC2626")
	ball(0.56, { 0, 0.1, -0.34 }, "E11D48")
	ball(0.56, { 0, 0.1, -0.66 }, "DC2626")
	ball(0.5, { 0, -0.14, -0.5 }, "B91C1C")
	ball(0.12, { 0.31, 0.14, -0.62 }, "FDA4AF")
	bar({ 0.34, -0.5 }, { 0.58, -0.44 }, 0.07, 0.07, DARKWOOD, "Wood")
	wedge({ 0.05, 0.16, 0.26 }, { 0, 0.52, -0.68 }, "22C55E", "Grass")
	wedge({ 0.05, 0.16, 0.2 }, { 0, 0.52, -0.91 }, "16A34A", "Grass", { 0, 180, 0 })
end)

build("tnt", function()
	for _, at in { { -0.26, 0.14 }, { 0.26, 0.14 }, { 0, -0.14 } } do
		rod(0.9, 0.42, { at[1], 0, -0.6 + at[2] }, "Y", "DC2626")
		rod(0.06, 0.34, { at[1], 0.47, -0.6 + at[2] }, "Y", CORD, "Fabric")
	end
	for _, y in { 0.26, -0.26 } do
		add({ 1.0, 0.11, 0.78 }, { 0, y, -0.58 }, BLACK, "Fabric")
	end
	add({ 0.46, 0.22, 0.05 }, { 0, 0, -0.98 }, CORD, "Fabric")
	bar({ 0.45, -0.74 }, { 0.7, -0.64 }, 0.06, 0.06, DARKWOOD, "Fabric")
	bar({ 0.68, -0.65 }, { 0.84, -0.44 }, 0.06, 0.06, DARKWOOD, "Fabric")
	ball(0.17, { 0, 0.87, -0.4 }, "FBBF24", "Neon")
	add({ 0.05, 0.3, 0.05 }, { 0, 0.87, -0.4 }, "F97316", "Neon", { 45, 0, 0 })
	add({ 0.05, 0.3, 0.05 }, { 0, 0.87, -0.4 }, "F97316", "Neon", { -45, 0, 0 })
end)

build("fireball", function()
	ball(0.62, { 0, 0.05, -0.62 }, "FDE047", "Neon")
	ball(0.86, { 0, 0.05, -0.58 }, "F97316", "Neon").fade = 0.45
	ball(0.3, { 0.24, -0.16, -0.76 }, "EA580C", "Neon")
	ball(0.28, { -0.22, 0.24, -0.5 }, "FB923C", "Neon")
	-- tongues of flame licking back and up
	for i, flame in
		{ { 0, 0.5, -0.35 }, { 0.26, 0.26, -0.18 }, { -0.26, 0.2, -0.12 }, { 0, -0.14, -0.04 }, { 0, 0.26, 0.04 } }
	do
		add({ 0.16, 0.2, 0.5 }, { flame[1], flame[2], flame[3] }, if i % 2 == 0 then "DC2626" else "F97316", "Neon", {
			180 + 20 * (i % 3),
			0,
			0,
		})
		list[#list].shape = "Wedge"
	end
end)

build("speed", function()
	ball(0.76, { 0, 0, -0.5 }, ICE, "Glass").fade = 0.55
	ball(0.6, { 0, -0.04, -0.5 }, "34D399", "Neon")
	ball(0.1, { 0.34, 0.16, -0.66 }, BRIGHT, "Neon")
	ball(0.09, { 0.2, 0.24, -0.34 }, "A7F3D0", "Neon")
	rod(0.34, 0.24, { 0, 0.5, -0.5 }, "Y", ICE, "Glass")
	list[#list].fade = 0.35
	rod(0.08, 0.34, { 0, 0.38, -0.5 }, "Y", GOLD, "Metal")
	rod(0.07, 0.32, { 0, 0.66, -0.5 }, "Y", GOLD, "Metal")
	rod(0.2, 0.2, { 0, 0.78, -0.5 }, "Y", WOOD, "Wood")
end)

build("pearl", function()
	ball(0.5, { 0, 0, -0.5 }, "C084FC", "Neon")
	ball(0.74, { 0, 0, -0.5 }, "7E22CE", "Glass").fade = 0.5
	ball(0.11, { 0.33, 0.16, -0.64 }, BRIGHT, "Neon")
	-- a ring of motes around it
	for i = 1, 8 do
		local a = math.rad(i * 45)
		add(
			{ 0.08, 0.08, 0.16 },
			{ 0, math.sin(a) * 0.52, -0.5 + math.cos(a) * 0.52 },
			if i % 2 == 0 then "E9D5FF" else "A855F7",
			"Neon",
			{ -i * 45 + 90, 0, 0 }
		)
	end
end)

-- A block in the hand looks like the block it places, with darker edges.
for _, id in Config.BlockOrder do
	local info = (Config.Blocks :: any)[id]
	build(id, function()
		add({ 0.9, 0.9, 0.9 }, { 0, 0, -0.5 }, info.Color, info.Material)
		for _, y in { 0.45, -0.45 } do
			add({ 0.95, 0.06, 0.95 }, { 0, y, -0.5 }, "374151")
		end
	end)
end

return Models
