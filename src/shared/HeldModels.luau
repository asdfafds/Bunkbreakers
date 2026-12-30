--!strict
-- The shapes of held things, built from plain parts. Positions are from the grip in the hand:
-- -Z points forward, +Y up the arm. Sizes are in studs, turns in degrees.
local Config = require("./Config")

export type Piece = {
	size: { number },
	at: { number },
	turn: { number }?,
	color: string,
	material: string?,
	shape: "Ball"?,
}

local WOOD, DARK, STEEL = "8B5A2B", "4B3020", "9CA3AF"

local function piece(size: { number }, at: { number }, color: string, material: string?, turn: { number }?): Piece
	return { size = size, at = at, color = color, material = material, turn = turn }
end

local function ball(diameter: number, at: { number }, color: string, material: string?): Piece
	return { size = { diameter, diameter, diameter }, at = at, color = color, material = material, shape = "Ball" }
end

local function sword(blade: string, material: string, guard: string): { Piece }
	return {
		ball(0.3, { 0, 0, 0.5 }, guard, "Metal"),
		piece({ 0.22, 0.22, 0.8 }, { 0, 0, 0 }, DARK, "Fabric"),
		piece({ 0.25, 1, 0.22 }, { 0, 0, -0.5 }, guard, "Metal"),
		piece({ 0.14, 0.42, 2.3 }, { 0, 0, -1.75 }, blade, material),
		piece({ 0.14, 0.3, 0.3 }, { 0, 0, -2.9 }, blade, material, { 45, 0, 0 }),
	}
end

local function shaft(): Piece
	return piece({ 0.24, 0.24, 2.2 }, { 0, 0, -0.7 }, WOOD, "Wood")
end

local function pickaxe(head: string, material: string): { Piece }
	return {
		shaft(),
		piece({ 0.3, 1.1, 0.3 }, { 0, 0, -1.7 }, head, material),
		piece({ 0.22, 0.6, 0.22 }, { 0, 0.7, -1.52 }, head, material, { 35, 0, 0 }),
		piece({ 0.22, 0.6, 0.22 }, { 0, -0.7, -1.52 }, head, material, { -35, 0, 0 }),
	}
end

