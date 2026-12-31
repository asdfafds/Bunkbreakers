--!strict
-- The shape of a map, and helpers for describing one side of it and turning that into all four.
local BlockWorld = require("../Rules/BlockWorld")

export type Cell = BlockWorld.Cell
export type Box = { min: Cell, max: Cell, color: string, material: string }
export type Base = { team: string, spawn: Cell, shop: Cell, bed: { Cell }, generator: Cell }
export type GeneratorSpot = { resource: string, cell: Cell }
-- A part that is only for looks (or, for the lobby walls, only for keeping people in). "at" and "size" are in
-- cells and may be fractions; "yaw" is in degrees.
export type Decor = {
	at: Cell,
	size: Cell,
	color: string,
	material: string,
	yaw: number,
	transparency: number,
	ball: boolean,
}
-- Sky and light, all optional.
export type Look = {
	ClockTime: number?,
	Brightness: number?,
	Ambient: string?, -- hex
	OutdoorAmbient: string?, -- hex
	FogColor: string?, -- hex
	Haze: number?, -- 0 to 10
	Density: number?, -- 0 to 1
	Stars: number?,
}
export type Map = {
	Id: string,
	Name: string,
	Blurb: string, -- one short line for the vote
	Bounds: { min: Cell, max: Cell }, -- where blocks may go
	KillBelow: number, -- cells
	Middle: Cell, -- where new ghosts appear
	Gravity: number?, -- times normal gravity; 1 if left out
	Look: Look?,
	Boxes: { Box }, -- solid ground
	Bases: { Base },
	Generators: { GeneratorSpot },
	Vents: { Cell },
	Decor: { Decor },
	Shopkeepers: { Decor },
}

local Build = {}

function Build.c(x: number, y: number, z: number): Cell
	return { x = x, y = y, z = z }
end

local c = Build.c

function Build.rotate(cell: Cell, turns: number): Cell
	local x, z = cell.x, cell.z
	for _ = 1, turns do
		x, z = -z, x
	end
	-- "+ 0" turns -0 into 0 so that cell keys match
	return c(x + 0, cell.y, z + 0)
end

function Build.rotateBox(box: Box, turns: number): Box
	local a, b = Build.rotate(box.min, turns), Build.rotate(box.max, turns)
	return {
		min = c(math.min(a.x, b.x), a.y, math.min(a.z, b.z)),
		max = c(math.max(a.x, b.x), b.y, math.max(a.z, b.z)),
		color = box.color,
		material = box.material,
	}
end

export type Extra = { yaw: number?, transparency: number?, ball: boolean? }

-- Adds a scenery part, described on the first team's side and turned into place.
function Build.part(
	list: { Decor },
	turns: number,
	at: Cell,
	size: Cell,
	color: string,
	material: string,
	extra: Extra?
)
	local more: Extra = extra or {}
	table.insert(list, {
		at = Build.rotate(at, turns),
		size = size,
		color = color,
		material = material,
		yaw = (more.yaw or 0) - 90 * turns,
		transparency = more.transparency or 0,
		ball = more.ball or false,
	})
end

return Build
