--!strict
-- The colours a team can give its bed. `main` is the big fabric, `dark` its shadow side, `light` the highlights.
export type BedColor = { id: string, name: string, main: string, dark: string, light: string }

local list: { BedColor } = {
	{ id = "crimson", name = "Crimson", main = "EF4444", dark = "991B1B", light = "FCA5A5" },
	{ id = "tangerine", name = "Tangerine", main = "F97316", dark = "9A3412", light = "FDBA74" },
	{ id = "gold", name = "Gold", main = "EAB308", dark = "854D0E", light = "FDE68A" },
	{ id = "lime", name = "Lime", main = "84CC16", dark = "3F6212", light = "D9F99D" },
	{ id = "emerald", name = "Emerald", main = "22C55E", dark = "166534", light = "86EFAC" },
	{ id = "teal", name = "Teal", main = "14B8A6", dark = "115E59", light = "99F6E4" },
	{ id = "sky", name = "Sky", main = "38BDF8", dark = "0369A1", light = "BAE6FD" },
	{ id = "sapphire", name = "Sapphire", main = "3B82F6", dark = "1E3A8A", light = "93C5FD" },
	{ id = "amethyst", name = "Amethyst", main = "8B5CF6", dark = "4C1D95", light = "C4B5FD" },
	{ id = "rose", name = "Rose", main = "EC4899", dark = "9D174D", light = "F9A8D4" },
	{ id = "ivory", name = "Ivory", main = "E7DFCB", dark = "A8997A", light = "FFFBEB" },
	{ id = "midnight", name = "Midnight", main = "334166", dark = "1A2238", light = "8593BC" },
}

local byId: { [string]: BedColor } = {}
for _, color in list do
	byId[color.id] = color
end

local BedColors = {
	List = list,
	ById = byId,
}

local TEAM_DEFAULT: { [string]: string } = { Red = "crimson", Blue = "sapphire", Green = "emerald", Yellow = "gold" }

-- What a team's bed uses when nobody has picked.
function BedColors.defaultFor(team: string): string
	return TEAM_DEFAULT[team] or "ivory"
end

return BedColors
