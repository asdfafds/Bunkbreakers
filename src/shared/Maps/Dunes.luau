--!strict
-- "Buried Dunes": not built yet, so it borrows Updraft's layout.
local Build = require("./Build")
local Updraft = require("./Updraft")

local map: Build.Map = table.clone(Updraft)
map.Id = "Dunes"
map.Name = "Buried Dunes"
map.Blurb = "Desert ruins around a pyramid"
return map
