--!strict
-- Where players wait between matches. It is the same for every map and stays put while the map below it
-- changes. High enough that nobody can build up to it.
local Build = require("./Build")
local Config = require("../Config")

type Cell = Build.Cell

local c, part = Build.c, Build.part

local SLATE, STONE, DEEP = "374151", "6B7280", "4B5263"
local LEAF, WOOD, WIND, TRIM = "3F8F4F", "A9743F", "BAE6FD", "E2E8F0"

local decor: { Build.Decor } = {}
local walls: { Build.Decor } = {}

local function add(turns: number, at: Cell, size: Cell, color: string, materialName: string, look: Build.Extra?)
	part(decor, turns, at, size, color, materialName, look)
end

for i, team in Config.Teams do
	local turns, color = i - 1, team.Color
	-- Lobby: this team's side of the platform faces its base.
	part(walls, turns, c(0, 40, 7.4), c(14.6, 3, 0.2), TRIM, "Glass", { transparency = 0.8 })
	add(turns, c(0, 41.55, 7.4), c(14.6, 0.2, 0.3), WOOD, "Wood")
	add(turns, c(7.4, 40, 7.4), c(0.4, 3.2, 0.4), WOOD, "Wood")
	add(turns, c(0, 38.52, 6.6), c(5, 0.04, 0.6), color, "SmoothPlastic")
	add(turns, c(0, 38.52, 2), c(4.12, 0.04, 0.12), STONE, "SmoothPlastic")
	add(turns, c(6.2, 39, 6.2), c(1.2, 1, 1.2), WOOD, "WoodPlanks")
	add(turns, c(6.2, 40.2, 6.2), c(1.6, 1.6, 1.6), LEAF, "SmoothPlastic", { ball = true })
	add(turns, c(0, 37.1, 5.5), c(11, 0.8, 1.4), STONE, "Slate")
end
add(0, c(0, 38.53, 0), c(1.4, 0.04, 1.4), WIND, "Neon", { yaw = 45 })
add(0, c(0, 36.9, 0), c(10, 1.2, 10), DEEP, "Slate")
add(0, c(0, 35.5, 0), c(4, 1.6, 4), SLATE, "Slate", { yaw = 45 })

return {
	Box = { min = c(-7, 38, -7), max = c(7, 38, 7), color = "CBD5E1", material = "SmoothPlastic" } :: Build.Box,
	Walls = walls, -- solid, so nobody walks off
	Decor = decor,
}
