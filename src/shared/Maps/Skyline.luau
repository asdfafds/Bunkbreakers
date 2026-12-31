--!strict
-- "Neon City": not built yet, so it borrows Updraft's layout.
local Build = require("./Build")
local Updraft = require("./Updraft")

local map: Build.Map = table.clone(Updraft)
map.Id = "Skyline"
map.Name = "Neon City"
map.Blurb = "Rooftops high above a glowing city"
return map
