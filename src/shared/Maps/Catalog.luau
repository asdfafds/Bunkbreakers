--!strict
-- Every map in the game, in the order players see them. The first is the default.
local Build = require("./Build")

local list: { Build.Map } = {
	require("./Updraft"),
	require("./Skyline"),
	require("./Orbit"),
	require("./Frostpeak"),
	require("./Emberforge"),
	require("./Lagoon"),
	require("./Canopy"),
	require("./Sweetspire"),
	require("./Dunes"),
}

return list
