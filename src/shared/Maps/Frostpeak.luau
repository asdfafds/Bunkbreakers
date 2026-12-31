--!strict
-- "Frostpeak": not built yet, so it borrows Updraft's layout.
local Build = require("./Build")
local Updraft = require("./Updraft")

local map: Build.Map = table.clone(Updraft)
map.Id = "Frostpeak"
map.Name = "Frostpeak"
map.Blurb = "Frozen lake below snowy cliffs"
return map
