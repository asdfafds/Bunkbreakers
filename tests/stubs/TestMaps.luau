-- Invented maps that break what Updraft happens to guarantee, for tests/specs/anymap. Each passes the rules of
-- tests/specs/map (four identical sides, room to stand, bridges within a stack of clay).
local Build = require("../../src/shared/Maps/Build")
local Config = require("../../src/shared/Config")

local c, rotate, rotateBox = Build.c, Build.rotate, Build.rotateBox

local function box(x0, y0, z0, x1, y1, z1)
	return { min = c(x0, y0, z0), max = c(x1, y1, z1), color = "7C8798", material = "Slate" }
end

local function make(info)
	local boxes, bases, generators = table.clone(info.centre), {}, { { resource = "red", cell = info.red } }
	for i, team in Config.Teams do
		local turns = i - 1
		for _, one in info.quarter do
			table.insert(boxes, rotateBox(one, turns))
		end
		local bed = {}
		for j, cell in info.bed do
			bed[j] = rotate(cell, turns)
		end
		table.insert(bases, {
			team = team.Id,
			spawn = rotate(info.spawn, turns),
			shop = rotate(info.shop, turns),
			bed = bed,
			generator = rotate(info.generator, turns),
		})
		table.insert(generators, { resource = "diamond", cell = rotate(info.diamond, turns) })
	end
	return {
		Id = info.id,
		Name = info.id,
		Blurb = "A test",
		Bounds = info.bounds,
		KillBelow = -14,
		Middle = info.middle,
		Gravity = info.gravity,
		Boxes = boxes,
		Bases = bases,
		Generators = generators,
		Vents = {},
		Decor = {},
		Shopkeepers = {},
	}
end

return {
	-- Nothing at the centre but a platform in the air, a base of three joined boxes with a wall in front of and
	-- behind a bed that lies sideways, and light gravity.
	Keep = make({
		id = "Keep",
		gravity = 0.5,
		bounds = { min = c(-44, -6, -44), max = c(44, 18, 44) },
		middle = c(0, 9, 0),
		centre = { box(-2, 3, -2, 2, 3, 2) },
		red = c(0, 4, 0),
		quarter = {
			box(-6, -2, 24, 0, 0, 38),
			box(1, -2, 24, 7, 0, 31),
			box(1, -2, 32, 6, 0, 38),
			box(14, -2, 14, 20, 0, 20),
			box(-6, 1, 26, 3, 3, 26),
			box(-3, 1, 32, 4, 2, 32),
		},
		spawn = c(0, 1, 35),
		shop = c(4, 1, 35),
		generator = c(-4, 1, 37),
		bed = { c(-1, 1, 29), c(0, 1, 29) },
		diamond = c(17, 1, 17),
	}),
	-- Big and far apart, with a building where Updraft has open ground in front of the bed, a raised step, and
	-- overhead walkways that join every base to the middle.
	Towers = make({
		id = "Towers",
		bounds = { min = c(-64, -6, -64), max = c(64, 24, 64) },
		middle = c(0, 12, 0),
		centre = { box(-10, -1, -10, 10, 0, 10) },
		red = c(0, 1, 0),
		quarter = {
			box(-8, -1, 40, 8, 0, 56),
			box(-2, -1, 23, 2, 0, 27),
			box(20, -1, 20, 26, 0, 26),
			box(-3, 1, 42, 3, 4, 45),
			box(4, 1, 46, 8, 1, 50),
			box(-8, 1, 40, -8, 6, 40),
			box(-8, 1, 8, -8, 5, 8),
			box(-8, 6, 8, -8, 6, 40),
		},
		spawn = c(0, 1, 53),
		shop = c(5, 1, 53),
		generator = c(-5, 1, 55),
		bed = { c(0, 1, 48), c(0, 1, 49) },
		diamond = c(23, 1, 23),
	}),
}