local Models: { [string]: { Piece } } = {
	sword1 = sword("B07D48", "Wood", WOOD),
	sword2 = sword("8D9096", "Slate", DARK),
	sword3 = sword("E5E7EB", "Metal", STEEL),
	sword4 = sword(Config.Resources.diamond.Color, "Neon", "1E7490"),
	sword5 = sword(Config.Resources.red.Color, "Neon", "7F1D1D"),
	hammer = {
		shaft(),
		piece({ 0.9, 1.4, 0.8 }, { 0, 0, -1.9 }, "6B7280", "Metal"),
		piece({ 1, 0.2, 0.9 }, { 0, 0.75, -1.9 }, DARK, "Metal"),
		piece({ 1, 0.2, 0.9 }, { 0, -0.75, -1.9 }, DARK, "Metal"),
	},
	bow = {
		piece({ 0.25, 0.7, 0.25 }, { 0, 0, -0.1 }, DARK, "Fabric"),
		piece({ 0.18, 1.1, 0.18 }, { 0, 0.8, 0.1 }, WOOD, "Wood", { 28, 0, 0 }),
		piece({ 0.18, 1.1, 0.18 }, { 0, -0.8, 0.1 }, WOOD, "Wood", { -28, 0, 0 }),
		piece({ 0.05, 2.55, 0.05 }, { 0, 0, 0.36 }, "F3F4F6"),
	},
	-- Longer than the plain bow, with tips that curl forward again and a gem above and below the grip.
	redBow = {
		piece({ 0.3, 0.8, 0.3 }, { 0, 0, -0.2 }, "1F2937", "Metal"),
		ball(0.34, { 0, 0.55, -0.15 }, Config.Resources.red.Color, "Neon"),
		ball(0.34, { 0, -0.55, -0.15 }, Config.Resources.red.Color, "Neon"),
		piece({ 0.22, 1.1, 0.26 }, { 0, 0.95, 0.12 }, "7F1D1D", "Metal", { 35, 0, 0 }),
		piece({ 0.22, 1.1, 0.26 }, { 0, -0.95, 0.12 }, "7F1D1D", "Metal", { -35, 0, 0 }),
		piece({ 0.16, 0.7, 0.18 }, { 0, 1.65, 0.24 }, "1F2937", "Metal", { -30, 0, 0 }),
		piece({ 0.16, 0.7, 0.18 }, { 0, -1.65, 0.24 }, "1F2937", "Metal", { 30, 0, 0 }),
		ball(0.22, { 0, 1.98, 0.05 }, Config.Resources.red.Color, "Neon"),
		ball(0.22, { 0, -1.98, 0.05 }, Config.Resources.red.Color, "Neon"),
		piece({ 0.05, 3.9, 0.05 }, { 0, 0, 0.52 }, "FCA5A5", "Neon"),
	},
	crossbow = {
		piece({ 0.3, 0.35, 1.9 }, { 0, 0, -0.6 }, WOOD, "Wood"),
		piece({ 1.9, 0.18, 0.22 }, { 0, 0.15, -1.45 }, STEEL, "Metal"),
		piece({ 1.8, 0.05, 0.05 }, { 0, 0.2, -0.9 }, "F3F4F6"),
		piece({ 0.1, 0.1, 1.2 }, { 0, 0.24, -1.15 }, DARK, "Wood"),
	},
	shovel = {
		shaft(),
		piece({ 0.8, 0.14, 0.9 }, { 0, 0, -2.2 }, STEEL, "Metal"),
	},
	axe = {
		shaft(),
		piece({ 0.2, 0.7, 0.6 }, { 0, -0.4, -1.6 }, STEEL, "Metal"),
		piece({ 0.12, 0.3, 0.9 }, { 0, -0.88, -1.6 }, "D1D5DB", "Metal"),
	},
	pickaxe = pickaxe(STEEL, "Metal"),
	diamondPickaxe = pickaxe(Config.Resources.diamond.Color, "Neon"),
	apple = {
		ball(0.8, { 0, 0, -0.4 }, "DC2626"),
		piece({ 0.1, 0.3, 0.1 }, { 0, 0.5, -0.4 }, DARK, "Wood"),
		piece({ 0.3, 0.06, 0.18 }, { 0.15, 0.55, -0.4 }, "22C55E"),
	},
	tnt = {
		piece({ 0.9, 0.9, 0.9 }, { 0, 0, -0.5 }, "DC2626"),
		piece({ 0.94, 0.3, 0.94 }, { 0, 0, -0.5 }, "F3F4F6"),
		piece({ 0.1, 0.4, 0.1 }, { 0, 0.62, -0.5 }, DARK, "Fabric"),
		ball(0.18, { 0, 0.86, -0.5 }, "FBBF24", "Neon"),
	},
	fireball = {
		ball(0.9, { 0, 0, -0.5 }, "F97316", "Neon"),
		ball(0.55, { 0, 0.35, -0.3 }, "FBBF24", "Neon"),
	},
	speed = {
		ball(0.75, { 0, 0, -0.4 }, "34D399", "Glass"),
		piece({ 0.25, 0.4, 0.25 }, { 0, 0.5, -0.4 }, "D1FAE5", "Glass"),
		piece({ 0.3, 0.15, 0.3 }, { 0, 0.75, -0.4 }, WOOD, "Wood"),
	},
	pearl = {
		ball(0.7, { 0, 0, -0.4 }, "A855F7", "Neon"),
	},
}

-- A block in the hand looks like the block it places.
for _, id in Config.BlockOrder do
	local info = (Config.Blocks :: any)[id]
	Models[id] = { piece({ 0.9, 0.9, 0.9 }, { 0, 0, -0.5 }, info.Color, info.Material) }
end

return Models
